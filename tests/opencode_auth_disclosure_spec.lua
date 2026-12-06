local config = assert(arg[1], "pass the MkChad config path")
local server_config = assert(arg[2], "pass an isolated server config path")
local mode = assert(arg[3], "pass tls or direct mode")
local candidate = arg[4] -- Opt-in installed native executable; fixtures remain the default.
local canary = assert(vim.env.MKCHAD_DISCLOSURE_CANARY, "missing generated disclosure canary")
local notifications = {}
vim.notify = function(message)
  table.insert(notifications, tostring(message))
end

assert(vim.fn.mkdir(vim.fs.dirname(server_config), "p", 448) ~= 0 or vim.uv.fs_stat(vim.fs.dirname(server_config)))
local config_value = {
  username = "opencode",
  password = canary,
  tls_proxy = mode == "tls",
}
local config_blob = vim.json.encode(config_value)
vim.fn.writefile({ config_blob }, server_config)
assert(vim.uv.fs_chmod(server_config, 384))
vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = server_config
dofile(config)
local lifecycle = vim.g.mkchad_opencode_test_api
local paired_launch = dofile(vim.fs.joinpath(vim.fs.dirname(arg[0]), "opencode_lifecycle_editor_fixture.lua"))(
  assert(vim.env.MKCHAD_OPENCODE_TEST_PLUGIN, "pass the qualified local opencode.nvim path via the disclosure driver")
)
local paths = lifecycle.paths()
assert(vim.fn.mkdir(paths.root, "p", 448) ~= 0 or vim.uv.fs_stat(paths.root))

local function await(invoke, timeout)
  local done, values = false, nil
  invoke(function(...)
    done, values = true, { n = select("#", ...), ... }
  end)
  assert(
    vim.wait(timeout or 40000, function()
      return done
    end, 20),
    "authentication operation timed out"
  )
  return unpack(values, 1, values.n)
end

local function assert_absent(label, value)
  value = value or ""
  assert(not value:find(canary, 1, true), label .. " exposed the generated password")
  assert(not value:find(config_blob, 1, true), label .. " exposed the protected config")
  assert(not value:find(vim.base64.encode("opencode:" .. canary), 1, true), label .. " exposed Basic credentials")
end

local fake = vim.fs.joinpath(paths.root, "opencode")
if not candidate then
  vim.fn.writefile({
    "#!/usr/bin/env python3",
    "import base64, json, os, socket, sys, threading",
    "if len(sys.argv) > 1 and sys.argv[1] == '--version': print('opencode v2.0.26-mkchad.1'); raise SystemExit(0)",
    "password = os.environ['OPENCODE_PASSWORD']",
    "username = os.environ.get('OPENCODE_SERVER_USERNAME', 'opencode')",
    "expected = b'Basic ' + base64.b64encode((username + ':' + password).encode())",
    "sock = socket.socket(); sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)",
    "sock.bind(('127.0.0.1', int(sys.argv[-1]))); sock.listen(64)",
    "def handle(client):",
    "  with client:",
    "    while True:",
    "      raw = b''",
    "      while b'\\r\\n\\r\\n' not in raw:",
    "        part = client.recv(4096)",
    "        if not part: return",
    "        raw += part",
    "      head = raw.split(b'\\r\\n\\r\\n', 1)[0]",
    "      assert head.split()[1] == b'/api/info', 'wrong transport probe route'",
    "      authorization = next((line.split(b':', 1)[1].strip() for line in head.split(b'\\r\\n')[1:] if line.lower().startswith(b'authorization:')), b'')",
    "      if authorization != expected:",
    "        client.sendall(b'HTTP/1.1 401 Unauthorized\\r\\nContent-Length: 0\\r\\nConnection: keep-alive\\r\\n\\r\\n'); continue",
    "      body = json.dumps(dict(version='2.0.26-mkchad.1', pid=os.getpid(), urls=['http://127.0.0.1'], paths=dict(tmp=os.environ['TMPDIR']), capabilities=dict(persistentPty=True))).encode()",
    "      client.sendall(b'HTTP/1.1 200 OK\\r\\nContent-Type: application/json\\r\\nContent-Length: ' + str(len(body)).encode() + b'\\r\\nConnection: keep-alive\\r\\n\\r\\n' + body)",
    "while True:",
    "  client, _ = sock.accept(); threading.Thread(target=handle, args=(client,), daemon=True).start()",
  }, fake)
  assert(vim.uv.fs_chmod(fake, 493))
  vim.env.PATH = paths.root .. ":" .. vim.env.PATH
else
  assert(candidate:sub(1, 1) == "/" and vim.fn.executable(candidate) == 1, "candidate must be an explicit executable")
  vim.env.PATH = vim.fs.dirname(candidate) .. ":" .. vim.env.PATH
end

local terminal_job
package.loaded["snacks.terminal"] = {
  get = function(command, opts)
    paired_launch(command)
    if mode == "tls" then
      assert(opts.env and opts.env.NODE_EXTRA_CA_CERTS)
    else
      assert(not opts.env or not opts.env.NODE_EXTRA_CA_CERTS)
    end
    assert(opts.env.OPENCODE_PASSWORD == canary and opts.env.OPENCODE_SERVER_PASSWORD == canary)
    assert_absent("TUI argv", table.concat(command, "\0"))
    terminal_job = vim.fn.jobstart { "python3", "-c", "import time; time.sleep(60)" }
    return {
      job = terminal_job,
      buf_valid = function()
        return true
      end,
      close = function(self)
        vim.fn.jobstop(self.job)
      end,
    },
      true
  end,
}

local ok, err = xpcall(function()
  local started, start_err = await(lifecycle.ensure_server)
  assert(started, start_err)
  local state = assert(lifecycle.read_state())
  assert(state.transport == (mode == "tls" and "tls-proxy" or "loopback-http"))
  local store_password = mode == "tls" and table.concat(vim.fn.readfile(paths.password), "\n") or nil
  if candidate then
    assert(state.backend.executable == vim.uv.fs_realpath(candidate), "wrong installed candidate was launched")
  end
  local attached, attach_err = await(function(done)
    lifecycle.ensure_local_tui(state, done)
  end)
  assert(attached, attach_err)

  local unauthenticated = { "curl", "--silent", "--output", "/dev/null", "--write-out", "%{http_code}" }
  if mode == "tls" then
    vim.list_extend(unauthenticated, { "--cacert", state.ca_path })
  end
  table.insert(unauthenticated, state.url .. "/api/info")
  local unauthenticated_code = vim.fn.system(unauthenticated)
  assert(vim.v.shell_error == 0 and unauthenticated_code == "401", "unauthenticated public request was not rejected")

  local protected_config = {
    "silent",
    'user = "opencode:' .. canary .. '"',
    'output = "/dev/null"',
    'write-out = "%{http_code}"',
    'url = "' .. state.url .. '/api/info"',
  }
  if mode == "tls" then
    table.insert(protected_config, 2, 'cacert = "' .. state.ca_path .. '"')
  end
  local authenticated_code = vim.fn.system({ "curl", "--config", "-" }, table.concat(protected_config, "\n"))
  assert(vim.v.shell_error == 0 and authenticated_code == "200", "authenticated public request failed")

  local unauthenticated_health, unauthenticated_detail = await(function(done)
    lifecycle.probe_health(state, done, false)
  end)
  assert(
    not unauthenticated_health and unauthenticated_detail.kind == "unauthorized",
    "credential-free proof became readiness"
  )
  vim.env.OPENCODE_PASSWORD = canary .. "-rejected"
  local rejected, rejected_detail = await(function(done)
    lifecycle.managed_state_if_healthy(state, nil, done)
  end)
  assert(not rejected and rejected_detail.kind == "unauthorized", "rejected password authorized attachment")
  assert_absent("rejected password diagnostic", vim.inspect(rejected_detail))
  vim.env.OPENCODE_PASSWORD = canary
  local healthy, detail = await(function(done)
    lifecycle.managed_state_if_healthy(state, nil, done)
  end)
  if candidate and not healthy then
    local subsequent, subsequent_detail = await(function(done)
      lifecycle.probe_health(state, done, true)
    end)
    local current = lifecycle.read_state()
    local diagnostic = {
      detail = detail,
      subsequent_detail = subsequent_detail,
      subsequently_healthy = subsequent ~= nil,
      same_generation = current and current.generation == state.generation or false,
      generation = state.generation,
      backend_pid = state.backend.pid,
      proxy_pid = state.proxy and state.proxy.pid,
    }
    assert_absent("restored-password diagnostic", vim.json.encode(diagnostic))
    vim.fn.writefile({ vim.json.encode(diagnostic) }, vim.fs.joinpath(vim.fn.getcwd(), "readiness-refusal.json"))
  end
  assert(
    healthy and detail.kind == "healthy",
    "authenticated v2 info did not prove readiness (" .. tostring(detail and detail.kind) .. ")"
  )
  if candidate then
    local client = await(function(done)
      vim.system({
        "python3",
        assert(arg[5], "pass the isolated native-client helper"),
        "--client",
        candidate,
        state.url,
        state.ca_path or "",
        vim.fn.getcwd(),
      }, { text = true }, done)
    end)
    assert_absent("native-client failure text", client.stdout .. client.stderr)
    assert(client.code == 0, "installed native TLS/direct PTY proof failed")
    local after_client = await(function(done)
      lifecycle.managed_state_if_healthy(state, nil, done)
    end)
    assert(after_client and after_client.generation == state.generation, "native client replaced managed generation")
  end

  local wrong_pid = vim.deepcopy(state)
  wrong_pid.backend.pid = vim.fn.getpid()
  local mismatched, mismatch_detail = await(function(done)
    lifecycle.managed_state_if_healthy(wrong_pid, nil, done)
  end)
  assert(not mismatched and mismatch_detail, "wrong recorded process authorized attachment")
  assert_absent("process mismatch diagnostic", vim.inspect(mismatch_detail))
  if mode == "tls" then
    local wrong_certificate = vim.deepcopy(state)
    wrong_certificate.certificate_identity = "wrong-certificate"
    local trusted, trust_detail = await(function(done)
      lifecycle.managed_state_if_healthy(wrong_certificate, nil, done)
    end)
    assert(not trusted and trust_detail.kind == "owned-unhealthy", "wrong certificate identity authorized attachment")
    local unpinned = vim.fn.system { "curl", "--silent", "--max-time", "2", state.url .. "/api/info" }
    assert(vim.v.shell_error ~= 0, "private CA was trusted without pinning")
    assert_absent("certificate failure", unpinned)
  end

  if mode == "tls" then
    local internal_url = "http://127.0.0.1:" .. state.backend.port .. "/api/info"
    local internal_unauthenticated = vim.fn.system {
      "curl",
      "--silent",
      "--output",
      "/dev/null",
      "--write-out",
      "%{http_code}",
      internal_url,
    }
    assert(
      vim.v.shell_error == 0 and internal_unauthenticated == "401",
      "unauthenticated internal request was not rejected"
    )
    local internal_authenticated = vim.fn.system(
      { "curl", "--config", "-" },
      table.concat({
        "silent",
        'user = "opencode:' .. canary .. '"',
        'output = "/dev/null"',
        'write-out = "%{http_code}"',
        'url = "' .. internal_url .. '"',
      }, "\n")
    )
    assert(vim.v.shell_error == 0 and internal_authenticated == "200", "authenticated internal request failed")
  end

  assert_absent("state", table.concat(vim.fn.readfile(paths.state), "\n"))
  for _, process in ipairs(state.proxy and { state.backend, state.proxy } or { state.backend }) do
    local argv = table.concat(vim.fn.readfile("/proc/" .. process.pid .. "/cmdline", "b"), "\n")
    assert_absent("process argv", argv)
    assert(not store_password or not argv:find(store_password, 1, true), "process argv exposed keystore password")
  end
  for _, log in ipairs { paths.log, paths.proxy_log } do
    if vim.uv.fs_stat(log) then
      local logged = table.concat(vim.fn.readfile(log, "b"), "\n")
      assert_absent("managed log", logged)
      assert(not store_password or not logged:find(store_password, 1, true), "managed log exposed keystore password")
    end
  end
  assert_absent("notifications", table.concat(notifications, "\n"))
  assert(
    not store_password or not table.concat(notifications, "\n"):find(store_password, 1, true),
    "notifications exposed keystore password"
  )
  if candidate then
    vim.fn.writefile({
      vim.json.encode {
        transport = state.transport,
        url = state.url,
        generation = state.generation,
        backend = state.backend,
        proxy = state.proxy,
        ca_path = state.ca_path,
        unauthenticated_status = unauthenticated_code,
        authenticated_status = authenticated_code,
        rejected_password = rejected_detail.kind,
        wrong_process = mismatch_detail.kind,
        ready = detail.kind,
        secrets_absent = true,
        native_pty_rendered = true,
      },
    }, vim.fs.joinpath(vim.fn.getcwd(), "evidence.json"))
  end
end, debug.traceback)
if terminal_job then
  vim.fn.jobstop(terminal_job)
end
local stopped, stop_err = await(lifecycle.stop_server)
assert(stopped, stop_err)
assert(lifecycle.read_state() == nil, "authenticated fixture cleanup retained state")
assert(ok, err)
vim.uv.fs_unlink(server_config)
vim.cmd "qa!"

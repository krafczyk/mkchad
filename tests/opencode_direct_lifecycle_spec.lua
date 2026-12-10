local config = assert(arg[1], "pass the MkChad OpenCode config path")
local server_config = assert(arg[2], "pass an isolated server config path")
local version = arg[4] or "2.0.26-mkchad.1"

vim.env.OPENCODE_PORT = nil
vim.env.OPENCODE_SERVER_USERNAME = nil
vim.env.OPENCODE_SERVER_PASSWORD = nil
vim.env.OPENCODE_PASSWORD = "synthetic-direct-startup-password"
vim.env.OPENCODE_DB = "environment database.db"

assert(vim.fn.mkdir(vim.fs.dirname(server_config), "p", 448) ~= 0 or vim.uv.fs_stat(vim.fs.dirname(server_config)))
vim.fn.writefile({ vim.json.encode { tls_proxy = false } }, server_config)
assert(vim.uv.fs_chmod(server_config, 384))
vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = server_config
dofile(config)

local lifecycle = vim.g.mkchad_opencode_test_api
local paired_launch = dofile(vim.fs.joinpath(vim.fs.dirname(arg[0]), "opencode_lifecycle_editor_fixture.lua"))(
  assert(arg[3], "pass the qualified local opencode.nvim path")
)
local root = lifecycle.paths().root
assert(vim.fn.mkdir(root, "p", 448) ~= 0 or vim.uv.fs_stat(root))
assert(lifecycle.requested_transport() == "loopback-http")

local function await(invoke, timeout)
  local done, values = false, nil
  invoke(function(...)
    done, values = true, { ... }
  end)
  assert(
    vim.wait(timeout or 15000, function()
      return done
    end, 20),
    "operation timed out"
  )
  return unpack(values)
end

local function process_dead(pid)
  if not vim.uv.fs_stat("/proc/" .. pid) then
    return true
  end
  local stat = table.concat(vim.fn.readfile("/proc/" .. pid .. "/stat"), "")
  return stat:match "%)%s+Z" ~= nil
end

local fake = vim.fs.joinpath(root, "opencode")
local spawn_log = vim.fs.joinpath(root, "backend-spawns.log")
local database_log = vim.fs.joinpath(root, "backend-databases.log")
local info_mode = vim.fs.joinpath(root, "info-mode")
vim.fn.writefile({ "ready" }, info_mode)
vim.fn.writefile({
  "#!/usr/bin/env python3",
  "import base64, json, os, socket, sys, threading",
  "version = os.environ.get('MKCHAD_LIFECYCLE_VERSION', " .. vim.json.encode(version) .. ")",
  "if len(sys.argv) > 1 and sys.argv[1] == '--version': print('opencode v' + version); raise SystemExit(0)",
  "with open(" .. vim.json.encode(spawn_log) .. ", 'a') as out: out.write(str(os.getpid()) + '\\n')",
  "with open("
    .. vim.json.encode(database_log)
    .. ", 'a') as out: out.write(json.dumps(os.environ.get('OPENCODE_DB')) + '\\n')",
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
  "      assert raw.startswith(b'GET /api/info ')",
  "      password = os.environ.get('OPENCODE_PASSWORD')",
  "      username = 'opencode'",
  "      expected = b'Authorization: Basic ' + base64.b64encode((username + ':' + password).encode()) if password else None",
  "      if expected and expected not in raw.split(b'\\r\\n\\r\\n', 1)[0]:",
  "        client.sendall(b'HTTP/1.1 401 Unauthorized\\r\\nContent-Length: 0\\r\\nConnection: keep-alive\\r\\n\\r\\n'); continue",
  "      with open(" .. vim.json.encode(info_mode) .. ") as source: info_mode = source.read().strip()",
  "      reported_version = 'other-' + version[6:] if info_mode == 'wrong-version' else version[:-1] + ('0' if version[-1] != '0' else '1') if info_mode == 'wrong-revision' else version",
  "      body = json.dumps(dict(version=reported_version, pid=os.getpid() + (1 if info_mode == 'wrong-pid' else 0), urls=['http://127.0.0.1:' + sys.argv[-1]], paths=dict(tmp='/tmp/direct-fixture'), capabilities=dict(persistentPty=info_mode != 'no-pty'))).encode()",
  "      status = b'500 Failed' if info_mode == 'failed' else b'503 Unavailable' if info_mode == 'not-ready' else b'200 OK'",
  "      client.sendall(b'HTTP/1.1 ' + status + b'\\r\\nContent-Type: application/json\\r\\nContent-Length: ' + str(len(body)).encode() + b'\\r\\nConnection: keep-alive\\r\\n\\r\\n' + body)",
  "while True:",
  "  client, _ = sock.accept(); threading.Thread(target=handle, args=(client,), daemon=True).start()",
}, fake)
assert(vim.uv.fs_chmod(fake, 493))
vim.env.PATH = root .. ":" .. vim.env.PATH

-- Guard rejected boundaries without allowing an unsafe regression to orphan a child.
local function check_rejected_boundaries(tls)
  local original_spawn, original_rename = vim.uv.spawn, vim.uv.fs_rename
  local detached_spawns, publications = 0, 0
  vim.uv.spawn = function(executable, options, callback)
    if options.detached and type(options.stdio[2]) == "number" then
      detached_spawns = detached_spawns + 1
      return nil, "boundary fixture refuses detached launches"
    end
    return original_spawn(executable, options, callback)
  end
  vim.uv.fs_rename = function(source, destination, ...)
    for _, name in ipairs { "launch", "pending", "state" } do
      if destination == lifecycle.paths()[name] then
        publications = publications + 1
      end
    end
    return original_rename(source, destination, ...)
  end
  local boundaries_ok, boundaries_err = xpcall(function()
    vim.fn.writefile({ vim.json.encode { tls_proxy = tls } }, server_config)
    assert(vim.uv.fs_chmod(server_config, 384))
    assert(lifecycle.load_server_config())
    for _, length in ipairs { 119, 128, 129 } do
      vim.env.MKCHAD_LIFECYCLE_VERSION = "dev-" .. string.rep("a", length - 4)
      local accepted, refusal = await(vim.g.opencode_opts.server.ensure, 40000)
      assert(not accepted and refusal:find("malformed version evidence", 1, true), refusal)
      assert(detached_spawns == 0, "rejected version attempted a detached launch")
      assert(publications == 0, "rejected version published lifecycle authority")
      for _, name in ipairs { "launch", "pending", "state" } do
        assert(not vim.uv.fs_stat(lifecycle.paths()[name]), "rejected version retained " .. name)
      end
      assert(not lifecycle.fence_is_held(), "rejected version retained the lifecycle fence")
    end
  end, debug.traceback)
  vim.uv.spawn, vim.uv.fs_rename = original_spawn, original_rename
  vim.env.MKCHAD_LIFECYCLE_VERSION = nil
  assert(boundaries_ok, boundaries_err)
end
check_rejected_boundaries(false)

local tui_command, tui_ca
package.loaded["snacks.terminal"] = {
  get = function(command, opts)
    paired_launch(command)
    tui_command = command
    tui_ca = opts.env and opts.env.NODE_EXTRA_CA_CERTS
    local job = vim.fn.jobstart { "python3", "-c", "import time; time.sleep(60)" }
    return {
      job = job,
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

assert(lifecycle.read_state() == nil)
local started, start_err = await(vim.g.opencode_opts.server.ensure)
assert(started, start_err)
local state, state_status = lifecycle.read_state()
assert(state_status == "valid" and state.schema == 3 and state.transport == "loopback-http")
assert(state.url == ("http://127.0.0.1:%d"):format(state.port))
assert(state.proxy == nil and state.ca_path == nil and state.certificate_identity == nil)
assert(state.backend.port == state.port)
assert(state.backend.local_version == "opencode v" .. version)
assert(lifecycle.process_is_owned(state))
assert(lifecycle.process_listens_on_port(state.backend.pid, state.port))
assert(vim.json.decode(vim.fn.readfile(database_log)[1]) == "environment database.db", "backend lost OPENCODE_DB")
assert(vim.deep_equal(vim.list_slice(tui_command, 1, 4), { fake, vim.fn.getcwd(), "--server", state.url }))
assert(tui_ca == nil, "direct TUI received a TLS CA setting")
assert(vim.g.opencode_opts.server.ca_cert() == nil, "direct plugin state exposed a CA")
assert(not vim.uv.fs_stat(lifecycle.paths().tls), "direct startup created TLS material")

local response = vim.fn.system {
  "curl",
  "--silent",
  "--show-error",
  "--max-time",
  "2",
  "--write-out",
  "%{http_code}",
  state.url .. "/api/info",
}
assert(vim.v.shell_error == 0 and response == "401", "direct v2 info accepted anonymous readiness")

local admitted_bytes = table.concat(vim.fn.readfile(lifecycle.paths().state), "\n")
local admitted_spawns = #vim.fn.readfile(spawn_log)
local command = vim.fs.joinpath(vim.fs.dirname(vim.fs.dirname(config)), "mkchad", "opencode", "command.lua")
for _, json_mode in ipairs { true, false } do
  local argv = { vim.v.progpath, "--headless", "-u", "NONE", "-l", command, "--", "start" }
  if json_mode then
    table.insert(argv, "--json")
  end
  local result = vim.system(argv, { text = true }):wait(15000)
  assert(result.code == 0, result.stderr .. result.stdout)
  if json_mode then
    assert(result.stdout:match "^%b{}\n$", "warning polluted machine output")
    local decoded = vim.json.decode(result.stdout)
    assert(decoded.ok and decoded.state.server_version == version and decoded.state.generation == state.generation)
  else
    assert(result.stdout == "start: healthy\n", result.stdout)
  end
  assert(not result.stderr:find("warning:", 1, true), "version label emitted a policy warning: " .. result.stderr)
end
assert(#vim.fn.readfile(spawn_log) == admitted_spawns, "standalone start replaced a healthy revision")
vim.fn.writefile({ "no-pty" }, info_mode)
local no_pty_ok, no_pty_err = await(vim.g.opencode_opts.server.ensure, 5000)
assert(no_pty_ok, no_pty_err)
assert(#vim.fn.readfile(spawn_log) == admitted_spawns, "capability observation replaced a backend")
assert(
  table.concat(vim.fn.readfile(lifecycle.paths().state), "\n") == admitted_bytes,
  "capability observation rewrote authority"
)
for _, mode in ipairs { "wrong-version", "wrong-revision", "wrong-pid", "failed", "not-ready" } do
  vim.fn.writefile({ mode }, info_mode)
  local admitted, refusal = await(vim.g.opencode_opts.server.ensure, 5000)
  assert(not admitted and refusal, mode .. " info was admitted")
  assert(#vim.fn.readfile(spawn_log) == admitted_spawns, mode .. " launched a replacement backend")
  assert(not process_dead(state.backend.pid), mode .. " signaled the recorded backend")
  assert(table.concat(vim.fn.readfile(lifecycle.paths().state), "\n") == admitted_bytes, mode .. " rewrote authority")
end
vim.fn.writefile({ "ready" }, info_mode)

local old_generation, old_backend = state.generation, state.backend.pid
local old_port = state.port
assert(vim.uv.kill(old_backend, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(old_backend)
end, 20))
local replacement_requested = false
local replacement = assert(vim.uv.new_tcp())
assert(replacement:bind("127.0.0.1", old_port) == 0)
assert(replacement:listen(8, function(err)
  assert(not err, err)
  replacement_requested = true
end) == 0)
local recovered, recover_err = await(vim.g.opencode_opts.server.ensure)
assert(recovered, recover_err)
state = assert(lifecycle.read_state())
assert(state.transport == "loopback-http" and state.generation ~= old_generation)
assert(state.backend.pid ~= old_backend and state.backend.port == state.port)
assert(state.port ~= old_port, "direct recovery adopted a replacement listener")
assert(not replacement_requested, "direct recovery sent health to a replacement listener")
replacement:close()
assert(not vim.uv.fs_stat(lifecycle.paths().tls), "direct recovery created TLS material")

local function stop_state(active)
  local lock_ok, lock_err = await(lifecycle.acquire_lock)
  assert(lock_ok, lock_err)
  local stopped, stop_err = await(function(done)
    lifecycle.stop_pair(active, vim.uv.hrtime() + 8000 * 1000000, done)
  end, 10000)
  assert(stopped, stop_err)
  assert(process_dead(active.backend.pid))
  assert(vim.uv.fs_unlink(lifecycle.paths().state))
  lifecycle.release_lock()
end

stop_state(state)

local direct_password = "direct-test-password-not-for-output"
vim.env.OPENCODE_PASSWORD = nil
vim.env.OPENCODE_SERVER_PASSWORD = nil
vim.env.OPENCODE_DB = nil
vim.fn.writefile({
  vim.json.encode {
    tls_proxy = false,
    username = "opencode",
    password = direct_password,
    database = "opencode-stable.db",
  },
}, server_config)
assert(vim.uv.fs_chmod(server_config, 384))
assert(lifecycle.load_server_config())
local authenticated, authenticated_err = await(vim.g.opencode_opts.server.ensure)
assert(authenticated, authenticated_err)
state = assert(lifecycle.read_state())
local database_records = vim.fn.readfile(database_log)
assert(
  vim.json.decode(database_records[#database_records]) == "opencode-stable.db",
  "backend lost file database selection"
)
local unauthenticated_code = vim.fn.system {
  "curl",
  "--silent",
  "--output",
  "/dev/null",
  "--write-out",
  "%{http_code}",
  state.url .. "/api/info",
}
assert(vim.v.shell_error == 0 and unauthenticated_code == "401", "direct unauthenticated request was not rejected")
local authenticated_code = vim.fn.system(
  { "curl", "--config", "-" },
  table.concat({
    "silent",
    'user = "opencode:' .. direct_password .. '"',
    'output = "/dev/null"',
    'write-out = "%{http_code}"',
    'url = "' .. state.url .. '/api/info"',
  }, "\n")
)
assert(vim.v.shell_error == 0 and authenticated_code == "200", "direct authenticated request failed")
local encoded_state = table.concat(vim.fn.readfile(lifecycle.paths().state), "\n")
assert(not encoded_state:find(direct_password, 1, true), "direct password leaked into lifecycle state")
local backend_argv = table.concat(vim.fn.readfile("/proc/" .. state.backend.pid .. "/cmdline", "b"), "\n")
assert(not backend_argv:find(direct_password, 1, true), "direct password leaked into backend argv")
stop_state(state)
vim.env.OPENCODE_PASSWORD = "synthetic-direct-startup-password"

local conflict = assert(vim.uv.new_tcp())
assert(conflict:bind("127.0.0.1", 0) == 0 and conflict:listen(1, function() end) == 0)
local conflict_port = conflict:getsockname().port
vim.fn.writefile({ vim.json.encode { tls_proxy = false, port = conflict_port } }, server_config)
assert(vim.uv.fs_chmod(server_config, 384))
assert(lifecycle.load_server_config())
local conflict_ok, conflict_err = await(vim.g.opencode_opts.server.ensure, 5000)
assert(not conflict_ok and conflict_err:find("occupied", 1, true), conflict_err)
assert(lifecycle.read_state() == nil, "direct configured-port conflict published state")
assert(not vim.uv.fs_stat(lifecycle.paths().tls), "direct configured-port conflict created TLS material")
conflict:close()

vim.fn.writefile({ vim.json.encode { tls_proxy = false } }, server_config)
assert(vim.uv.fs_chmod(server_config, 384))
assert(lifecycle.load_server_config())
local spawns_before_failure = #vim.fn.readfile(spawn_log)
vim.g.mkchad_opencode_test_fail_pending_write = true
vim.g.mkchad_opencode_test_pidfd_helper = vim.fs.joinpath(root, "missing-pidfd-helper.py")
local pending_ok, pending_err = await(vim.g.opencode_opts.server.ensure, 5000)
assert(not pending_ok and pending_err:find("injected pending write failure", 1, true), pending_err)
assert(pending_err:find("pidfd signal helper is unavailable", 1, true), pending_err)
local spawn_records = vim.fn.readfile(spawn_log)
assert(#spawn_records == spawns_before_failure + 1, "failed direct pending publication launched a replacement backend")
local untracked_pid = assert(tonumber(spawn_records[#spawn_records]))
assert(not process_dead(untracked_pid), "pending failure fixture did not retain the cleanup-refused backend")
local launch_intent = assert(lifecycle.read_launch_intent())
assert(launch_intent.role == "backend" and launch_intent.pid == untracked_pid)
local blocked_ok, blocked_err = await(vim.g.opencode_opts.server.ensure, 3000)
assert(not blocked_ok and blocked_err:find("unresolved backend launch intent", 1, true), blocked_err)
assert(#vim.fn.readfile(spawn_log) == #spawn_records, "unresolved launch intent allowed another backend spawn")
assert(lifecycle.read_state() == nil and not vim.uv.fs_stat(lifecycle.paths().pending))
assert(vim.uv.kill(untracked_pid, "sigkill"))
assert(
  vim.wait(2000, function()
    return process_dead(untracked_pid)
  end, 20),
  "pending failure fixture backend did not stop"
)
local intent_lock_ok, intent_lock_err = await(lifecycle.acquire_lock, 3000)
assert(intent_lock_ok, intent_lock_err)
assert(lifecycle.remove_matching_launch_intent(launch_intent.generation))
lifecycle.release_lock()
assert(lifecycle.read_launch_intent() == nil)
vim.g.mkchad_opencode_test_fail_pending_write = nil
vim.g.mkchad_opencode_test_pidfd_helper = nil
check_rejected_boundaries(true)
vim.uv.fs_unlink(server_config)

print "opencode direct lifecycle tests passed"

local config = assert(arg[1], "pass the MkChad config path")
local version = arg[3] or "2.0.26-mkchad.1"
vim.env.OPENCODE_PASSWORD = "u6-synthetic-lifecycle-password"
vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME, "server.json")
dofile(config)
local lifecycle = vim.g.mkchad_opencode_test_api
local paired_launch = dofile(vim.fs.joinpath(vim.fs.dirname(arg[0]), "opencode_lifecycle_editor_fixture.lua"))(
  assert(arg[2], "pass the qualified local opencode.nvim path")
)
local root = lifecycle.paths().root
assert(vim.fn.mkdir(root, "p", 448) ~= 0 or vim.uv.fs_stat(root))

local function wait_for(invoke, timeout)
  local done, values = false, nil
  invoke(function(...)
    values, done = { ... }, true
  end)
  assert(
    vim.wait(timeout or 40000, function()
      return done
    end, 20),
    "timed out"
  )
  return unpack(values)
end

local function process_argv(pid)
  local fd = assert(vim.uv.fs_open("/proc/" .. pid .. "/cmdline", "r", 0))
  local content = assert(vim.uv.fs_read(fd, 8192, 0))
  vim.uv.fs_close(fd)
  return vim.split(content, "\0", { plain = true, trimempty = true })
end

local function process_dead(pid)
  if not vim.uv.fs_stat("/proc/" .. pid) then
    return true
  end
  local stat = table.concat(vim.fn.readfile("/proc/" .. pid .. "/stat"), "")
  return stat:match "%)%s+Z" ~= nil
end

local fake = vim.fs.joinpath(root, "opencode")
local request_log = vim.fs.joinpath(root, "requests.log")
vim.fn.writefile({
  "#!/usr/bin/env python3",
  "import base64, json, os, socket, sys, threading, time",
  "version = " .. vim.json.encode(version),
  "if len(sys.argv) > 1 and sys.argv[1] == '--version': print('opencode v' + version); raise SystemExit(0)",
  "expected = b'Basic ' + base64.b64encode(('opencode:' + os.environ['OPENCODE_PASSWORD']).encode())",
  "sock = socket.socket(); sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)",
  "sock.bind(('127.0.0.1', int(sys.argv[-1]))); sock.listen(64)",
  "def handle(client):",
  "  with client:",
  "    if os.environ.get('MKCHAD_LEGACY_REQUEST_RECORD'):",
  "      open(os.environ['MKCHAD_LEGACY_REQUEST_RECORD'], 'wb').write(b'requested')",
  "    while True:",
  "      raw = b''",
  "      while b'\\r\\n\\r\\n' not in raw:",
  "        part = client.recv(4096)",
  "        if not part: return",
  "        raw += part",
  "      head = raw.split(b'\\r\\n\\r\\n', 1)[0]",
  "      target = head.split()[1]",
  "      with open(" .. vim.json.encode(request_log) .. ", 'a') as out: out.write(target.decode('latin1') + '\\n')",
  "      authorization = next((line.split(b':', 1)[1].strip() for line in head.split(b'\\r\\n')[1:] if line.lower().startswith(b'authorization:')), b'')",
  "      if authorization != expected:",
  "        client.sendall(b'HTTP/1.1 401 Unauthorized\\r\\nContent-Length: 0\\r\\nConnection: keep-alive\\r\\n\\r\\n'); continue",
  "      if target == b'/event':",
  '        client.sendall(b\'HTTP/1.1 200 OK\\r\\nContent-Type: text/event-stream\\r\\nConnection: keep-alive\\r\\n\\r\\ndata: {\\"type\\":\\"server.connected\\"}\\n\\n\')',
  "        while True: time.sleep(1)",
  "      body = json.dumps(dict(version=version, pid=os.getpid(), urls=['http://127.0.0.1'], paths=dict(tmp=os.environ['TMPDIR']), capabilities=dict(persistentPty=True))).encode()",
  "      client.sendall(b'HTTP/1.1 200 OK\\r\\nContent-Type: application/json\\r\\nContent-Length: ' + str(len(body)).encode() + b'\\r\\nConnection: keep-alive\\r\\n\\r\\n' + body)",
  "while True:",
  "  client, _ = sock.accept(); threading.Thread(target=handle, args=(client,), daemon=True).start()",
}, fake)
assert(vim.uv.fs_chmod(fake, 493))
vim.env.PATH = root .. ":" .. vim.env.PATH

local tui_count, tui_job, tui_command, tui_ca = 0
package.loaded["snacks.terminal"] = {
  get = function(command, opts)
    paired_launch(command)
    tui_count = tui_count + 1
    tui_command = command
    tui_ca = opts.env and opts.env.NODE_EXTRA_CA_CERTS
    tui_job = vim.fn.jobstart { "python3", "-c", "import time; time.sleep(60)" }
    return {
      job = tui_job,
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

assert(lifecycle.read_state() == nil, "configuration load must remain lazy")
local inactive_info
local inactive_notify = vim.notify
vim.notify = function(message)
  inactive_info = message
end
lifecycle.show_info()
assert(
  vim.wait(3000, function()
    return inactive_info ~= nil
  end, 10),
  "inactive info version probe timed out"
)
vim.notify = inactive_notify
assert(inactive_info and inactive_info:find("inactive/untrusted", 1, true), inactive_info)
assert(lifecycle.read_state() == nil and not vim.uv.fs_stat(lifecycle.paths().tls), "info changed lifecycle state")
vim.env.OPENCODE_PORT = "invalid"
local invalid_ok, invalid_err = wait_for(vim.g.opencode_opts.server.ensure, 1000)
assert(not invalid_ok and invalid_err:find("must be an integer", 1, true), invalid_err)
vim.env.OPENCODE_PORT = nil

local startup_notifications = {}
local startup_notify = vim.notify
vim.notify = function(message)
  table.insert(startup_notifications, tostring(message))
end
local started, start_err = wait_for(vim.g.opencode_opts.server.ensure)
vim.notify = startup_notify
assert(started, start_err)
assert(#startup_notifications == 0, "configured v2 password unexpectedly warned")
local state, state_status = lifecycle.read_state()
assert(state and state_status == "valid" and state.schema == 4 and state.transport == "tls-proxy")
assert(state.url == ("https://127.0.0.1:%d"):format(state.port))
assert(state.backend.port ~= state.port and state.backend.port >= 49152)
assert(state.backend.local_version == "opencode v" .. version)
for _, process in ipairs { state.proxy, state.backend } do
  assert(type(process.process_executable_dev) == "string" and type(process.process_executable_ino) == "string")
  assert(type(process.executable_dev) == "string" and type(process.executable_ino) == "string")
end
assert(type(state.proxy.source_dev) == "string" and type(state.proxy.source_ino) == "string")
assert(lifecycle.process_is_owned(state))
assert(lifecycle.process_listens_on_port(state.proxy.pid, state.port))
assert(lifecycle.process_listens_on_port(state.backend.pid, state.backend.port))
assert(tui_command[1] == state.backend.executable and tui_command[2] == vim.fn.getcwd())
assert(tui_command[3] == "--server" and tui_command[4] == state.url)
assert(tui_ca == state.ca_path, "attached TUI did not receive the managed CA")

local state_paths = lifecycle.paths()
for _, path in ipairs {
  state_paths.state,
  state_paths.log,
  state_paths.proxy_log,
  state_paths.ca,
  state_paths.ca_store,
  state_paths.server_store,
  state_paths.password,
} do
  local stat = assert(vim.uv.fs_stat(path), path)
  assert(stat.mode % 512 == 384, path .. " is not mode 0600")
end
assert(assert(vim.uv.fs_stat(state_paths.root)).mode % 512 == 448)
assert(assert(vim.uv.fs_stat(state_paths.tls)).mode % 512 == 448)
local encoded = table.concat(vim.fn.readfile(state_paths.state), "\n")
assert(not encoded:find("OPENCODE_SERVER_PASSWORD", 1, true))
assert(
  not encoded:find("store.password", 1, true) or encoded:find("--password-file", 1, true),
  "state may contain only the non-secret password path in proxy argv"
)

local without_ca = vim.fn.system { "curl", "--silent", "--show-error", "--max-time", "2", state.url .. "/api/info" }
assert(vim.v.shell_error ~= 0, "curl unexpectedly trusted the private CA")
local with_ca = vim.fn.system {
  "curl",
  "--silent",
  "--show-error",
  "--cacert",
  state.ca_path,
  "--max-time",
  "3",
  state.url .. "/api/info",
}
assert(vim.v.shell_error == 0, with_ca)
local authenticated_info, authenticated_detail = wait_for(function(done)
  lifecycle.probe_health(state, done, true)
end)
assert(authenticated_info and authenticated_detail.kind == "healthy", vim.inspect(authenticated_detail))

local broker_generation = state.generation
local broker_proxy_pid, broker_backend_pid = state.proxy.pid, state.backend.pid
local reused_broker, reuse_broker_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(reused_broker, reuse_broker_err)
state = assert(lifecycle.read_state())
assert(state.schema == 4 and state.transport == "tls-proxy" and state.generation == broker_generation)
assert(
  state.proxy.pid == broker_proxy_pid and state.backend.pid == broker_backend_pid,
  "schema-4 reuse changed the pair"
)

local ca_contents = vim.fn.readfile(state_paths.ca, "b")
vim.fn.writefile({ "invalidated CA fixture" }, state_paths.ca, "b")
assert(vim.uv.fs_chmod(state_paths.ca, 384))
local certificate_info
local certificate_notify = vim.notify
vim.notify = function(message)
  certificate_info = tostring(message)
end
lifecycle.show_info()
assert(
  vim.wait(3000, function()
    return certificate_info ~= nil
  end, 10),
  "certificate-mismatch info timed out"
)
vim.notify = certificate_notify
assert(certificate_info:find("certificate identity validation failed; no request sent", 1, true), certificate_info)
assert(not certificate_info:find("HTTPS endpoint:", 1, true), certificate_info)
vim.fn.writefile(ca_contents, state_paths.ca, "b")
assert(vim.uv.fs_chmod(state_paths.ca, 384))
assert(lifecycle.certificate_identity(state_paths) == state.certificate_identity)

-- Diagnostics use active state during a requested/active mode mismatch and
-- explain the explicit transition sequence without mutating the generation.
vim.fn.writefile({ vim.json.encode { tls_proxy = false } }, lifecycle.server_config_path)
assert(vim.uv.fs_chmod(lifecycle.server_config_path, 384))
assert(lifecycle.load_server_config())
local mismatch_info
local mismatch_notify = vim.notify
vim.notify = function(message)
  mismatch_info = tostring(message)
end
lifecycle.show_info()
assert(
  vim.wait(3000, function()
    return mismatch_info and mismatch_info:find("HTTPS endpoint: healthy", 1, true)
  end, 10),
  mismatch_info or "mode-mismatch info timed out"
)
vim.notify = mismatch_notify
assert(mismatch_info:find("URL: " .. state.url, 1, true), mismatch_info)
assert(mismatch_info:find("Mode mismatch: requested loopback-http, active tls-proxy", 1, true), mismatch_info)
assert(mismatch_info:find(":OpenCodeStop, restart Neovim", 1, true), mismatch_info)
local mismatch_ok, mismatch_err = wait_for(vim.g.opencode_opts.server.ensure, 3000)
assert(not mismatch_ok and mismatch_err:find("differs from active", 1, true), mismatch_err)
assert(lifecycle.read_state().generation == state.generation, "mode mismatch changed the active generation")
vim.fn.writefile({ vim.json.encode { tls_proxy = true } }, lifecycle.server_config_path)
assert(vim.uv.fs_chmod(lifecycle.server_config_path, 384))
assert(lifecycle.load_server_config())

vim.env.OPENCODE_PASSWORD = "wrong-for-fixture"
local public_401 = vim.fn.system {
  "curl",
  "--silent",
  "--cacert",
  state.ca_path,
  "--user",
  "opencode:wrong-for-fixture",
  "--write-out",
  "%{http_code}",
  "--output",
  "/dev/null",
  state.url .. "/api/info",
}
assert(vim.v.shell_error == 0 and public_401 == "401", "public authenticated endpoint did not return 401")
local internal_401 = vim.fn.system {
  "curl",
  "--silent",
  "--user",
  "opencode:wrong-for-fixture",
  "--write-out",
  "%{http_code}",
  "--output",
  "/dev/null",
  "http://127.0.0.1:" .. state.backend.port .. "/api/info",
}
assert(vim.v.shell_error == 0 and internal_401 == "401", "direct internal authenticated endpoint did not return 401")
local auth_ok, auth_err = wait_for(vim.g.opencode_opts.server.ensure, 5000)
assert(not auth_ok and auth_err:find("authentication failed", 1, true), auth_err)
assert(lifecycle.read_state().generation == state.generation, "401 replaced the managed pair")
vim.env.OPENCODE_PASSWORD = "u6-synthetic-lifecycle-password"

assert(vim.uv.kill(vim.fn.jobpid(tui_job), "sigkill"))
assert(vim.wait(1000, function()
  return vim.fn.jobwait({ tui_job }, 0)[1] ~= -1
end, 20))
assert(wait_for(vim.g.opencode_opts.server.ensure))
assert(tui_count == 2, "dead local TUI was not recreated")

-- Explicit stop cleans either separately verified TLS survivor without
-- launching a replacement.
local backend_dead_state = assert(lifecycle.read_state())
assert(vim.uv.kill(backend_dead_state.backend.pid, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(backend_dead_state.backend.pid)
end, 20))
local stop_notice
local original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(10000, function()
    return stop_notice ~= nil
  end, 20),
  "backend-death explicit stop timed out"
)
vim.notify = original_notify
assert(stop_notice:find("Stopped shared OpenCode broker and backend", 1, true), stop_notice)
assert(process_dead(backend_dead_state.proxy.pid), "backend-death explicit stop left the proxy alive")
assert(lifecycle.read_state() == nil, "backend-death explicit stop retained state")
assert(wait_for(vim.g.opencode_opts.server.ensure))

local proxy_dead_state = assert(lifecycle.read_state())
assert(vim.uv.kill(proxy_dead_state.proxy.pid, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(proxy_dead_state.proxy.pid)
end, 20))
local proxy_dead_encoded = table.concat(vim.fn.readfile(state_paths.state), "\n")
local failed_stop_notice
original_notify = vim.notify
vim.notify = function(message)
  failed_stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(5000, function()
    return failed_stop_notice ~= nil
  end, 20),
  "broker-death explicit stop timed out"
)
vim.notify = original_notify
assert(failed_stop_notice:find("recorded broker control path remains present", 1, true), failed_stop_notice)
assert(table.concat(vim.fn.readfile(state_paths.state), "\n") == proxy_dead_encoded)
assert(not process_dead(proxy_dead_state.backend.pid), "broker-dead stop signaled the surviving backend")

assert(vim.uv.kill(proxy_dead_state.backend.pid, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(proxy_dead_state.backend.pid)
end, 20))
local both_dead_stop_notice
original_notify = vim.notify
vim.notify = function(message)
  both_dead_stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(5000, function()
    return both_dead_stop_notice ~= nil
  end, 20),
  "both-dead explicit stop timed out"
)
vim.notify = original_notify
assert(both_dead_stop_notice:find("Stopped shared OpenCode broker and backend", 1, true), both_dead_stop_notice)
assert(lifecycle.read_state() == nil, "both-dead explicit stop retained state")
assert(wait_for(vim.g.opencode_opts.server.ensure), "both-dead schema-4 recovery did not reconcile safely")
state = assert(lifecycle.read_state())

local first_generation = state.generation
local first_ca = state.certificate_identity
local first_port = state.port
local old_backend = state.backend.pid
local stream_output = {}
local stream_job = vim.fn.jobstart({
  "curl",
  "--silent",
  "--show-error",
  "--no-buffer",
  "--cacert",
  state.ca_path,
  "--max-time",
  "30",
  "--config",
  "-",
  state.url .. "/event",
}, {
  on_stdout = function(_, data)
    if data then
      vim.list_extend(stream_output, data)
    end
  end,
})
assert(stream_job > 0)
vim.fn.chansend(stream_job, 'user = "opencode:' .. vim.env.OPENCODE_PASSWORD .. '"\n')
vim.fn.chanclose(stream_job, "stdin")
assert(
  vim.wait(5000, function()
    return table.concat(stream_output, "\n"):find("server.connected", 1, true) ~= nil
  end, 20),
  "TLS client stream did not connect"
)
local requests_before_death = #vim.fn.readfile(request_log)
assert(vim.uv.kill(state.proxy.pid, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(state.proxy.pid)
end, 20))
assert(
  vim.wait(3000, function()
    return vim.fn.jobwait({ stream_job }, 0)[1] ~= -1
  end, 20),
  "proxy death did not disconnect the existing client stream"
)
local dead_proxy_state = table.concat(vim.fn.readfile(state_paths.state), "\n")
vim.wait(700, function()
  return false
end, 20)
assert(table.concat(vim.fn.readfile(state_paths.state), "\n") == dead_proxy_state, "watchdog changed dead-proxy state")
assert(not process_dead(old_backend), "watchdog stopped the surviving backend")

local dead_proxy_info
original_notify = vim.notify
vim.notify = function(message)
  dead_proxy_info = tostring(message)
end
lifecycle.show_info()
assert(
  vim.wait(5000, function()
    return dead_proxy_info ~= nil
  end, 20),
  "dead-proxy info timed out"
)
vim.notify = original_notify
assert(dead_proxy_info:find("no request sent", 1, true), dead_proxy_info)
local dead_reload_ok = wait_for(function(done)
  lifecycle.direct_control("reload", done)
end, 5000)
assert(not dead_reload_ok, "reload accepted a dead proxy")
assert(
  table.concat(vim.fn.readfile(state_paths.state), "\n") == dead_proxy_state,
  "info or reload changed dead-proxy state"
)
assert(not process_dead(old_backend), "info or reload stopped the surviving backend")
assert(#vim.fn.readfile(request_log) == requests_before_death, "info or reload sent a request after proxy death")
local recovered, recover_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(not recovered and recover_err:find("broker recovery", 1, true), recover_err)
assert(table.concat(vim.fn.readfile(state_paths.state), "\n") == dead_proxy_state, "broker-dead recovery changed state")
assert(vim.uv.kill(old_backend, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(old_backend)
end, 20))
recovered, recover_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(recovered, recover_err)
state = assert(lifecycle.read_state())
assert(state.generation ~= first_generation and state.certificate_identity == first_ca)
assert(state.port == first_port, "proxy-only recovery did not reuse the free public port")
assert(process_dead(old_backend), "proxy-only recovery did not stop the old backend")

local captured_port = state.port
local captured_generation = state.generation
local captured_backend = state.backend.pid
assert(vim.uv.kill(state.proxy.pid, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(state.proxy.pid)
end, 20))
assert(
  vim.wait(5000, function()
    return lifecycle.port_is_available(captured_port)
  end, 20),
  "captured public port did not become reusable"
)
local replacement_requested = false
local replacement = assert(vim.uv.new_tcp())
assert(replacement:bind("127.0.0.1", captured_port) == 0)
local replacement_listened, replacement_listen_err = replacement:listen(8, function(err)
  assert(not err, err)
  replacement_requested = true
end)
assert(replacement_listened == 0 or replacement_listened == true, replacement_listen_err)
assert(vim.uv.kill(captured_backend, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(captured_backend)
end, 20))
local recaptured, recapture_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(recaptured, recapture_err)
state = assert(lifecycle.read_state())
assert(state.generation ~= captured_generation and state.port ~= captured_port)
assert(state.certificate_identity == first_ca, "occupied-port recovery rotated the CA")
assert(process_dead(captured_backend), "occupied-port recovery left the old backend alive")
assert(not replacement_requested, "recovery sent a request to the replacement listener")
replacement:close()

local proxy_before_backend_death = state.proxy.pid
assert(vim.uv.kill(state.backend.pid, "sigkill"))
assert(vim.wait(2000, function()
  return process_dead(state.backend.pid)
end, 20))
local backend_recovery, backend_recovery_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(not backend_recovery and backend_recovery_err:find("broker recovery", 1, true), backend_recovery_err)
stop_notice = nil
original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(10000, function()
    return stop_notice ~= nil
  end, 20),
  "broker cleanup after backend death timed out"
)
vim.notify = original_notify
assert(stop_notice:find("Stopped shared OpenCode broker and backend", 1, true), stop_notice)
assert(wait_for(vim.g.opencode_opts.server.ensure))
state = assert(lifecycle.read_state())
assert(state.proxy.pid ~= proxy_before_backend_death, "backend-death cleanup did not replace the broker")
assert(state.certificate_identity == first_ca, "ordinary recovery rotated the public certificate")

stop_notice = nil
original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(10000, function()
    return stop_notice ~= nil
  end, 20),
  "TLS-to-direct broker stop timed out"
)
vim.notify = original_notify
assert(stop_notice:find("Stopped shared OpenCode broker and backend", 1, true), stop_notice)
assert(lifecycle.read_state() == nil)

-- Explicit TLS/direct transitions preserve retained certificates, refuse stale
-- opposite-mode ensures, and do not touch Java or keytool in direct mode.
local retained_ca = table.concat(vim.fn.readfile(state_paths.ca), "\n")
local dependency_marker = vim.fs.joinpath(root, "direct-dependency-invoked")
local failing_dependency = {
  "#!/bin/sh",
  "touch " .. vim.fn.shellescape(dependency_marker),
  "exit 97",
}
local fake_java = vim.fs.joinpath(root, "java")
local fake_keytool = vim.fs.joinpath(root, "keytool")
vim.fn.writefile(failing_dependency, fake_java)
vim.fn.writefile(failing_dependency, fake_keytool)
assert(vim.uv.fs_chmod(fake_java, 493) and vim.uv.fs_chmod(fake_keytool, 493))
vim.g.mkchad_opencode_test_proxy_source = vim.fs.joinpath(root, "missing-direct-proxy-source.java")
vim.fn.writefile({ vim.json.encode { tls_proxy = false } }, lifecycle.server_config_path)
assert(vim.uv.fs_chmod(lifecycle.server_config_path, 384))
assert(lifecycle.load_server_config())
local direct_started, direct_start_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(direct_started, direct_start_err)
local direct_state = assert(lifecycle.read_state())
assert(direct_state.transport == "loopback-http" and not direct_state.proxy and not direct_state.ca_path)
assert(not vim.uv.fs_stat(dependency_marker), "direct startup invoked Java or keytool")
assert(table.concat(vim.fn.readfile(state_paths.ca), "\n") == retained_ca, "direct mode changed retained CA material")

vim.fn.writefile({ vim.json.encode { tls_proxy = true } }, lifecycle.server_config_path)
assert(vim.uv.fs_chmod(lifecycle.server_config_path, 384))
assert(lifecycle.load_server_config())
local stale_tls_ok, stale_tls_err = wait_for(vim.g.opencode_opts.server.ensure, 3000)
assert(not stale_tls_ok and stale_tls_err:find("differs from active", 1, true), stale_tls_err)
assert(
  lifecycle.read_state().generation == direct_state.generation,
  "opposite-mode ensure replaced the direct generation"
)

stop_notice = nil
original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(10000, function()
    return stop_notice ~= nil
  end, 20),
  "direct transition stop timed out"
)
vim.notify = original_notify
assert(stop_notice:find("Stopped shared OpenCode direct backend", 1, true), stop_notice)
assert(lifecycle.read_state() == nil)
assert(vim.uv.fs_unlink(fake_java) and vim.uv.fs_unlink(fake_keytool))
vim.g.mkchad_opencode_test_proxy_source = nil
local tls_restarted, tls_restart_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(tls_restarted, tls_restart_err)
state = assert(lifecycle.read_state())
assert(state.transport == "tls-proxy" and state.certificate_identity == first_ca)
assert(
  table.concat(vim.fn.readfile(state_paths.ca), "\n") == retained_ca,
  "TLS re-enable changed valid retained CA material"
)
stop_notice = nil
original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(10000, function()
    return stop_notice ~= nil
  end, 20),
  "TLS test cleanup stop timed out"
)
vim.notify = original_notify
assert(stop_notice:find("Stopped shared OpenCode broker and backend", 1, true), stop_notice)
assert(lifecycle.read_state() == nil)

vim.g.mkchad_opencode_test_fail_pending_write_after = 2
vim.g.mkchad_opencode_test_pidfd_helper = vim.fs.joinpath(root, "missing-pidfd-helper.py")
local proxy_pending_ok, proxy_pending_err = wait_for(vim.g.opencode_opts.server.ensure, 10000)
assert(
  not proxy_pending_ok and proxy_pending_err:find("Java 21 broker or OpenCode executable is unavailable", 1, true),
  proxy_pending_err
)
assert(lifecycle.read_launch_intent() == nil and lifecycle.read_pending() == nil and lifecycle.read_state() == nil)
local proxy_blocked_ok, proxy_blocked_err = wait_for(vim.g.opencode_opts.server.ensure, 3000)
assert(
  not proxy_blocked_ok and proxy_blocked_err:find("Java 21 broker or OpenCode executable is unavailable", 1, true),
  proxy_blocked_err
)
vim.g.mkchad_opencode_test_fail_pending_write_after = nil
vim.g.mkchad_opencode_test_pidfd_helper = nil

-- Explicit public conflicts fail without launching a pair or selecting fallback.
local conflict = assert(vim.uv.new_tcp())
assert(conflict:bind("127.0.0.1", 0) == 0 and conflict:listen(1, function() end) == 0)
vim.env.OPENCODE_PORT = tostring(conflict:getsockname().port)
local conflict_ok, conflict_err = wait_for(vim.g.opencode_opts.server.ensure, 5000)
assert(not conflict_ok and conflict_err:find("occupied", 1, true), conflict_err)
assert(lifecycle.read_state() == nil)
vim.env.OPENCODE_PORT = nil
conflict:close()

local future = vim.json.encode { schema = 5, sentinel = "preserve-future-state" }
vim.fn.writefile({ future }, state_paths.state)
local future_ok, future_err = wait_for(vim.g.opencode_opts.server.ensure, 5000)
assert(not future_ok and future_err:find("unsupported future", 1, true), future_err)
assert(table.concat(vim.fn.readfile(state_paths.state), "\n") == future, "future state was overwritten")

vim.fn.writefile({ "{" }, state_paths.state)
local malformed_info
original_notify = vim.notify
vim.notify = function(message)
  malformed_info = message
end
lifecycle.show_info()
assert(
  vim.wait(3000, function()
    return malformed_info ~= nil
  end, 10),
  "malformed info version probe timed out"
)
vim.notify = original_notify
assert(malformed_info and malformed_info:find("State status: malformed", 1, true), malformed_info)
local malformed_recovered, malformed_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(malformed_recovered, malformed_err)
local malformed_state = assert(lifecycle.read_state())
assert(malformed_state.schema == 4)
local stopped, stop_err = wait_for(lifecycle.stop_server, 10000)
assert(stopped, stop_err)
assert(lifecycle.read_state() == nil)

-- A live schema-1 PID is never signalable, even when its current path and argv
-- exactly match the legacy record. Migration and explicit stop preserve state.
local legacy_port = assert(lifecycle.select_port(nil))
local legacy_request_record = vim.fs.joinpath(root, "legacy-http-requested")
vim.uv.fs_unlink(legacy_request_record)
vim.env.MKCHAD_LEGACY_REQUEST_RECORD = legacy_request_record
local legacy_job = vim.fn.jobstart { fake, "serve", "--hostname", "127.0.0.1", "--port", tostring(legacy_port) }
vim.env.MKCHAD_LEGACY_REQUEST_RECORD = nil
local legacy_pid = vim.fn.jobpid(legacy_job)
assert(vim.wait(3000, function()
  return lifecycle.process_listens_on_port(legacy_pid, legacy_port)
end, 20))
local legacy = {
  schema = 1,
  hostname = vim.uv.os_gethostname():gsub("[^%w_.-]", "_"),
  pid = legacy_pid,
  generation = "legacy-generation",
  port = legacy_port,
  url = "http://127.0.0.1:" .. legacy_port,
  process_executable = vim.uv.fs_readlink("/proc/" .. legacy_pid .. "/exe"),
  argv = process_argv(legacy_pid),
}
local lock_ok, lock_err = wait_for(lifecycle.acquire_lock, 3000)
assert(lock_ok, lock_err)
assert(lifecycle.write_state(legacy))
lifecycle.release_lock()
local legacy_encoded = table.concat(vim.fn.readfile(state_paths.state), "\n")
local observed
original_notify = vim.notify
vim.notify = function(message)
  observed = message
end
lifecycle.show_info()
assert(
  vim.wait(3000, function()
    return observed ~= nil
  end, 10),
  "legacy info version probe timed out"
)
vim.notify = original_notify
assert(observed and observed:find("legacy", 1, true) and observed:find("never probed", 1, true), observed)
local migrated, migrate_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(not migrated and migrate_err:find("trusted OS process accounting", 1, true), migrate_err)
assert(not process_dead(legacy_pid), "migration signaled a live schema-1 PID")
assert(table.concat(vim.fn.readfile(state_paths.state), "\n") == legacy_encoded, "migration changed live legacy state")
assert(not vim.uv.fs_stat(legacy_request_record), "migration probed legacy HTTP")

local stop_notice
original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(3000, function()
    return stop_notice ~= nil
  end, 20),
  "explicit legacy stop did not finish"
)
vim.notify = original_notify
assert(stop_notice:find("trusted OS process accounting", 1, true), stop_notice)
assert(not process_dead(legacy_pid), "explicit stop signaled a live schema-1 PID")
assert(
  table.concat(vim.fn.readfile(state_paths.state), "\n") == legacy_encoded,
  "explicit stop changed live legacy state"
)
assert(not vim.uv.fs_stat(legacy_request_record), "explicit stop probed legacy HTTP")

assert(vim.uv.kill(legacy_pid, "sigkill"))
assert(
  vim.wait(2000, function()
    return process_dead(legacy_pid)
  end, 20),
  "legacy fixture did not die"
)
local dead_migrated, dead_migrate_err = wait_for(vim.g.opencode_opts.server.ensure)
assert(dead_migrated, dead_migrate_err)
state = assert(lifecycle.read_state())
assert(state.schema == 4 and state.transport == "tls-proxy" and state.generation ~= legacy.generation)
stopped, stop_err = wait_for(lifecycle.stop_server, 10000)
assert(stopped, stop_err)
assert(lifecycle.read_state() == nil)

-- Malformed schema-1 metadata remains observational and cannot target even the
-- current test process during explicit stop.
local malformed_legacy = {
  schema = 1,
  hostname = vim.uv.os_gethostname():gsub("[^%w_.-]", "_"),
  pid = vim.fn.getpid(),
  generation = {},
  port = 4096,
  url = "http://127.0.0.1:4096",
}
vim.fn.writefile({ vim.json.encode(malformed_legacy) }, state_paths.state)
local malformed_legacy_encoded = table.concat(vim.fn.readfile(state_paths.state), "\n")
stop_notice = nil
original_notify = vim.notify
vim.notify = function(message)
  stop_notice = tostring(message)
end
lifecycle.stop_shared_server()
assert(
  vim.wait(3000, function()
    return stop_notice ~= nil
  end, 20),
  "malformed legacy stop did not finish"
)
vim.notify = original_notify
assert(stop_notice:find("state malformed", 1, true), stop_notice)
assert(table.concat(vim.fn.readfile(state_paths.state), "\n") == malformed_legacy_encoded)
assert(vim.uv.fs_stat("/proc/" .. vim.fn.getpid()), "malformed legacy state signaled the test process")
vim.uv.fs_unlink(state_paths.state)
if tui_job and vim.fn.jobwait({ tui_job }, 0)[1] == -1 then
  vim.fn.jobstop(tui_job)
end
vim.cmd "qa!"

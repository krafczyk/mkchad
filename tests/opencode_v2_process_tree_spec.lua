--- Opt-in native selective-death proof, driven by the private Python fixture.
--- Requires an explicit candidate and preinitialized HOME/XDG/tmp/DB. Exercises
--- real PTYs, interrupted HTTP provider/shell work and broker recovery. Retains
--- only synthetic process evidence; assertions fail without retries or replay.
local config, candidate = assert(arg[1]), assert(arg[2])
local root = assert(vim.env.MKCHAD_U6_ROOT)
local settings = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME, "mkchad", "opencode-server.json")
assert(vim.fn.mkdir(vim.fs.dirname(settings), "p", 448) ~= 0)
vim.fn.writefile({ '{"tls_proxy":true}' }, settings)
assert(vim.uv.fs_chmod(settings, 384))
vim.env.PATH = vim.fs.dirname(candidate) .. ":/usr/sbin:/usr/bin:/bin"
vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = settings
dofile(config)
local api = vim.g.mkchad_opencode_test_api
local evidence = {}

local function save(label, value)
  evidence[#evidence + 1] = { scenario = label, value = value }
  local encoded = vim.json.encode(evidence)
  assert(not encoded:find(vim.env.OPENCODE_PASSWORD, 1, true), "evidence disclosed credentials")
  vim.fn.writefile({ encoded }, vim.fs.joinpath(root, "proof.json"))
end

local function await(invoke, timeout)
  local done, values
  invoke(function(...)
    values, done = { n = select("#", ...), ... }, true
  end)
  assert(
    vim.wait(timeout or 40000, function()
      return done
    end, 10),
    "bounded native operation timed out"
  )
  return unpack(values, 1, values.n)
end

local function dead(pid)
  if not vim.uv.fs_stat("/proc/" .. pid) then
    return true
  end
  return vim.fn.readfile("/proc/" .. pid .. "/stat")[1]:match "%)%s+Z" ~= nil
end

local function record_fixture_process(pid)
  local stat = vim.fn.readfile("/proc/" .. pid .. "/stat")[1]
  local fields = vim.split(stat:match "%)%s+(.+)$", " ", { trimempty = true })
  save("fixture-process", { pid = pid, start_time = fields[20] })
end

local function start()
  local ok, err = await(api.ensure_server)
  assert(ok, err)
  local state = assert(api.read_state())
  assert(state.backend.executable == vim.uv.fs_realpath(candidate))
  assert(api.process_is_owned(state))
  assert(api.process_listens_on_port(state.backend.pid, state.backend.port))
  assert(api.process_listens_on_port(state.proxy.pid, state.port))
  save("generation", state)
  return state
end

local function request(state, path, method, body, async)
  local stdin = 'cacert = "' .. state.ca_path .. '"\nuser = "opencode:' .. vim.env.OPENCODE_PASSWORD .. '"\n'
  local command = {
    "curl",
    "--silent",
    "--show-error",
    "--max-time",
    "30",
    "--max-filesize",
    "65536",
    "--write-out",
    "\n%{http_code}",
    "--config",
    "-",
    "-X",
    method or "GET",
  }
  if body then
    stdin = stdin
      .. 'header = "Content-Type: application/json"\ndata-binary = "'
      .. vim.json.encode(body):gsub("\\", "\\\\"):gsub('"', '\\"')
      .. '"\n'
  end
  table.insert(command, state.url .. path)
  if async then
    local job = vim.fn.jobstart(command)
    assert(job > 0)
    vim.fn.chansend(job, stdin)
    vim.fn.chanclose(job, "stdin")
    return job
  end
  local result = await(function(done)
    vim.system(command, { stdin = stdin, text = true }, done)
  end)
  assert(result.code == 0, "native HTTP transport failed")
  local status = tonumber(result.stdout:match "\n(%d%d%d)%s*$")
  local content = result.stdout:gsub("\n%d%d%d%s*$", "")
  if status == 204 then
    return {}
  end
  local parsed, value = pcall(vim.json.decode, content)
  if not parsed or not status or status < 200 or status >= 300 then
    save("native-http-refusal", { path = path, status = status, detail = parsed and value or "non-JSON response" })
  end
  assert(parsed, "native HTTP response was not JSON (HTTP " .. tostring(status) .. ")")
  assert(status and status >= 200 and status < 300, vim.inspect(value))
  assert(not value.error and not value._tag, vim.inspect(value))
  return value
end

local function status_unchanged(state)
  local before = table.concat(vim.fn.readfile(api.paths().state), "\n")
  local result = await(api.observe_server)
  assert(table.concat(vim.fn.readfile(api.paths().state), "\n") == before, "status mutated authority")
  assert(api.read_state().generation == state.generation)
  save("observational-status", result)
end

local function stop(state)
  local ok, err = await(api.stop_server)
  assert(ok, err)
  assert(dead(state.backend.pid) and dead(state.proxy.pid))
  assert(not vim.uv.fs_lstat(api.paths().control) and not api.read_state())
end

local function kill_role(state, role)
  local process = state[role]
  local deadline_ns = vim.uv.hrtime() + 3000000000
  local locked, lock_err = await(function(done)
    api.acquire_lock(done, nil, deadline_ns)
  end, 5000)
  assert(locked, lock_err)
  local completed, sent, signal_err = pcall(await, function(done)
    api.signal_process(process, state.boot_id, "sigkill", deadline_ns, done)
  end, 5000)
  api.release_lock()
  assert(completed, sent)
  assert(sent, signal_err)
  assert(vim.wait(3000, function()
    return dead(process.pid)
  end, 10))
end

assert(not vim.uv.fs_stat(api.paths().root), "fixture was not fresh")
local inactive = await(api.observe_server)
assert(inactive == "inactive" and not vim.uv.fs_stat(api.paths().root), "inactive status created authority")
local concurrent, completions = {}, 0
for index = 1, 2 do
  vim.system({
    "/usr/sbin/nvim",
    "--headless",
    "-u",
    "NONE",
    "-l",
    vim.fs.joinpath(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(config))), "lua/mkchad/opencode/command.lua"),
    "start",
    "--json",
  }, { text = true }, function(result)
    concurrent[index] = result
    completions = completions + 1
  end)
end
assert(
  vim.wait(40000, function()
    return completions == 2
  end, 10),
  "concurrent managers exceeded bound"
)
local winner
for _, result in ipairs(concurrent) do
  assert(result.code == 0, "concurrent start failed")
  local value = vim.json.decode(result.stdout)
  assert(value.ok and value.status == "healthy", "concurrent manager did not prove readiness")
  assert(not winner or winner == value.state.generation, "concurrent start launched duplicate generations")
  winner = value.state.generation
end
save("concurrent-start", { generation = winner, managers = 2 })
local state = start()
local password = vim.env.OPENCODE_PASSWORD
for iteration = 1, 10 do
  vim.env.OPENCODE_PASSWORD = password .. "-rejected"
  local rejected, rejection = await(function(done)
    api.managed_state_if_healthy(state, nil, done)
  end)
  assert(not rejected and rejection.kind == "unauthorized", "wrong password was not refused")
  vim.env.OPENCODE_PASSWORD = password
  local healthy, detail = await(function(done)
    api.managed_state_if_healthy(state, nil, done)
  end)
  if not healthy then
    local subsequent, next_detail = await(function(done)
      api.probe_health(state, done, true)
    end)
    local current = api.read_state()
    save("restored-password-refusal", {
      iteration = iteration,
      detail = detail,
      subsequent = next_detail,
      subsequently_healthy = subsequent ~= nil,
      same_generation = current and current.generation == state.generation or false,
    })
  end
  assert(healthy and detail.kind == "healthy", "restored-password readiness failed: " .. vim.inspect(detail))
end
save("restored-password-pairs", { count = 10, generation = state.generation })
-- This terminal deliberately creates an independently detached background child.
-- The fixture owns its eventual cleanup; MkChad must never signal its process group.
local tool = vim.fs.joinpath(root, "blocking-tool.py")
vim.fn.writefile({
  "import json, os, pathlib, subprocess, sys, time",
  "base = pathlib.Path(sys.argv[1]); name = sys.argv[2]",
  "with (base / (name + '.starts')).open('a') as log: log.write(str(os.getpid()) + '\\n')",
  "(base / (name + '.pid')).write_text(str(os.getpid()))",
  "if name == 'pty': subprocess.Popen([sys.executable, __file__, str(base), 'background'], start_new_session=True)",
  "time.sleep(120)",
}, tool)
local query = "?location%5Bdirectory%5D=" .. vim.uri_encode(vim.fn.getcwd())
local session = request(
  state,
  "/api/session",
  "POST",
  { title = "U6 interrupted work", location = { directory = vim.fn.getcwd() } }
).data
assert(session and session.id)
-- A real in-flight provider request and a real shell tool each leave a durable
-- marker. Restarts/status may observe them but must never issue a second one.
request(
  state,
  "/api/session/" .. session.id .. "/prompt",
  "POST",
  { text = "U6 block provider", metadata = vim.empty_dict() }
)
assert(
  vim.wait(10000, function()
    return #vim.fn.readfile(root .. "/provider-requests.jsonl") > 0
  end, 20),
  "native session never reached deterministic provider"
)
local shell_session =
  request(state, "/api/session", "POST", { title = "U6 shell work", location = { directory = vim.fn.getcwd() } }).data
local shell_job = request(state, "/api/session/" .. shell_session.id .. "/shell", "POST", {
  command = "python3 " .. vim.fn.shellescape(tool) .. " " .. vim.fn.shellescape(root) .. " shell",
}, true)
assert(
  vim.wait(5000, function()
    return vim.uv.fs_stat(root .. "/shell.pid")
  end, 20),
  "native shell tool never executed"
)
local shell_pid = tonumber(vim.fn.readfile(root .. "/shell.pid")[1])
record_fixture_process(shell_pid)
local provider_count = #vim.fn.readfile(root .. "/provider-requests.jsonl")
kill_role(state, "backend")
status_unchanged(state)
local recovery, recovery_err = await(api.ensure_server)
assert(not recovery and recovery_err:find("broker recovery", 1, true), recovery_err)
assert(not dead(state.proxy.pid), "failed ensure stopped surviving broker")
stop(state)
save("backend-death-descendants", { shell_dead = dead(shell_pid) })
state = start()
request(state, "/api/session?directory=" .. vim.uri_encode(vim.fn.getcwd()))
status_unchanged(state)
vim.wait(2000, function()
  return false
end, 20)
assert(
  #vim.fn.readfile(root .. "/provider-requests.jsonl") == provider_count,
  "restart silently replayed provider work"
)
assert(#vim.fn.readfile(root .. "/shell.starts") == 1, "restart silently replayed shell tool work")
save("no-hidden-replay", { provider_requests = provider_count, shell_executions = 1, backend = state.backend })
vim.fn.jobstop(shell_job)
local before = table.concat(vim.fn.readfile(api.paths().state), "\n")
kill_role(state, "proxy")
status_unchanged(state)
local stopped, stop_err = await(api.stop_server)
assert(not stopped and stop_err, "broker-dead stop acquired backend signal authority")
assert(not dead(state.backend.pid) and table.concat(vim.fn.readfile(api.paths().state), "\n") == before)
recovery, recovery_err = await(api.ensure_server)
assert(not recovery and recovery_err:find("broker recovery", 1, true), recovery_err)
local restarted, restart_err = await(api.restart_broker)
assert(restarted, restart_err)
local adopted = assert(api.read_state())
assert(adopted.backend.pid == state.backend.pid and adopted.backend.start_time == state.backend.start_time)
save("broker-death-adoption", adopted)
state = adopted
local first = state
local pty = request(state, "/api/pty" .. query, "POST", {
  command = "python3",
  args = { tool, root, "pty" },
  cwd = vim.fn.getcwd(),
  title = "U6 ephemeral terminal",
}).data
assert(pty and pty.pid)
assert(
  vim.wait(5000, function()
    return vim.uv.fs_stat(root .. "/background.pid")
  end, 20),
  "native PTY processes did not execute"
)
local background = tonumber(vim.fn.readfile(root .. "/background.pid")[1])
record_fixture_process(pty.pid)
record_fixture_process(background)
save("native-terminals", { pty = pty, background = background })
status_unchanged(state)
local replaced, replace_err = await(api.restart_broker)
assert(replaced, replace_err)
state = assert(api.read_state())
assert(state.backend.pid == first.backend.pid and state.backend.start_time == first.backend.start_time)
assert(dead(first.proxy.pid) and not dead(pty.pid) and not dead(background))
save("broker-only-restart", state)
stop(state)
vim.wait(500, function()
  return false
end, 10)
save("normal-stop-descendants", { pty_dead = dead(pty.pid), background_dead = dead(background) })
assert(dead(pty.pid), "graceful native stop left its ordinary PTY alive")
assert(not dead(background), "managed stop crossed into independently detached background work")
state = start()
local persistent = request(state, "/api/experimental/session/" .. session.id .. "/terminal", "POST", {
  command = "python3",
  args = { tool, root, "persistent" },
  cwd = vim.fn.getcwd(),
  title = "U6 persistent terminal",
  env = vim.empty_dict(),
}).data
assert(persistent and persistent.pid)
assert(vim.wait(5000, function()
  return vim.uv.fs_stat(root .. "/persistent.pid")
end, 20))
record_fixture_process(persistent.pid)
local persistent_stat = vim.fn.readfile("/proc/" .. persistent.pid .. "/stat")[1]
local daemon_pid = tonumber(vim.split(persistent_stat:match "%)%s+(.+)$", " ", { trimempty = true })[2])
local daemon_executable = assert(vim.uv.fs_readlink("/proc/" .. daemon_pid .. "/exe"))
assert(daemon_executable:find("/opencode-pty/", 1, true), "persistent terminal parent was not its native daemon")
local daemon_identity = assert(api.file_identity(daemon_executable))
local daemon = assert(api.capture_process(daemon_pid, {
  executable = daemon_executable,
  executable_dev = daemon_identity.dev,
  executable_ino = daemon_identity.ino,
}))
-- The daemon is observed native topology, not a managed backend/proxy record.
-- Verify its real identity without inventing managed port/log/version fields.
assert(daemon.process_executable == daemon_executable)
assert(daemon.process_executable_dev == daemon_identity.dev and daemon.process_executable_ino == daemon_identity.ino)
assert(daemon.argv[1] == daemon_executable and daemon.argv[2] == "daemon")
assert(
  daemon.argv[3] == "--runtime-dir" and daemon.argv[4] == vim.fs.joinpath(vim.env.XDG_STATE_HOME, "opencode", "pty")
)
assert(
  vim.deep_equal(
    daemon,
    assert(api.capture_process(daemon_pid, {
      executable = daemon_executable,
      executable_dev = daemon_identity.dev,
      executable_ino = daemon_identity.ino,
    }))
  ),
  "native daemon identity changed during observation"
)
save("persistent-terminal", { terminal = persistent, daemon = daemon })
stop(state)
assert(
  vim.wait(3000, function()
    return dead(daemon.pid)
  end, 20),
  "graceful foreground serve stop left its native PTY daemon alive"
)
save("persistent-after-stop", { dead = dead(persistent.pid), daemon_dead = dead(daemon.pid) })
assert(dead(persistent.pid), "graceful foreground serve stop left its persistent terminal alive")
state = start()
local restored = request(state, "/api/experimental/session/" .. session.id .. "/terminal").data
save("persistent-after-restart", restored)
assert(#restored == 0, "foreground serve restart silently recreated a stopped terminal")
assert(#vim.fn.readfile(root .. "/persistent.starts") == 1, "restart silently replayed persistent terminal work")
assert(#vim.fn.readfile(root .. "/provider-requests.jsonl") == provider_count, "later restart replayed provider work")
assert(#vim.fn.readfile(root .. "/shell.starts") == 1, "later restart replayed shell work")
request(state, "/api/experimental/persistent-pty/shutdown", "POST", vim.empty_dict())
stop(state)
local final = await(api.observe_server)
assert(final == "inactive" and not api.read_state())
save("terminal", final)
print "Native selective-death/replay characterization passed"
vim.cmd "qa!"

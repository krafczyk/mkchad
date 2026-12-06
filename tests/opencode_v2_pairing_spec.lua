-- U17 / R1-R3, R9-R10: our managed launcher/selector lifetime, using U16's
-- real protocol and target capture with deterministic HTTP/terminal seams.
local config = assert(arg[1], "pass the MkChad config path")
local plugin = assert(arg[2], "pass the qualified local opencode.nvim path")
vim.opt.runtimepath:append(plugin)
local root = assert(vim.env.XDG_STATE_HOME, "use isolated roots")
local binary = vim.fs.joinpath(root, "selected-opencode")
vim.fn.writefile({ "#!/bin/sh", "printf 'opencode v2.0.26-mkchad.1\\n'" }, binary)
assert(vim.uv.fs_chmod(binary, 493))
vim.env.OPENCODE_PASSWORD = "synthetic-pairing-secret"
vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME, "mkchad", "opencode-server.json")
vim.g.mkchad_opencode_test_pairing_timeout_ms = 300
dofile(config)
local api = vim.g.mkchad_opencode_test_api
local opts = vim.g.opencode_opts.server
assert(opts.protocol == "v2", "managed editor did not select the v2 protocol")
assert(type(opts.editor) == "function", "managed editor has no launch selector")
assert(opts.username == "opencode" and opts.password == vim.env.OPENCODE_PASSWORD, "managed auth options differ")
local Server = require "opencode.server"
local Protocol = require "opencode.server.protocol"
local state = {
  schema = 3,
  url = "https://127.0.0.1:4096",
  transport = "tls-proxy",
  ca_path = vim.fs.joinpath(root, "fixture-ca.pem"),
  certificate_identity = "fixture-certificate",
  generation = "shared-backend-unchanged",
  server_version = "2.0.26-mkchad.1",
  executable = binary,
}
local directory = vim.fn.getcwd()
local launched, jobs, requests, releases = {}, {}, {}, {}
local registration = false
local hold = false
local session_posts, session_failure, session_release = 0, false, nil
local hold_session = false
local response_state = "target-required"
local target = {
  id = "registration-1",
  clientID = "client-1",
  tabID = "tab-1",
  generation = 1,
  sessionID = "session-1",
  projectID = "project-1",
  location = { directory = directory },
}
local current_launch
local shown = 0
package.loaded["snacks.terminal"] = {
  get = function(command, options)
    table.insert(launched, { command = command, options = options })
    assert(command[5] == "--editor-launch" and type(command[6]) == "string", "missing launch correlation")
    assert(command[7] == "--session" and command[8] == "created-session", "U14 requires an existing exact --session")
    current_launch = command[6]
    local buffer = vim.api.nvim_create_buf(false, true)
    launched[#launched].buffer = buffer
    local job = vim.fn.jobstart { "python3", "-B", "-c", "import time; time.sleep(30)" }
    table.insert(jobs, job)
    return {
      buf = buffer,
      job = job,
      buf_valid = function()
        return vim.api.nvim_buf_is_valid(buffer)
      end,
      close = function()
        vim.fn.jobstop(job)
      end,
      show = function()
        shown = shown + 1
      end,
    },
      true
  end,
}
local original_curl = Server.curl
Server.curl = function(self, path, method, body, success, failure)
  table.insert(requests, { path = path, method = method, body = vim.deepcopy(body) })
  if path == "/api/session" then
    session_posts = session_posts + 1
    assert(method == "POST" and body.location.directory == directory, "session bootstrap lost managed Location")
    local function created()
      success { data = { id = "created-session", projectID = "project-1", location = { directory = directory } } }
    end
    if session_failure then
      failure "lost Session response"
    elseif hold_session then
      session_release = created
    else
      created()
    end
  elseif path:find("/api/location?", 1, true) then
    success { directory = directory, project = { id = "project-1" } }
  elseif path:find("/api/mkchad/editor/resolve?", 1, true) then
    assert(method == "POST" and body.launchID == current_launch, "resolved another TUI instead of owned launch")
    local function reply()
      success(registration and { state = "ready", target = vim.deepcopy(target) } or { state = response_state })
    end
    if hold then
      table.insert(releases, reply)
    else
      reply()
    end
  else
    failure("unexpected request " .. path)
  end
  return 1
end
local function await(invoke)
  local result, count
  count = 0
  invoke(function(...)
    result, count = { ... }, count + 1
  end)
  assert(
    vim.wait(2500, function()
      return result ~= nil
    end, 5),
    "pairing callback remained pending"
  )
  assert(count == 1, "pairing callback ran more than once")
  return unpack(result)
end
local function promise(p)
  return await(function(done)
    p:next(function(value)
      done(true, value)
    end):catch(function(err)
      done(false, err)
    end)
  end)
end
local protocol = Protocol.new("v2", directory)
protocol.project_id = "project-1"
local server = setmetatable({ url = state.url, protocol = protocol }, Server)
assert(opts.editor(server) == nil, "unowned external TUI was implicitly selected")
local external_ok, external_err = promise(server:capture_target())
assert(
  not external_ok and external_err:find("target-required", 1, true),
  "external TUI needs actionable explicit selection"
)

local result, callbacks = nil, 0
api.ensure_local_tui(state, function(...)
  result, callbacks = { ... }, callbacks + 1
end)
assert(vim.wait(1000, function()
  return #launched == 1 and #requests >= 2
end, 5))
assert(result == nil and opts.editor(server) == nil, "actions enabled before authenticated registration")
local joined
api.ensure_local_tui(state, function(value)
  joined = value
end)
assert(session_posts == 1 and joined == nil, "pending pairing launched another Session/TUI")
assert(launched[1].options.env.NODE_EXTRA_CA_CERTS == state.ca_path, "managed TUI lost TLS CA")
assert(launched[1].options.env.OPENCODE_PASSWORD == opts.password, "TUI/editor authentication differs")
assert(not table.concat(launched[1].command, " "):find(opts.password, 1, true), "secret entered launch argv")
registration = true
assert(vim.wait(1500, function()
  return result ~= nil
end, 5))
assert(result[1] and callbacks == 1, tostring(result[2]))
assert(joined == true)
local first_launch = current_launch
assert(opts.editor(server).launchID == first_launch)
local captured_ok, captured = promise(server:capture_target())
assert(captured_ok and captured.id == "registration-1", "U16 did not capture the owned registration")
target.sessionID, target.generation = "session-2", 2
local fresh_ok, fresh = promise(server:capture_target())
assert(
  fresh_ok and fresh.sessionID == "session-2" and captured.sessionID == "session-1",
  "interactions did not capture separate targets"
)

Server.connected = server
local connecting = {
  url = server.url,
  protocol = server.protocol,
  disconnect = function(self)
    self.disconnected = true
    Server.connecting = nil
  end,
}
Server.connecting = connecting
server.disconnect = function(self)
  self.disconnected = true
  Server.connected = nil
end
vim.api.nvim_exec_autocmds("TermClose", { buffer = launched[1].buffer, data = { status = 0 } })
assert(opts.editor(server) == nil and server.disconnected, "TermClose retained old pairing/subscription")
assert(connecting.disconnected, "TermClose retained an in-flight editor subscription")
-- Close through the owning seam too: no lifecycle stop command is involved.
api.close_local_tui()
assert(opts.editor(server) == nil and server.disconnected, "closing retained old pairing/subscription")
assert(state.generation == "shared-backend-unchanged", "local close changed backend lifetime")

registration, hold = false, true
local pending
api.ensure_local_tui(state, function(...)
  pending = { ... }
end)
assert(vim.wait(1000, function()
  return #releases > 0
end, 5))
local second_launch = current_launch
assert(second_launch ~= first_launch, "relaunch reused an old launch identity")
api.close_local_tui()
registration = true
for _, reply in ipairs(releases) do
  reply()
end
assert(vim.wait(1000, function()
  return pending ~= nil
end, 5))
assert(not pending[1] and opts.editor(server) == nil, "late registration revived a closed generation")

hold, registration, response_state = false, false, "stale"
local stale_ok, stale_err = await(function(done)
  api.ensure_local_tui(state, done)
end)
assert(not stale_ok and stale_err:find("target-required", 1, true), "stale registration did not refuse")
api.close_local_tui()
response_state = "target-required"
local timeout_ok, timeout_err = await(function(done)
  api.ensure_local_tui(state, done)
end)
assert(not timeout_ok and timeout_err:find("timed out", 1, true), "delayed registration was not bounded")
assert(opts.editor(server) == nil)
registration = true
local retry_launch = current_launch
assert(await(function(done)
  api.ensure_local_tui(state, done)
end))
assert(current_launch == retry_launch, "registration retry launched a duplicate TUI")
local foreign = {
  url = state.url,
  protocol = { directory = directory },
  target = { clientID = "another-client" },
  disconnect = function()
    error "closing the owned TUI disconnected another client's subscription"
  end,
}
Server.connected, Server.connecting = foreign, foreign
api.close_local_tui()
assert(Server.connected == foreign and Server.connecting == foreign, "owned close cleared foreign subscriptions")
Server.connected, Server.connecting = nil, nil

session_failure = true
local posts_before, launches_before = session_posts, #launched
local failed_ok, failed_err = await(function(done)
  api.ensure_local_tui(state, done)
end)
assert(not failed_ok and failed_err:find("uncertain", 1, true), "lost bootstrap response was treated as success")
assert(
  session_posts == posts_before + 1 and #launched == launches_before,
  "bootstrap mutation was replayed or launched without an ID"
)
session_failure, hold_session = false, true
local interrupted
api.ensure_local_tui(state, function(...)
  interrupted = { ... }
end)
assert(vim.wait(1000, function()
  return session_release ~= nil
end, 5))
api.close_local_tui()
session_release()
assert(vim.wait(1000, function()
  return interrupted ~= nil
end, 5))
assert(not interrupted[1] and #launched == launches_before, "late Session bootstrap launched after local close")
hold_session = false

local before = #launched
local capture_method = Server.capture_target
Server.capture_target = nil
local mixed_ok, mixed_err = await(function(done)
  api.ensure_local_tui(state, done)
end)
Server.capture_target = capture_method
assert(not mixed_ok and mixed_err:find("U15/U16", 1, true), "old editor component was not meaningfully refused")
assert(#launched == before, "incompatible editor launched a TUI")
local old_version = state.server_version
state.server_version = "1.18.35-mkchad.2"
assert(not await(function(done)
  api.ensure_local_tui(state, done)
end), "mixed native family was admitted")
state.server_version = old_version
Server.curl = original_curl
for _, job in ipairs(jobs) do
  pcall(vim.fn.jobstop, job)
end
print "opencode v2 pairing tests passed"

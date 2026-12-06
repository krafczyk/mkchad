-- U24 host command integration. U23 owns direct mutation policy and local repair;
-- controls must preserve the paired terminal/backend and never ensure an inactive one.
local config, plugin = assert(arg[1]), assert(arg[2])
vim.opt.runtimepath:append(plugin)
vim.env.OPENCODE_PASSWORD = "synthetic-reload-secret"
vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = vim.env.XDG_CONFIG_HOME .. "/server.json"
dofile(config)
local api = vim.g.mkchad_opencode_test_api
local function await(invoke)
  local result, calls = nil, 0
  invoke(function(...)
    result, calls = { ... }, calls + 1
  end)
  assert(
    vim.wait(5000, function()
      return result ~= nil
    end, 5),
    "reload deadline"
  )
  assert(calls == 1)
  return unpack(result)
end
local inactive, diagnostic = await(function(done)
  api.direct_control("reload", done)
end)
assert(not inactive and diagnostic:find("did not start a server", 1, true), diagnostic)
assert(not api.read_state(), "inactive control created state")
local binary = vim.env.TMPDIR .. "/opencode"
vim.fn.writefile({ "#!/bin/sh", "printf 'opencode v2.0.26-mkchad.1\\n'" }, binary)
assert(vim.uv.fs_chmod(binary, 493))
local state = {
  url = "https://127.0.0.1:4096",
  transport = "tls-proxy",
  generation = "same-generation",
  ca_path = vim.env.TMPDIR .. "/ca.pem",
  executable = binary,
  server_version = "2.0.26-mkchad.1",
}
local original = vim.deepcopy(state)
local launches, job = 0, nil
package.loaded["snacks.terminal"] = {
  get = function(_, opts)
    launches = launches + 1
    assert(opts.env.NODE_EXTRA_CA_CERTS == state.ca_path)
    job = vim.fn.jobstart { "python3", "-B", "-c", "import threading; threading.Event().wait(30)" }
    return {
      job = job,
      buf_valid = function()
        return true
      end,
      close = function()
        vim.fn.jobstop(job)
      end,
    },
      true
  end,
}
local directory, mode, commands = vim.fn.getcwd(), "ready", {}
local editor_cwd = directory
local appends = 0
local Server = require "opencode.server"
Server.curl = function(self, path, method, body, success, failure)
  if path == "/api/session" then
    success { data = { id = "selected", projectID = "project", location = { directory = directory } } }
  elseif path:find("/api/location?", 1, true) then
    success { directory = self.protocol.directory, project = { id = "project" } }
  elseif path == "/api/info" then
    success { version = "2.0.26-mkchad.1", pid = 1, urls = {}, paths = {} }
  elseif path:find("/api/session?", 1, true) then
    success { data = {}, cursor = {} }
  elseif path:find("/api/agent?", 1, true) then
    success { data = {}, location = { directory = self.protocol.directory } }
  elseif path == "/api/session/active" then
    success { data = {} }
  elseif path == "/api/session/selected/permission" or path == "/api/session/selected/form" then
    success { data = {} }
  elseif path == "/api/session/selected" then
    success { data = { id = "selected", projectID = "project", location = { directory = directory } } }
  elseif path:find("/resolve?", 1, true) then
    if mode == "unregistered" then
      success { state = "target-required" }
      return 1
    end
    if self.protocol.directory ~= directory then
      success { state = "target-required" }
      return 1
    end
    success {
      state = "ready",
      target = {
        id = "registration",
        clientID = "client",
        tabID = "tab",
        generation = 1,
        sessionID = "selected",
        projectID = "project",
        location = { directory = directory },
      },
    }
  elseif path == "/api/session/selected/inspect" then
    if mode == "missing" then
      failure("HTTP 404", 22, 404)
      return 1
    end
    success {
      data = {
        session = { id = "selected", location = { directory = directory } },
        project = { id = "project" },
        counts = { userPrompts = 1, completedAssistantResponses = 1 },
        control = {},
        directories = { { directory = editor_cwd }, { directory = directory } },
      },
    }
  elseif path:find("/action?", 1, true) then
    assert(method == "POST" and self.protocol.directory == directory and body.target.location.directory == directory)
    if body.action.type == "append" then
      assert(body.action.text == "ordinary editor context after movement ")
      appends = appends + 1
      success { state = "completed" }
    else
      assert(body.action.type == "command")
      table.insert(commands, body.action.command)
      success { state = mode == "refused" and "refused" or mode == "uncertain" and "uncertain" or "acknowledged" }
    end
  else
    error("obsolete or unexpected request: " .. path)
  end
  return 1
end
assert(await(function(done)
  api.ensure_local_tui(state, done)
end))
-- Complete native movement, then exercise real ensure/discovery/capture/append
-- with the editor cwd unchanged and no previously connected editor subscription.
directory = vim.env.TMPDIR .. "/moved-worktree"
vim.g.mkchad_opencode_test_pairing_timeout_ms = 300
require("opencode.config").opts.server.ensure = function(done)
  api.ensure_local_tui(state, done)
end
require("opencode.config").opts.server.url = state.url
local stream_job
Server.sse_subscribe = function(_, success)
  stream_job = vim.fn.jobstart { "python3", "-B", "-c", "import threading; threading.Event().wait(30)" }
  vim.schedule(function()
    success { type = "server.connected" }
  end)
  return stream_job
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
assert(promise(require("opencode").prompt "ordinary editor context after movement "))
assert(appends == 1, "moved ordinary editor append did not reach selected TUI")
local ordinary = assert(Server.connected, "ordinary editor did not connect")
local captured_ok, captured = promise(ordinary:capture_target())
assert(captured_ok, "moved ordinary capture: " .. tostring(captured))
assert(vim.fn.getcwd() == editor_cwd and launches == 1 and api.tui_valid())
assert(
  await(function(done)
    api.direct_control("inspect", done)
  end),
  "editor reuse stranded direct controls"
)
-- A second move exercises refresh of an already subscribed editor Server.
directory = vim.env.TMPDIR .. "/moved-again"
assert(promise(require("opencode").prompt "ordinary editor context after movement "))
assert(appends == 2, "subscribed ordinary editor did not follow second move")
local reconnected = assert(Server.connected)
assert(promise(reconnected:capture_target()))
assert(launches == 1 and vim.fn.getcwd() == editor_cwd)
mode = "unregistered"
local timed_out, timeout_message = await(function(done)
  api.ensure_local_tui(state, done)
end)
assert(not timed_out and timeout_message:find("timed out", 1, true), tostring(timeout_message))
mode = "ready"
assert(
  await(function(done)
    api.direct_control("resync", done)
  end),
  "ready=false blocked observational recovery"
)
local selected_directory = directory
vim.cmd.cd(vim.env.TMPDIR)
local ok, message = await(function(done)
  api.direct_control("reload", done)
end)
assert(ok and message:find("dispatched", 1, true) and not message:find("completed", 1, true), message)
assert(directory == selected_directory and directory ~= vim.fn.getcwd())
assert(launches == 1 and api.tui_valid(), "reload recreated/closed the local TUI")
assert(vim.deep_equal(state, original), "reload changed backend identity/TLS/generation")
assert(not api.read_state() and not api.fence_is_held(), "control changed lifecycle state or held its lock")
mode = "refused"
local refused, refusal = await(function(done)
  api.direct_control("reload", done)
end)
assert(not refused and refusal:find("refused", 1, true), refusal)
mode = "uncertain"
local before = #commands
local uncertain, uncertainty = await(function(done)
  api.direct_control("reload", done)
end)
assert(not uncertain and uncertainty:find("uncertain", 1, true), uncertainty)
assert(#commands == before + 1, "uncertain reload was replayed")
mode = "missing"
before = #commands
local missing_ok, missing_err = await(function(done)
  api.direct_control("reload", done)
end)
assert(not missing_ok and missing_err:find("selected-session inspection unavailable", 1, true), missing_err)
assert(#commands == before and launches == 1, "capability refusal replaced the composer/TUI")
mode = "ready"
local notices = {}
vim.notify = function(text)
  table.insert(notices, text)
end
for _, command in ipairs {
  "OpenCodeInspect",
  "OpenCodeResync",
  "OpenCodeReloadContext",
  "OpenCodeChangeDirectory",
  "OpenCodeReload",
} do
  local count = #commands
  vim.cmd(command)
  assert(
    vim.wait(2000, function()
      return #commands > count
    end, 5),
    command .. " was not direct"
  )
end
assert(vim.deep_equal(vim.list_slice(commands, #commands - 4), {
  "session.inspect",
  "session.resync",
  "session.reload-context",
  "session.change-directory",
  "project.reload",
}))
assert(vim.wait(1000, function()
  return #notices == 5
end, 5))
local disconnected = false
local foreign = {
  url = state.url,
  protocol = { directory = directory },
  target = { clientID = "foreign-client" },
  disconnect = function()
    error "owned terminal close disconnected foreign subscription"
  end,
}
Server.connecting = foreign
Server.connected = {
  url = state.url,
  protocol = { directory = "/prior-location" },
  target = { clientID = "client" },
  disconnect = function()
    disconnected = true
    Server.connected = nil
  end,
}
api.close_local_tui()
assert(disconnected, "closing after control placement changes retained the paired editor subscription")
assert(Server.connecting == foreign, "owned close removed foreign subscription")
Server.connecting = nil
assert(vim.fn.jobwait({ job }, 2000)[1] ~= -1)
assert(not api.tui_valid() and launches == 1)
print "opencode reload tests passed"

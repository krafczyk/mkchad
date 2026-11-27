-- U24 / R1, R11-R16: host delegates to U23, preserving exact placement and
-- at-most-once U14 dispatch. Native control policy remains in the adapter/server.
local root, plugin = assert(arg[1]), assert(arg[2])
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(plugin)
local Controls = require "mkchad.opencode.controls"
local Server = require "opencode.server"
local Protocol = require "opencode.server.protocol"
local contract = require("mkchad.opencode.contracts").direct_controls
local directory = vim.env.TMPDIR .. "/selected-worktree"
local target = {
  id = "registration",
  clientID = "client",
  tabID = "tab",
  generation = 2,
  sessionID = "selected",
  projectID = "project",
  location = { directory = directory },
}
local server = setmetatable({ url = "https://127.0.0.1:4096", protocol = Protocol.new("v2", "/editor") }, Server)
server.protocol.project_id = "project"
local requests, mode, current = {}, "ready", true
local previous = target
local held
Server.curl = function(self, path, method, body, success, failure)
  table.insert(
    requests,
    { path = path, method = method, body = vim.deepcopy(body), directory = self.protocol.directory }
  )
  if path == "/api/session/selected" then
    success { data = { id = "selected", projectID = "project", location = { directory = directory } } }
  elseif path:find("/resolve?", 1, true) then
    assert(body.launchID == "owned-launch")
    success(
      mode == "stale" and { state = "stale" }
        or self.protocol.directory ~= directory and { state = "target-required" }
        or { state = "ready", target = target }
    )
  elseif path == "/api/session/former" then
    if mode == "deleted" then
      failure("HTTP 404", 22, 404)
    else
      success { data = { id = "former", projectID = "project", location = { directory = "/editor" } } }
    end
  elseif path == "/api/session/former/inspect" then
    if mode == "deleted" then
      failure("HTTP 404", 22, 404)
    else
      success {
        data = {
          session = { id = "former", location = { directory = "/editor" } },
          project = { id = "project" },
          directories = { { directory = "/editor" }, { directory = directory }, { directory = directory } },
          counts = {},
          control = {},
        },
      }
    end
  elseif path == "/api/session/selected/inspect" then
    if mode == "missing" then
      failure("HTTP 404", 22, 404)
      return 1
    end
    local snapshot = {
      session = { id = "selected", location = { directory = directory } },
      project = { id = "project" },
      counts = { userPrompts = 1, completedAssistantResponses = 1 },
      control = {},
      directories = {},
    }
    if mode == "old" then
      snapshot.counts = nil
    end
    if mode == "moved" then
      snapshot.session.location.directory = "/successor"
    end
    if mode == "hold" then
      held = function()
        success { data = snapshot }
      end
    else
      success { data = snapshot }
    end
  elseif path:find("/action?", 1, true) then
    assert(method == "POST" and body.action.type == "command", "control replaced the composer or submitted a prompt")
    assert(vim.deep_equal(body.target, target), "control lost exact client/tab/session")
    assert(self.protocol.directory == directory and directory ~= vim.fn.getcwd(), "control used editor cwd")
    if mode == "lost" then
      failure "response lost"
    elseif mode == "unsupported" then
      success { state = "refused" }
    elseif mode == "hold-action" then
      held = function()
        success { state = "acknowledged" }
      end
    else
      success { state = "acknowledged" }
    end
  elseif path:find("/status?", 1, true) then
    success { state = "uncertain" }
  else
    error("unexpected control request: " .. path)
  end
  return 1
end
local function invoke(action)
  local done, value, err
  Controls.dispatch(server, "owned-launch", previous, action, function()
    return current
  end)
    :next(function(result)
      value, done = result, true
    end)
    :catch(function(reason)
      err, done = reason, true
    end)
  return function()
    assert(
      vim.wait(1500, function()
        return done
      end, 5),
      "control did not settle"
    )
    return value, err
  end
end
local function writes()
  return vim.tbl_filter(function(request)
    return request.path:find("/action?", 1, true)
  end, requests)
end
-- Different native selections, not another copy of the cached former target.
local failures = {}
for _, scenario in ipairs { "deleted", "cross-worktree" } do
  mode = scenario
  previous = vim.tbl_deep_extend("force", vim.deepcopy(target), {
    id = "former-registration",
    tabID = "former-tab",
    generation = 1,
    sessionID = "former",
    location = { directory = "/editor" },
  })
  server.protocol.directory = scenario == "deleted" and directory or "/editor"
  local before = #writes()
  local reads_before = #requests
  local value, err = invoke "inspect"()
  if not value then
    table.insert(failures, scenario .. ": " .. tostring(err))
    print("REGRESSION RED " .. failures[#failures])
  else
    assert(value.target.sessionID == "selected" and value.server.protocol.directory == directory)
    assert(#writes() == before + 1, "selection recovery replayed a command")
    local resolutions = {}
    for _, request in ipairs(vim.list_slice(requests, reads_before + 1)) do
      if scenario == "deleted" then
        assert(not request.path:find("/former", 1, true), "healthy launch depended on deleted former Session")
      end
      if request.path:find("/resolve?", 1, true) then
        resolutions[request.directory] = (resolutions[request.directory] or 0) + 1
      end
    end
    if scenario == "cross-worktree" then
      assert(
        resolutions["/editor"] == 1 and resolutions[directory] == 2,
        "placement hints were not deduplicated/rechecked"
      )
    end
    for _, action in ipairs { "resync", "reload-context", "change-directory", "reload" } do
      assert(invoke(action)(), "successor controls became unavailable")
    end
  end
end
assert(#failures == 0, table.concat(failures, "\n"))
previous, mode, server.protocol.directory = target, "ready", directory
for _, action in ipairs { "inspect", "resync", "reload-context", "change-directory", "reload" } do
  local value, err = invoke(action)()
  assert(value and value.outcome.state == "acknowledged", tostring(err))
  assert(writes()[#writes()].body.action.command == contract.commands[action])
end
local successful_writes = #writes()
assert(successful_writes == 15)
for _, failure in ipairs { "missing", "old", "stale", "moved" } do
  mode = failure
  local count = #writes()
  local value, err = invoke "reload"()
  assert(not value and err, failure .. " capability/target was accepted")
  if failure == "missing" then
    assert(tostring(err):find("selected-session inspection unavailable", 1, true), tostring(err))
  end
  assert(#writes() == count, failure .. " dispatched a control")
end
mode = "hold"
local pending = invoke "reload"
assert(
  vim.wait(1000, function()
    return held ~= nil
  end, 5),
  "inspection did not start"
)
current = false
held()
local value, err = pending()
assert(not value and tostring(err):find("target-required", 1, true), "closed pair dispatched late")
current, mode, held = true, "hold-action", nil
pending = invoke "reload"
assert(vim.wait(1000, function()
  return held ~= nil
end, 5))
current = false
held()
value, err = pending()
assert(not value and tostring(err):find("uncertain", 1, true), "post-dispatch replacement claimed a pre-action refusal")
current, mode = true, "lost"
local count = #writes()
value, err = invoke "reload"()
assert(not value and tostring(err):find("uncertain", 1, true), "lost dispatch was reported completed")
assert(#writes() == count + 1, "uncertain control was replayed")
mode = "unsupported"
value, err = invoke "reload"()
assert(
  not value and tostring(err):find(contract.capability, 1, true),
  "missing native adapter lacked capability guidance"
)
count = #requests
value, err = invoke "restart"()
assert(not value and #requests == count, "lifecycle operation entered direct controls")
server.protocol.version = "v1"
value, err = invoke "reload"()
assert(not value and #requests == count, "v1 capability fell back to native/global reload")
print "opencode v2 controls tests passed"

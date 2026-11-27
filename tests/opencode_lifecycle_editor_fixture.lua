-- Lifecycle specs use the qualified local editor protocol with deterministic native
-- Session/Location/registration responses; transport readiness stays real.
-- Takes the local plugin path and returns a verifier for each synthetic TUI
-- launch. Invalid request/launch shapes assert; only pairing HTTP is replaced.
return function(plugin)
  vim.opt.runtimepath:append(plugin)
  local Server = require "opencode.server"
  local original_curl = Server.curl
  local launch, generation = nil, 0
  Server.curl = function(self, path, method, body, success, failure, ...)
    local directory = self.protocol.directory
    if path:find("/api/location?", 1, true) == 1 then
      success { directory = directory, project = { id = "lifecycle-project" } }
    elseif path == "/api/session" then
      assert(method == "POST" and body.location.directory == directory)
      success {
        data = { id = "lifecycle-session", projectID = "lifecycle-project", location = { directory = directory } },
      }
    elseif path:find("/api/mkchad/editor/resolve?", 1, true) == 1 then
      assert(method == "POST" and launch and body.launchID == launch)
      success {
        state = "ready",
        target = {
          id = "lifecycle-registration",
          clientID = "lifecycle-client",
          tabID = "lifecycle-tab",
          generation = generation,
          sessionID = "lifecycle-session",
          projectID = "lifecycle-project",
          location = { directory = directory },
        },
      }
    else
      return original_curl(self, path, method, body, success, failure, ...)
    end
    return 1
  end
  return function(command)
    assert(command[5] == "--editor-launch" and type(command[6]) == "string" and command[6] ~= "")
    assert(command[7] == "--session" and command[8] == "lifecycle-session" and #command == 8)
    launch, generation = command[6], generation + 1
  end
end

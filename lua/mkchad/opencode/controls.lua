--- Owned-launch observations shared by editor pairing and selected-session controls.
--- U23 owns dialogs, direct mutations and U22 reconciliation; this host resolves
--- its owned TUI and dispatches a keymap ID.
--- Exposes operation-specific capability and command IDs for editor routing and
--- diagnostics, not lifecycle admission or installed-source provenance.
local M = {
  capability = "mkchad.session-controls.u22",
  commands = {
    inspect = "session.inspect",
    resync = "session.resync",
    ["reload-context"] = "session.reload-context",
    ["change-directory"] = "session.change-directory",
    reload = "project.reload",
  },
}

local function encode(value)
  return (value:gsub("[^%w%-._~]", function(char)
    return string.format("%%%02X", string.byte(char))
  end))
end

local function read(server, path)
  return require("opencode.promise").new(function(resolve, reject)
    server:curl(path, "GET", nil, function(response)
      if type(response) == "table" and type(response.data) == "table" then
        resolve(response.data)
      else
        reject("OpenCode controls require " .. M.capability .. "; incompatible control response")
      end
    end, function(_, _, status)
      reject(
        status == 404 and ("OpenCode controls require " .. M.capability .. "; selected-session inspection unavailable")
          or "OpenCode control inspection unavailable; check the selected endpoint, CA and authentication before trying again"
      )
    end)
  end)
end

--- Observe the same owned launch at its fresh canonical placement, without actions.
--- @param server table Existing v2 Server with a resolved Location/project.
--- @param launch_id string Exact owned launch correlation.
--- @param previous table? Last Target, used only for authoritative placement hints.
--- @param current fun():boolean Caller-owned lifetime fence.
--- @return Promise<table> Resolves {target, server}; rejects stale/ambiguous targets,
--- unavailable inspection/transport or a five-second observation deadline. Does not
--- list Sessions, change cwd, start services, or replay any mutation.
function M.resolve(server, launch_id, previous, current)
  local Promise = require "opencode.promise"
  local Protocol = require "opencode.server.protocol"
  local missing = "OpenCode target-required: select a fresh owned TUI target"
  local function scoped(directory, project_id)
    local client = setmetatable({ url = server.url, protocol = Protocol.new("v2", directory) }, getmetatable(server))
    client.protocol.project_id = project_id
    return client
  end
  return Promise.new(function(resolve, reject)
    local finished = false
    local function finish(value, err)
      if finished then
        return
      end
      finished = true
      if err then
        reject(err)
      else
        resolve(value)
      end
    end
    vim.defer_fn(function()
      finish(nil, "OpenCode target-required: owned launch observation timed out")
    end, 5000)
    local function live()
      if finished or not current() then
        error("OpenCode target-required: local TUI was closed or superseded", 0)
      end
    end
    local function observe(client)
      live()
      return client.protocol:request(client, "editor.resolve", { launchID = launch_id }):next(function(result)
        live()
        if result.state == "ready" then
          return { target = vim.deepcopy(result.target), server = client }
        elseif result.state ~= "target-required" then
          error("OpenCode target-required: owned TUI registration is " .. result.state .. "; relaunch the local TUI", 0)
        end
        return false
      end)
    end
    observe(server)
      :next(function(found)
        if found then
          return found
        end
        if not previous then
          return Promise.reject(missing)
        end
        -- The former Session is not selection authority and need not still exist
        -- when the launch resolves above. Inspection supplies same-Project hints
        -- only when selection has left the cached Location.
        return read(server, "/api/session/" .. encode(previous.sessionID) .. "/inspect"):next(function(snapshot)
          live()
          if
            not snapshot.session
            or snapshot.session.id ~= previous.sessionID
            or not snapshot.project
            or snapshot.project.id ~= previous.projectID
            or not snapshot.session.location
            or not snapshot.directories
          then
            return Promise.reject "OpenCode target-required: previous Session placement unavailable"
          end
          local seen = { [server.protocol.directory] = true }
          local directories = { snapshot.session.location }
          vim.list_extend(directories, snapshot.directories)
          local chain = Promise.resolve(false)
          local selected
          for _, location in ipairs(directories) do
            local directory = location.directory
            if type(directory) == "string" and not seen[directory] then
              seen[directory] = true
              chain = chain
                :next(function()
                  return observe(scoped(directory, snapshot.project.id))
                end)
                :next(function(candidate)
                  if candidate then
                    if selected then
                      error("OpenCode target-required: owned launch placement changed during observation", 0)
                    end
                    selected = candidate
                  end
                end)
            end
          end
          return chain:next(function()
            if not selected then
              return Promise.reject(missing)
            end
            return observe(selected.server):next(function(fresh)
              if not fresh or not vim.deep_equal(fresh.target, selected.target) then
                return Promise.reject "OpenCode target-required: owned launch changed during observation"
              end
              return fresh
            end)
          end)
        end)
      end)
      :next(function(found)
        live()
        finish(found)
      end)
      :catch(function(err)
        finish(nil, err)
      end)
  end)
end

--- Dispatch one model-free native control to the owned selected Session UI.
--- @param server table Existing opencode.nvim Server; never discovered or started here.
--- @param launch_id string Owned TUI correlation, not an authorization principal.
--- @param previous table Last captured Target; inspection supplies placement hints.
--- @param action string Key in this module's commands table.
--- @param current fun():boolean Caller-owned terminal/endpoint lifetime check.
--- @return Promise<table> promise Resolves {target, server, outcome}; outcome acknowledges
--- command dispatch only. U23 presents eventual control/refusal/repair feedback.
--- Rejects missing/old inspection capability, stale placement/UI, transport loss or
--- uncertainty. Performs observational reads and one U14 command, never a prompt,
--- direct control mutation, service replacement or automatic command replay.
function M.dispatch(server, launch_id, previous, action, current)
  local Promise = require "opencode.promise"
  if
    not M.commands[action]
    or not server
    or not server.protocol
    or server.protocol.version ~= "v2"
    or type(server.tui_execute_command) ~= "function"
    or not previous
    or not previous.sessionID
  then
    return Promise.reject("OpenCode controls require " .. M.capability .. " and an owned v2 target")
  end
  local dispatched = false
  local function live()
    if not current() then
      error(
        dispatched
            and "OpenCode control outcome is uncertain after local TUI replacement; inspect before trying again; do not resend automatically"
          or "OpenCode target-required: local TUI was closed or superseded",
        0
      )
    end
  end
  local captured, scoped
  return M.resolve(server, launch_id, previous, current)
    :next(function(resolution)
      live()
      scoped = resolution.server
      captured = vim.deepcopy(resolution.target)
      return read(scoped, "/api/session/" .. encode(captured.sessionID) .. "/inspect")
    end)
    :next(function(snapshot)
      live()
      if
        not snapshot.session
        or snapshot.session.id ~= captured.sessionID
        or not snapshot.project
        or snapshot.project.id ~= captured.projectID
        or not snapshot.session.location
        or snapshot.session.location.directory ~= captured.location.directory
      then
        return Promise.reject "OpenCode target-required: selected Session Location changed before control dispatch"
      end
      if not snapshot.counts or not snapshot.control or not snapshot.directories then
        return Promise.reject("OpenCode controls require " .. M.capability .. "; stale inspection capability")
      end
      dispatched = true
      return scoped:tui_execute_command(M.commands[action], captured)
    end)
    :next(function(outcome)
      live()
      return { target = captured, server = scoped, outcome = outcome }
    end)
    :catch(function(err)
      if tostring(err):find("editor refused", 1, true) then
        return Promise.reject(
          "OpenCode control dispatch refused; requires "
            .. M.capability
            .. " (U23 adapter) and a current selected target; no control completion is implied"
        )
      end
      return Promise.reject(err)
    end)
end

return M

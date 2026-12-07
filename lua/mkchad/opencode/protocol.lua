--- Narrow managed-v2 launch and authenticated-info interpretation.
--- Pure helpers neither discover services nor spawn, signal, replace, resume,
--- log, or persist anything. Callers own process/listener/TLS proof and deadlines.
local contract = require("mkchad.opencode.contracts").managed_protocol
local M = {}

--- Admit the baseline or a later MkChad revision of the same upstream version.
--- @param value string CLI `opencode v<version>` (optional final newline) or version.
--- @return string|nil version Canonical version, or nil on malformed/incompatible versions.
--- @return string|nil error Actionable refusal; never includes supplied output.
--- @return string|nil warning Non-baseline revision notice; admission is not build qualification.
function M.version(value)
  if type(value) == "string" then
    value = value:gsub("\r?\n$", ""):gsub("^opencode v", "")
    if value == contract.version then
      return value
    end
    local upstream, revision = value:match "^(%d+%.%d+%.%d+)%-mkchad%.([1-9]%d*)$"
    local baseline, minimum = contract.version:match "^(%d+%.%d+%.%d+)%-mkchad%.(%d+)$"
    if #value <= 128 and upstream == baseline and revision and tonumber(revision) >= tonumber(minimum) then
      return value,
        nil,
        "Managed OpenCode "
          .. value
          .. " differs from qualified baseline "
          .. contract.version
          .. "; continuing with a same-upstream MkChad revision, not claiming build qualification"
    end
  end
  return nil,
    "Managed OpenCode requires pinned v2 upstream and minimum MkChad revision "
      .. contract.version
      .. "; select the qualified binary and explicitly stop incompatible generations before retrying"
end

--- Resolve fixed v2 Basic auth and intentionally mirror its password for v1 clients.
--- @param environment table String-valued environment; preferred OPENCODE_PASSWORD,
--- legacy OPENCODE_SERVER_PASSWORD fallback, optional OPENCODE_SERVER_USERNAME.
--- @return table|nil settings Names/values to apply privately; no mutation performed.
--- @return string|nil error Refusal of incompatible username or malformed password.
--- Missing passwords produce no password keys; launch callers must refuse them.
function M.credentials(environment)
  local username = environment.OPENCODE_SERVER_USERNAME
  if username and username ~= "" and username ~= contract.username then
    return nil, "Managed v2 requires fixed username opencode; remove the incompatible configured username"
  end
  local password = environment.OPENCODE_PASSWORD
  if not password or password == "" then
    password = environment.OPENCODE_SERVER_PASSWORD
  end
  if password == "" then
    password = nil
  end
  if password and (type(password) ~= "string" or #password > 4096 or password:find "[%z\1-\31\127]") then
    return nil, "Managed OpenCode password must be a non-empty control-free string of at most 4096 bytes"
  end
  return {
    OPENCODE_SERVER_USERNAME = contract.username,
    OPENCODE_PASSWORD = password,
    OPENCODE_SERVER_PASSWORD = password,
  }
end

--- Build foreground server arguments for the selected owned executable.
--- @param host string Explicit loopback bind address, validated by lifecycle owner.
--- @param port integer Explicit selected port (0 only for isolated native fixtures).
--- @return string[] arguments `serve` arguments; no credentials or service discovery.
function M.serve_args(host, port)
  return { "serve", "--hostname", host, "--port", tostring(port) }
end

--- Build an explicit TUI attachment, never native daemon/private-server mode.
--- @param executable string Canonical binary selected by the verified lifecycle result.
--- @param directory string Absolute caller cwd, independently selected for each TUI.
--- @param url string Verified selected public endpoint; caller owns TLS CA settings.
--- @return string[] argv Credential-free command; helper has no side effects.
function M.tui_argv(executable, directory, url)
  return { executable, directory, "--server", url }
end

--- Interpret bounded authenticated `/api/info` without disclosing response contents.
--- @param status integer|nil HTTP status, nil for transport failure.
--- @param body string Bounded JSON response body, supplied by transport owner.
--- @param expected table Recorded backend pid and local CLI version (pid, version).
--- @param failure string|nil `timeout` or `unavailable` from bounded transport.
--- @return table|nil info Only a 200 admitted response matching the selected CLI version,
--- recorded PID and required capabilities; a revision warning does not relax identity.
--- @return table detail Stable kind/message; a 503 without an explicit phase code
--- remains not-ready. Transport failure never proves a lifecycle phase.
function M.readiness(status, body, expected, failure)
  local function refuse(kind, message)
    return nil, { kind = kind, message = message, status = status }
  end
  if status == 401 or status == 403 then
    return refuse("unauthorized", "Managed endpoint rejected authentication")
  end
  if failure then
    return refuse(
      failure,
      failure == "timeout" and "Authenticated info probe timed out" or "Authenticated info probe unavailable"
    )
  end
  local parsed, info = pcall(vim.json.decode, body)
  if status == 500 then
    return refuse("failed", "Managed v2 service initialization failed")
  end
  if status == 503 then
    local code = parsed and type(info) == "table" and info.code
    local kind = ({ service_starting = "starting", service_stopping = "stopping", service_failed = "failed" })[code]
      or "not-ready"
    return refuse(
      kind,
      kind == "not-ready" and "Managed v2 service is starting or stopping (info does not distinguish phase)"
        or "Managed v2 service is " .. kind
    )
  end
  if status ~= 200 then
    return refuse("unavailable", "Authenticated info probe returned an unavailable HTTP status")
  end
  if not parsed or type(info) ~= "table" then
    return refuse("invalid-json", "Managed endpoint returned malformed info JSON")
  end
  local version = M.version(info.version)
  if
    not version
    or version ~= M.version(expected.version)
    or info.pid ~= expected.pid
    or type(info.pid) ~= "number"
    or info.pid < 1
    or info.pid % 1 ~= 0
  then
    return refuse(
      "incompatible",
      "Managed info version or PID differs from the selected pinned backend; refusing replacement"
    )
  end
  if
    type(info.paths) ~= "table"
    or type(info.paths.tmp) ~= "string"
    or info.paths.tmp:sub(1, 1) ~= "/"
    or info.paths.tmp:find "[%z\1-\31\127]"
    or type(info.urls) ~= "table"
    or #info.urls == 0
  then
    return refuse("incompatible", "Managed v2 info is missing required paths or URLs")
  end
  for _, url in ipairs(info.urls) do
    if type(url) ~= "string" or not url:match "^https?://" or url:find "[%z\1-\31\127]" then
      return refuse("incompatible", "Managed v2 info contains malformed URLs")
    end
  end
  for _, capability in ipairs(contract.required_capabilities) do
    if type(info.capabilities) ~= "table" or info.capabilities[capability] ~= true then
      return refuse("incompatible", "Managed v2 endpoint lacks required capability " .. capability)
    end
  end
  return info, { kind = "healthy", status = status }
end

return M

-- Run headlessly with isolated HOME/XDG roots; no plugins or provider credentials.
local config = assert(arg[1], "pass the MkChad OpenCode config path")
local root = assert(vim.env.XDG_STATE_HOME, "use isolated state")
local checkout = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(config)))
package.path = vim.fs.joinpath(checkout, "lua", "?.lua") .. ";" .. package.path
local protocol = require "mkchad.opencode.protocol"
local version = "2.0.26-mkchad.1"
assert(protocol.version("opencode v" .. version .. "\n") == version)
for _, value in ipairs {
  "2.4.5",
  "2.4.5-mkchad.1",
  version,
  "2.0.26",
  "2.0.26-mkchad.2",
  "2.0.26-mkchad.3",
  "2.0.26-mkchad.10",
  "1.18.35-mkchad.2",
  "2.0.26-mkchad.0",
  "2.0.26-mkchad.03",
  "2.0.27-mkchad.1",
  "2.0.26-mkchad.3-dev",
  "0.0.0-dev-20261210+abcdef",
  "local",
  "dev-abcdef",
  "Dev_abcdef+build.1",
  "dev-" .. string.rep("a", 114),
} do
  assert(protocol.version(value) == value, "bare version label was refused: " .. value)
  local admitted, err, warning = protocol.version("opencode v" .. value .. "\r\n")
  assert(admitted == value and not err and not warning, "version label was refused or warned: " .. value)
end
for _, value in ipairs {
  "",
  "not a version",
  " local",
  "local ",
  "local\t",
  "local\r",
  "local\n\n",
  "local\r\nextra",
  "opencode local",
  "opencode Vlocal",
  "opencode v local",
  "-local",
  ".local",
  "+local",
  "_local",
  "2.4.5\0",
  "dev-" .. string.rep("a", 115),
  string.rep("2", 128),
  string.rep("2", 129),
  "opencode v" .. version .. "\nextra",
} do
  local admitted, err = protocol.version(value)
  assert(not admitted and err, "malformed version was admitted")
end
local info = {
  version = version,
  pid = 42,
  urls = { "http://127.0.0.1:4096" },
  paths = { tmp = "/tmp/fixture" },
  capabilities = { persistentPty = true },
}
local function interpret(status, body, failure)
  return protocol.readiness(status, vim.json.encode(body), { pid = 42, version = "opencode v" .. version }, failure)
end
assert(interpret(200, info))
local revised = vim.deepcopy(info)
revised.version = "2.0.26-mkchad.3"
assert(protocol.readiness(200, vim.json.encode(revised), { pid = 42, version = "opencode v" .. revised.version }))
assert(not interpret(200, revised), "different admitted CLI/server revisions were treated as identical")
for _, case in ipairs {
  { 401, {}, "unauthorized" },
  { 403, {}, "unauthorized" },
  { 404, {}, "unavailable" },
  { 500, info, "failed" },
  { 503, info, "not-ready" },
  { 503, { code = "service_starting" }, "starting" },
  { 503, { code = "service_stopping" }, "stopping" },
  { 503, { code = "service_failed" }, "failed" },
  { 200, { healthy = true }, "incompatible" },
} do
  local admitted, detail = interpret(case[1], case[2])
  assert(not admitted and detail.kind == case[3], vim.inspect(detail))
end
for _, field in ipairs { "pid", "version", "paths", "urls" } do
  local invalid = vim.deepcopy(info)
  invalid[field] = nil
  local admitted, detail = interpret(200, invalid)
  assert(not admitted and detail.kind == "incompatible", field)
end
local wrong_pid = vim.deepcopy(info)
wrong_pid.pid = 43
assert(not interpret(200, wrong_pid))
local no_pty = vim.deepcopy(info)
no_pty.capabilities.persistentPty = false
assert(interpret(200, no_pty), "informational capability gated lifecycle readiness")
no_pty.capabilities = nil
assert(interpret(200, no_pty), "missing informational capabilities gated lifecycle readiness")
for _, label in ipairs {
  "2.4.5",
  "2.4.5-mkchad.1",
  "1.18.35-mkchad.2",
  "0.0.0-dev-20261210+abcdef",
  "local",
  "dev-abcdef",
  "dev-" .. string.rep("a", 114),
} do
  local candidate = vim.deepcopy(no_pty)
  candidate.version = label
  assert(protocol.readiness(200, vim.json.encode(candidate), { pid = 42, version = label }), label)
  assert(not interpret(200, candidate), "CLI/server mismatch was admitted: " .. label)
end
local _, malformed = protocol.readiness(200, "{", {})
assert(malformed.kind == "invalid-json")
local _, timeout = interpret(nil, {}, "timeout")
assert(timeout.kind == "timeout")

-- Real HTTP/curl subprocess proves route, private authentication, and bounded failures.
vim.fn.mkdir(root, "p", 448)
local fixture = vim.fs.joinpath(root, "readiness.py")
local mode = vim.fs.joinpath(root, "mode")
local port_file = vim.fs.joinpath(root, "port")
vim.fn.writefile({
  "import base64, http.server, json, os, pathlib, sys, time",
  "mode, port_file = map(pathlib.Path, sys.argv[1:])",
  "class Handler(http.server.BaseHTTPRequestHandler):",
  " def log_message(self, *args): pass",
  " def do_GET(self):",
  "  assert self.path == '/api/info'",
  "  choice = mode.read_text().strip()",
  "  expected = 'Basic ' + base64.b64encode(('opencode:' + os.environ['OPENCODE_PASSWORD']).encode()).decode()",
  "  status = 200 if self.headers.get('Authorization') == expected else 401",
  "  body = dict(version=choice[8:] if choice.startswith('version:') else '2.0.26-mkchad.1', pid=os.getpid(), urls=['http://127.0.0.1'], paths=dict(tmp='/tmp/fixture'))",
  "  if choice == 'failed': status = 500",
  "  if choice == 'not-ready': status = 503",
  "  if choice == 'stopping': status = 503; body = dict(code='service_stopping')",
  "  if choice == 'timeout': time.sleep(4)",
  "  data = json.dumps(body).encode() if choice != 'malformed' else b'{'",
  "  self.send_response(status); self.send_header('Content-Length', str(len(data))); self.end_headers()",
  "  try: self.wfile.write(data)",
  "  except BrokenPipeError: pass",
  "server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)",
  "port_file.write_text(str(server.server_port)); server.serve_forever()",
}, fixture)
vim.env.OPENCODE_PASSWORD = "synthetic-readiness-secret"
vim.env.OPENCODE_SERVER_PASSWORD = nil
vim.env.OPENCODE_SERVER_USERNAME = nil
vim.fn.writefile({ "ready" }, mode)
local job = vim.fn.jobstart { "python3", fixture, mode, port_file }
assert(job > 0)
local ok, err = xpcall(function()
  assert(vim.wait(3000, function()
    return vim.uv.fs_stat(port_file) ~= nil
  end, 10))
  vim.g.mkchad_opencode_test_api = true
  vim.g.mkchad_opencode_test_server_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME, "server.json")
  dofile(config)
  local api = vim.g.mkchad_opencode_test_api
  local bin = vim.fs.joinpath(root, "bin")
  vim.fn.mkdir(bin, "p", 448)
  local selected = vim.fs.joinpath(bin, "opencode")
  vim.fn.writefile({ "#!/bin/sh", "printf '1.18.35-mkchad.2\\n'" }, selected)
  assert(vim.uv.fs_chmod(selected, 493))
  vim.env.PATH = bin .. ":" .. vim.env.PATH
  local resolved
  api.resolve_executable(vim.uv.hrtime() + 3000000000, function(executable, local_version, failure)
    assert(executable == selected and local_version == "opencode v1.18.35-mkchad.2" and not failure)
    resolved = true
  end)
  assert(vim.wait(4000, function()
    return resolved ~= nil
  end, 10))
  assert(api.read_state() == nil, "binary inspection created managed state")
  local state = {
    transport = "loopback-http",
    url = "http://127.0.0.1:" .. vim.fn.readfile(port_file)[1],
    backend = { pid = vim.fn.jobpid(job), local_version = "opencode v" .. version },
  }
  vim.env.OPENCODE_PASSWORD = nil
  vim.env.OPENCODE_SERVER_PASSWORD = nil
  local missing_credentials
  api.probe_health(state, function(value, detail)
    assert(value == nil)
    missing_credentials = detail
  end, true)
  assert(missing_credentials.kind == "unauthorized" and missing_credentials.latency_ms == 0)
  vim.env.OPENCODE_PASSWORD = "synthetic-readiness-secret"
  for _, choice in ipairs { "ready", "failed", "not-ready", "stopping", "malformed", "timeout", "unauthorized" } do
    vim.fn.writefile({ choice }, mode)
    vim.env.OPENCODE_PASSWORD = choice == "unauthorized" and "wrong-synthetic-secret" or "synthetic-readiness-secret"
    local calls, result = 0, nil
    local started = vim.uv.hrtime()
    api.probe_health(state, function(value, detail)
      calls = calls + 1
      result = { value, detail }
    end, true)
    assert(
      vim.wait(4000, function()
        return result ~= nil
      end, 10),
      choice .. " probe exceeded bound"
    )
    assert(calls == 1)
    assert(
      result[2].kind == (choice == "ready" and "healthy" or choice == "malformed" and "invalid-json" or choice),
      vim.inspect(result[2])
    )
    assert(not vim.inspect(result[2]):find("synthetic", 1, true), "diagnostic exposed a credential")
    assert((vim.uv.hrtime() - started) / 1e6 < 3500)
  end
  vim.env.OPENCODE_PASSWORD = "synthetic-readiness-secret"
  state.backend.local_version = "1.18.35-mkchad.2"
  local mixed
  api.probe_health(state, function(value, detail)
    assert(value == nil)
    mixed = detail
  end, true)
  assert(vim.wait(4000, function()
    return mixed ~= nil
  end, 10))
  assert(mixed.kind == "incompatible", "CLI/server version mismatch was admitted")
  for _, label in ipairs {
    "2.4.5",
    "2.4.5-mkchad.1",
    "1.18.35-mkchad.2",
    "0.0.0-dev-20261210+abcdef",
    "local",
    "dev-abcdef",
  } do
    vim.fn.writefile({ "version:" .. label }, mode)
    state.backend.local_version = label
    local healthy
    api.probe_health(state, function(value, detail)
      assert(value and detail.kind == "healthy", vim.inspect(detail))
      healthy = true
    end, true)
    assert(
      vim.wait(4000, function()
        return healthy
      end, 10),
      label
    )
  end
end, debug.traceback)
vim.fn.jobstop(job)
vim.fn.jobwait({ job }, 2000)
assert(ok, err)
print "opencode v2 readiness tests passed"

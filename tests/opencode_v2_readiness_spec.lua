-- Run headlessly with isolated HOME/XDG roots; no plugins or provider credentials.
local config = assert(arg[1], "pass the MkChad OpenCode config path")
local root = assert(vim.env.XDG_STATE_HOME, "use isolated state")
local checkout = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(config)))
package.path = vim.fs.joinpath(checkout, "lua", "?.lua") .. ";" .. package.path
local protocol = require "mkchad.opencode.protocol"
local version = "2.0.26-mkchad.1"
assert(protocol.version("opencode v" .. version .. "\n") == version)
local _, baseline_error, baseline_warning = protocol.version(version)
assert(not baseline_error and not baseline_warning, "baseline emitted a revision warning")
for _, revision in ipairs { "2", "3", "10" } do
  local newer = "2.0.26-mkchad." .. revision
  local admitted, err, warning = protocol.version("opencode v" .. newer .. "\r\n")
  assert(admitted == newer and not err, "same-upstream MkChad revision was refused")
  assert(warning and warning:find(newer, 1, true) and warning:find(version, 1, true), "revision warning missing")
end
for _, value in ipairs {
  "1.18.35-mkchad.2",
  "2.0.26-mkchad.0",
  "2.0.26-mkchad.03",
  "2.0.27-mkchad.1",
  "2.4.5-mkchad.1",
  "2.0.26-mkchad.3-dev",
  "opencode v2.0.26",
  "opencode v" .. version .. "\nextra",
} do
  local admitted, err = protocol.version(value)
  assert(not admitted and err:find("pinned", 1, true), "incompatible binary was admitted")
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
for _, field in ipairs { "pid", "version", "paths", "urls", "capabilities" } do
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
assert(not interpret(200, no_pty))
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
  "  body = dict(version='2.0.26-mkchad.1', pid=os.getpid(), urls=['http://127.0.0.1'], paths=dict(tmp='/tmp/fixture'), capabilities=dict(persistentPty=True))",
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
  dofile(config)
  local api = vim.g.mkchad_opencode_test_api
  local bin = vim.fs.joinpath(root, "bin")
  vim.fn.mkdir(bin, "p", 448)
  local incompatible = vim.fs.joinpath(bin, "opencode")
  vim.fn.writefile({ "#!/bin/sh", "printf '1.18.35-mkchad.2\\n'" }, incompatible)
  assert(vim.uv.fs_chmod(incompatible, 493))
  vim.env.PATH = bin .. ":" .. vim.env.PATH
  local refusal
  api.resolve_executable(vim.uv.hrtime() + 3000000000, function(executable, _, failure)
    assert(executable == nil)
    refusal = failure
  end)
  assert(vim.wait(4000, function()
    return refusal ~= nil
  end, 10))
  assert(refusal:find("pinned v2", 1, true), refusal)
  assert(api.read_state() == nil, "binary refusal created managed state")
  local state = {
    transport = "loopback-http",
    url = "http://127.0.0.1:" .. vim.fn.readfile(port_file)[1],
    backend = { pid = vim.fn.jobpid(job), local_version = "opencode v" .. version },
  }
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
  state.backend.local_version = "1.18.35-mkchad.2"
  local mixed
  api.probe_health(state, function(value, detail)
    assert(value == nil)
    mixed = detail
  end, true)
  assert(mixed.kind == "incompatible" and mixed.latency_ms == 0, "mixed family sent an authenticated probe")
end, debug.traceback)
vim.fn.jobstop(job)
vim.fn.jobwait({ job }, 2000)
assert(ok, err)
print "opencode v2 readiness tests passed"

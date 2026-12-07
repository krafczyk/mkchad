local config = assert(arg[1], "pass the MkChad config path")
vim.opt.runtimepath:append(assert(arg[2], "pass the qualified local opencode.nvim path"))
local root = assert(vim.env.XDG_STATE_HOME, "use an isolated state path")
local fixture = vim.fs.joinpath(root, "command-fixture.py")
local log = vim.fs.joinpath(root, "command-actions.log")
local selected_binary = vim.fs.joinpath(root, "selected-opencode")

assert(vim.fn.mkdir(root, "p", 448) ~= 0 or vim.uv.fs_stat(root))
vim.fn.writefile({ "#!/bin/sh", "printf 'opencode v2.0.26-mkchad.1\\n'" }, selected_binary)
assert(vim.uv.fs_chmod(selected_binary, 493))
vim.env.MKCHAD_SELECTED_BINARY = selected_binary
vim.env.OPENCODE_PASSWORD = "synthetic-attachment-secret"
vim.fn.writefile({
  "#!/usr/bin/env python3",
  "import json, os, sys, time",
  "action = sys.argv[1]",
  "with open(os.environ['MKCHAD_COMMAND_LOG'], 'a') as output: output.write(action + '\\n')",
  "if action == 'status':",
  "  if os.environ.get('MKCHAD_STATUS_MODE') == 'healthy': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'healthy', 'state': {'url': 'http://127.0.0.1:4096', 'transport': 'loopback-http', 'generation': 'external-generation', 'ca_cert': None, 'server_version': '2.0.26-mkchad.1', 'executable': os.environ['MKCHAD_SELECTED_BINARY']}}))",
  "  elif os.environ.get('MKCHAD_STATUS_MODE') == 'unhealthy': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'unhealthy', 'state': None, 'diagnostic': {'code': 'broker_running_pending', 'message': 'broker-running-pending'}}))",
  "  elif os.environ.get('MKCHAD_STATUS_MODE') == 'stopping': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'stopping', 'state': None, 'diagnostic': {'code': 'broker_stopping', 'message': 'broker-stopping'}}))",
  "  else: print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'inactive', 'state': None}))",
  "  raise SystemExit(0)",
  "if action == 'stop': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'inactive', 'state': None})); raise SystemExit(0)",
  "mode = os.environ.get('MKCHAD_COMMAND_MODE', 'valid')",
  "if mode == 'malformed': print('not json')",
  "elif mode == 'trailing': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'healthy', 'state': {'url': 'http://127.0.0.1:4096', 'transport': 'loopback-http', 'generation': 'external-generation', 'ca_cert': None}}) + ' trailing')",
  "elif mode == 'oversized': print('x' * (64 * 1024 + 1))",
  "elif mode == 'exit': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'healthy', 'state': {'url': 'http://127.0.0.1:4096', 'transport': 'loopback-http', 'generation': 'external-generation', 'ca_cert': None}})); raise SystemExit(7)",
  "elif mode == 'badversion': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'healthy', 'state': {'url': 'http://127.0.0.1:4096', 'transport': 'loopback-http', 'generation': 'external-generation', 'ca_cert': None, 'server_version': 7}}))",
  "elif mode == 'blocked': print(json.dumps({'schema': 1, 'ok': False, 'command': action, 'status': 'blocked', 'error': {'code': 'fixture_blocked', 'message': 'fixture refused startup'}})); raise SystemExit(1)",
  "elif mode == 'legacy': print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'healthy', 'state': {'url': 'http://127.0.0.1:4096', 'transport': 'loopback-http', 'generation': 'legacy-generation', 'ca_cert': None}}))",
  "else:",
  "  if mode == 'slow': time.sleep(0.3); generation = 'stale-generation'",
  "  elif mode == 'valid2': generation = 'new-generation'",
  "  else: generation = 'external-generation'",
  "  print(json.dumps({'schema': 1, 'ok': True, 'command': action, 'status': 'healthy', 'state': {'url': 'https://127.0.0.1:4096' if mode == 'tls' else 'http://127.0.0.1:4096', 'transport': 'tls-proxy' if mode == 'tls' else 'loopback-http', 'generation': generation, 'ca_cert': os.environ.get('MKCHAD_COMMAND_CA') if mode == 'tls' else None, 'server_version': '2.0.26-mkchad.1', 'executable': os.environ['MKCHAD_SELECTED_BINARY']}}))",
}, fixture)
assert(vim.uv.fs_chmod(fixture, 493))

vim.g.mkchad_opencode_test_api = true
vim.g.mkchad_opencode_test_server_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME, "mkchad", "opencode-server.json")
vim.g.mkchad_opencode_test_command_argv = { "python3", fixture }
vim.env.MKCHAD_COMMAND_LOG = log
dofile(config)
local Server = require "opencode.server"
local original_curl = Server.curl
local resolutions, sessions = 0, 0
local resolution_error
Server.curl = function(_, path, _, body, success)
  if path == "/api/session" then
    sessions = sessions + 1
    success {
      data = { id = "created-session", projectID = "fixture-project", location = { directory = vim.fn.getcwd() } },
    }
  elseif path:find("/api/location?", 1, true) then
    success { directory = vim.fn.getcwd(), project = { id = "fixture-project" } }
  else
    assert(path:find("/api/mkchad/editor/resolve?", 1, true) and body.launchID)
    resolutions = resolutions + 1
    if resolution_error then
      success { state = resolution_error }
      return 1
    end
    success {
      state = "ready",
      target = {
        id = "registration-" .. resolutions,
        clientID = "fixture-client",
        tabID = "fixture-tab",
        generation = resolutions,
        sessionID = "fixture-session",
        projectID = "fixture-project",
        location = { directory = vim.fn.getcwd() },
      },
    }
  end
  return 1
end
local api = vim.g.mkchad_opencode_test_api
assert(type(api.command_adapter_ensure) == "function", "missing command adapter test seam")
local fixture_argv = vim.g.mkchad_opencode_test_command_argv
local home = vim.env.HOME
local test_home = vim.fs.joinpath(root, "home")
local test_bin = vim.fs.joinpath(test_home, ".local", "bin")
local image_command = vim.fs.joinpath(test_bin, "mkchad-opencode-server-image")
assert(vim.fn.mkdir(test_bin, "p", 448) ~= 0 or vim.uv.fs_stat(test_bin))
vim.fn.writefile({ "#!/usr/bin/env bash" }, image_command)
assert(vim.uv.fs_chmod(image_command, 493))
vim.env.HOME = test_home
vim.g.mkchad_opencode_test_command_argv = nil
local production_argv = api.command_adapter_argv "status"
assert(production_argv[1] == image_command, "production adapter did not use the installed in-image command path")
assert(production_argv[2] == "status" and production_argv[3] == "--json", "production adapter argv changed")
assert(vim.uv.fs_unlink(image_command))
local fallback_argv = api.command_adapter_argv "status"
assert(
  fallback_argv[1] == vim.fs.joinpath(test_bin, "mkchad-opencode-server"),
  "production adapter did not preserve staggered-upgrade fallback"
)
vim.env.HOME = nil
local missing_home_argv, missing_home_err = api.command_adapter_argv "status"
vim.env.HOME = home
vim.g.mkchad_opencode_test_command_argv = fixture_argv
assert(
  missing_home_argv == nil and missing_home_err:find("HOME must be an absolute path", 1, true),
  "missing HOME did not fail closed"
)

local function await(invoke)
  local calls, result = 0, nil
  invoke(function(...)
    calls, result = calls + 1, { ... }
  end)
  assert(
    vim.wait(5000, function()
      return result ~= nil
    end, 10),
    "command callback timed out"
  )
  vim.wait(100, function()
    return false
  end, 10)
  assert(calls == 1, "command callback ran more than once")
  return unpack(result, 1, 3)
end

local function expect_start_failure(mode)
  vim.env.MKCHAD_COMMAND_MODE = mode
  local ok, err = await(api.command_adapter_ensure)
  assert(ok == false, mode .. " command output was accepted")
  local url
  vim.g.opencode_opts.server.url(function(value)
    url = value
  end)
  assert(url == nil, mode .. " retained a stale endpoint")
  return err
end

expect_start_failure "malformed"
expect_start_failure "trailing"
expect_start_failure "oversized"
expect_start_failure "exit"
expect_start_failure "badversion"
assert(
  expect_start_failure "blocked" == "mkchad-opencode-server: fixture refused startup",
  "structured command failure was hidden"
)
vim.g.mkchad_opencode_test_command_argv = { vim.fs.joinpath(root, "missing-command") }
local spawn_ok, spawn_err = await(api.command_adapter_ensure)
vim.g.mkchad_opencode_test_command_argv = fixture_argv
assert(spawn_ok == false and spawn_err:find("unable to start missing-command", 1, true), "spawn failure was hidden")

vim.env.MKCHAD_COMMAND_MODE = "legacy"
expect_start_failure "legacy"

vim.env.MKCHAD_COMMAND_MODE = "valid"
local ok, err, state = await(api.command_adapter_ensure)
assert(ok and not err and state.generation == "external-generation" and state.server_version == "2.0.26-mkchad.1")
local url
vim.g.opencode_opts.server.url(function(value)
  url = value
end)
assert(url == "http://127.0.0.1:4096", "validated external generation was not cached")
assert(vim.g.opencode_opts.server.ca_cert() == nil, "direct command result exposed a CA")

vim.env.MKCHAD_COMMAND_MODE = "slow"
local first = nil
api.command_adapter_ensure(function(value)
  first = value
end)
vim.env.MKCHAD_COMMAND_MODE = "valid2"
local second, _, second_state = await(api.command_adapter_ensure)
assert(second and second_state.generation == "new-generation")
assert(
  vim.wait(5000, function()
    return first ~= nil
  end, 10),
  "stale command did not complete"
)
assert(first == false, "stale command completion was accepted")
vim.g.opencode_opts.server.url(function(value)
  url = value
end)
assert(url == "http://127.0.0.1:4096", "stale completion replaced the current endpoint")

local status = await(api.command_adapter_status)
assert(status == "inactive", "status was not delegated to the command")
vim.env.MKCHAD_STATUS_MODE = "healthy"
local healthy_status, healthy_state = await(api.command_adapter_status)
assert(
  healthy_status == "healthy" and healthy_state.server_version == "2.0.26-mkchad.1",
  "status omitted server version"
)
vim.env.MKCHAD_STATUS_MODE = "unhealthy"
local unhealthy_status, unhealthy_state, unhealthy_message = await(api.command_adapter_status)
assert(
  unhealthy_status == "unhealthy" and unhealthy_state == nil and unhealthy_message == "broker-running-pending",
  "structured observation diagnostic was not preserved"
)
vim.env.MKCHAD_STATUS_MODE = "stopping"
local stopping_status, stopping_state, stopping_message = await(api.command_adapter_status)
assert(
  stopping_status == "stopping" and stopping_state == nil and stopping_message == "broker-stopping",
  "stopping observation was rejected or changed"
)
vim.env.MKCHAD_STATUS_MODE = "healthy"
local info
local original_notify = vim.notify
vim.notify = function(message)
  info = message
end
api.show_info()
assert(
  vim.wait(5000, function()
    return info ~= nil
  end, 10),
  "OpenCodeInfo callback timed out"
)
vim.notify = original_notify
vim.env.MKCHAD_STATUS_MODE = nil
assert(info:find("Server version: 2.0.26-mkchad.1", 1, true), "OpenCodeInfo omitted server version")
assert(info:find("mkchad.session-controls.u22", 1, true), "OpenCodeInfo omitted the separate control contract")
local attached, closed = 0, false
local attachments = {}
local visibility_actions = 0
package.loaded["snacks.terminal"] = {
  get = function(command, options)
    attached = attached + 1
    attachments[attached] = { command = command, env = options.env }
    local job = vim.fn.jobstart { "python3", "-c", "import time; time.sleep(60)" }
    local buffer = vim.api.nvim_create_buf(false, true)
    local term = {
      buf = buffer,
      job = job,
      visible = true,
      buf_valid = function()
        return vim.api.nvim_buf_is_valid(buffer)
      end,
      valid = function(self)
        return self.visible and self:buf_valid()
      end,
      show = function(self)
        visibility_actions = visibility_actions + 1
        self.visible = true
      end,
      toggle = function(self)
        visibility_actions = visibility_actions + 1
        self.visible = not self.visible
      end,
      close = function()
        closed = true
        vim.fn.jobstop(job)
        vim.api.nvim_buf_delete(buffer, { force = true })
      end,
    }
    attachments[attached].term = term
    return term, true
  end,
}
local function display(command)
  local before = visibility_actions
  vim.cmd(command)
  assert(
    vim.wait(2000, function()
      return visibility_actions > before
    end, 10),
    "TUI visibility action timed out"
  )
end
vim.env.MKCHAD_COMMAND_MODE = "valid"
display "Opencode toggle"
assert(
  vim.wait(2000, function()
    return attached == 1
  end, 10),
  "editor did not attach to the externally returned generation"
)
assert(attachments[1].term:valid(), "first toggle hid the newly created TUI")
local first_job = attachments[1].term.job
local first_sessions = sessions
display "Opencode toggle"
assert(not attachments[1].term:valid(), "toggle did not hide the existing TUI")
assert(api.tui_valid(), "hidden live TUI was treated as dead")
display "Opencode toggle"
assert(attachments[1].term:valid() and attached == 1, "toggle replaced instead of revealing the hidden TUI")
display "OpenCodeStart"
assert(attachments[1].term:valid() and attached == 1, "explicit start hid or replaced the visible TUI")
display "Opencode toggle"
display "OpenCodeStart"
assert(attachments[1].term:valid() and attached == 1, "explicit start replaced the hidden TUI")
assert(sessions == first_sessions, "visibility changes created another Session")
assert(vim.fn.jobwait({ first_job }, 0)[1] == -1, "visibility changes stopped the original TUI job")
assert(
  vim.deep_equal(
    vim.list_slice(attachments[1].command, 1, 4),
    { selected_binary, vim.fn.getcwd(), "--server", "http://127.0.0.1:4096" }
  )
    and attachments[1].command[5] == "--editor-launch"
    and attachments[1].command[6],
  "TUI did not use the selected binary/directory/explicit endpoint"
)
assert(
  attachments[1].command[7] == "--session" and attachments[1].command[8] == "created-session",
  "U14 initial Session missing"
)
assert(
  attachments[1].env.OPENCODE_PASSWORD == "synthetic-attachment-secret"
    and attachments[1].env.OPENCODE_SERVER_PASSWORD == "synthetic-attachment-secret",
  "TUI credentials were not privately mapped"
)
assert(not table.concat(attachments[1].command, " "):find("synthetic", 1, true), "TUI argv disclosed credentials")
local first_cwd = vim.fn.getcwd()
vim.cmd("lcd " .. vim.fn.fnameescape(root))
display "Opencode toggle"
assert(vim.wait(2000, function()
  return attached == 2
end, 10))
assert(
  vim.deep_equal(
    vim.list_slice(attachments[2].command, 1, 4),
    { selected_binary, root, "--server", "http://127.0.0.1:4096" }
  )
    and attachments[2].command[5] == "--editor-launch"
    and attachments[2].command[6] ~= attachments[1].command[6],
  "second attachment changed endpoint or selected implicit daemon mode"
)
assert(attachments[2].term:valid(), "directory replacement toggle hid the new TUI")
assert(not attachments[1].term:buf_valid(), "directory replacement retained the old TUI buffer")
vim.cmd("lcd " .. vim.fn.fnameescape(first_cwd))
vim.fn.writefile({ "#!/bin/sh", "printf '1.18.35-mkchad.2\\n'" }, selected_binary)
local mixed_ok, mixed_err = await(function(done)
  api.ensure_local_tui(state, done)
end)
assert(not mixed_ok and mixed_err:find("pinned v2", 1, true), "replaced selected TUI binary was not refused")
assert(attached == 2, "incompatible binary launched a replacement TUI")
vim.fn.writefile({ "#!/bin/sh", "printf 'opencode v2.0.26-mkchad.3\\n'" }, selected_binary)
local mismatched_ok, mismatched_err = await(function(done)
  api.ensure_local_tui(state, done)
end)
assert(
  not mismatched_ok and mismatched_err:find("differs", 1, true),
  "different admitted TUI/server revisions were paired"
)
assert(attached == 2, "mismatched revision launched a replacement TUI")
vim.fn.writefile({ "#!/bin/sh", "sleep 0.3", "printf 'opencode v2.0.26-mkchad.1\\n'" }, selected_binary)
local interrupted_attachment
api.ensure_local_tui(state, function(value)
  interrupted_attachment = value
end)
assert(await(api.command_adapter_stop))
assert(vim.wait(2000, function()
  return interrupted_attachment ~= nil
end, 10))
assert(interrupted_attachment == false and attached == 2, "stop did not cancel pending binary verification/attachment")
vim.fn.writefile({ "#!/bin/sh", "printf 'opencode v2.0.26-mkchad.1\\n'" }, selected_binary)
closed = false
vim.cmd "OpenCodeStop"
assert(
  vim.wait(2000, function()
    return closed
  end, 10),
  "editor stop did not close its local TUI after command success"
)
vim.g.opencode_opts.server.url(function(value)
  url = value
end)
assert(url == nil, "stop did not clear the endpoint cache")

local actions = table.concat(vim.fn.readfile(log), ",")
assert(actions:find("status", 1, true) and actions:find("stop", 1, true), "status or stop bypassed the command")
assert(await(vim.g.opencode_opts.server.ensure), "first editor action did not automatically launch/pair its TUI")
assert(attached == 3 and resolutions >= 3, "editor ensure bypassed managed pairing")
vim.env.MKCHAD_COMMAND_MODE = "tls"
vim.env.MKCHAD_COMMAND_CA = vim.fs.joinpath(root, "managed-ca.pem")
assert(await(vim.g.opencode_opts.server.ensure))
vim.g.opencode_opts.server.url(function(value)
  url = value
end)
assert(url == "https://127.0.0.1:4096", "editor did not use the managed TLS endpoint")
assert(vim.g.opencode_opts.server.ca_cert() == vim.env.MKCHAD_COMMAND_CA, "editor CA did not follow the command result")
assert(attachments[4].env.NODE_EXTRA_CA_CERTS == vim.env.MKCHAD_COMMAND_CA, "TUI used a different CA")
vim.env.MKCHAD_COMMAND_CA = vim.fs.joinpath(root, "replacement-ca.pem")
assert(await(api.command_adapter_ensure))
assert(
  vim.g.opencode_opts.server.ca_cert() == vim.env.MKCHAD_COMMAND_CA,
  "CA was captured instead of resolved at request time"
)
assert(await(vim.g.opencode_opts.server.ensure))
assert(attachments[5].env.NODE_EXTRA_CA_CERTS == vim.env.MKCHAD_COMMAND_CA, "TUI reused an obsolete CA setting")
local prior_launch = attachments[5].command[6]
assert(await(api.command_adapter_stop))
assert(await(vim.g.opencode_opts.server.ensure), "invalidated local generation prevented a later explicit start")
assert(attachments[6].command[6] ~= prior_launch, "post-stop attachment reused an invalidated launch")
api.close_local_tui()
resolution_error = "refused"
local pairing_ok, pairing_err = await(vim.g.opencode_opts.server.ensure)
assert(not pairing_ok and pairing_err:find("target-required", 1, true), "editor ensure ignored refused pairing")
api.close_local_tui()
resolution_error = nil
display "Opencode toggle"
local hidden = attachments[8].term
display "Opencode toggle"
assert(not hidden:valid() and api.tui_valid(), "hidden TUI lost liveness before generation replacement")
vim.env.MKCHAD_COMMAND_MODE = "valid2"
display "Opencode toggle"
assert(attached == 9 and attachments[9].term:valid(), "generation replacement toggle hid the new TUI")
assert(not hidden:buf_valid(), "generation replacement did not close the hidden old TUI")
assert(vim.fn.jobwait({ hidden.job }, 1000)[1] ~= -1, "generation replacement leaked the hidden TUI job")
local exited = attachments[9].term
vim.fn.jobstop(exited.job)
assert(vim.fn.jobwait({ exited.job }, 1000)[1] ~= -1, "fixture job did not exit")
assert(not api.tui_valid(), "exited TUI was still considered live")
display "Opencode toggle"
assert(attached == 10 and attachments[10].term:valid(), "exited TUI replacement was hidden or not launched")
display "Opencode toggle"
local last = attachments[10].term
assert(not last:valid() and api.tui_valid(), "last toggle did not hide a live TUI")
api.close_local_tui()
assert(not last:buf_valid(), "local close did not dispose of the hidden TUI buffer")
assert(vim.fn.jobwait({ last.job }, 1000)[1] ~= -1, "local close leaked the hidden TUI job")
Server.curl = original_curl
print "opencode command adapter tests passed"

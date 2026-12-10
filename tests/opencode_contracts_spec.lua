local source = debug.getinfo(1, "S").source:gsub("^@", "")
local root = vim.fs.dirname(vim.fs.dirname(source))
package.path = vim.fs.joinpath(root, "lua", "?.lua") .. ";" .. package.path
vim.opt.runtimepath:prepend(root)
local expected_revision = "52d848181a8b1fd9f57500666651b26184250dfc"

assert(not vim.uv.fs_stat(vim.fs.joinpath(root, "lua/mkchad/opencode/contracts.lua")), "release-policy module remains")
local controls = require "mkchad.opencode.controls"
assert(controls.capability == "mkchad.session-controls.u22")
assert(
  vim.deep_equal(controls.commands, {
    inspect = "session.inspect",
    resync = "session.resync",
    ["reload-context"] = "session.reload-context",
    ["change-directory"] = "session.change-directory",
    reload = "project.reload",
  }),
  "direct actions must stay distinct from lifecycle and terminal movement"
)

local plugin_source = table.concat(vim.fn.readfile(vim.fs.joinpath(root, "lua", "plugins", "init.lua")), "\n")
assert(
  plugin_source:find('commit = "' .. expected_revision .. '"', 1, true),
  "Lazy plugin specification must retain its ordinary dependency commit selection"
)

local config = vim.json.decode(table.concat(vim.fn.readfile(vim.fs.joinpath(root, "opencode.jsonc")), "\n"))
assert(config.plugin == nil and config.plugins == nil, "MkChad must not reload the legacy usage entrypoint")
assert(config.compaction.auto and config.compaction.buffer == 20000 and config.compaction.keep.tokens == 8000)
assert(config.compaction.prune == nil and config.compaction.reserved == nil)
assert(config.compaction.max_tokens == nil, "the global host configuration owns its compaction ceiling")

print "opencode contract tests passed"

local source = debug.getinfo(1, "S").source:gsub("^@", "")
local root = vim.fs.dirname(vim.fs.dirname(source))
package.path = vim.fs.joinpath(root, "lua", "?.lua") .. ";" .. package.path
vim.opt.runtimepath:prepend(root)
package.loaded["mkchad.opencode.contracts"] = nil

local contracts = require "mkchad.opencode.contracts"
local expected_revision = "52d848181a8b1fd9f57500666651b26184250dfc"

assert(contracts.opencode_nvim_revision == expected_revision, "owner declaration must pin the parent gitlink revision")
assert(contracts.deployment_interlock_schema == 1, "owner declaration must identify the host deployment lock contract")
assert(contracts.managed_protocol.version == "2.0.26-mkchad.1", "host must admit the measured U22 candidate")
assert(contracts.direct_controls.capability == "mkchad.session-controls.u22")
assert(
  vim.deep_equal(contracts.direct_controls.commands, {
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
  plugin_source:find("commit = opencode_contracts.opencode_nvim_revision", 1, true),
  "Lazy plugin specification must consume the owner declaration"
)

local config = vim.json.decode(table.concat(vim.fn.readfile(vim.fs.joinpath(root, "opencode.jsonc")), "\n"))
assert(config.plugin == nil and config.plugins == nil, "MkChad must not reload the legacy usage entrypoint")
assert(config.compaction.auto and config.compaction.buffer == 20000 and config.compaction.keep.tokens == 8000)
assert(config.compaction.prune == nil and config.compaction.reserved == nil)
assert(config.compaction.max_tokens == nil, "the global host configuration owns its compaction ceiling")

print "opencode contract tests passed"

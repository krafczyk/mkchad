--- Standalone managed lifecycle module, returning bounded callback operations.
--- Loads only the checkout's lifecycle configuration, not editor initialization
--- or plugins. The returned API owns verified recorded broker/backend roles;
--- status never creates authority, and stop never recursively signals descendants
--- or uses native PID-only service stop. Refusals preserve unresolved authority.
--- A later explicit stop can resume a completed incomplete broker attempt within
--- the same generation and frozen process authority; no background retry occurs.
--- Explicit stop also recovers lost broker-control transport for published
--- schema-4 state through bounded exact-identity pidfd termination and normal
--- terminal cleanup. Protocol/authority mismatches preserve unresolved state.
--- Loading reads private settings and registers shutdown cleanup for this caller's
--- bounded subprocesses; it does not launch a service or resume execution.
local source = debug.getinfo(1, "S").source:gsub("^@", "")
local config_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(source))))

vim.g.mkchad_opencode_lifecycle_only = true

return dofile(vim.fs.joinpath(config_root, "lua", "configs", "opencode.lua"))

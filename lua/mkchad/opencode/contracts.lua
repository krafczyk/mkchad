--- MkChad owner declarations for installed plugin and managed launch admission.
--- Values describe required contracts, not evidence of installed-source provenance
--- or completion of pending editor/control ports. Importing has no side effects.
local M = {
  schema = 1,
  component_id = "mkchad",
  deployment_interlock_schema = 1,
  opencode_nvim_revision = "37033dc157ac4c05c1e1525fe2fc9e87ae83e2ac",
  managed_protocol = {
    family = "v2",
    version = "2.0.26-mkchad.1",
    username = "opencode",
    info_path = "/api/info",
    required_capabilities = { "persistentPty" },
  },
  -- U23 checks native methods/capture, independently of the managed version.
  -- This is a required consumer contract, not an /api/info capability flag.
  direct_controls = {
    capability = "mkchad.session-controls.u22",
    commands = {
      inspect = "session.inspect",
      resync = "session.resync",
      ["reload-context"] = "session.reload-context",
      ["change-directory"] = "session.change-directory",
      reload = "project.reload",
    },
  },
  relationships = {
    {
      id = "ships-opencode-nvim",
      type = "ships",
      target_component = "opencode-nvim",
      contract = { kind = "identity", profile = "git-commit-v1" },
    },
  },
}

return M

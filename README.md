**This repo is supposed to used as config by NvChad users!**

- The main nvchad repo (NvChad/NvChad) is used as a plugin by this repo.
- So you just import its modules , like `require "nvchad.options" , require "nvchad.mappings"`
- So you can delete the .git from this repo ( when you clone it locally ) or fork it :)

## OpenCode shared server

The [v2 integration guide](docs/opencode-v2.md) documents U17's managed launch
pairing and installed Checkpoint A evidence, plus U24's direct-control consumer
and representative installed TLS evidence. Branch `mkchad-v1-2` now selects the
ported editor revision `52d84818...` as an ordinary Lazy dependency pin.
Pair it with Schumann's `schumann-mkchad-v1-2` source
configuration, including native CE, reload and usage plugins. See the guide's
[source-branch test procedure](docs/opencode-v2.md#source-branches-for-the-next-container-test).
Final image/deployment qualification remains separate from these source selections.

### Managed launch adapter

Managed start, stop and status do not require a particular server release,
MkChad family, upstream version, minimum revision or source provenance.
Well-formed stock, fork and development version labels are accepted without
release-policy warnings, including `2.4.5`, `2.4.5-mkchad.1` and older releases
that implement the same protocol. This is not qualification of those builds:
the actual API responses and process/listener/TLS identity remain authoritative.
There is no centralized `contracts.lua` release declaration. The editor plugin's
commit remains selected in `lua/plugins/init.lua`, independently of server versions.

Launch uses an explicit selected binary with
`serve --hostname 127.0.0.1 --port <selected port>`. Each local TUI
uses that same canonical binary as `opencode <caller directory> --server <url>`;
the U17 managed editor adds its fresh `--editor-launch` and exact initial
`--session` as described in the pilot guide.
It never falls back to native daemon discovery, replacement, or a private
server. The container profile and lifecycle process/listener/TLS ownership
checks remain authoritative. Raw native service commands are a separate mode.
Version evidence alone is not build-source attestation.

Readiness is an authenticated `GET /api/info`, requiring the well-formed version
to exactly match the recorded backend's CLI version,
recorded backend PID and valid paths/URLs. Capabilities (including
`persistentPty`) are informational, not global lifecycle gates.
The selected TUI binary must also exactly match that authenticated server version.
Updating the package does not replace a live generation: explicitly stop the old
managed server and start again before attaching the updated TUI.
The v1 `healthy:true` response alone is not readiness evidence. Malformed info or
CLI/server version mismatches refuse with an actionable diagnostic and do not trigger
replacement of a recorded live generation. HTTP 401/403, 500 initialization
failure, malformed JSON, and bounded transport timeout are distinct failures.
The historically qualified native server includes `service_starting`,
`service_stopping`, or `service_failed` in non-ready info responses. A 503 without an explicit code
remains `not-ready`; transport loss or timeout does not prove a phase. Shutdown
may close the connection before a stopping response can be delivered. Broker
stopping observations remain distinct.

Set a strong `OPENCODE_PASSWORD` before managed launch. The legacy
`OPENCODE_SERVER_PASSWORD` remains an intentional fallback; the selected value
is mirrored into both names for existing managed consumers. A non-empty
`OPENCODE_PASSWORD` wins over the legacy name and the protected file's password.
V2's Basic username is fixed to `opencode`; any other file/environment username
is refused. Passwords travel in environment variables and protected curl stdin,
never argv, machine results, or diagnostics. Missing passwords refuse launch;
MkChad does not discover a native generated password.

The historical U4 evidence qualifies the Lua launch/info adapter and isolated
native startup and attachment. U5 additionally qualifies the credential-free Java connection proof,
CA-pinned authenticated info and explicit native TUI attachment through the host
TLS broker. U6's bounded native lifecycle proof passed as described below;
U7 additionally passed the isolated Linux x64 CPU container proof. Final images
and architecture qualification, editor/CE/control ports, adoption/rollback, and
live activation are pending. Explicit foreground `serve` skips the native
service-registration restart-continuity hook; the
adapter also passes no TUI resume arguments. This qualification uses fresh
isolated databases and does not qualify persisted-work migration/recovery.

The phase-enabled Linux x64 candidate passed the Lua adapter/configuration,
command, direct lifecycle, contract, state and executable-identity checks. Its
installed smoke used two real PTY clients on one authenticated backend and
verified standalone start/reuse/status/identity-safe stop. The executable SHA-256
is `8e47527a93f7240ce81b83b3a6731f4dc27826292a4f42675534c1734ba4409d`;
source baseline `1103212a3a48ad777404fed747c43614fe667b01`, build snapshot tree
`c6865faede9c6b55b8184267f2cb8baa71f9e774`. The owning OpenCode documentation
records the separate artifact and real HTTP starting/failure evidence. Stopping
state and response interpretation are tested, but no stopping HTTP body was
captured during native connection teardown.

### Broker connection proof and credential transport (U5)

The fixed backend probe is now credential-free `GET /api/info`. A bounded
HTTP 200 or 401 response with a drained Content-Length body and a reusable
connection permits exact reverse-tuple/socket-inode/process proof. Neither status
nor the probe body establishes application readiness. Only the separate
CA-pinned authenticated info check can admit a managed attachment, requiring the
recorded PID, matching CLI/server version and valid paths/URLs. A rejected password,
wrong process/tuple or certificate identity refuses attachment. Malformed,
truncated, oversized, chunked or closing probe responses fail before forwarding
client credentials; timeout or backend death never causes stream reconnection.

The same phase-enabled candidate identified above passed isolated host TLS
broker startup, anonymous 401 rejection, authenticated readiness, password and
identity failures, standalone status/identity-safe stop, and one real explicit
native PTY attachment using `NODE_EXTRA_CA_CERTS`. Generated synthetic configured
passwords, their Basic encoding and generated keystore passwords were checked
against applicable argv/log/diagnostic surfaces. This is local transport
qualification, not a published release or U6 lifecycle/U7 container qualification.
Preferred `OPENCODE_PASSWORD`, legacy alias mapping, fixed username and the
explicit trusted-host HTTP profile retain their existing semantics.

Focused checks are `tests/opencode_broker_response_spec.lua`,
`tests/opencode_disclosure_spec.py` (which drives the authentication/disclosure
Lua spec in TLS and direct mode), the Java tuple/control suites, and
`tests/tls_proxy_integration.py`. Run executable tests only after isolating
HOME, all XDG/cache/tmp roots and `OPENCODE_DB`; Lua specs need the checkout's
`lua/?.lua` on `LUA_PATH`. The Python disclosure driver bootstraps its own clean
per-mode roots and defaults to a synthetic backend. Its opt-in
`--native /absolute/path/to/opencode` selects an already installed candidate,
renders an explicit native PTY with privately inherited credentials and the
selected CA, retains synthetic evidence and never discovers a service or
downloads a runtime. It sends no prompts or model requests.
The TLS integration fixture tests malformed preflight framing, rejected
application authentication, interrupted backend proof and replacement refusal;
it is not a native TUI compatibility fixture. Test roots default beneath
`/tmp/mkchad-v1/opencode-v2-port/u5/`, with `MKCHAD_DISCLOSURE_TEST_ROOT` and
`MKCHAD_TLS_TEST_ROOT` available for task-local overrides.

Qualification retains one **P2 unresolved observation**: an initial native TLS
run refused readiness after a rejected password was restored. That assertion
did not retain the failure kind; it now includes that diagnostic. Four complete
native TLS/direct reruns, forty rejected/restored-password probe pairs, and the
standalone TLS smoke subsequently passed without weakening assertions or adding
retries. The observed impact is a failed readiness observation; its cause and
occurrence likelihood remain unestablished. The native disclosure assertion now
retains `readiness-refusal.json` on recurrence: the original kind/diagnostic,
one subsequent authenticated probe of the same generation, and its backend/broker
PIDs before teardown. This diagnostic probe does not retry or relax the failed
assertion. U6's authoritative native process proof passed ten rejected/restored
password pairs on one native TLS generation. The original observation remains
**P2 unresolved**; neither those passes nor storage-related failures establish its
cause or likelihood.

### Lifecycle qualification (U6)

MkChad's stop authority is the recorded backend and TLS broker, verified by
process birth, executable/source identity and broker control authority. It never
recursively signals a process tree or uses native PID-only stop. Broker-only
replacement must retain the backend identity; an unverifiable or incomplete stop
preserves authority. Once an incomplete bounded broker stop attempt has finished,
another explicit `stop` can resume that same generation; concurrent requests
observe `stopping` while one attempt is active. No automatic retry is scheduled.
The committed adoption decision survives retries: an uncommitted adopted backend
is left alive, while a fully running adopted backend retains its termination
obligation. TERM and escalation use the original immutable process evidence,
validated after each pidfd-open, so a closing backend listener cannot prevent
safe escalation or authorize a different incarnation. The terminal receipt is
written only after relay quiescence, required backend death and matching control
removal; a failed attempt does not release the receipt latch for a later attempt.
Status observes without service creation or authority mutation.

`mkchad-opencode-server stop` and `:OpenCodeStop` also handle a published schema-4
generation whose broker-control transport closes without a complete response or
times out. After the normal control attempt, stop verifies **both** surviving
recorded process identities before signaling either, then uses the existing
bounded pidfd TERM/KILL path for the backend and broker. It reconciles only the
matching dead control socket and terminal metadata under the lifecycle fence.
No separate trial recovery command is needed. Identity/helper failures preserve
unresolved state and return a blocked result. Malformed, mismatched or unsupported
protocol responses still refuse; startup/adoption cleanup and observational
status do not use this explicit-stop recovery. Stop never opens or clears the
session database.

The focused regression is `tests/opencode_broker_startup_spec.lua CONFIG stop-recovery`
under the isolated test environment above. It covers real broker response loss,
preflight refusal for either role, helper refusal, unsupported/malformed replies,
terminal cleanup, restart and a timed-out standalone `stop --json`.

Broker-only restart/adoption still requires its broker-control exchange. If it
refuses because that channel is unavailable, explicit `stop` followed by `start`
can recover the published generation by restarting both roles instead. The
broader startup fixture retains a separate dead-backend/provisional-adoption
control refusal; the focused stop checks do not claim that entire fixture passes.

Native terminal/background-job survival and interrupted-work replay are checked
with actual processes, not mocked stop acknowledgments. Graceful foreground
`serve` shutdown closed the ordinary PTY and
its native persistent-terminal daemon/terminal. Independently detached background
work, and shell work orphaned by backend SIGKILL, survived outside MkChad's
recorded-role authority. Account for that work explicitly; server stop is not a
recursive process-tree cleanup command.

`tests/opencode_v2_process_tree_spec.py --native /absolute/path/to/opencode`
bootstraps private HOME/XDG/cache/tmp roots and an explicit fresh database,
checks the candidate SHA-256, then drives `tests/opencode_v2_process_tree_spec.lua`.
It uses a deterministic local provider and blocking shell/PTY fixtures, checks
concurrent managers, selective role death, broker-only replacement, status and
restart replay counts, and retains evidence under
`/tmp/mkchad-v1/opencode-v2-port/u6/`. Fixture cleanup uses captured pidfds for
its own descendants, separately from production lifecycle authority.
`MKCHAD_PROCESS_TEST_ROOT` can select an explicitly authorized absolute task root;
all fixture runtime storage follows it. Serialized role births must match before
capturing or descending, and child capture retains verified parent/child birth
associations. Selective role-death injections use the lifecycle fence and existing
identity-checked pidfd helper; descendant cleanup uses only retained pidfds. The
proof fails with retained evidence if any intended native role or descendant lacks
a safe capture.

The initial lifecycle, startup-race and state-validation fixtures were updated
to the declared v2 password/version/info contract; partial-stop and identity
checks also passed. An uncovered schema-2 broker launch intent now returns the
bounded `launch_intent_blocked` refusal with broker accounting guidance, instead
of throwing while formatting a legacy-only `role` field. The intent remains
unchanged and supplies no signal authority. A failing-before-fix state-validation
regression covers this path.
The complete nominal native process proof subsequently passed:
two concurrent managers selected one generation, selective role death preserved
authority, broker-only replacement preserved the backend, status was observational,
and restart made no additional provider requests, shell executions or terminal
creations. All captured fixture processes were confirmed dead after exact cleanup.

Coordinator verification on the current U6 code passed all twelve affected
subsystem commands, focused capture/recovery checks, and the complete installed
native process proof. Every intended process was captured and every captured
process was dead after exact fixture cleanup; managed status was inactive.
Independent coordinator identity/pidfd accounting also resolved the early unpinned
fixture. These are isolated native results for the candidate identified above;
matching version strings do not establish that current source is the installed
artifact. Code review and scoped formatting/syntax checks also passed. U7's
separate container evidence is described below.

Earlier quota/storage failures included `EDQUOT`, SQLite disk-I/O failure and a
native PTY shared-library loading failure. One failed generation retained a
control-ready broker with persistent `stopping` receipts: a historical **P1
broker-stop wedge**. Deterministic red/green regressions and the authoritative
focused/subsystem/native proofs verify fixes for permanent refusal after an
incomplete stop and listener-close escalation failure. They cover failed
activation, concurrent stops, receipt ordering, both adopted-backend policies and
changed-process refusal. The historical SQLite/quota trigger cause and occurrence
likelihood on other generations are not newly established.

### Container qualification (U7)

An operator-run, coordinator-reviewed SingularityCE proof passed all 15 checks
and exact fixture cleanup using the phase-enabled candidate identified above.
Separate installed launcher invocations preserved one backend, authenticated TLS,
caller cwd, private XDG/DB paths and the `linux-x64-node24` writable package prefix.
Broker replacement retained the backend; managed stop removed service authority
while retaining the task container until verified exact instance cleanup.

The owning `msk_containers/docs/opencode-v2-qualification.md` records exact source,
runtime, image and package hashes, supported test commands and the qualification
scope. This proof covers the isolated CPU profile on Linux x64; final image pins,
GPU and ARM64 qualification remain later work. The P2 readiness observation above
remains unresolved.

### Standalone lifecycle command

After installing the Neovim container tools, use the active `neovim.sif` from
an ordinary shell to manage the shared detached service without opening MkChad:

```text
mkchad-opencode-server start [--json]
mkchad-opencode-server status [--json]
mkchad-opencode-server stop [--json]
mkchad-opencode-server restart-broker [--json]
mkchad-opencode-server clear [--json]
mkchad-opencode-server kill [--json]
```

The public host command is installed as `~/.local/bin/mkchad-opencode-server`
by `msk_containers/bin/install_nvim.sh`. It enters the active image through the
same profile-bound persistent SingularityCE/Apptainer contract as the MkChad
launcher, including configured container mounts, then delegates to the installed
`mkchad-opencode-server-image` companion. The instance retains image executables
and libraries after a short-lived manager or originating editor exits.
MkChad prefers that companion directly because it is already inside the image;
during a staggered upgrade it falls back to the public launcher's compatible
in-image route until the companion has been installed.
The commands require the installed MkChad lifecycle assets, the active
`${NVIM_CONTAINER_DIR:-$HOME/containers}/neovim.sif` (or the supported
`NVIM_CONT_LOCATION` override), and SingularityCE or Apptainer when run from the
host. They use minimal `nvim -u NONE` execution; they do not load `init.lua`,
plugins, an attached OpenCode TUI, or a MkChad UI. There is no host-native
OpenCode fallback.

MkChad uses the in-image companion asynchronously before it connects opencode.nvim.
It accepts only the current validated command result for its URL and TLS CA;
command failure leaves no plugin terminal-start fallback. `:OpenCodeStop` uses
the command and closes only that editor's local TUI after successful or inactive
stop. `:OpenCodeInfo` obtains its server status through the command while
reporting editor-local TUI and SSE presentation separately. When invoked from a
MkChad Neovim image, the wrapper recognizes the image/runtime marker and runs
that image's Neovim directly without nesting SingularityCE or Apptainer; its
MkChad XDG, npm, and `OPENCODE_CONFIG` environment remain in effect. Detached
`start` is refused inside an ordinary foreground container because its image
mount can disappear while the server is still running.

`start` reuses a fully validated generation or performs the bounded reviewed
recovery flow. `status` is observational: it reports `healthy`, `inactive`,
`unhealthy`, `stopping`, or `blocked` without starting, stopping, repairing, or
creating lifecycle state. Its additive inventory accounts for the MkChad,
container, OpenCode, plugin, controller, and prerequisite components across
declared, shipped, installed, cached, selected, loaded, persisted, and running
evidence. Missing optional components and unattested loaded plugins are explicit
states, not failures or claims that installed content is loaded. Human status
lists those facts by component before a separate compatibility section. `stop`
follows validated active state rather than the current
transport setting and is an idempotent success when no managed service is
active. Usage errors exit `2`; refused or failed lifecycle operations exit `1`;
completed operations, including observational unhealthy or blocked status, exit
`0`.

`restart-broker` replaces only an exactly verified schema-4 TLS broker while
preserving the existing OpenCode backend PID, port, and process identity. It
accepts either complete state or a control-ready/running pending generation,
including a broker whose frozen Java source was replaced by a trusted
deployment. Existing TLS streams disconnect during replacement, but direct
backend clients and backend work continue. The public port is retained when it
can be rebound and otherwise moves to a reported fallback, including when
pre-upgrade connections still reserve the old port. The command publishes a new
broker generation and returns success only after CA-pinned HTTPS health passes.
It refuses direct HTTP, malformed or future authority, and any unverifiable
backend without signaling that backend. Like detached `start`, it is refused
outside the managed persistent container instance.

Server `stop` leaves the idle runtime instance available for future MkChad and
lifecycle commands. It never maps a successful server stop to `instance stop`,
which could race another caller and kill a newly started generation or editor.
After stopping the server and accounting for all MkChad/container users, an
operator may list and stop the exact idle instance with the selected container
runtime. Image or bootstrap upgrades select a new instance profile rather than
silently reusing stale mounts.

`clear` is the explicit stale-authority reset for an operator who has already
accounted for any old processes. It removes this host lifecycle root's metadata,
control artifacts, logs, stale lock debris, and TLS material. It refuses when a
valid record proves a managed broker, proxy, or backend is live, but may remove
malformed or stale metadata because it never derives signal authority from it.
Unsupported future schemas and broker protocols remain protected authority and
must be handled by a compatible MkChad version.
It never deletes OpenCode sessions, authentication or credentials, XDG data, or
general XDG cache. `kill` first performs the strongest validated managed
shutdown available, including broker-owned schema-4 stop and direct TERM-to-KILL
escalation. It verifies every recorded role and schema-4 control authority is
absent before performing the same reset; a failed validation, shutdown, or live
recorded role preserves lifecycle authority for manual accounting. Both commands
are idempotent when inactive and serialize with lifecycle start and stop.

With `--json`, stdout contains exactly one versioned JSON result and newline.
Successful healthy results contain only `url`, `transport`, `generation`, the
live `server_version`, selected canonical `executable`, and the active `ca_cert` (or JSON `null` in direct mode);
they never contain credentials or config contents. Non-healthy observations may
include one bounded `diagnostic` object with a stable code and presentation
message. Status adds `inventory.schema = 1` without changing the top-level
schema or lifecycle exit behavior. The inventory preserves complete version
strings, evaluates owner-declared `ships`, `requires`, `supports`,
`tested-with`, and `loaded-from` relationships, and marks incomplete evidence
as partial rather than inferring compatibility. Its normalized `observations`
and `relationships` remain authoritative; additive `facts` and `compatibility`
indexes group their stable IDs for simpler consumers. Keep wrapper/runtime
diagnostics on stderr.
Without `--json`, `status` reports the shared `:OpenCodeInfo` fields available
outside the editor: command status, public URL, transport, generation, live
server version, active TLS CA, and any blocked or unhealthy lifecycle
diagnostic. Editor-local plugin SSE and attached-TUI state remain exclusive to
`:OpenCodeInfo`.
If the runtime, active image, or lifecycle asset is missing, correct that
installation issue before retrying; do not bypass the managed state with a
host-native server.

OpenCode starts lazily: ordinary MkChad startup and `:OpenCodeInfo` do not
create a server. The first OpenCode action starts one detached loopback-only
server and attaches a local TUI for the current Neovim directory. The default
is the hardened TLS profile. `<leader>ot` shows a new TUI on first use, then
hides or reveals the same running TUI without creating another session.
`:OpenCodeStart` always shows it. Changing the directory or managed server
generation replaces the local TUI; an exited TUI is recreated on next use.

The default connection is:

```text
clients -> HTTPS 127.0.0.1:<public port> -> Java TLS proxy -> HTTP OpenCode backend on an internal port
```

An explicit trusted-host opt-out (`"tls_proxy": false`) instead uses:

```text
clients -> HTTP 127.0.0.1:<public port> -> OpenCode backend
```

`:OpenCodeInfo` reports the persisted URL and fresh transport-appropriate
health without changing lifecycle state.

> **Multi-user host warning:** TLS authenticates the server to clients; it does
> not authenticate clients and possession of `ca.pem` does not control access.
> The protected `opencode-server.json` password or `OPENCODE_PASSWORD` (legacy
> `OPENCODE_SERVER_PASSWORD` fallback) is required for managed v2 launch. Both
> public TLS and discoverable internal loopback endpoints require it. Set a
> strong existing password before first use. If the pair is already running,
> set the password, run `:OpenCodeStop`, restart Neovim when the file changed,
> and start OpenCode again so both endpoints enforce it.

> **Direct HTTP warning:** Direct mode is only for a host where every relevant
> same-host user and process is trusted, or where the owner explicitly accepts
> their plaintext-loopback and replacement-listener capability. It has no CA
> server identity, proxy tuple proof, or stale-client protection after backend
> death. Basic Auth can reject unauthenticated requests but does not encrypt its
> header. An SSH tunnel does not restore host-local endpoint identity after it
> terminates.

State lives in `${XDG_STATE_HOME:-$HOME/.local/state}/mkchad/opencode/<host>/`:
`state.json`, `pending.json`, `launch.json`, `control.sock`, `server.log`,
`proxy.log`, a startup lock, and `tls/`. The directory and `tls/` are mode
`0700`; state, logs, TLS files, lock metadata, and broker-created control files
are current-user-only. The password value is passed to keytool with
`-storepass:file` and is never placed in argv, state, logs, or notifications.

New TLS generations use schema 4. They record the broker protocol, protected
control-socket path and device/inode, plus immutable runtime and launch
executable identity, exact argv, PID start time, boot identity, listener proof,
and certificate identity for the broker and backend. Direct HTTP remains schema
3. Schema 2 and schema 3 TLS records retain their existing exact ownership/stop
proof route. Reuse additionally requires well-formed authenticated info matching
the recorded backend PID and CLI version. Incompatible protocol responses refuse
reuse; explicitly stop the old generation before launching a different binary.
State paths and PIDs are evidence, not authority by themselves: MkChad also
requires current-user private path checks and exact process, boot, executable,
argv, listener, certificate, and control-socket evidence before it uses a
recorded generation.

Before each process spawn, MkChad records a generation-specific `launch.json`
intent. A TLS broker first publishes control-ready schema-4 `pending.json`, then
commits backend activation and finally complete state. The broker owns backend
creation and committed stop after the control request is accepted; Lua owns the
kernel fence and metadata publication/removal. Its private protocol accepts one
bounded request on the recorded socket and exposes `control-ready`, `activating`,
`running`, `unhealthy`, `activation-failed`, `stopping`, `stopped`, or `blocked`
status. The nonce correlates a response but is not authorization. The socket is
not a public lifecycle API and must remain inside the protected state root.

Concurrent starts serialize through the lifecycle fence and logical lock. A
losing caller waits only for a fully validated winning generation and never
activates another backend or sends a duplicate lifecycle signal. An unresolved
intent or pending record that cannot be proved remains blocking authority rather
than a candidate for replacement.

The proxy completes TLS first, opens one backend connection, sends only a fixed
unauthenticated `GET /api/info`, and proves the exact reverse established
tuple's socket inode belongs to the recorded backend PID before reading or
forwarding client HTTP bytes. It never reconnects a client stream. For schema-4
TLS, a live broker with a dead backend is unhealthy and may be cleaned only by a
committed broker stop; a dead broker with a live backend remains blocked for
ordinary start and status, but an explicit `restart-broker` may adopt it after
exact process and control accounting. Both dead roles may be reconciled only
after the recorded control inode is safely accounted for. Loss or explicit
restart of the public broker drops existing TLS streams. Status and reload remain
observational and never restart it.

MkChad reads optional server settings from
`${XDG_CONFIG_HOME:-$HOME/.config}/mkchad/opencode-server.json` when the
OpenCode plugin first loads. The file is ignored by Git because it may contain
a password, and MkChad refuses it unless it is a current-user-owned regular
file with mode `0600`. The supported keys are:

```json
{
  "port": 4096,
  "username": "opencode",
  "password": "a-strong-existing-password",
  "database": "opencode-stable.db",
  "tls_proxy": true
}
```

See `opencode-server.example.json` for a template. Non-empty
`OPENCODE_PORT`, `OPENCODE_DB` and password environment variables override the
corresponding file values. `OPENCODE_SERVER_USERNAME` and the file username may only be
`opencode`; incompatible usernames are refused even if overridden. `tls_proxy`
accepts only JSON `true` or `false`, defaults to `true` when absent, and has no
environment override. Settings are process-cached: restart Neovim after changing
the file. If a shared server is already running, use `:OpenCodeStop` before
starting it again so port, authentication, database, or transport changes take effect.
MkChad refuses an opposite requested/active transport rather than replacing it;
stop it, restart Neovim, and start again to make a transport transition.

`database` maps to OpenCode's `OPENCODE_DB` environment variable for both editor
and standalone managed startup. Use `"opencode-stable.db"` to retain the history
selected by the current stable-channel v2 release. Relative values resolve under
`${XDG_DATA_HOME:-$HOME/.local/share}/opencode`, not the project directory;
absolute paths are used as-is. Values are not shell-expanded: use an absolute
path rather than `~` or `$HOME`. The optional value must be a non-empty,
control-free string of at most 4096 bytes. Omission leaves OpenCode's native
channel-based default unchanged. This setting belongs in `opencode-server.json`,
beside `password`, not in native `opencode.jsonc` or `cli.json`.

Host launchers explicitly forward a non-empty `OPENCODE_DB` into the container,
including foreground status. No file is renamed, copied or migrated. A database
change applies only to a newly started backend; an already-running service is
not switched or replaced. Stop the existing service and restart clients before
activating a changed selection, and keep the authoritative database selected.

Without a configured port, the server prefers port `4096` and persists a high
fallback port when `4096` is occupied. A port set by the config file or
`OPENCODE_PORT` is used exactly. `:OpenCodeStart` refuses to launch when that
port is occupied and never selects a fallback. Use `:OpenCodeStop` (or
`:Opencode stop`) to stop the **shared** server, which affects other MkChad and
web clients.

TLS mode binds both ports to loopback. Direct mode binds its one public backend
port to loopback. Set the config-file password or the corresponding password
environment variables for required OpenCode Basic Auth. On a
multi-user TLS host, a strong password remains required because the internal
backend port is discoverable and directly reachable.
Credentials sent by managed clients travel only inside CA-pinned TLS on the
public endpoint; the internal HTTP endpoint receives no managed client bytes
until the proxy proves ownership of that same established connection. This
relay proof does not prevent a local user from connecting directly to the
internal port.

In TLS mode the stable host CA is:

`${XDG_STATE_HOME:-$HOME/.local/state}/mkchad/opencode/<host>/tls/ca.pem`

`opencode <directory> --server <url>` receives this path through `NODE_EXTRA_CA_CERTS`, and
opencode.nvim/curl receive it through protected stdin curl configuration.
Browsers are not configured automatically: import/trust this CA manually, then
open the exact HTTPS URL shown by `:OpenCodeInfo`. Keep the CA private to the
host account even though it is a certificate; its signing key remains in the
mode-0600 `ca.p12` store. The CA and public leaf remain stable across ordinary
backend recovery and rotate only when protected certificate material is absent
or invalid.
Direct mode neither creates nor validates TLS material; retained valid material
is inactive until TLS mode is selected again. Direct clients receive no CA
setting, and browser bookmarks change scheme between `https://` and `http://`.
After updating a mounted OpenCode runtime, inspect the version mismatch in
`:OpenCodeInfo`, run `:OpenCodeStop`, then use OpenCode again to launch the new
executable. Detached-child persistence depends on the SingularityCE/Apptainer
runtime. When a schema-4 TLS broker dies, existing clients disconnect;
`:OpenCodeInfo` and reload remain observational. Ordinary ensuring actions and
`:OpenCodeStop` refuse a dead-broker/live-backend generation and preserve its
authority. Explicit `restart-broker` may adopt the exact surviving backend after
process and control accounting. A live broker with a dead backend requires an
explicit `:OpenCodeStop` before starting a new generation. These lifecycle actions
never automatically replay interrupted provider or tool work. U17's paired
editor actions distinguish same-directory TUIs by explicit launch registration;
independently launched TUIs require an explicit target selection.

Persisted schema-1 HTTP state is treated as legacy. Diagnostics label it and
never probe its URL with credentials. Live schema-1 processes are never
signalable because their records lack the immutable identity required by the
current lifecycle. Stop a live legacy process through trusted OS process
accounting; once it is dead, the next lifecycle operation removes its stale
state and attempts a schema-4 TLS generation (or schema-3 direct generation),
subject to the protocol, ownership and authentication checks described above.

Schema-2 state created before immutable executable device/inode fields were
added is malformed and is never used to signal a process. Recovery is bounded:
the next operation may create a new pair on free ports, or fail on a conflict.
Use process information from a trusted administrator to terminate any old pair
manually; do not delete pending metadata until its old processes are accounted
for.

Before downgrading MkChad, run `:OpenCodeStop` while the current version can
still validate and remove its schema-4 broker generation. A committed broker
stop first closes public admission and registered relays, then stops its backend,
removes the matching control socket, returns its terminal receipt, and exits.
Lua removes matching metadata only after that receipt, broker termination, and
control-path absence. If the receipt is lost, state is deliberately preserved
until later fenced reconciliation proves the broker, backend, and recorded
control path are absent. Do not delete it to force a replacement.

Confirm that complete state, pending metadata, and `launch.json` are absent
before starting a reviewed pre-broker version. Older launchers must preserve
schema-4 complete, pending, and broker-launch bytes and must not signal their
recorded processes. On upgrade, current MkChad continues to validate restricted
schema-2/3 state through its legacy proof route; stop a healthy old TLS
generation before starting again to move to schema 4. Retained valid certificate
material survives this migration and ordinary recovery.

Direct controls use the **already paired TUI's selected Session**, including its
durable worktree when editor cwd or Project primary differs:

| Editor command | `:Opencode` action | Native U23 command |
| --- | --- | --- |
| `:OpenCodeInspect` | `inspect` | `session.inspect` |
| `:OpenCodeResync` | `resync` | `session.resync` |
| `:OpenCodeReloadContext` | `reload-context` | `session.reload-context` |
| `:OpenCodeChangeDirectory` | `change-directory` | `session.change-directory` |
| `:OpenCodeReload` | `reload` | `project.reload` |

Inspection reports authoritative placement/classification, separate user-prompt
and completed-assistant counts, activity, pending input/interaction categories
and available directories. Re-sync refreshes exact state without resubmission.
Context reload quiesces execution and installs a fresh instruction baseline.
Directory change opens the native directory dialog and sends the inspected
expected source; native policy validates same-project placement. Guarded reload
asks for confirmation of the selected exact Location and refuses active work or
pending interactions there. It preserves history, the local TUI and the shared
backend. Process-cached global configuration still requires explicit shared
stop/start.

All five are model-free actions: no prompt replacement, model-visible tool call
or provider request. The host requires the independent
`mkchad.session-controls.u22` consumer contract and the U23 TUI adapter. Missing or
stale inspection/target capability refuses before control dispatch; an absent
native command refuses at the TUI boundary. A version string is not capability
proof. Host feedback acknowledges **dispatch only**; native dialogs/toasts report
refusal, completion, local reconciliation failure or uncertainty. A lost result
is never automatically replayed. Use inspection/re-sync before an explicit new
attempt. Controls never start an inactive server, replace the composer/TUI, use
v1 disposal or fall back to global reload/restart.

`:OpenCodeInfo` and standalone `status` remain lifecycle diagnostics; `move`
changes terminal layout, not Session placement. Standalone
`start`/`stop`/`restart-broker`/`clear`/`kill` retain their separate lifecycle
contracts. See [U24 capability and evidence notes](docs/opencode-v2.md#u24-selected-session-controls).

# Credits

1) Lazyvim starter https://github.com/LazyVim/starter as nvchad's starter was inspired by Lazyvim's . It made a lot of things easier!

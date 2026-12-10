# OpenCode v2 editor/CE pilot and selected-session controls

The disposable Checkpoint A pilot passed on Linux x64/CPU with the exact local
components and installed evidence below. This is not publication or live adoption,
and the overall v2 port is still in progress. See the immutable
workspace [port plan](../../docs/plans/2026-10-11-001-feat-opencode-v2-port-plan.md).

## Managed editor behavior

`:OpenCodeStart`, `:Opencode start`/`toggle`, and the first editor action ensure
the existing managed backend through the installed lifecycle command. The
editor explicitly selects `server.protocol = "v2"`, the validated public URL,
fixed Basic username `opencode`, and the configured password. The CA callback
reads the current validated command result on every request. Password aliases,
selected-binary admission, backend identity, connection proof and TLS policy
retain the [shared-server contract](../README.md#opencode-shared-server).

For each new local terminal lifecycle, MkChad:

1. Requires the U15/U16 editor API and verifies the selected native binary.
2. Resolves the canonical native Location, then creates **one fresh empty
   Session** through authenticated `POST /api/session`. No prompt or provider
   request is submitted. It never chooses an existing Session from a listing.
3. Launches that same executable with `<directory> --server <managed URL>
   --editor-launch <fresh opaque ID> --session <created Session ID>`. U14's CLI
   requires an existing Session when `--editor-launch` is present.
4. Waits up to five seconds for authenticated U14 `editor.resolve` on that launch
   ID before enabling editor actions. Session bootstrap has its own five-second
   bound; binary verification retains its existing five-second bound. Only
   observational resolution is polled. Stale/refused or transport failures fail
   clearly; no mutation is automatically replayed.

A bootstrap response lost after native creation may leave an empty Session.
The error reports uncertainty; inspect the candidate before explicitly retrying.
There is no automatic Session deletion or prompt replay. A registration timeout
leaves the local terminal available; a later explicit action can resolve the
same launch without creating another Session or terminal.

`server.editor(server)` returns only the owned, ready launch selector at the
matching URL. Preparation resolves that same launch again after native selection
or movement, and the selector aligns the editor Server with its canonical
Location using the existing target API, without changing Neovim cwd. U16 resolves
and captures the complete client/tab/generation/Session target **for each interaction**, including before
opening editor UI. It retains U14's stale-target, TTL and receipt semantics;
completion/command acknowledgment is not provider completion. Changing the
native selection can yield a fresh target for a new interaction, never retarget
an already captured one.

Terminal exit or local replacement invalidates that pairing and its matching
editor subscription. Relaunch gets a fresh correlation and Session while
reusing the shared backend. Closing a local terminal does not stop the backend.
`:OpenCodeStop` remains the explicit shared-server stop operation. A
broker-control transport failure on published state now falls back to bounded
exact-process pidfd recovery within the same stop call. Both surviving role
identities must validate before any fallback signal; mismatches preserve state.
The standalone `mkchad-opencode-server stop` uses this same lifecycle operation.
An external TUI is never selected merely because it shares a directory or is the only one.
Without an owned pair, U16 reports `target-required`; an independently configured
external integration must explicitly supply `server.editor = { launchID = ... }`,
`{ targetID = ... }`, or a complete Target. Its own `ensure` must prepare that
explicit endpoint/target rather than invoke MkChad's automatic local launcher.

## Component admission and compatibility

Managed lifecycle operations have no hard-coded release, MkChad-family, upstream
version, minimum revision or source-identity admission policy. Well-formed stock
`2.4.5`, fork `2.4.5-mkchad.1`, older same-protocol and development labels are
accepted without release-policy warnings. The authenticated server must exactly
match its recorded CLI version, and the selected TUI must match that server.
This generation-consistency check neither qualifies a build nor attests source
provenance or editor/CE compatibility. The authenticated `/api/info` response
must still have the recorded PID and valid paths/URLs; capabilities, including
`persistentPty`, are informational for lifecycle readiness. Missing actual API
operations fail at the affected operation, not based on the release label.
The editor requires callable
U15/U16 target/action/form/recovery APIs before creating a Session or terminal;
an old plugin fails with an actionable `U15/U16` candidate-selection diagnostic.
The authenticated U14 resolve supplies the actual target evidence before an
action. Native CE `setup()` separately checks its required host methods and
capabilities and refuses unsupported combinations with `CE_V2_UNSUPPORTED_HOST`
or the affected operation's explicit refusal. Neither a CE package version nor
an inventory `tested-with` declaration replaces these gates. See CE's owning
[v2 contract](../../compound-engineering/docs/integrations/opencode-v2.md).

Historical revision-admission regressions exercised `.1` without a warning and
`.3` with a warning through real isolated standalone starts (human and JSON), authenticated
info, generation reuse and explicit stop under the former policy. Those receipts
do not describe current release admission. Pure readiness and editor tests rejected
different admitted CLI/server revisions, malformed versions and other upstream
versions; the capability gate has since been removed, while PID checks remain.
Eight focused Lua commands passed, including direct and TLS lifecycle, pairing, command adapter,
contracts and executable identity. These deterministic fixture results do not
qualify an installed image or change a live service. An initial TLS fixture hit
the Unix-socket path limit; its shorter-root rerun passed. Command receipts are
under `/tmp/mkchad-v1/opencode-v2-port/release-admission/runs/`, with the passing
TLS receipt at `/tmp/mkchad-v1/admission/runs/tls/`.

Current regressions accept stock, fork, older same-protocol and development
labels, including when `persistentPty` is absent or false. Wrong PID, mismatched
CLI/server versions, malformed info, missing authentication and unavailable
endpoints still fail; controls retain their operation-specific API checks.

The historical candidate selections below retain their original evidence
identities. The source branch now pins the ported editor
`52d848181a8b1fd9f57500666651b26184250dfc`, which is published on its
`mkchad-v1-2` prerequisite branch. Historical pin
`37033dc157ac4c05c1e1525fe2fc9e87ae83e2ac` lacks the v2 editor API and is
intentionally refused. Updating npm alone does not update the editor selection.
The editor inventory's historical `1.17.4` tested baseline is also not a v2
candidate admission claim.

| Component/selection | Local identity | Evidence and disposition |
| --- | --- | --- |
| MkChad source | `/data1/matthew/Projects/mkchad/mkchad`, `mkchad-v1-2`, U17 changes on `f4a1b78db5515cc55efd6a3006619e91201423b5` | Focused pairing/config/command specs and installed Checkpoint A `a1`; this guide's commit contains the qualified U17 source |
| Local editor candidate | `/data1/matthew/Projects/mkchad/opencode.nvim`, `52d848181a8b1fd9f57500666651b26184250dfc` (includes U16 `2765e02`) | Actual U16 Lua protocol/capture implementation used in U17 focused tests; prior U16 installed evidence is separate |
| Native U14 source | `/data1/matthew/Projects/mkchad/opencode`, `5c5cbaf8e26e5ad8a2e53f71d386d13c04004575`, `2.0.26-mkchad.0` | Authoritative bridge source; reused measured artifact, no U17 native rebuild |
| Installed U14 binary | `/data1/matthew/mkchad-v1-v2/u14/install01/node_modules/opencode-ai/bin/opencode` | SHA-256 `d25c937b744a3fe2a8d7696782ce800b7d9eeea5d789fdb95364583b0d4ddde9`; actual managed backend and TUI in `a1` |
| Local native CE candidate | `/data1/matthew/Projects/mkchad/compound-engineering`, `eb1725c769469e031ed140c054da3b1236dd530c` | Actual `setup()`, prepare/dispatch and verified serving receipt on the editor's managed TLS backend in `a1` |
| Historical old editor pin / mixed v1 server | `37033dc...` / native `1.x` | Unsupported; explicit component or pinned-v2 refusal before editor action |

## Minimal isolated native-v2 configuration

Establish a fresh `HOME`, **all** XDG roots, temporary/cache/service roots,
`OPENCODE_DB`, and a synthetic strong `OPENCODE_PASSWORD` before starting any
executable client. Use task-local roots beneath
`/tmp/mkchad-v1/opencode-v2-port/u17`. Never use the live MkChad paths or copy
private credentials/session data. Use the coordinator's deterministic provider
fixture and offline environment from U13/U16.

The minimal native package-selection shape in the isolated
`$OPENCODE_CONFIG_DIR/opencode.json` is:

```json
{
  "plugins": ["/data1/matthew/Projects/mkchad/compound-engineering"],
  "update": "disable",
  "share": "disabled",
  "snapshots": false
}
```

Merge the existing deterministic provider/model definitions into this fixture.
The native v2 key is `plugins`, and the local CE package exports `setup()`.
The production `opencode.jsonc`, singular v1 `plugin` key, converted v1 hooks and
private host configuration are not pilot inputs. In the isolated MkChad server
settings use `tls_proxy: true` (the default), fixed username `opencode`, and the
synthetic password through the existing protected-file/environment contract.

Install the reviewed lifecycle assets and real
`$HOME/.local/bin/mkchad-opencode-server-image` command in that fixture using the
coordinator's existing preparation. Select the U14 binary on fixture `PATH`.
To load the real **managed local launcher**, without Lazy downloading the old
public editor pin, start an interactive fixture Neovim as follows:

```sh
nvim -u NONE \
  --cmd 'set rtp^=/data1/matthew/Projects/mkchad/mkchad' \
  --cmd 'set rtp+=/data1/matthew/Projects/mkchad/opencode.nvim' \
  --cmd 'set rtp+=/tmp/mkchad-v1/opencode-v2-port/u15/fixtures/snacks.nvim' \
  -c 'lua require("snacks").setup({terminal={enabled=true}}); require("configs.opencode")' \
  -c OpenCodeStart
```

Run this only inside the prepared isolated environment, from the fixture project
directory. Do not set `mkchad_opencode_test_api`, replace the lifecycle command
with JSON, manually pass `--editor-launch`, or supply an editor selector for this
acceptance flow. Those would bypass the launcher being qualified.

From a fixture file buffer, `:lua require("opencode").prompt("U17 context @this ")`
exercises the real editor path; its trailing space means append without submit.
For the remaining U16 event/reply smoke, retain the existing driver's event
plugin loading and observations rather than assuming `-u NONE` loads them.

### Installed Checkpoint A flow

- Use the same real managed TLS backend for this launcher, the U16 editor flow,
  and the existing deterministic CE prepare/dispatch/serving-receipt fixture.
  Preserve the prior U16 fixture's task-local `patch` 2.8 on `PATH` if exercising
  edit preview (`/tmp/mkchad-v1/opencode-v2-port/u16/dependencies/bin/patch`).
- Observe automatically generated native `--editor-launch` **and** `--session`,
  resolution of that owned registration, and context append to the real TUI's
  editable draft without provider work. Explicit submission may then drive the
  existing CE fixture. Use U16 target/receipt observations, not a fabricated UI.
- Close that local TUI, verify the backend identity persists, then start again;
  verify a fresh launch/registration and refusal of a retained old target. No
  exhaustive native failure matrix or new native conformance checks are required.
- In a separate isolated editor, select the old public plugin or a mixed v1
  native binary and verify meaningful refusal before action. Use the existing CE
  unsupported-host fixture for CE admission; do not infer CE compatibility from
  the version string or add a second CE capability registry here.

U17 focused checks: `tests/opencode_v2_pairing_spec.lua` (config and local editor
root arguments), `tests/opencode_command_adapter_spec.lua` (same arguments), and
`tests/opencode_server_config_spec.lua` (config and isolated settings path).
They use deterministic transport/terminal seams with the real U16 Lua adapter;
they are not installed acceptance. The U17 task-local supervisor is
`/tmp/mkchad-v1/opencode-v2-port/u17/run.py`, invoked with
`LABEL ABS_CWD SECONDS ARGV...`; it creates fresh roots before executing Neovim.

### Recorded qualification

The coordinator's `runs/a1` used the production in-image lifecycle companion,
copied lifecycle assets, real Snacks terminal and Neovim, and the measured native
binary above. The process was already inside a managed persistent MkChad image;
the supervisor preserved only its actual container identity markers while creating
fresh HOME/XDG/service/database/cache roots. No live MkChad state was used.

The first installed attempt passed:

- Automatic managed launch created an empty native Session and resolved its actual
  TUI registration; no hand-supplied launch selector or test API bypass was used.
- A public editor context append reached the editable native draft with no provider
  request. The subsequent explicit editor submission exercised native CE preparation
  and dispatch on that same verified TLS backend.
- CE returned `U17 CE worker output`; its native receipt reported requested
  `fixture/worker` / `high`, actual provider `fixture`, model `worker`, variant
  `high`, and `identity_status: verified`. This proves the native deterministic
  serving contract, not any paid or physical provider. Five synthetic requests
  covered the title, three primary turns and the one child turn; no provider errors
  were recorded.
- Closing the owned local TUI invalidated its pair while the backend PID stayed
  unchanged. Relaunch obtained fresh client, registration and Session identities;
  the retained old target was refused as stale.
- A separate Neovim used an actual checkout of public editor pin `37033dc...` and
  received the `U15/U16` refusal before new Session or terminal creation.
- The real lifecycle stop returned `inactive`, exit 0. The supervisor recorded no
  timeout and no remaining child handles. The pre-existing persistent container
  instance was not stopped.

Private drivers, observations, proof and command receipts remain beneath
`/tmp/mkchad-v1/opencode-v2-port/u17/`; `runs/a1/t/p/proof.json` summarizes the
installed result. Authoritative pairing, adapter, config and contract checks also
passed. The first authoritative pairing run emitted a default Neovim autocmd error
because the new fixture omitted synthetic `TermClose` data; supplying its normal
`status` field fixed the fixture, and `pairing-authoritative02` passed cleanly.
No production change or installed rerun was needed for that fixture-only repair.

Scoped StyLua passes for the pairing and command-adapter specs, and
`git diff --check` passes. A broader touched-file format check reports pre-existing
formatting in the lifecycle and server-config spec; checking both files at the
unchanged parent revision reproduces it. Those unrelated formatting changes were
preserved rather than mixed into U17. Reuse, code-quality and efficiency reviews
found no worthwhile behavior-preserving simplifications.

U14–U16 transport/action/reply and U13 CE host-refusal evidence are reused where
unchanged. This smoke does not repeat their fault matrices, native permission/form
conformance, or lifecycle selective-death qualification. No additional native
security hardening or conformance suite is part of this boundary.

## Pilot boundary

Checkpoint A's historical evidence covers the disposable lifecycle/TLS, native
CE, and exact-target editor/TUI development pilot through U17 on Linux x64/CPU.
The U24 evidence below adds direct controls on the newer U22 installed candidate;
the U14 binary above is not controls evidence. Final source configuration/public
pins, database tooling/migration, final release/image/architecture qualification,
deployment and adoption/rollback remain later work. U18's compaction source port
has separate owning evidence; effective production configuration remains U31.

## U24 selected-session controls

The [command table](../README.md#opencode-shared-server) exposes all five U23
actions through the already-owned terminal. `lua/mkchad/opencode/controls.lua`
uses the current opencode.nvim transport and U14 exact-target command receipt;
it does not duplicate the adapter's dialogs, mutation/blocker policy or U22
Client reconciliation. No new Protocol/Server API or native validator was added.

Controls and ordinary editor preparation share bounded observational resolution:
first resolve the owned launch in the known Location. A healthy successor there
does not depend on the former Session surviving. If the launch left that Location,
inspect the former exact Session for durable placement and same-Project directory
hints, deduplicate those Locations, and require a unique, freshly rechecked owned
launch. A control then inspects the fresh selected Session before dispatch. The
prior ID and directory hints supply no selection authority; native registration
does. A pairing timeout can be recovered by a later explicit observational control
while the same terminal remains alive. Missing/old inspection shape and stale
placement refuse before a control is dispatched. The native bridge rechecks the entire target
and reachable command before dispatch. U23 separately checks callable generated
control methods and native `captureSession()`; absent/old hosts cannot invoke a
fallback mutation. UI replacement or terminal closure fences pending work.

`controls.capability = "mkchad.session-controls.u22"` in
`lua/mkchad/opencode/controls.lua` names
that **required consumer contract**. It is not an advertised `/api/info` flag,
an installed-provenance attestation or a new authorization principal. Info reports
the requirement independently of numeric version, not as a verified installed
capability. The controls module owns these operation IDs; the protocol module
owns `/api/info` and Basic authentication semantics. No `contracts.lua` owner
declaration or replacement server-release policy exists. A server version label
does not prove control/target capability: actual responses are checked per action.
Inventory reads a full declared editor commit from the loaded Lazy specification
when available. Headless or incomplete selections retain an unavailable declared
identity; the fixed `mkchad:declared` slot is `not_applicable`. Neither is fabricated
from a deleted declaration or treated as a required server release.
The source branch still selects the ported editor above as an ordinary Lazy pin; final
container/deployment and inventory qualification remains a separate boundary.

The host returns dispatch acknowledgment, never asynchronous control completion.
U23's selected native UI presents inspection/counts, confirmation/directory input,
refusal, precommit/reset failure, completion/no-op, confirmed completion plus
local repair failure, and uncertain response loss. The host never retries a
mutation/command; U14 may only observe the original receipt. There is no new
prompt, provider request, terminal replacement, shared restart, global reload
or v1 `/instance/dispose` path. An inactive/unpaired invocation is actionable
`target-required`, with no implicit launch. Terminal closure invalidates the
paired editor subscription even after a control changed its Location.

### S5 fork dispositions and consumer evidence

These are component-scoped port dispositions, not the final U32 admission matrix.

| Preserved customization | Disposition and evidence |
| --- | --- |
| Session/exact-Location admission and aggregate inspection | **Ported** in native U19/U20/U35; owning [native v2 guide](../../opencode/docs/mkchad/v2-port.md) records deterministic Core/Server tests, races, counts and separate pending categories. U24 uses the generated inspection shape and exact selected target. |
| Atomic eligible directory placement/registration/context reset | **Ported** in native U20; U22 shared repair follows durable placement; U23 adapter sends inspected `expectedSource`. U23's installed smoke proves same-ID/history movement and exact post-move reload. U24 focused tests prove its command mapping and durable placement independent of editor cwd. |
| Quiescent selected-session context reload | **Ported** in U21; U22/U23 own reconciliation and truthful typed outcomes. U24 installed TLS smoke executes the real context command with zero provider calls and unchanged history. |
| Guarded selected-Location reload | **Ported** in U35/U22/U23; U24 removes host v1 disposal and delegates `project.reload`. Installed U24 confirms the selected recognized worktree differs from editor cwd and Project primary, reload completes, and backend identity/TLS/history/draft survive. |
| Exact Client/App/TUI re-sync and history/draft/viewport preservation | **Ported** in U14–U17/U22; U22 owning guide records Client/OpenTUI/browser evidence. U23 installed proof and U24 TLS smoke exercise the consumer; U24 neither rebuilds Client caches nor replaces the TUI. |
| CE child cards, role labels and running/completed navigation | **Ported** in U11/U22; reuse their unchanged source/native/browser evidence. U24 changes no CE API, routing, receipt or card implementation; the U17 deterministic CE serving receipt above remains scoped to its measured artifact. |

Native U22 source is `795e88fba7b7bb51755873af52672a8281ceeca8`; U23 adapter source
is `43eff7221419a8d3549f664263a9e28a922b19c2`. The installed U22 executable is
`/tmp/mkchad-v1/opencode-v2-port/u3/u23-installed-coordinator-final/managed-install/node_modules/opencode-ai/bin/opencode`,
SHA-256 `8de703a666559976cff321b725482778d02f2f5cf1d8256a096fa35b4a362c5b`.
The actual U23 `dist/tui.js` SHA-256 is
`43fb4a0965f7d7d9c2c16ff33171f26f0951ea3b7292511e1ebfcaecc5ed2414`.
U24 uses the current local editor from the U17 table; the full compatible pin
matrix, release/config conversion and architecture admission belong to U32 and
their declared owners, not this local evidence.

### Runnable installed TLS recipe

Task-local `installed-smoke.py` and `installed-client.lua` under
`/tmp/mkchad-v1/opencode-v2-port/u24` are the small representative driver. Run with
a **new unique label** through its supplied supervisor:

```sh
python3 -B /tmp/mkchad-v1/opencode-v2-port/u24/run.py u24-accept-new \
  /tmp/mkchad-v1/opencode-v2-port/u24 300 \
  /usr/bin/env U24_MOVEMENT_CONTINUATION=1 \
  /usr/bin/python3 -B /tmp/mkchad-v1/opencode-v2-port/u24/installed-smoke.py
```

Prerequisites are that exact installed binary and actual adapter artifact, current
local opencode.nvim, the existing U15 Snacks fixture, `/usr/sbin/nvim`, Python 3,
curl, Git, OpenSSL/keytool and the existing Java 21. The prior U23 synthetic Git
fixture supplies only committed history to a task-local clone; no new staging or
commits occur. No second OpenCode source/dependency tree or binary copy/install
is created. The native v2 TUI plugin is selected in isolated `cli.json`'s
`plugins` array; `tui.json` is not used.

The copied MkChad standalone command and lifecycle/TLS broker own backend startup
and stop. The host adapter uses its standalone-command fallback, with a small
task-private shell entrypoint; the fixture does not pretend to be an in-image
container deployment. Actual editor pairing/selection, draft append, host inspect,
re-sync, context reload, and guarded reload run in the real Snacks terminal. An
independent authenticated HTTPS observer checks exact Session, worktree
classification/counts, retained imported transcript, unrelated Session and stable
backend/generation/CA. A local sentinel counts unexpected provider requests.

Authoritative installed run `h24done` passed against the final candidate with
zero provider requests, successful managed stop, no timeout and no remaining
child handles. Its `runs/h24done/t/smoke/proof.json` and terminal observations
retain the evidence. Neovim stayed in the primary checkout while the selected
Session occupied a worktree. After the controls completed, the independent TLS
client performed one eligible native directory mutation; ordinary editor append,
fresh capture and re-sync then followed the same Session to its new worktree.
The terminal/client, backend/generation/CA, existing draft, imported transcript
and unrelated Session survived. U23's installed proof separately covers its
directory-input dialog and typed movement outcomes. This representative flow
does not repeat every focused counterfactual.

Nine review lenses and an independent validator identified and repaired moved
editor pairing, deletion of a formerly selected Session, cross-worktree selection
and an outdated help expectation. Regression tests observed the failures before
the fixes. Cross-model corroboration was unavailable; local adversarial review
covered that lens. Reuse simplification consolidated the command aliases.

Authoritative focused contracts/controls/reload/command-adapter/pairing/readiness,
eight editor/inventory/state/broker consumers, direct and TLS lifecycle,
broker-startup, subprocess/disclosure, pidfd/process-capture and Java compilation
plus all three broker classes passed. The help-only assertion and baseline-aware
StyLua check passed. The aggregate subsystem attempt recorded a missing fixture
argument for server-config; its corrected standalone rerun `hcfg24` passed.
Earlier failures remain recorded in task handbacks and receipts: stale editor
mocks, missing synthetic inputs, Unix socket paths exceeding the platform limit,
and installed-fixture setup/observation mistakes were repaired without changing
native policy. Two early failed-fixture services were stopped through their
recorded lifecycle owners. Unchanged formatting debt is compared to the prior
revision rather than reformatted into this unit. No final release, image,
database, source-configuration or live-adoption qualification is implied.

## Source branches and deployment selection

The configuration changes are on MkChad `mkchad-v1-2` and host configuration
`mkchad-v1-2`. They prepare the existing managed workflow for an operator
trial; they do not change the live checkout, lazy lock, npm prefix or processes.
The historical U22/U23 evidence above retains its original source identities;
current release/config qualification is recorded in the parent's
[deployment selection](../../docs/deployment/opencode-v2-qualification.md).

| Selection | Required source/value |
| --- | --- |
| Managed binary | Released `2.5.1-mkchad.2` in the selected image's writable prefix |
| Editor adapter | `opencode.nvim` commit `52d848181a8b1fd9f57500666651b26184250dfc` |
| CE server plugin | `ecb9aad26917ea62af17c3f4eac81996a214e417` in the host's `opencode.jsonc` |
| Direct selected-session TUI adapter | Built runtime from `46c06644eae3fdb43f410923bf6ad61208809691`, installed `dist` path in the host's `cli.json` |
| Codex usage | npm `opencode-codex-usage@2.2.2`, native server/TUI wrapper directories in the selected prefix |

Schumann's configuration documents the x64/Node24 auxiliary paths and exact npm
install command. Its global file owns the 500K ceiling, model variants, depth2,
ordered permissions and CE policy. MkChad's additional `opencode.jsonc` retains
automatic compaction with 20K buffer/8K keep and does not override that ceiling.
The old `opencode-codex-usage@latest` server hook is removed from this additional
layer; the host config selects the published package's native-v2 entries instead.
Preserve the authoritative managed database selection during package updates.
On migrated Schumann, retain explicit `opencode-stable.db`; `.2`'s native
`latest`-channel default is `opencode.db`, not a request to switch history.
Preserve the protected password and TLS settings, and check for an unintended
`OPENCODE_DB` override before activation.

After selecting these source branches in the operator's actual checkouts:

1. Stop the old shared generation through its existing lifecycle owner before
   replacing the selected package/configuration. Closing a TUI is not a stop.
2. Retain the original v1 database/sidecars/configuration/credential set. Migration
   changes the copy used by v2; rollback uses the retained v1 original.
3. Install the released binary and usage package inside the intended `nvim_shell`
   writable prefix, then update only the `opencode.nvim` Lazy selection. A retained
   old lazy lock or installed editor is not upgraded by an npm install. This source
   change does not rewrite `lazy-lock.json`.
4. Start through `mkchad-opencode-server start` or `:OpenCodeStart`. The managed
   owner starts foreground `serve`; the editor attaches with explicit `--server`,
   exact initial Session and owned launch ID. Do not use native `service start`,
   `pair` or a bare `opencode` command as substitutes for this managed launch test.
5. Check `:OpenCodeInfo`, TUI toggle, editor text/context delivery, CE availability,
   inspection/re-sync, context/directory/reload controls and `/codex-usage`. Confirm
   the same managed backend/CA persists across editor/TUI reuse. Finish with an
   explicit managed stop and restart; the v1 attach/health routes must not appear.

The component collector continues to report original component-owner metadata.
For example, the editor package's historical `1.17.4` tested baseline is not
rewritten into v2 evidence by selecting a new pin. Older embedded image metadata,
unknown cache identities or an incomplete architecture/runtime test can therefore
still produce unknown/outside-tested-matrix diagnostics. They must remain honest
until final component-owner/image/deployment qualification; these source branches
do not relabel them as verified or complete U30-U34.

### Source preparation verification

Focused contracts, inventory/model collection, controls, reload, command adapter,
pairing, readiness, deployment interlock, direct lifecycle and TLS lifecycle
fixtures passed. StyLua checks passed for the changed Lua files. The collector
fixture's original system-Git trust assumption failed on this harness even at the
unchanged baseline; it now uses a task-owned Git copy with an explicitly trusted
fixture root. Production executable admission is unchanged. The first interlock
invocation omitted its synthetic password; the configured rerun passed.

The separate released-binary configuration check observed both source layers and
the actual native CE/model-policy/usage registrations, plus usage and selected-
session inspection commands in a real TUI. It used synthetic authentication and
model metadata with no provider prompts. The lifecycle tests above use their
existing deterministic fixtures; final installed container/TLS/editor adoption
remains the operator trial described here.

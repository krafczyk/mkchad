# OpenCode v2 editor/CE pilot (U17)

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

1. Requires the U15/U16 editor API and verifies the selected pinned native binary.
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
matching URL and canonical directory. U16 resolves and captures the complete
client/tab/generation/Session target **for each interaction**, including before
opening editor UI. It retains U14's stale-target, TTL and receipt semantics;
completion/command acknowledgment is not provider completion. Changing the
native selection can yield a fresh target for a new interaction, never retarget
an already captured one.

Terminal exit or local replacement invalidates that pairing and its matching
editor subscription. Relaunch gets a fresh correlation and Session while
reusing the shared backend. Closing a local terminal does not stop the backend.
`:OpenCodeStop` remains the explicit shared-server stop operation. An external
TUI is never selected merely because it shares a directory or is the only one.
Without an owned pair, U16 reports `target-required`; an independently configured
external integration must explicitly supply `server.editor = { launchID = ... }`,
`{ targetID = ... }`, or a complete Target. Its own `ensure` must prepare that
explicit endpoint/target rather than invoke MkChad's automatic local launcher.

## Component admission and compatibility

Version equality is necessary for managed binary admission, but does not attest
build provenance or editor/CE compatibility. The editor requires callable
U15/U16 target/action/form/recovery APIs before creating a Session or terminal;
an old plugin fails with an actionable `U15/U16` candidate-selection diagnostic.
The authenticated U14 resolve supplies the actual target evidence before an
action. Native CE `setup()` separately checks its required host methods and
capabilities and refuses unsupported combinations with `CE_V2_UNSUPPORTED_HOST`
or the affected operation's explicit refusal. Neither a CE package version nor
an inventory `tested-with` declaration replaces these gates. See CE's owning
[v2 contract](../../compound-engineering/docs/integrations/opencode-v2.md).

The local candidate selections below are evidence identities, **not public
plugin pins**. The ordinary Lazy recipe still pins
`37033dc157ac4c05c1e1525fe2fc9e87ae83e2ac`; that preserved public selection lacks
the v2 editor API and is intentionally refused by this source integration.
Publication and reviewed public pin changes belong to later integration.
The editor inventory's historical `1.17.4` tested baseline is also not a v2
candidate admission claim.

| Component/selection | Local identity | Evidence and disposition |
| --- | --- | --- |
| MkChad source | `/data1/matthew/Projects/mkchad/mkchad`, `mkchad-v1-2`, U17 changes on `f4a1b78db5515cc55efd6a3006619e91201423b5` | Focused pairing/config/command specs and installed Checkpoint A `a1`; this guide's commit contains the qualified U17 source |
| Local editor candidate | `/data1/matthew/Projects/mkchad/opencode.nvim`, `52d848181a8b1fd9f57500666651b26184250dfc` (includes U16 `2765e02`) | Actual U16 Lua protocol/capture implementation used in U17 focused tests; prior U16 installed evidence is separate |
| Native U14 source | `/data1/matthew/Projects/mkchad/opencode`, `5c5cbaf8e26e5ad8a2e53f71d386d13c04004575`, `2.0.26-mkchad.0` | Authoritative bridge source; reused measured artifact, no U17 native rebuild |
| Installed U14 binary | `/data1/matthew/mkchad-v1-v2/u14/install01/node_modules/opencode-ai/bin/opencode` | SHA-256 `d25c937b744a3fe2a8d7696782ce800b7d9eeea5d789fdb95364583b0d4ddde9`; actual managed backend and TUI in `a1` |
| Local native CE candidate | `/data1/matthew/Projects/mkchad/compound-engineering`, `eb1725c769469e031ed140c054da3b1236dd530c` | Actual `setup()`, prepare/dispatch and verified serving receipt on the editor's managed TLS backend in `a1` |
| Old public editor pin / mixed v1 server | Preserved recipe above / native `1.x` | Unsupported; explicit component or pinned-v2 refusal before editor action |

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

Checkpoint A covers the disposable lifecycle/TLS, native CE, and exact-target
editor/TUI development pilot through U17, qualified above on Linux x64/CPU.
Unfinished S5-S7 functionality is excluded: direct scoped controls/reload,
compaction ceiling, final source configuration and public pins, database tooling
and migration, final release/image/architecture qualification, deployment and
adoption/rollback. Existing v1 control commands are not v2 pilot parity evidence.

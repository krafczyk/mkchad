#!/usr/bin/env python3
"""Prove credential privacy with private per-mode roots and synthetic passwords.

The default backend is deterministic. --native takes an absolute already-installed
candidate path, retains synthetic evidence and performs no download/discovery.
--plugin selects the qualified local editor checkout for lifecycle pairing fixtures.
Failures retain task-local artifacts; managed stop runs even after test failure.
"""
import os
import argparse
import base64
import hashlib
import fcntl
from pathlib import Path
import pty
import select
import secrets
import shutil
import struct
import subprocess
import tempfile
import termios
import time


ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "lua" / "configs" / "opencode.lua"
SPEC = ROOT / "tests" / "opencode_auth_disclosure_spec.lua"
BASE = Path(os.environ.get("MKCHAD_DISCLOSURE_TEST_ROOT", "/tmp/mkchad-v1/opencode-v2-port/u5/disclosure"))


def repository_snapshot(path: Path) -> bytes:
    status = subprocess.run(["git", "status", "--porcelain=v1", "-z"], cwd=path, check=True, capture_output=True).stdout
    diff = subprocess.run(["git", "diff", "--binary"], cwd=path, check=True, capture_output=True).stdout
    untracked = subprocess.run(
        ["git", "ls-files", "--others", "--exclude-standard", "-z"],
        cwd=path,
        check=True,
        capture_output=True,
    ).stdout.split(b"\0")
    contents = []
    for encoded in sorted(item for item in untracked if item):
        file_path = path / os.fsdecode(encoded)
        if file_path.is_file():
            contents.append(encoded + b"\0" + file_path.read_bytes())
    return status + b"\0" + diff + b"\0" + b"\0".join(contents)


def native_client(executable: str, url: str, ca: str, directory: str) -> None:
    """Render one explicit native PTY with private inherited auth, then stop its owned handle.

    Inputs are the selected executable, proven URL/CA (empty CA for direct HTTP)
    and isolated directory. Raises on timeout, early exit or credential disclosure.
    Writes only checked synthetic terminal evidence beneath that directory.
    """
    env = os.environ.copy()  # The parent Lua proof supplies its already isolated environment.
    if ca:
        env["NODE_EXTRA_CA_CERTS"] = ca
    else:
        env.pop("NODE_EXTRA_CA_CERTS", None)
    secret = env["OPENCODE_PASSWORD"].encode()
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))
    child = None
    output = b""
    try:
        child = subprocess.Popen([executable, directory, "--server", url], env=env, cwd=directory,
                                 stdin=slave, stdout=slave, stderr=slave, start_new_session=True)
        os.close(slave)
        slave = None
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline and child.poll() is None:
            if select.select([master], [], [], 0.1)[0]:
                try:
                    output += os.read(master, 65536)
                except OSError:
                    break
            assert len(output) < 2 * 1024 * 1024, "native PTY output exceeded bound"
            if b"Ask anything" in output and b"Deterministic fixture chat" in output:
                break
        assert child.poll() is None and b"Ask anything" in output and b"Deterministic fixture chat" in output, "native CA-pinned PTY failed to render"
        assert secret not in output and base64.b64encode(b"opencode:" + secret) not in output, "native PTY disclosed credentials"
        assert secret not in Path(f"/proc/{child.pid}/cmdline").read_bytes(), "native PTY argv disclosed password"
        (Path(directory) / "native-client.log").write_bytes(output)
    finally:
        if child is not None and child.poll() is None:
            child.terminate()
            try:
                child.wait(3)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait(3)
        os.close(master)
        if slave is not None:
            os.close(slave)


def main() -> None:
    """Run TLS/direct proofs; print identity/evidence on native success or raise on failure."""
    parser = argparse.ArgumentParser(description="Isolated credential-disclosure proof; native candidate is opt-in.")
    parser.add_argument("--plugin", type=Path, default=ROOT.parent / "opencode.nvim", help="Qualified local opencode.nvim checkout")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--native", type=Path, help="Explicit offline-installed v2 executable (no service discovery)")
    mode.add_argument("--client", nargs=4, metavar=("EXECUTABLE", "URL", "CA", "DIRECTORY"), help=argparse.SUPPRESS)
    args = parser.parse_args()
    if args.client:
        native_client(*args.client)
        return
    if args.native:
        assert args.native.is_absolute() and os.access(args.native, os.X_OK)
    BASE.mkdir(parents=True, exist_ok=True, mode=0o700)
    root = Path(tempfile.mkdtemp(prefix="run-", dir=BASE))
    canary = "mkchad-" + secrets.token_urlsafe(32)
    canary_bytes = canary.encode()
    basic_bytes = base64.b64encode(("opencode:" + canary).encode())
    before = repository_snapshot(ROOT)
    success = False
    try:
        for mode in ("tls", "direct"):
            state = root / (mode + "-state")
            config_home = root / (mode + "-config")
            state.mkdir(mode=0o700)
            config_home.mkdir(mode=0o700)
            server_config = config_home / "mkchad" / "opencode-server.json"
            env = {"PATH": "/usr/sbin:/usr/bin:/bin", "LANG": "C.UTF-8", "TERM": "xterm-256color", "SHELL": "/bin/sh"}
            for name, suffix in {
                "HOME": "home", "OPENCODE_TEST_HOME": "home", "XDG_DATA_HOME": "data",
                "XDG_CACHE_HOME": "cache", "XDG_RUNTIME_DIR": "runtime", "TMPDIR": "tmp",
                "XDG_CONFIG_DIRS": "config-dirs", "XDG_DATA_DIRS": "data-dirs",
                "BUN_INSTALL": "bun", "BUN_INSTALL_CACHE_DIR": "cache/bun",
                "BUN_RUNTIME_TRANSPILER_CACHE_PATH": "cache/transpiler", "npm_config_cache": "cache/npm",
            }.items():
                target = root / mode / suffix
                target.mkdir(parents=True, exist_ok=True, mode=0o700)
                env[name] = str(target)
            env["TMP"] = env["TEMP"] = env["TMPDIR"]
            opencode_config = config_home / "opencode"
            opencode_config.mkdir(mode=0o700)
            (opencode_config / "opencode.json").write_text('''{
              "model":{"providerID":"fixture","model":"chat"},
              "update":"disable","share":"disabled","snapshots":false,
              "providers":{"fixture":{"package":"@opencode/ai/providers/openai/chat",
                "settings":{"baseURL":"http://127.0.0.1:9/v1","apiKey":"mkchad-synthetic-provider-key"},
                "models":{"chat":{"name":"Deterministic fixture chat",
                  "capabilities":{"input":["text"],"output":["text"]},"limit":{"context":8192,"output":1024}}}}}
            }\n''')
            models = root / mode / "models.json"
            models.write_text("{}\n")
            env.update({
                "XDG_CONFIG_HOME": str(config_home),
                "XDG_STATE_HOME": str(state),
                "NVIM_APPNAME": "mkchad",
                "MKCHAD_DISCLOSURE_CANARY": canary,
                "OPENCODE_CONFIG_DIR": str(opencode_config),
                "OPENCODE_DB": str(root / mode / "data" / "fixture.db"),
                "OPENCODE_DISABLE_MODELS_FETCH": "1", "OPENCODE_MODELS_PATH": str(models),
                "OPENCODE_DISABLE_AUTOUPDATE": "1", "OPENCODE_CONFIG_PROJECT_DISABLE": "1",
                "OPENCODE_DISABLE_FILEWATCHER": "1", "OPENCODE_DISABLE_FFF": "1",
                "LUA_PATH": str(ROOT / "lua" / "?.lua") + ";;",
                "MKCHAD_OPENCODE_TEST_PLUGIN": str(args.plugin),
            })
            try:
                result = subprocess.run(
                    ["/usr/sbin/nvim", "--headless", "-u", "NONE", "-l", str(SPEC), str(CONFIG), str(server_config), mode]
                    + ([str(args.native), str(Path(__file__).resolve())] if args.native else []),
                    env=env,
                    cwd=root / mode,
                    capture_output=True,
                    timeout=120,
                )
            finally:
                cleanup = subprocess.run(
                    ["/usr/sbin/nvim", "--headless", "-u", "NONE", "-l", str(ROOT / "lua/mkchad/opencode/command.lua"), "--", "stop", "--json"],
                    env=env,
                    capture_output=True,
                    timeout=60,
                )
                assert canary_bytes not in cleanup.stdout and canary_bytes not in cleanup.stderr, "generated password entered cleanup output"
                assert basic_bytes not in cleanup.stdout and basic_bytes not in cleanup.stderr, "Basic credentials entered cleanup output"
                assert cleanup.returncode == 0, cleanup.stderr.decode(errors="replace")
            assert canary_bytes not in result.stdout and canary_bytes not in result.stderr, "generated password entered test output"
            assert basic_bytes not in result.stdout and basic_bytes not in result.stderr, "Basic credentials entered test output"
            assert result.returncode == 0, result.stderr.decode(errors="replace")
            for path in state.rglob("*"):
                if path.is_file():
                    assert canary_bytes not in path.read_bytes(), f"generated password persisted in {path}"
                    assert basic_bytes not in path.read_bytes(), f"Basic credentials persisted in {path}"
        assert repository_snapshot(ROOT) == before, "runtime verification changed repository diff"
        assert canary_bytes not in repository_snapshot(ROOT), "generated password entered repository diff"
        if args.native:
            print("native TLS/direct disclosure proof passed; executable SHA256=" + hashlib.sha256(args.native.resolve().read_bytes()).hexdigest())
            print(f"retained installed transport evidence: {root}")
        else:
            print("fixture TLS/direct disclosure proof passed")
        success = True
    finally:
        if success and not args.native:
            shutil.rmtree(root)
        elif not success:
            print(f"preserved disclosure fixture: {root}")


if __name__ == "__main__":
    main()

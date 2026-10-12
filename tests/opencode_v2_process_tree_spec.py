#!/usr/bin/env python3
"""Qualify an explicitly selected installed v2 candidate in a private U6 fixture.

The driver initializes all HOME/XDG/cache/tmp/DB roots before Neovim or OpenCode,
serves only deterministic loopback provider responses, and retains synthetic
evidence. --native is required; no download, service discovery or live fallback.
MKCHAD_PROCESS_TEST_ROOT may select an explicitly authorized absolute task root
when the default disposable filesystem lacks capacity; every child root follows it.
Failed assertions preserve evidence and run managed cleanup. Fixture descendants
are captured through procfs and pinned pidfds while their parents are alive;
final cleanup signals only those retained handles, never a group or rediscovered
PID. An unavailable prerequisite or failed cleanup raises and fails the run.
"""
import argparse
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import secrets
import signal
import socket
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
BASE = Path(os.environ.get('MKCHAD_PROCESS_TEST_ROOT', '/tmp/mkchad-v1/opencode-v2-port/u6'))
SHA256 = '8e47527a93f7240ce81b83b3a6731f4dc27826292a4f42675534c1734ba4409d'


def capture_state_processes(state, tracked):
    """Pin only birth-matching roles and children associated with that exact parent.

    ``state`` (dict) supplies serialized role PID/start_time roots; ``tracked`` (dict) receives
    immutable procfs evidence and open pidfds. Missing/dead/changed evidence grants
    no handle or traversal authority. Child capture checks both births and PPID
    before and after pidfd-open; no reconstructed PID is used for signaling.
    Returns None; absent or malformed procfs evidence is skipped, with overall
    missing-intended-process capture reported as a run failure by main().
    """
    def fields(pid):
        text = Path(f'/proc/{pid}/stat').read_text()
        return text[text.rindex(')') + 2:].split()

    queue = []
    for role in ('backend', 'proxy'):
        item = state.get(role, {})
        pid, birth = item.get('pid'), item.get('start_time')
        if isinstance(pid, int) and not isinstance(pid, bool) and pid > 0 and isinstance(birth, str) and birth.isdecimal():
            queue.append((pid, birth, None))
    seen = set()
    while queue:
        pid, birth, parent = queue.pop()
        identity = (pid, birth)
        if identity in seen:
            continue
        seen.add(identity)
        try:
            current = fields(pid)
            if current[0] == 'Z' or current[19] != birth:
                continue
            if parent and (int(current[1]) != parent['pid'] or fields(parent['pid'])[19] != parent['start_time']):
                continue
            if identity not in tracked:
                item = {'pid': pid, 'start_time': birth, 'parent': parent,
                    'argv': Path(f'/proc/{pid}/cmdline').read_bytes().replace(b'\0', b' ').decode(errors='replace'),
                    'executable': os.readlink(f'/proc/{pid}/exe')}
                fd = os.pidfd_open(pid)
                try:
                    current = fields(pid)
                    if current[0] == 'Z' or current[19] != birth:
                        continue
                    if parent and (int(current[1]) != parent['pid'] or fields(parent['pid'])[19] != parent['start_time']):
                        continue
                    item['fd'] = fd
                    tracked[identity] = item
                finally:
                    if identity not in tracked:
                        os.close(fd)
            children = []
            for task in Path(f'/proc/{pid}/task').iterdir():
                for child_pid in map(int, (task / 'children').read_text().split()):
                    try:
                        child = fields(child_pid)
                        if int(child[1]) == pid and child[0] != 'Z':
                            children.append((child_pid, child[19], {'pid': pid, 'start_time': birth}))
                    except (OSError, ValueError, IndexError):
                        continue
            current = fields(pid)
            if current[0] != 'Z' and current[19] == birth:
                queue.extend(children)
        except (OSError, ValueError, IndexError):
            continue


def main():
    """Validate the candidate/task root, run the Lua proof, and require exact cleanup."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--native', type=Path, required=True)
    args = parser.parse_args()
    assert BASE.is_absolute(), 'MKCHAD_PROCESS_TEST_ROOT must be an absolute task root'
    assert args.native.is_absolute() and os.access(args.native, os.X_OK)
    assert hashlib.sha256(args.native.resolve().read_bytes()).hexdigest() == SHA256, 'candidate SHA256 mismatch'
    BASE.mkdir(parents=True, exist_ok=True, mode=0o700)
    root = Path(tempfile.mkdtemp(prefix='p-', dir=BASE))
    env = {'PATH': '/usr/sbin:/usr/bin:/bin', 'LANG': 'C.UTF-8', 'TERM': 'xterm-256color', 'SHELL': '/bin/sh',
           'PYTHONDONTWRITEBYTECODE': '1'}
    for name, suffix in {
        'HOME': 'h', 'OPENCODE_TEST_HOME': 'h', 'XDG_CONFIG_HOME': 'c', 'XDG_STATE_HOME': 's',
        'XDG_DATA_HOME': 'd', 'XDG_CACHE_HOME': 'cache', 'XDG_RUNTIME_DIR': 'runtime',
        'XDG_CONFIG_DIRS': 'config-dirs', 'XDG_DATA_DIRS': 'data-dirs',
        'TMPDIR': 't', 'TMP': 't', 'TEMP': 't', 'BUN_INSTALL': 'bun',
        'BUN_INSTALL_CACHE_DIR': 'cache/bun', 'BUN_RUNTIME_TRANSPILER_CACHE_PATH': 'cache/transpiler',
        'npm_config_cache': 'cache/npm', 'OPENCODE_CONFIG_DIR': 'c/opencode',
    }.items():
        directory = root / suffix
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        env[name] = str(directory)
    project = root / 'project'
    project.mkdir(mode=0o700)
    (root / 'models.json').write_text('{}\n')
    env.update({
        'OPENCODE_DB': str(root / 'd/fixture.db'), 'OPENCODE_MODELS_PATH': str(root / 'models.json'),
        'OPENCODE_DISABLE_MODELS_FETCH': '1', 'OPENCODE_DISABLE_AUTOUPDATE': '1',
        'OPENCODE_CONFIG_PROJECT_DISABLE': '1', 'OPENCODE_DISABLE_FILEWATCHER': '1',
        'OPENCODE_DISABLE_FFF': '1', 'OPENCODE_PASSWORD': secrets.token_urlsafe(32),
        'LUA_PATH': str(ROOT / 'lua/?.lua') + ';;', 'MKCHAD_U6_ROOT': str(root),
    })
    requests = root / 'provider-requests.jsonl'
    requests.touch(mode=0o600)
    closing = threading.Event()

    class Provider(BaseHTTPRequestHandler):
        def log_message(self, *_args):
            pass

        def do_POST(self):
            assert self.path == '/v1/chat/completions'
            assert self.headers.get('Authorization') == 'Bearer mkchad-synthetic-provider-key'
            body = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
            with requests.open('a') as log:
                log.write(json.dumps({'model': body['model'], 'time': time.monotonic()}) + '\n')
            # A real accepted provider request remains incomplete until teardown.
            # Restart must not issue another request for this interrupted session.
            self.send_response(200)
            self.send_header('Content-Type', 'text/event-stream')
            self.end_headers()
            self.wfile.flush()
            closing.wait(120)

    provider = ThreadingHTTPServer(('127.0.0.1', 0), Provider)
    provider.daemon_threads = True
    thread = threading.Thread(target=provider.serve_forever, daemon=True)
    thread.start()
    (root / 'c/opencode/opencode.json').write_text(json.dumps({
        'model': {'providerID': 'fixture', 'model': 'chat'}, 'update': 'disable',
        'share': 'disabled', 'snapshots': False,
        'providers': {'fixture': {'package': '@opencode/ai/providers/openai/chat',
            'settings': {'baseURL': f'http://127.0.0.1:{provider.server_port}/v1', 'apiKey': 'mkchad-synthetic-provider-key'},
            'models': {'chat': {'name': 'Deterministic fixture chat',
                'capabilities': {'input': ['text'], 'output': ['text']}, 'limit': {'context': 8192, 'output': 1024}}}}},
    }) + '\n')
    tracked = {}
    stop_monitor = threading.Event()
    storage_errors = []

    def retain(name, content):
        try:
            (root / name).write_bytes(content)
        except OSError as error:
            storage_errors.append(f'{name}: {error}')

    def monitor():
        while not stop_monitor.wait(0.01):
            state_path = root / 's/mkchad/opencode' / socket.gethostname() / 'state.json'
            try:
                if not state_path.exists():
                    state_path = state_path.with_name('pending.json')
                state = json.loads(state_path.read_text())
                capture_state_processes(state, tracked)
            except (OSError, ValueError, KeyError):
                continue

    watcher = threading.Thread(target=monitor, daemon=True)
    watcher.start()
    print(f'U6 native fixture: {root}', flush=True)
    result = None
    cleanup = None
    cleanup_failure = None
    capture_failure = None
    try:
        result = subprocess.run([
            '/usr/sbin/nvim', '--headless', '-u', 'NONE', '-l', str(ROOT / 'tests/opencode_v2_process_tree_spec.lua'),
            str(ROOT / 'lua/configs/opencode.lua'), str(args.native),
        ], env=env, cwd=project, capture_output=True, timeout=180)
        retain('stdout', result.stdout)
        retain('stderr', result.stderr)
    finally:
        try:
            cleanup = subprocess.run([
                '/usr/sbin/nvim', '--headless', '-u', 'NONE', '-l', str(ROOT / 'lua/mkchad/opencode/command.lua'), 'stop', '--json',
            ], env=env, cwd=project, capture_output=True, timeout=45)
            retain('cleanup.json', cleanup.stdout)
        except (OSError, subprocess.TimeoutExpired) as error:
            cleanup_failure = str(error)
        stop_monitor.set()
        watcher.join(2)
        closing.set()
        provider.shutdown()
        provider.server_close()
        residual = []
        for item in tracked.values():
            fd = item.pop('fd')
            try:
                try:
                    text = Path(f"/proc/{item['pid']}/stat").read_text()
                    fields = text[text.rindex(')') + 2:].split()
                    if fields[0] != 'Z' and fields[19] == item['start_time']:
                        residual.append(item['pid'])
                        signal.pidfd_send_signal(fd, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                except FileNotFoundError:
                    pass
            finally:
                os.close(fd)
        time.sleep(0.2)
        for item in tracked.values():
            try:
                text = Path(f"/proc/{item['pid']}/stat").read_text()
                fields = text[text.rindex(')') + 2:].split()
                assert fields[19] != item['start_time'] or fields[0] == 'Z', 'fixture process survived pidfd cleanup'
            except FileNotFoundError:
                pass
        evidence = {'binary': str(args.native), 'sha256': SHA256, 'processes': list(tracked.values()),
                    'fixture_only_residual_cleanup': residual, 'all_captured_processes_dead': True}
        proof = root / 'proof.json'
        if proof.exists():
            def require_captured(value):
                if isinstance(value, dict):
                    if 'pid' in value and 'start_time' in value:
                        assert (value['pid'], value['start_time']) in tracked, f'intended process was not safely captured: {value["pid"]}/{value["start_time"]}'
                    for child in value.values():
                        require_captured(child)
                elif isinstance(value, list):
                    for child in value:
                        require_captured(child)
            try:
                require_captured(json.loads(proof.read_text()))
                evidence['all_intended_processes_captured'] = True
            except (AssertionError, OSError, ValueError) as error:
                capture_failure = str(error)
                evidence['capture_failure'] = capture_failure
        encoded = json.dumps(evidence, indent=2)
        assert env['OPENCODE_PASSWORD'] not in encoded
        retain('process-identities.json', (encoded + '\n').encode())
        if proof.exists():
            try:
                retain('proof.json', (json.dumps(json.loads(proof.read_text()), indent=2) + '\n').encode())
            except (OSError, ValueError) as error:
                storage_errors.append(f'proof.json: {error}')
        if storage_errors:
            print(json.dumps({'storage_errors': storage_errors, 'cleanup': evidence}), flush=True)
    assert result is not None
    print(result.stdout.decode(errors='replace'), end='')
    assert result.returncode == 0, result.stderr.decode(errors='replace')
    assert not cleanup_failure, cleanup_failure
    assert cleanup is not None
    assert cleanup.returncode == 0, cleanup.stderr.decode(errors='replace')
    assert not storage_errors, '; '.join(storage_errors)
    assert not capture_failure, capture_failure
    print('U6 native process proof and exact fixture cleanup passed')


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Prove stale serialized role births cannot acquire fixture cleanup pidfds.

Run through a private runtime bootstrap. Owned test processes are separately
pinned before supplying wrong role evidence; no PID-only or group cleanup occurs.
"""
import os
from pathlib import Path
import signal
import subprocess
import sys
import time

from opencode_v2_process_tree_spec import capture_state_processes


def main():
    """Reject wrong/missing root births, then prove a correct parent-child capture."""
    marker = Path(os.environ['TMPDIR']) / 'capture-child.pid'
    process = subprocess.Popen([sys.executable, '-c',
        'import subprocess,sys,time; from pathlib import Path; '
        'child=subprocess.Popen([sys.executable,"-c","import time; time.sleep(60)"]); '
        'Path(sys.argv[1]).write_text(str(child.pid)); time.sleep(60)', str(marker)])
    parent_fd = os.pidfd_open(process.pid)
    child_fd = None
    tracked = {}
    try:
        deadline = time.monotonic() + 5
        while not marker.exists() and time.monotonic() < deadline:
            time.sleep(0.01)
        child_pid = int(marker.read_text())
        child_fd = os.pidfd_open(child_pid)
        text = Path(f'/proc/{process.pid}/stat').read_text()
        birth = text[text.rindex(')') + 2:].split()[19]
        for wrong in (str(int(birth) + 1), None):
            role = {'pid': process.pid, 'start_time': wrong}
            capture_state_processes({'backend': role}, tracked)
            assert not tracked, 'stale/wrong-birth role acquired cleanup authority over an independent process'
        assert process.poll() is None
        signal.pidfd_send_signal(child_fd, 0)
        capture_state_processes({'backend': {'pid': process.pid, 'start_time': birth}}, tracked)
        assert {item['pid'] for item in tracked.values()} == {process.pid, child_pid}
        child = next(item for item in tracked.values() if item['pid'] == child_pid)
        assert child['parent'] == {'pid': process.pid, 'start_time': birth}
        for item in tracked.values():
            signal.pidfd_send_signal(item['fd'], signal.SIGKILL)
        process.wait(5)
        print('wrong-birth capture refusal and associated descendant pidfd cleanup passed')
    finally:
        for fd in (parent_fd, child_fd):
            if fd is not None:
                try:
                    signal.pidfd_send_signal(fd, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                os.close(fd)
        process.wait(5)
        for item in tracked.values():
            os.close(item['fd'])


if __name__ == '__main__':
    main()

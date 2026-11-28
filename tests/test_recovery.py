#!/usr/bin/env python3
"""Live macOS integration test: real helper restarts and bounded cleanup."""
import os
from pathlib import Path
import re
import signal
import subprocess
import time

binary = Path(__file__).resolve().parents[1] / "build/Bluewake.app/Contents/MacOS/Bluewake"


def assert_reaped(output):
    pids = [int(pid) for pid in re.findall(r"Helper started, PID (\d+)", output)]
    assert pids, output
    for pid in pids:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            continue
        raise AssertionError(f"Helper {pid} still exists after shutdown")
    return pids


def finish(process):
    try:
        output, _ = process.communicate(timeout=15)
    except subprocess.TimeoutExpired:
        process.terminate()
        output, _ = process.communicate(timeout=5)
        raise AssertionError(f"Supervisor exceeded timeout:\n{output}")
    assert process.returncode == 0, output
    assert "Stopped; helper reaped" in output, output
    return output


process = subprocess.Popen(
    [str(binary), "--recover", "--interval", "2", "--duration", "8"],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
output = finish(process)
pids = assert_reaped(output)
assert len(pids) >= 3, output
assert output.count("Refreshing: periodic fallback") >= 2, output
assert "Keepalive running: silence" in output, output
print(f"PASS: duration shutdown, {len(pids)} helper starts, all helpers reaped")

process = subprocess.Popen(
    [str(binary), "--recover"], stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT, text=True)
time.sleep(2)
process.send_signal(signal.SIGTERM)
assert_reaped(finish(process))
print("PASS: SIGTERM stops supervisor and reaps helper")

# If the supervisor is forcibly killed, the helper must notice parent death.
process = subprocess.Popen(
    [str(binary), "--recover"], stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT, text=True)
time.sleep(2)
process.kill()
output, _ = process.communicate(timeout=8)
time.sleep(1)
assert_reaped(output)
print("PASS: helper exits after abrupt parent death")

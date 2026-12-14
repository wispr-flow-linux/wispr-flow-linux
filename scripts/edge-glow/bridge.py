"""Run Wispr Flow and drive a bundled native Wayland recording indicator."""
from contextlib import suppress
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

STATE = re.compile(r"^\d{2}:\d{2}:\d{2}\.\d+\s+› updateDictationStatus: (\w+)")
PILL_TITLE = "Flow Status Indicator"
HIDDEN_WORKSPACE = "special:wispr-flow-status"


def hide_pill(electron_pid, windows):
    try:
        clients = json.loads(subprocess.check_output(
            ["hyprctl", "-j", "clients"], timeout=0.5,
        ))
        for client in clients:
            if client["pid"] != electron_pid or client["initialTitle"] != PILL_TITLE:
                continue
            address = client["address"]
            workspace = client["workspace"]["name"]
            if not re.fullmatch(r"0x[0-9a-fA-F]+", address) or workspace == HIDDEN_WORKSPACE:
                continue
            result = move_pill(address, HIDDEN_WORKSPACE)
            if result.returncode == 0 and result.stdout.strip() == "ok":
                windows[address] = workspace
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pass


def move_pill(address, workspace):
    return subprocess.run(
        ["hyprctl", "dispatch",
         "hl.dsp.window.move({ window = " + json.dumps("address:" + address)
         + ", workspace = " + json.dumps(workspace) + ", follow = false })"],
        text=True, capture_output=True, timeout=0.5,
    )


def emit(renderer, phase, level=0.0, bass=0.0, waveform=None):
    renderer.stdin.write(json.dumps({
        "style": "edgeGlow", "visible": phase != "idle", "phase": phase,
        "title": "Recording" if phase == "recording" else "Transcribing",
        "level": level, "bass": bass, "waveform": waveform or [2] * 6,
    }) + "\n")
    renderer.stdin.flush()


def stop(process):
    if process is None:
        return
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    if process.stdout:
        process.stdout.close()


def run_indicator(electron, log):
    directory = Path(__file__).resolve().parent
    env = dict(os.environ, GTK_A11Y="none")
    env["LD_LIBRARY_PATH"] = str(directory / "lib") + (
        ":" + env["LD_LIBRARY_PATH"] if env.get("LD_LIBRARY_PATH") else ""
    )
    renderer = subprocess.Popen(
        ["dbus-run-session", "--config-file=" + str(directory / "indicator-bus.conf"),
         "--", str(directory / "superwhisper-indicator")],
        stdin=subprocess.PIPE, text=True, env=env,
    )
    meter = None
    phase = "idle"
    waveform = [2] * 6
    buffer = b""
    next_scan = 0.0
    hidden_pills = {}
    try:
        emit(renderer, phase)
        while electron.poll() is None and renderer.poll() is None:
            if time.monotonic() >= next_scan:
                hide_pill(electron.pid, hidden_pills)
                next_scan = time.monotonic() + 0.5

            for line in log:
                match = STATE.match(line)
                if not match:
                    continue
                state = match[1]
                new_phase = ("recording" if state == "listening" else
                             "processing" if state in {"stopping", "processing"} else "idle")
                if new_phase == phase:
                    continue
                phase = new_phase
                if phase == "recording":
                    waveform = [2] * 6
                    buffer = b""
                    meter = subprocess.Popen(
                        [sys.executable, str(directory / "meter.py")],
                        stdout=subprocess.PIPE,
                    )
                    os.set_blocking(meter.stdout.fileno(), False)
                else:
                    stop(meter)
                    meter = None
                emit(renderer, phase)

            if meter:
                buffer += meter.stdout.read1(4096) or b""
                lines = buffer.split(b"\n")
                buffer = lines.pop()
                for line in lines:
                    try:
                        level, bass = map(float, line.split())
                    except ValueError:
                        continue
                    waveform = waveform[1:] + [2 + 12 * level]
                    emit(renderer, phase, level, bass, waveform)
            time.sleep(0.02)
    finally:
        stop(meter)
        with suppress(BrokenPipeError):
            renderer.stdin.close()
        try:
            renderer.wait(timeout=2)
        except subprocess.TimeoutExpired:
            stop(renderer)
        if electron.poll() is None:
            for address, workspace in hidden_pills.items():
                try:
                    move_pill(address, workspace)
                except (OSError, subprocess.SubprocessError):
                    pass


def main():
    logfile, *electron_args = sys.argv[1:]
    with open(logfile, encoding="utf-8", errors="replace") as log:
        log.seek(0, os.SEEK_END)
        electron = subprocess.Popen(electron_args)

        def forward(signum, _frame):
            if electron.poll() is None:
                electron.send_signal(signum)

        signal.signal(signal.SIGTERM, forward)
        signal.signal(signal.SIGINT, forward)
        if all(shutil.which(tool) for tool in ("dbus-run-session", "hyprctl", "parec", "pactl")):
            try:
                run_indicator(electron, log)
            except (OSError, subprocess.SubprocessError) as error:
                print(f"Wispr Flow edge glow: {error}", file=sys.stderr)
        return electron.wait()


if __name__ == "__main__":
    raise SystemExit(main())

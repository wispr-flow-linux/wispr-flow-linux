"""Emit local microphone levels while Wispr Flow is listening."""
import json
import math
import signal
import struct
import subprocess
import time


def wispr_source():
    # Chromium can take a moment to open the capture stream.
    for _ in range(6):
        try:
            outputs = json.loads(subprocess.check_output(
                ["/usr/bin/pactl", "-f", "json", "list", "source-outputs"],
                timeout=1, stderr=subprocess.DEVNULL,
            ))
        except (OSError, ValueError, subprocess.SubprocessError):
            break

        for stream in outputs:
            properties = stream.get("properties", {})
            application = properties.get("application.name", "").lower()
            binary = properties.get("application.process.binary", "")
            if not stream.get("corked") and (application in {"wispr flow", "wispr-flow"}
                                             or binary == "wispr-flow"):
                try:
                    sources = json.loads(subprocess.check_output(
                        ["/usr/bin/pactl", "-f", "json", "list", "sources"],
                        timeout=1, stderr=subprocess.DEVNULL,
                    ))
                except (OSError, ValueError, subprocess.SubprocessError):
                    return "@DEFAULT_SOURCE@"
                for source in sources:
                    if source["index"] == stream["source"]:
                        return source["name"]
        time.sleep(0.07)
    return "@DEFAULT_SOURCE@"


def terminate(_signum, _frame):
    raise SystemExit


def normalize(mean_square):
    db = 20 * math.log10(max(1, math.sqrt(mean_square)) / 32768)
    return min(1.0, max(0.0, (db + 57) / 35))


def main():
    signal.signal(signal.SIGTERM, terminate)
    with subprocess.Popen(
        ["/usr/bin/parec", "--raw", "--format=s16le", "--rate=16000", "--channels=1",
         "--latency-msec=35", "--process-time-msec=20", "--client-name=Wispr Flow Glow",
         "--device=" + wispr_source()],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    ) as capture:
        try:
            level = 0.0
            bass = 0.0
            low_pass = 0.0
            while len(block := capture.stdout.read(640)) == 640:
                samples = struct.unpack("<320h", block)
                bass_energy = 0.0
                for sample in samples:
                    low_pass += 0.055 * (sample - low_pass)
                    bass_energy += low_pass * low_pass
                target = normalize(sum(sample * sample for sample in samples) / len(samples))
                bass += 0.25 * (normalize(bass_energy / len(samples)) - bass)
                blend = 0.55 if target > level else 0.16
                level += blend * (target - level)
                print(f"{level:.4f} {bass:.4f}", flush=True)
        finally:
            if capture.poll() is None:
                capture.terminate()


if __name__ == "__main__":
    main()

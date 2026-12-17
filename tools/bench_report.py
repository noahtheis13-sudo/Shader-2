#!/usr/bin/env python3
"""Dev tool (not part of the mod jar): measures cargo test + build timings and test counts."""
import re
import subprocess
import sys
import time


def run(cmd: list[str]) -> tuple[float, str]:
    t0 = time.perf_counter()
    proc = subprocess.run(cmd, capture_output=True, text=True, check=True)
    return time.perf_counter() - t0, proc.stdout + proc.stderr


def main() -> int:
    total = 0.0
    print(f"{'step':<28} {'seconds':>9}  result")
    print("-" * 60)
    for label, cmd in [
        ("cargo test --release", ["cargo", "test", "--release"]),
        ("cargo build --release", ["cargo", "build", "--release"]),
        ("cargo clippy -D warnings", ["cargo", "clippy", "--release", "--all-targets", "--", "-D", "warnings"]),
    ]:
        secs, out = run(cmd)
        total += secs
        tests = re.findall(r"test result: ok\. (\d+) passed", out)
        note = f"{tests[0]} tests passed" if tests else ("clippy clean" if "clippy" in label else "ok")
        print(f"{label:<28} {secs:>8.2f}s  {note}")
    print("-" * 60)
    print(f"{'TOTAL':<28} {total:>8.2f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())

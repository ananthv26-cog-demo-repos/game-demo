#!/usr/bin/env python3
"""Pair fixed-input hill drives. See downhill_replay.md for measurement definitions."""

import argparse
import csv
import json
import math
import os
from pathlib import Path
import statistics
import subprocess

ROOT = Path(__file__).resolve().parents[1]
KEYS = (132, 193, 221, 300, 375, 480)


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def read_csv(path):
    with path.open() as stream:
        return [{k: v if k == "phase" else float(v) for k, v in row.items()}
                for row in csv.DictReader(stream)]


def measure(rows, wet):
    require([r["tick"] for r in rows] == list(range(510)), "Incomplete physics trace")
    require(all(math.isfinite(v) for r in rows for k, v in r.items() if k != "phase"),
            "Non-finite value or missing road contact ray")
    crest = [r for r in rows if r["phase"] == "crest"]
    bend = [r for r in rows if r["phase"] in ("turn", "correct", "recover")]
    braking = [r for r in rows if r["brake"]]
    stop = next((i for i, r in enumerate(braking) if r["speed_mps"] < 0.15), None)
    require(stop is not None and max(r["speed_mps"] for r in braking[stop:]) < 0.2,
            "EV did not stop and hold")
    require(braking[0]["speed_mps"] > 10 and max(abs(r["x_m"]) for r in rows) < 6.3,
            "Check for curb strikes or a stalled launch")
    require(min(r["yaw_rad"] for r in bend) < -0.1 and abs(braking[0]["yaw_rad"]) < 0.1
            and braking[0]["slip_mps"] < 0.3, "Missing turn or steering recovery")
    require(max(r["fl_N"] + r["fr_N"] for r in crest) >
            1.25 * min(r["fl_N"] + r["fr_N"] for r in crest), "No crest load transfer")
    require((max(r["water"] for r in rows) > 0) == wet and
            (max(r["spray_gain"] for r in rows) > 0) == wet and
            (max(r["emitters"] for r in rows) > 0) == wet and not rows[-1]["emitters"],
            "Water/audio/spray mismatch")
    path = [(r["x_m"], r["y_m"], r["z_m"]) for r in braking[:stop + 1]]
    metrics = {
        "peak_spray_emitters": int(max(r["emitters"] for r in rows)),
        "crest_min_front_N": min(r["fl_N"] + r["fr_N"] for r in crest),
        "unloaded_ticks": sum(min(r[k] for k in ("fl_N", "fr_N", "rl_N", "rr_N")) <= 0
                              for r in rows),
        "max_gap_m": max(r["max_gap_m"] for r in rows),
        "bend_peak_slip_mps": max(r["slip_mps"] for r in bend),
        "bend_peak_yaw_deg": math.degrees(max(abs(r["yaw_rad"]) for r in bend)),
        "bend_lateral_m": bend[-1]["x_m"] - bend[0]["x_m"],
        "recovered_slip_mps": braking[0]["slip_mps"],
        "brake_entry_mps": braking[0]["speed_mps"],
        "stop_m": sum(math.dist(a, b) for a, b in zip(path, path[1:])),
        "stop_s": stop / 60,
        "max_camera_yaw_step_deg": math.degrees(max(
            abs(a["cam_yaw_rad"] - b["cam_yaw_rad"]) for a, b in zip(rows, rows[1:]))),
    }
    return {k: round(v, 4) for k, v in metrics.items()}


def encode(prefix, rows):
    movie = prefix.with_suffix(".avi")
    start = int(rows[0]["frame"])
    require(all(r["frame"] == start + i for i, r in enumerate(rows)), "Movie tick drift")
    command = ["ffmpeg", "-loglevel", "error", "-y", "-i", movie]
    subprocess.run(command + ["-ss", str(start / 60), "-t", str(len(rows) / 60),
                              "-map", "0:v", "-map", "0:a", "-c:v", "libx264", "-crf", "16",
                              "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
                              "-movflags", "+faststart", prefix.with_suffix(".mp4")], check=True)
    select = "+".join(f"eq(n\\,{start + tick})" for tick in KEYS)
    subprocess.run(command + ["-vf", "select=" + select, "-vsync", "0", "-frame_pts", "1",
                              f"{prefix}_frame_%03d.png"], check=True)
    movie.unlink()


def run(mode, out, weather):
    prefix = out / weather
    command = [os.getenv("GODOT", "godot"), "--path", ROOT, "--disable-vsync"]
    if mode == "check":
        command.append("--headless")
    else:
        command.extend(["--resolution", "1920x1080"])
    if mode != "live":
        command.extend(["--fixed-fps", "60"])
    if mode == "movie":
        command.extend(["--write-movie", prefix.with_suffix(".avi")])
    command.extend(["--script", "res://tools/downhill_replay.gd", "--", weather, prefix])
    subprocess.run(command, check=True, timeout=600)
    rows = read_csv(prefix.with_suffix(".csv"))
    result = measure(rows, weather == "wet")
    if mode == "live":
        intervals = sorted(r["wall_ms"] for r in read_csv(out / f"{weather}_frames.csv")
                           if 30 <= r["tick"] < 390)
        require(intervals, "No live frame samples")
        result.update(frames=len(intervals), median_ms=statistics.median(intervals),
                      p95_ms=intervals[math.ceil(0.95 * len(intervals)) - 1],
                      max_ms=intervals[-1])
    elif mode == "movie":
        encode(prefix, rows)
        result["key_frames"] = {tick: int(rows[tick]["frame"]) for tick in KEYS}
    return rows, result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["check", "live", "movie"])
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    out = args.output.resolve() / args.mode
    out.mkdir(parents=True, exist_ok=True)
    summary_path = out / "summary.json"
    summary_path.unlink(missing_ok=True)
    dry, a = run(args.mode, out, "dry")
    wet, b = run(args.mode, out, "wet")
    require(all(x[k] == y[k] for x, y in zip(dry, wet)
                for k in ("phase", "steer", "throttle", "brake")), "Input mismatch")
    summary = json.dumps({"dry": a, "wet": b}, indent=2)
    print(summary)
    require(not a["unloaded_ticks"] and not b["unloaded_ticks"], "Lost tire support")
    require(abs(a["brake_entry_mps"] - b["brake_entry_mps"]) < 0.5,
            "Brake-entry speeds too different to compare")
    require(b["stop_m"] > a["stop_m"], "Expected a longer wet stop")
    summary_path.write_text(summary + "\n")


if __name__ == "__main__":
    main()

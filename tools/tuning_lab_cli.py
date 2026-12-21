#!/usr/bin/env python3
"""Call the local Tuning Lab or launch a standalone visual replay."""

import argparse
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
from urllib.error import HTTPError
from urllib.request import ProxyHandler, Request, build_opener


def replay(args, parser):
    if not re.fullmatch(r"[1-9]\d{0,3}x[1-9]\d{0,3}", args.resolution):
        parser.error("--resolution must be WIDTHxHEIGHT")
    if not math.isfinite(args.max_rmse) or not 0 <= args.max_rmse <= 255:
        parser.error("--max-rmse must be between 0 and 255")
    route = args.route.expanduser().resolve()
    output = args.output.expanduser().resolve()
    baseline = args.baseline.expanduser().resolve() if args.baseline else None
    if not route.is_file() or (baseline and not (baseline / "manifest.json").is_file()):
        parser.error("Missing route or baseline manifest")
    try:
        output.mkdir(parents=True, exist_ok=False)
        env = os.environ.copy()
        env.pop("TUNING_LAB_PORT", None)
        command = [
            env.get("GODOT", "godot"), "--path", str(Path(__file__).resolve().parents[1]),
            "--fixed-fps", "60", "--disable-vsync", "--audio-driver", "Dummy",
            "--resolution", args.resolution, "--script", "res://scripts/lab/replay.gd",
            "--", str(route), str(output), str(args.max_rmse), str(baseline or "-"), *args.without,
        ]
        result = subprocess.run(command, env=env)
        if not (output / "manifest.json").is_file():
            parser.exit(1, "Replay ended without a manifest.\n")
        if result.returncode:
            parser.exit(1, "Replay checks failed; see the comparisons above.\n")
    except FileExistsError:
        parser.error("Choose a new output directory; replays never overwrite captures")
    except OSError as error:
        parser.exit(1, f"Could not run replay: {error}\n")


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=os.environ.get("TUNING_LAB_PORT", "18484"))
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("health")
    commands.add_parser("state")
    tune = commands.add_parser("tune")
    tune.add_argument("--json", required=True, type=json.loads, metavar="OBJECT")
    capture = commands.add_parser("capture")
    capture.add_argument("image", type=Path)
    play = commands.add_parser("replay", help="Run an isolated, fixed-step visual inspection")
    play.add_argument("route", type=Path)
    play.add_argument("output", type=Path)
    play.add_argument("--baseline", type=Path)
    play.add_argument("--resolution", default="1920x1080")
    play.add_argument("--max-rmse", type=float, default=2.0, help="8-bit RGB tolerance per frame")
    play.add_argument("--without", action="append", default=[], choices=["ssil", "sdfgi", "ssao", "ssr"],
                      help="Disable one environment effect for a controlled comparison (repeatable)")
    args = parser.parse_args()
    if args.command == "replay":
        return replay(args, play)
    if not 1 <= args.port <= 65535:
        parser.error("--port must be between 1 and 65535")

    payload = None
    if args.command == "tune":
        if not isinstance(args.json, dict):
            tune.error("--json must be a JSON object")
        payload = args.json
    elif args.command == "capture":
        payload = {"path": str(args.image.expanduser().resolve())}
    request = Request(f"http://127.0.0.1:{args.port}/{args.command}")
    if payload is not None:
        request.data = json.dumps(payload).encode("utf-8")
        request.add_header("Content-Type", "application/json")
    try:
        opener = build_opener(ProxyHandler({}))
        with opener.open(request, timeout=180 if args.command == "capture" else 5) as response:
            print(json.dumps(json.load(response), indent=2, sort_keys=True))
    except HTTPError as error:
        try:
            detail = json.load(error).get("error", error.reason)
        except (ValueError, AttributeError):
            detail = error.reason
        parser.exit(1, f"Tuning Lab HTTP {error.code}: {detail}\n")
    except (OSError, ValueError) as error:
        parser.exit(1, f"Tuning Lab request failed: {error}\n")


if __name__ == "__main__":
    run()

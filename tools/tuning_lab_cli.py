#!/usr/bin/env python3
"""Call the opt-in Godot Tuning Lab on this machine."""

import argparse
import json
import os
from pathlib import Path
import sys
from urllib.error import HTTPError
from urllib.request import ProxyHandler, Request, build_opener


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
    args = parser.parse_args()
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

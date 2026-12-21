#!/usr/bin/env python3
"""Render and encode the populated Crissy Field showcase at a fixed 60 fps."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FPS = 60


def capture(movie):
    result = subprocess.run([
        os.getenv("GODOT", "godot"), "--path", ROOT, "--resolution", "1920x1080",
        "--disable-vsync", "--fixed-fps", str(FPS), "--write-movie", movie,
        "--script", "res://tests/crissy_drive.gd", "--", "--showcase",
    ], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=600)
    print(result.stdout, end="", flush=True)
    result.check_returncode()
    match = re.search(r"^SHOWCASE_FRAMES (\d+) (\d+)$", result.stdout, re.MULTILINE)
    if not match:
        raise RuntimeError("Showcase replay did not report its drive frame range")
    return tuple(map(int, match.groups()))


def encode(source, output, first, frames):
    command = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", source,
        "-ss", str(first / FPS), "-t", str(frames / FPS), "-map", "0:v:0", "-map", "0:a:0?",
        "-vsync", "0", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
        "-movflags", "+faststart", "-c:v",
    ]
    nvenc = command + ["h264_nvenc", "-preset", "p4", "-rc", "constqp", "-qp", "18", output]
    attempt = subprocess.run(nvenc, capture_output=True, text=True, timeout=120)
    if attempt.returncode:
        print(attempt.stderr.rstrip())
        print("NVENC did not encode the movie; retrying with libx264.")
        subprocess.run(command + ["libx264", "-preset", "fast", "-crf", "17", output],
                       check=True, timeout=120)
        return "libx264"
    return "h264_nvenc"


def verify(output, frames):
    probe = subprocess.check_output([
        "ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0",
        "-show_entries", "stream=width,height,r_frame_rate,avg_frame_rate,nb_read_frames",
        "-of", "json", output,
    ], text=True, timeout=120)
    expected = {"width": 1920, "height": 1080, "r_frame_rate": "60/1",
                "avg_frame_rate": "60/1", "nb_read_frames": str(frames)}
    if json.loads(probe)["streams"] != [expected]:
        raise RuntimeError(f"Expected {frames} frames at 1920x1080/60 fps. ffprobe: {probe}")


def publish(encoded, output):
    try:
        os.link(encoded, output)
        return
    except OSError:
        pass

    with encoded.open("rb") as source:
        target = output.open("xb")
        try:
            with target:
                shutil.copyfileobj(source, target)
        except BaseException:
            output.unlink(missing_ok=True)
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new .mp4 output path")
    args = parser.parse_args()
    output = args.output.resolve()
    if output.suffix != ".mp4" or output.exists():
        parser.error("Choose a new .mp4 output path")
    try:
        output.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".crissy-showcase-", dir=output.parent) as work:
            source = Path(work) / "source.avi"
            encoded = Path(work) / "showcase.mp4"
            first, frames = capture(source)
            encoder = encode(source, encoded, first, frames)
            verify(encoded, frames)
            publish(encoded, output)
        print(f"{output}: {frames} frames at {FPS} fps ({encoder})")
    except (RuntimeError, OSError, subprocess.SubprocessError) as exc:
        parser.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()

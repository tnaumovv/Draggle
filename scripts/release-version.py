"""Assign the next minor release, preserving the version on retries."""
from pathlib import Path
import re
import subprocess


def versions(*args):
    tags = subprocess.check_output(["git", "tag", *args], text=True).splitlines()
    return [tuple(map(int, tag[1:].split("."))) for tag in tags
            if re.fullmatch(r"v[0-9]+\.[0-9]+", tag)]


base = tuple(map(int, (Path(__file__).resolve().parents[1] / "AtollBase/VERSION").read_text().split(".")))
current = versions("--points-at", "HEAD")
previous = versions("--merged", "HEAD")
if current:
    version = max(current)
elif previous:
    major, minor = max(previous)
    version = max(base, (major, minor + 1))
else:
    version = base
print(".".join(map(str, version)))

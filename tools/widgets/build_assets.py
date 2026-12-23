#!/usr/bin/env python3
"""Small copies of the app's pictures for the widget extension: python3 tools/widgets/build_assets.py

A widget may use about 30 MB of memory and cannot read the app's asset catalog, so it gets its own catalog with the day
photographs at 600 px and the mascot at 300 px. Run it again after one of the source pictures changes."""
import json
import shutil
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "ios/App/Resources/Assets.xcassets"
OUT = ROOT / "ios/Widgets/Resources/Widgets.xcassets"
DAYS = ["Push", "Pull", "Legs", "Deadlift", "Arms", "Shoulders", "Core", "Full", "Push2", "Pull2", "Legs2", "Deadlift2", "Arms2", "Shoulders2"]
MASCOTS = ["Welcome", "Lift", "Flex", "Trophy"]
INFO = {"author": "xcode", "version": 1}


def source(name: str) -> Path:
    folder = SOURCE / f"{name}.imageset"
    files = [i["filename"] for i in json.loads((folder / "Contents.json").read_text())["images"] if "filename" in i]
    return folder / files[-1]


def write(name: str, side: int, suffix: str) -> int:
    image = Image.open(source(name))
    image.thumbnail((side, side * 2), Image.LANCZOS)
    folder = OUT / f"{name}.imageset"
    folder.mkdir(parents=True)
    file = folder / f"{name}{suffix}"
    if suffix == ".jpg":
        image.convert("RGB").save(file, quality=78, optimize=True, progressive=True)
    else:
        image.convert("RGBA").quantize(colors=256, method=Image.FASTOCTREE).save(file, optimize=True)
    (folder / "Contents.json").write_text(json.dumps({"images": [{"filename": file.name, "idiom": "universal"}], "info": INFO}, indent=2) + "\n")
    return file.stat().st_size


if __name__ == "__main__":
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    (OUT / "Contents.json").write_text(json.dumps({"info": INFO}, indent=2) + "\n")
    total = sum(write(f"Train{day}", 600, ".jpg") for day in DAYS) + sum(write(f"Mascot{pose}", 300, ".png") for pose in MASCOTS)
    print(f"{len(DAYS) + len(MASCOTS)} pictures, {total / 1024:.0f} KB")

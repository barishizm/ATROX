#!/usr/bin/env python3
"""App Store preview video from simulator recordings: preview.py FILMS_DIR LANGUAGE OUT.mp4   (recordings: tools/autopilot/film.sh)

Writes one 886 x 1920 plate per scene (headline and phone body, as in compose.py), then preview.swift plays the recordings
inside it. FILMS_DIR/LANGUAGE.json: [[scene, [[recording, from, to], ...]], ...] in seconds of the recording.
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw
import compose

SCENES = {
    "score": ("TrainChalk", compose.ORANGE, {"en": ["Know how strong", "you really are"], "tr": ["Gerçekte ne kadar", "güçlüsün?"]}),
    "log": ("TrainPush", compose.BLUE, {"en": ["One tap", "per set"], "tr": ["Set başına", "tek dokunuş"]}),
    "summary": ("TrainClap", compose.BLUE, {"en": ["Every workout", "adds up"], "tr": ["Her antrenman", "sayılır"]}),
    "coach": ("TrainRack", compose.BLUE, {"en": ["A coach that has", "read your log"], "tr": ["Kayıtlarını", "okuyan bir koç"]}),
    "year": ("TrainDeadlift", compose.ORANGE, {"en": ["Look back", "on your year"], "tr": ["Yılına", "dönüp bak"]}),
}
SCALE = 886 / compose.W
compose.TOP, compose.SCREEN_W = 536, 1040


def main(films, language, out):
    films, board = Path(films).resolve(), []
    work = Path(tempfile.mkdtemp())
    for name, clips in json.loads((films / f"{language}.json").read_text()):
        photo, accent, words = SCENES[name]
        canvas = compose.background(photo, accent)
        blank = work / "blank.png"
        Image.new("RGB", (1170, 2532)).save(blank)
        compose.phone(canvas, blank)
        compose.headline(canvas, words[language], "", accent)
        plate = work / f"{name}.png"
        canvas.resize((886, round(compose.H * SCALE)), Image.LANCZOS).crop((0, 0, 886, 1920)).save(plate)
        board.append({"plate": str(plate), "clips": [{"film": str(films / language / f), "from": a, "to": b} for f, a, b in clips]})
    left = (compose.W - compose.SCREEN_W) / 2
    size = (compose.SCREEN_W * SCALE, compose.SCREEN_W * 2532 / 1170 * SCALE)
    (work / "board.json").write_text(json.dumps(
        {"x": left * SCALE, "y": compose.TOP * SCALE, "width": size[0], "height": size[1], "radius": 130 * SCALE, "scenes": board}))
    tool = work / "preview"
    subprocess.run(["swiftc", "-O", "-suppress-warnings", str(Path(__file__).with_name("preview.swift")), "-o", str(tool)], check=True)
    subprocess.run([str(tool), str(work / "board.json"), out], check=True)


if __name__ == "__main__":
    main(*sys.argv[1:4])

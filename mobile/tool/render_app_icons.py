"""Render the STerm terminal mark for Android and iOS. Requires Pillow."""
from pathlib import Path
import json
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]


def icon(size):
    image = Image.new("RGB", (size * 4, size * 4), "#090d16")
    draw = ImageDraw.Draw(image)
    def points(items):
        return [(round(x * size * 4), round(y * size * 4)) for x, y in items]
    for path in [[(.26, .34), (.43, .50), (.26, .66)], [(.50, .66), (.73, .66)]]:
        draw.line(points(path), fill="#38bdf8", width=max(1, round(size * 4 * .065)), joint="curve")
    return image.resize((size, size), Image.Resampling.LANCZOS)


for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    folder = ROOT / f"android/app/src/main/res/mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    icon(size).save(folder / "ic_launcher.png")

folder = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for item in json.loads((folder / "Contents.json").read_text())["images"]:
    size = round(float(item["size"].split("x")[0]) * float(item["scale"].rstrip("x")))
    icon(size).save(folder / item["filename"])

folder = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
for item in json.loads((folder / "Contents.json").read_text())["images"]:
    icon(96 * int(item["scale"].rstrip("x"))).save(folder / item["filename"])

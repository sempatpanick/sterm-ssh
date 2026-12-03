"""Render all Shellcat assets from sterm-mark.svg. Requires Pillow and resvg-py."""

import json
from io import BytesIO
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image
from resvg_py import svg_to_bytes

MOBILE = Path(__file__).resolve().parents[1]
SOURCE = MOBILE / "assets/sterm-mark.svg"
ANDROID = MOBILE / "android/app/src/main/res"
IOS = MOBILE / "ios/Runner/Assets.xcassets"
DESKTOP = MOBILE.parent / "crates/sterm-gpui/assets"


def resize(image, size):
    return image.resize((size, size), Image.Resampling.LANCZOS)


def save_drawable(name, image, size):
    folder = ANDROID / "drawable-xxxhdpi"
    folder.mkdir(exist_ok=True)
    resize(image, size).save(folder / f"{name}.png")


def main():
    svg = ElementTree.parse(SOURCE).getroot()
    tile = Image.open(BytesIO(svg_to_bytes(svg_path=str(SOURCE)))).convert("RGBA")
    background = svg[0].attrib["fill"]
    square = Image.new("RGB", tile.size, background)
    square.paste(tile, mask=tile.getchannel("A"))
    resize(tile, 160).save(MOBILE / "assets/shellcat.png")
    tile.save(DESKTOP / "shellcat.ico", sizes=[(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 128, 256)])
    tile.save(DESKTOP / "shellcat.icns")

    for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        resize(tile, size).save(ANDROID / f"mipmap-{density}/ic_launcher.png")
    save_drawable("sterm_mark", tile, 384)

    svg.remove(svg[0])
    foreground = Image.open(BytesIO(svg_to_bytes(svg_string=ElementTree.tostring(svg, encoding="unicode"))))
    save_drawable("shellcat_foreground", foreground, 432)
    mask = foreground.getchannel("A")
    svg.remove(svg[0])
    eyes = Image.open(BytesIO(svg_to_bytes(svg_string=ElementTree.tostring(svg, encoding="unicode"))))
    mask.paste(0, mask=eyes.getchannel("A"))
    monochrome = Image.new("RGBA", foreground.size, "white")
    monochrome.putalpha(mask)
    save_drawable("shellcat_mono", monochrome, 432)

    for name, image in [("AppIcon.appiconset", square), ("LaunchImage.imageset", tile)]:
        folder = IOS / name
        for item in json.loads((folder / "Contents.json").read_text())["images"]:
            points = float(item.get("size", "96").split("x")[0])
            size = round(points * int(item["scale"].rstrip("x")))
            resize(image, size).save(folder / item["filename"])


if __name__ == "__main__":
    main()

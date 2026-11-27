"""Flattens the iOS app icons onto MapVot Deep teal and drops their alpha channel.

App Store Connect rejects app icons that have an alpha channel, and Flutter's renderer
always writes RGBA. Run after `flutter test tool/brand_icons.dart`. Needs Pillow.
"""

import pathlib

from PIL import Image

TEAL = (11, 100, 119)
folder = pathlib.Path(__file__).resolve().parent.parent / "ios/Runner/Assets.xcassets/AppIcon.appiconset"

for f in sorted(folder.glob("*.png")):
    img = Image.open(f).convert("RGBA")
    flat = Image.new("RGB", img.size, TEAL)
    flat.paste(img, mask=img.split()[3])
    flat.save(f)
    print(f.name, flat.size, flat.mode)

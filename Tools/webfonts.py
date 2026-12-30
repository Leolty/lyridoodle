#!/usr/bin/env python3
"""The six fancy faces for the project page: one weight each, Latin only."""
import pathlib
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

root = pathlib.Path(__file__).resolve().parent.parent
soft = {"SOFT": 100}
faces = {
    "butter": ("Fraunces", {"wght": 780, "WONK": 1, "opsz": 72, **soft}),
    "valentine": ("FrauncesItalic", {"wght": 700, "WONK": 1, "opsz": 72, **soft}),
    "fable": ("Berkshire", {}),
    "marquee": ("Limelight", {}),
    "opera": ("PlayfairItalic", {"wght": 800}),
    "gothic": ("GrenzeGotisch", {"wght": 700}),
    # For the names of the artists.
    "butter-by": ("FrauncesItalic", {"wght": 640, "WONK": 1, "opsz": 40, **soft}),
    "valentine-by": ("Fraunces", {"wght": 640, "WONK": 0, "opsz": 40, **soft}),
    "marquee-by": ("PlayfairItalic", {"wght": 640}),
}
for name, (source, axes) in faces.items():
    font = TTFont(root / f"App/Fonts/{source}.ttf")
    if "fvar" in font:
        known = {axis.axisTag for axis in font["fvar"].axes}
        font = instancer.instantiateVariableFont(font, {k: v for k, v in axes.items() if k in known})
    options = subset.Options(flavor="woff2", layout_features=["kern", "liga", "mark", "mkmk", "ccmp", "locl", "calt"])
    cutter = subset.Subsetter(options)
    cutter.populate(unicodes=[*range(0x20, 0x180), *range(0x2010, 0x2028), 0x2026, 0x20AC, 0x2122])
    cutter.subset(font)
    font.flavor = "woff2"
    font.save(root / f"docs/page/fonts/{name}.woff2")

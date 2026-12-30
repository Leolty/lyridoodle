# What the window of the disk image looks like. Used by dmgbuild in scripts/build.sh.
files = ["build/Lyridoodle.app"]
symlinks = {"Applications": "/Applications"}
background = "App/dmg-background.tiff"
window_rect = ((240, 240), (600, 400))
icon_locations = {"Lyridoodle.app": (160, 180), "Applications": (440, 180)}
icon_size = 128
text_size = 13

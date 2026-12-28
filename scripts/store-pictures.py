#!/usr/bin/env python3
"""The pictures on Google Play, from the screens the Test build workflow took (docs/play-store.md):

    python3 scripts/store-pictures.py <pictures>/store ../servera ../servera-ios

The second is a checkout of servera-build/servera with its web packages (the typeface), the third one of
servera-build/ios (the feature graphic). It needs Pillow and Google Chrome.
"""
import subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

if len(sys.argv) != 4:
    sys.exit(__doc__)
screens, servera, ios = (Path(p).resolve() for p in sys.argv[1:])
out = Path(__file__).resolve().parent.parent / "docs/play-store"
inter = servera / "web/node_modules/@fontsource-variable/inter/files/inter-latin-standard-normal.woff2"
chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# One idea each, the lead-in in grey and the point in white, as on the App Store.
pictures = {
    "phone": [
        ("map", "Your servers,", "in your pocket."),
        ("lock-screen", "Know the moment", "it breaks."),
        ("notifications", "Every deploy,", "as it happens."),
        ("logs", "Logs,", "live."),
        ("health", "Every service", "on one page."),
        ("state", "All well?", "One look."),
    ],
    "tablet": [
        ("map", "Your servers,", "wherever you are."),
        ("logs", "Logs,", "live."),
        ("health", "Every service", "on one page."),
        ("state", "All well?", "One look."),
    ],
}
# The picture, and in it the screen's width, its top, its corner, and the size of the words and where they begin.
shapes = {"phone": (1440, 2560, 900, 500, 72, 118, 150), "tablet": (2560, 1440, 1840, 330, 36, 104, 120)}


def page(kind, screen, lead, point):
    width, height, wide, top, corner, size, above = shapes[kind]
    line = " " if kind == "tablet" else "<br>"
    return f"""<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:Inter;src:url('{inter.as_uri()}');font-weight:100 900}}
html,body{{margin:0;width:{width}px;height:{height}px;background:#000;overflow:hidden}}
h1{{position:absolute;top:{above}px;width:100%;margin:0;text-align:center;font:700 {size}px/1.14 Inter;letter-spacing:-.028em;color:#f5f5f7}}
h1 span{{color:#86868b}}
img{{position:absolute;top:{top}px;left:{(width - wide) // 2}px;width:{wide}px;border-radius:{corner}px;box-shadow:0 0 0 16px #1c1c1e,0 0 0 19px #3a3a3c,0 60px 160px #ffffff1c}}
</style><h1><span>{lead}</span>{line}{point}</h1><img src="{screen.as_uri()}">"""


def without_carrier(screen, folder):
    """The lock screen names the emulator's phone company: the wallpaper under it is drawn over the name."""
    picture = Image.open(screen).convert("RGB")
    wide, high = picture.width // 4, picture.width // 9
    picture.paste(picture.crop((0, high, wide, high + 1)).resize((wide, high)), (0, 0))
    picture.save(folder / "screen.png")
    return folder / "screen.png"


def make(job):
    kind, number, (name, lead, point) = job
    width, height = shapes[kind][:2]
    with tempfile.TemporaryDirectory() as folder:
        html, shot = Path(folder) / "page.html", Path(folder) / "page.png"
        screen = screens / f"{kind}-{name}.png"
        html.write_text(page(kind, without_carrier(screen, Path(folder)) if name == "lock-screen" else screen, lead, point))
        subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1", "--allow-file-access-from-files", f"--user-data-dir={folder}/profile",
                        f"--window-size={width},{height}", f"--screenshot={shot}", html.as_uri()], check=True, capture_output=True, timeout=90)
        (out / kind).mkdir(parents=True, exist_ok=True)
        Image.open(shot).convert("RGB").save(out / kind / f"{number:02}-{name}.png", optimize=True)


out.mkdir(parents=True, exist_ok=True)
for kind in pictures:
    for old in (out / kind).glob("*.png"):
        old.unlink()
with ThreadPoolExecutor(6) as pool:
    list(pool.map(make, [(kind, number, one) for kind, all in pictures.items() for number, one in enumerate(all, 1)]))
Image.open(ios / "Servera/Assets.xcassets/AppIcon.appiconset/icon-1024.png").convert("RGBA").resize((512, 512), Image.LANCZOS).save(out / "icon-512.png", optimize=True)
subprocess.run([sys.executable, ios / "tools/store/hero.py", "--play", out / "feature-1024x500.png", inter], check=True)
for picture in sorted(out.rglob("*.png")):
    print(picture.relative_to(out), *Image.open(picture).size)

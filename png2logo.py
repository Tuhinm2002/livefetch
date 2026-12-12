#!/usr/bin/env python3
"""Convert an image (PNG/JPG) into a plain-text logo for livefetch.

Usage:
    python3 png2logo.py IMAGE [WIDTH] [--invert] [--install]

    WIDTH      characters wide (default 24, try 16-28)
    --invert   swap light/dark (use if the result looks like a negative)
    --install  write the result to ~/.config/livefetch/logo.txt
               (otherwise it is printed to the terminal)
"""
import os
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit(
        "Pillow is not installed. Install it with your package manager:\n"
        "  Arch:           sudo pacman -S python-pillow\n"
        "  Debian/Ubuntu:  sudo apt install python3-pil\n"
        "  Fedora:         sudo dnf install python3-pillow\n"
        "  openSUSE:       sudo zypper install python3-Pillow\n"
        "  Alpine:         sudo apk add py3-pillow"
    )

CHARS = " .:-=+*#%@"  # light -> dense


def convert(path, width, invert):
    img = Image.open(path).convert("RGBA")
    bg = Image.new("RGBA", img.size, (0, 0, 0, 255))  # transparent -> blank
    img = Image.alpha_composite(bg, img).convert("L")
    height = max(1, int(img.height / img.width * width * 0.5))  # cells are ~2x taller than wide
    img = img.resize((width, height))

    rows = []
    for y in range(height):
        row = ""
        for x in range(width):
            v = img.getpixel((x, y)) / 255
            if invert:
                v = 1 - v
            row += CHARS[int(v * (len(CHARS) - 1))]
        rows.append(row.rstrip())

    while rows and not rows[0].strip():
        rows.pop(0)
    while rows and not rows[-1].strip():
        rows.pop()
    return "\n".join(rows)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    if not args or "--help" in flags:
        sys.exit(__doc__)
    path = args[0]
    width = int(args[1]) if len(args) > 1 and args[1].isdigit() else 24
    if not os.path.isfile(path):
        sys.exit(f"File not found: {path}")

    art = convert(path, width, "--invert" in flags)
    if "--install" in flags:
        dest_dir = os.path.expanduser("~/.config/livefetch")
        os.makedirs(dest_dir, exist_ok=True)
        dest = os.path.join(dest_dir, "logo.txt")
        with open(dest, "w", encoding="utf-8") as f:
            f.write(art + "\n")
        print(art)
        print(f"\nSaved to {dest} ({len(art.splitlines())} lines). Restart livefetch to see it.")
    else:
        print(art)


if __name__ == "__main__":
    main()

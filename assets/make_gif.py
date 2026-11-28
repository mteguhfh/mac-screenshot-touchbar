#!/usr/bin/env python3
"""Render the README demo GIF for mac-screenshot-touchbar."""

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H = 900, 440
SCREEN = (24, 20, 876, 300)
BAR = (24, 320, 876, 416)
FRAME_MS = 70
FPS_HOLD = 3

BG = (9, 10, 12)
SCREEN_BG = (18, 19, 23)
SCREEN_LINE = (35, 37, 43)
PANEL = (27, 29, 34)
PANEL_LINE = (43, 46, 53)
BAR_BG = (0, 0, 0)
KEY_BG = (28, 29, 33)
ICON = (214, 216, 221)
TEXT = (230, 232, 236)
MUTED = (138, 142, 150)
GREEN = (126, 231, 135)
WHITE = (245, 246, 248)

BUTTONS_Y = 340
BUTTON_H = 56
CAMERA = (792, BUTTONS_Y, 848, BUTTONS_Y + BUTTON_H)
CAMERA_C = ((CAMERA[0] + CAMERA[2]) // 2, (CAMERA[1] + CAMERA[3]) // 2)

FONT_PATH = "/System/Library/Fonts/SFNS.ttf"
FALLBACK_FONT = "/System/Library/Fonts/Helvetica.ttc"


def font(size, weight=None):
    path = FONT_PATH if Path(FONT_PATH).exists() else FALLBACK_FONT
    face = ImageFont.truetype(path, size)
    if weight:
        try:
            face.set_variation_by_name(weight)
        except Exception:
            pass
    return face


F_SMALL = font(13)
F_LABEL = font(15, "Medium")
F_BODY = font(16)
F_BODY_STRONG = font(16, "Semibold")


def dashed_rect(draw, box, color, dash=7, gap=5, width=2):
    x0, y0, x1, y1 = box
    for x in range(int(x0), int(x1), dash + gap):
        draw.line((x, y0, min(x + dash, x1), y0), fill=color, width=width)
        draw.line((x, y1, min(x + dash, x1), y1), fill=color, width=width)
    for y in range(int(y0), int(y1), dash + gap):
        draw.line((x0, y, x0, min(y + dash, y1)), fill=color, width=width)
        draw.line((x1, y, x1, min(y + dash, y1)), fill=color, width=width)


def icon_sun(draw, cx, cy, r=6, color=ICON):
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=color, width=2)
    for i in range(8):
        a = i * math.pi / 4
        draw.line(
            (
                cx + math.cos(a) * (r + 5),
                cy - math.sin(a) * (r + 5),
                cx + math.cos(a) * (r + 10),
                cy - math.sin(a) * (r + 10),
            ),
            fill=color,
            width=2,
        )


def icon_speaker(draw, cx, cy, muted=False, color=ICON):
    body = [(cx - 10, cy - 4), (cx - 5, cy - 4), (cx + 1, cy - 10), (cx + 1, cy + 10), (cx - 5, cy + 4), (cx - 10, cy + 4)]
    draw.polygon(body, fill=color)
    if muted:
        draw.line((cx + 5, cy - 7, cx + 15, cy + 7), fill=color, width=2)
        draw.line((cx + 15, cy - 7, cx + 5, cy + 7), fill=color, width=2)
    else:
        for rr in (7, 12):
            draw.arc((cx + 1 - rr, cy - rr, cx + 1 + rr, cy + rr), -55, 55, fill=color, width=2)


def icon_chevron(draw, cx, cy, color=MUTED):
    draw.line((cx + 3, cy - 7, cx - 4, cy), fill=color, width=2)
    draw.line((cx - 4, cy, cx + 3, cy + 7), fill=color, width=2)


def icon_camera(draw, cx, cy, color=ICON):
    draw.rounded_rectangle((cx - 12, cy - 7, cx + 12, cy + 8), radius=3, outline=color, width=2)
    draw.rounded_rectangle((cx - 5, cy - 11, cx + 1, cy - 6), radius=1.5, fill=color)
    draw.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), outline=color, width=2)


def draw_button(draw, box, pressed=False):
    fill = WHITE if pressed else KEY_BG
    draw.rounded_rectangle(box, radius=10, fill=fill)


def screen_frame():
    bg = Image.new("RGBA", (W, H), BG + (255,))
    d = ImageDraw.Draw(bg, "RGBA")
    d.rounded_rectangle(SCREEN, radius=12, fill=SCREEN_BG, outline=SCREEN_LINE, width=1)

    win = (80, 54, 700, 262)
    d.rounded_rectangle(win, radius=8, fill=PANEL, outline=PANEL_LINE, width=1)
    for i, c in enumerate([(255, 95, 86), (255, 189, 46), (39, 201, 63)]):
        d.ellipse((96 + i * 16, 64, 106 + i * 16, 74), fill=c + (170,))
    d.rounded_rectangle((140, 60, 420, 78), radius=5, fill=(38, 41, 48))

    rows = [(100, 96, 640), (100, 122, 560), (100, 148, 600), (100, 174, 470), (100, 200, 520)]
    for x0, y, x1 in rows:
        d.rounded_rectangle((x0, y, x1, y + 8), radius=4, fill=(46, 49, 57))

    prev = (520, 96, 668, 232)
    d.rounded_rectangle(prev, radius=6, fill=(33, 36, 42), outline=(51, 55, 63))
    d.ellipse((588, 122, 602, 136), fill=(74, 80, 91))
    d.polygon([(534, 226), (578, 168), (606, 200), (626, 226)], fill=(48, 52, 60))
    d.polygon([(596, 226), (630, 178), (660, 226)], fill=(60, 65, 75))

    return bg, d


def touch_bar(img, d, pressed=False, ripple=0.0, alpha=0):
    d.rounded_rectangle(BAR, radius=14, fill=BAR_BG)
    d.rounded_rectangle((BAR[0], BAR[1], BAR[2], BAR[1] + 3), radius=2, fill=(38, 40, 46))

    draw_button(d, (52, BUTTONS_Y, 112, BUTTONS_Y + BUTTON_H))
    d.text((82, BUTTONS_Y + BUTTON_H / 2), "esc", font=F_LABEL, fill=MUTED, anchor="mm")

    for box in [(480, 508), (558, 586), (636, 664), (714, 742)]:
        draw_button(d, (box[0], BUTTONS_Y, box[0] + 56, BUTTONS_Y + BUTTON_H))
    draw_button(d, CAMERA, pressed=pressed)

    icon_chevron(d, 508, BUTTONS_Y + BUTTON_H // 2)
    icon_sun(d, 586, BUTTONS_Y + BUTTON_H // 2)
    icon_speaker(d, 664, BUTTONS_Y + BUTTON_H // 2)
    icon_speaker(d, 742, BUTTONS_Y + BUTTON_H // 2, muted=True)
    icon_camera(d, CAMERA_C[0], CAMERA_C[1], color=(11, 11, 12) if pressed else ICON)

    if ripple > 0 and alpha > 0:
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer, "RGBA")
        r = 14 + ripple * 30
        ld.ellipse(
            (CAMERA_C[0] - r, CAMERA_C[1] - r, CAMERA_C[0] + r, CAMERA_C[1] + r),
            outline=(255, 255, 255, int(alpha)),
            width=3,
        )
        img.alpha_composite(layer)


def toast(img, d, progress):
    """progress 0..1 slides the saved file notice in from the bottom."""
    if progress <= 0:
        return
    ease = 1 - (1 - progress) ** 3
    x0, y0, x1, y1 = 60, 232, 560, 282
    dy = int((1 - ease) * 16)
    box = (x0, y0 + dy, x1, y1 + dy)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer, "RGBA")
    ld.rounded_rectangle(box, radius=10, fill=(29, 32, 39, int(255 * ease)), outline=(47, 51, 60, int(255 * ease)))
    img.alpha_composite(layer)
    if ease < 0.5:
        return
    cy = (box[1] + box[3]) // 2
    icon_camera(d, x0 + 26, cy, color=GREEN)
    lead = "Saved to "
    d.text((x0 + 48, cy), lead, font=F_BODY, fill=TEXT, anchor="lm")
    lead_w = d.textlength(lead, font=F_BODY)
    d.text((x0 + 48 + lead_w, cy), "~/Pictures/Screenshots", font=F_BODY_STRONG, fill=GREEN, anchor="lm")


def selection(img, scale):
    if scale <= 0:
        return
    target = (300, 108, 640, 232)
    cx = (target[0] + target[2]) / 2
    cy = (target[1] + target[3]) / 2
    box = (
        cx + (target[0] - cx) * scale,
        cy + (target[1] - cy) * scale,
        cx + (target[2] - cx) * scale,
        cy + (target[3] - cy) * scale,
    )
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer, "RGBA")
    ld.rounded_rectangle(box, radius=2, fill=(255, 255, 255, 18))
    dashed_rect(ld, box, (245, 246, 248, 235))
    img.alpha_composite(layer)


def compose(pressed=False, ripple=0.0, ripple_alpha=0, sel=0.0, flash=0, toast_p=0.0):
    img, d = screen_frame()
    d.rounded_rectangle((30, 26, 178, 48), radius=6, fill=(26, 28, 33))
    d.text((40, 37), "Desktop", font=F_SMALL, fill=MUTED, anchor="lm")
    selection(img, sel)
    if flash:
        layer = Image.new("RGBA", (W, H), (255, 255, 255, 0))
        ld = ImageDraw.Draw(layer, "RGBA")
        ld.rounded_rectangle(SCREEN, radius=12, fill=(255, 255, 255, flash))
        img.alpha_composite(layer)
        d = ImageDraw.Draw(img, "RGBA")
    toast(img, d, toast_p)
    touch_bar(img, d, pressed=pressed, ripple=ripple, alpha=ripple_alpha)
    return img.convert("RGB")


def build():
    frames = []

    for _ in range(FPS_HOLD):
        frames.append(compose())

    for step in range(3):
        p = (step + 1) / 3
        frames.append(compose(pressed=True, ripple=p, ripple_alpha=int(200 * (1 - p) + 40)))

    for step in range(5):
        frames.append(compose(pressed=False, sel=0.25 + step * 0.19))

    frames.append(compose(sel=1.0, flash=110))

    for step in range(4):
        frames.append(compose(sel=1.0, toast_p=(step + 1) / 4))

    for step in range(6):
        frames.append(compose(sel=max(0.0, 1.0 - (step + 1) / 6), toast_p=1.0))

    return frames


def main():
    out = Path(__file__).resolve().parent / "touchbar-screenshot.gif"
    frames = build()
    palette_frames = [f.quantize(colors=64, method=Image.MEDIANCUT) for f in frames]
    palette_frames[0].save(
        out,
        save_all=True,
        append_images=palette_frames[1:],
        duration=FRAME_MS,
        loop=0,
        optimize=True,
        disposal=2,
    )
    size_kb = out.stat().st_size / 1024
    print(f"{out}  {len(frames)} frames  {size_kb:.0f} KB")


if __name__ == "__main__":
    main()

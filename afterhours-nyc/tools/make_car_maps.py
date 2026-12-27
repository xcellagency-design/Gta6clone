#!/usr/bin/env python3
"""Emissive maps for the cockpit and a fictional number plate -> assets/textures/pbr."""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
O = Path("assets/textures/pbr"); F = lambda s, w="SemiBold": ImageFont.truetype(next(str(p) for p in Path("assets/fonts").glob(f"*{w}*.ttf")), s)
W, H = 1400, 490
def dial(cx, cy, R, marks, sub, red, cap):
    d.ellipse((cx-R, cy-R, cx+R, cy+R), outline=(70, 74, 80), width=3); n = len(marks)-1
    for i in range(n*sub+1):
        v = i/(n*sub); a = math.radians(-130+260*v); s, c = math.sin(a), -math.cos(a); big = i % sub == 0; col = (255, 60, 30) if v >= red else (232, 234, 238); r0 = R*(.80 if big else .88); d.line((cx+s*r0, cy+c*r0, cx+s*R*.96, cy+c*R*.96), fill=col, width=7 if big else 3)
        if big: d.text((cx+s*R*.64, cy+c*R*.64), marks[i//sub], font=F(38), fill=col, anchor="mm")
    d.text((cx, cy+R*.44), cap, font=F(24), fill=(150, 156, 164), anchor="mm")
for name, title, miles, kr, red, kv in (("gauge", "VESPER", "42 187 mi", 8, .87, 8), ("gauge_v10", "V10", "1 214 mi", 10, .85, 11)):
    im = Image.new("RGB", (W, H), (0, 0, 0)); d = ImageDraw.Draw(im)
    dial(W*.215, H*.5, 222, [str(i) for i in range(kr+1)], 5, red, "x1000 r/min"); dial(W*.785, H*.5, 222, [str(i*20) for i in range(kv+1)], 4, 2, "MPH")
    d.text((W/2, 90), title, font=F(44), fill=(224, 158, 62), anchor="mm"); d.text((W/2, 250), miles, font=F(36), fill=(190, 196, 204), anchor="mm"); d.text((W/2, 300), "68 F   02:14", font=F(30), fill=(140, 146, 154), anchor="mm")
    for i, (n, c) in enumerate((("FUEL", (90, 200, 130)), ("TEMP", (90, 170, 220)))): x = W/2-110+i*120; d.rectangle((x, 380, x+100, 392), outline=(90, 94, 100), width=2); d.rectangle((x+3, 383, x+62, 389), fill=c); d.text((x+50, 416), n, font=F(22), fill=(150, 156, 164), anchor="mm")
    g = im.filter(ImageFilter.GaussianBlur(9)); im = Image.blend(im, Image.eval(g, lambda v: min(255, v*2)), .22); im.save(O/f"{name}.png", optimize=True)
im = Image.new("RGB", (512, 292), (8, 12, 18)); d = ImageDraw.Draw(im)
for i in range(-3, 9): d.line((i*70, -10, i*70+90, 310), fill=(38, 52, 68), width=7); d.line((-10, i*52, 530, i*52-60), fill=(38, 52, 68), width=7)
d.line((280, 300, 246, 150, 300, 20), fill=(224, 158, 62), width=12, joint="curve"); d.polygon([(262, 176), (246, 218), (262, 208), (278, 218)], fill=(240, 240, 244)); d.rectangle((0, 0, 512, 44), fill=(14, 18, 25)); d.text((18, 22), "N CENTRAL AV", font=F(28), fill=(230, 232, 236), anchor="lm"); d.text((494, 22), "0.4 mi", font=F(28), fill=(224, 158, 62), anchor="rm"); im.save(O/"screen.png", optimize=True)
im = Image.new("RGB", (512, 256), (222, 220, 210)); d = ImageDraw.Draw(im); d.rounded_rectangle((6, 6, 505, 249), 22, outline=(28, 46, 84), width=6); d.rectangle((14, 14, 497, 52), fill=(28, 46, 84)); d.text((256, 33), "LONG ISLAND", font=F(34), fill=(236, 226, 190), anchor="mm"); d.text((256, 146), "AHC 0214", font=F(142), fill=(24, 34, 62), anchor="mm"); d.text((256, 228), "AFTER HOURS", font=F(24), fill=(24, 34, 62), anchor="mm")
for x in (60, 452): d.ellipse((x-9, 66, x+9, 84), fill=(110, 110, 108))
im.save(O/"plate.png", optimize=True)

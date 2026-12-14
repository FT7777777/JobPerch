import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 2048; k = S / 1024
y, x = np.mgrid[0:S, 0:S].astype(np.float32) / S

def L(f):  # float 0..1 array -> L image
    return Image.fromarray((np.clip(f, 0, 1) * 255).astype(np.uint8), "L")
def solid(rgb, alpha):
    im = Image.new("RGBA", (S, S), rgb + (255,)); im.putalpha(alpha); return im
def rr(box, r):
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).rounded_rectangle([v * k for v in box], radius=r * k, fill=255); return m
def ell(cx, cy, r, fill=255, img=None):
    m = img or Image.new("L", (S, S), 0); ImageDraw.Draw(m).ellipse([(cx - r) * k, (cy - r) * k, (cx + r) * k, (cy + r) * k], fill=fill); return m

# 1. Background: macOS squircle-ish rounded square, deep ocean gradient (navy -> teal -> emerald)
t = np.clip(x * 0.45 + y * 0.75, 0, 1.2) / 1.2
stops = [(0.0, (8, 26, 78)), (0.45, (8, 92, 120)), (0.8, (12, 140, 120)), (1.0, (40, 185, 120))]
def ramp(t):
    out = np.zeros(t.shape + (3,), np.float32)
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        m = (t >= a) & (t <= b); f = ((t - a) / (b - a))[..., None]
        out[m] = (np.array(ca) + (np.array(cb) - np.array(ca)) * f)[m]
    return out
bgc = ramp(t)
glow = np.exp(-(((x - 0.72) ** 2 + (y - 0.22) ** 2) / 0.05))[..., None]      # soft light top-right
bgc = np.clip(bgc + glow * np.array([40, 90, 120]), 0, 255)
bg = Image.fromarray(bgc.astype(np.uint8), "RGB").convert("RGBA")
shape = rr((100, 100, 924, 924), 186)
icon = Image.new("RGBA", (S, S), (0, 0, 0, 0)); icon.paste(bg, (0, 0), shape)
# subtle inner top highlight on the tile
hl = ImageChops.multiply(rr((100, 100, 924, 924), 186), L(np.clip(0.16 - (y - 0.1) * 1.2, 0, 0.16)))
icon = Image.alpha_composite(icon, solid((255, 255, 255), hl))

# 2. Magnifier geometry
cx, cy, R = 455, 445, 215          # lens center/radius
rim = 44
a = math.radians(45)
hx0, hy0 = cx + (R + rim * 0.2) * math.cos(a), cy + (R + rim * 0.2) * math.sin(a)
hx1, hy1 = cx + (R + 205) * math.cos(a), cy + (R + 205) * math.sin(a)
def handle_mask(w):
    m = Image.new("L", (S, S), 0); d = ImageDraw.Draw(m)
    d.line([hx0 * k, hy0 * k, hx1 * k, hy1 * k], fill=255, width=int(w * k))
    ell(hx1, hy1, w / 2, img=m); return m

# soft drop shadow of the whole magnifier
sh = ell(cx, cy, R + rim / 2); sh = ImageChops.lighter(sh, handle_mask(86))
sh = sh.transform((S, S), Image.AFFINE, (1, 0, -18 * k, 0, 1, -26 * k)).filter(ImageFilter.GaussianBlur(28 * k))
icon = Image.alpha_composite(icon, solid((0, 15, 35), sh.point(lambda v: int(v * 0.55))))

# 3. Lens glass: blurred, brightened background inside the circle + a cool tint
lens = ell(cx, cy, R)
frost = icon.filter(ImageFilter.GaussianBlur(30 * k))
frost = Image.blend(frost, Image.new("RGBA", (S, S), (170, 240, 255, 255)), 0.34)
icon.paste(frost, (0, 0), lens)
# inner depth: darker toward the bottom of the lens
d_in = L(np.clip((y * 1024 - (cy - R)) / (2 * R), 0, 1) * 0.28)
icon = Image.alpha_composite(icon, solid((0, 40, 70), ImageChops.multiply(lens, d_in)))

# 4. House inside the lens (white) with a warm lit window and door
house = Image.new("L", (S, S), 0); dh = ImageDraw.Draw(house)
hx, hy = cx, cy + 10
roof = [((hx - 128) * k, (hy - 4) * k), (hx * k, (hy - 120) * k), ((hx + 128) * k, (hy - 4) * k)]
dh.line(roof, fill=255, width=int(38 * k), joint="curve")
for px, py in (roof[0], roof[2]): dh.ellipse([px - 19 * k, py - 19 * k, px + 19 * k, py + 19 * k], fill=255)
dh.rounded_rectangle([(hx - 88) * k, (hy - 26) * k, (hx + 88) * k, (hy + 112) * k], radius=18 * k, fill=255)
dh.rounded_rectangle([(hx + 52) * k, (hy - 112) * k, (hx + 80) * k, (hy - 50) * k], radius=6 * k, fill=255)  # chimney
hs = house.transform((S, S), Image.AFFINE, (1, 0, 0, 0, 1, -10 * k)).filter(ImageFilter.GaussianBlur(10 * k))
icon = Image.alpha_composite(icon, solid((0, 40, 70), hs.point(lambda v: int(v * 0.35))))
icon = Image.alpha_composite(icon, solid((255, 255, 255), house))
# warm window (with soft glow) and door
win = Image.new("L", (S, S), 0); dw = ImageDraw.Draw(win)
dw.rounded_rectangle([(hx - 62) * k, (hy + 8) * k, (hx - 8) * k, (hy + 58) * k], radius=8 * k, fill=255)
icon = Image.alpha_composite(icon, solid((255, 196, 80), win.filter(ImageFilter.GaussianBlur(16 * k)).point(lambda v: int(v * 0.6))))
wg = L(np.clip(1.0 - (y * 1024 - (hy + 8)) / 70, 0.55, 1))
winc = Image.fromarray(np.dstack([np.full((S, S), 255), (190 + 50 * np.clip(1 - (y * 1024 - (hy + 8)) / 50, 0, 1)), np.full((S, S), 70)]).astype(np.uint8), "RGB").convert("RGBA")
winc.putalpha(win); icon = Image.alpha_composite(icon, winc)
door = Image.new("L", (S, S), 0); ImageDraw.Draw(door).rounded_rectangle([(hx + 14) * k, (hy + 20) * k, (hx + 58) * k, (hy + 112) * k], radius=9 * k, fill=255)
icon = Image.alpha_composite(icon, solid((14, 110, 130), door))

# 5. Lens highlight (glassy arc top-left)
arc = Image.new("L", (S, S), 0); da = ImageDraw.Draw(arc)
da.arc([(cx - R + 26) * k, (cy - R + 26) * k, (cx + R - 26) * k, (cy + R - 26) * k], start=200, end=265, fill=255, width=int(18 * k))
icon = Image.alpha_composite(icon, solid((255, 255, 255), arc.filter(ImageFilter.GaussianBlur(3 * k)).point(lambda v: int(v * 0.75))))

# 6. Rim: white-to-mint gradient ring with a thin bright edge
ring = ImageChops.subtract(ell(cx, cy, R + rim / 2), ell(cx, cy, R - rim / 2))
ringc = Image.fromarray(np.dstack([
    255 - 60 * np.clip(y * 1.6 - 0.35, 0, 1), np.full((S, S), 255.0), 255 - 30 * np.clip(y * 1.6 - 0.35, 0, 1)]).astype(np.uint8), "RGB").convert("RGBA")
ringc.putalpha(ring); icon = Image.alpha_composite(icon, ringc)

# 7. Handle: rounded bar with a light-to-teal gradient along its width
hm = handle_mask(86)
hand = Image.fromarray(np.dstack([
    np.clip(235 - 120 * (x + y - 1.0), 120, 245), np.clip(250 - 60 * (x + y - 1.0), 190, 255), np.clip(250 - 40 * (x + y - 1.0), 200, 255)]).astype(np.uint8), "RGB").convert("RGBA")
hand.putalpha(hm); icon = Image.alpha_composite(icon, hand)
# collar where handle meets the rim
col = Image.new("L", (S, S), 0); dc = ImageDraw.Draw(col)
c0x, c0y = cx + (R + rim * 0.35) * math.cos(a), cy + (R + rim * 0.35) * math.sin(a)
c1x, c1y = cx + (R + 70) * math.cos(a), cy + (R + 70) * math.sin(a)
dc.line([c0x * k, c0y * k, c1x * k, c1y * k], fill=255, width=int(100 * k))
icon = Image.alpha_composite(icon, solid((255, 255, 255), col))

# 8. Sparkles (one bright, one small)
sp = Image.new("L", (S, S), 0); ds = ImageDraw.Draw(sp)
def star(sx, sy, r):
    pts = []
    for i in range(8):
        ang = math.pi / 4 * i - math.pi / 2; q = r if i % 2 == 0 else r * 0.26
        pts.append(((sx + q * math.cos(ang)) * k, (sy + q * math.sin(ang)) * k))
    ds.polygon(pts, fill=255)
star(760, 250, 52); star(820, 340, 22); star(250, 760, 18)
icon = Image.alpha_composite(icon, solid((180, 255, 220), sp.filter(ImageFilter.GaussianBlur(14 * k)).point(lambda v: int(v * 0.7))))
icon = Image.alpha_composite(icon, solid((240, 255, 245), sp))

# keep everything inside the tile
final = Image.new("RGBA", (S, S), (0, 0, 0, 0)); final.paste(icon, (0, 0), shape)
out = final.resize((1024, 1024), Image.LANCZOS)
out.save("/home/claude/icon/AppIcon-1024-v3.png")
out.resize((512, 512), Image.LANCZOS).save("/home/claude/icon/preview-v3.png")
# small-size check
small = Image.new("RGBA", (300, 90), (30, 30, 34, 255))
for i, sz in enumerate([64, 32, 16]):
    small.paste(out.resize((sz, sz), Image.LANCZOS), (10 + i * 100, (90 - sz) // 2), out.resize((sz, sz), Image.LANCZOS))
small.save("/home/claude/icon/small-v3.png")
print("done")

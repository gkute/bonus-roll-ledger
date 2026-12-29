# Draws the addon icon. Needs Python with Pillow:  python make_icon.py <output folder>
# Icon.tga goes into Media/ (the game reads it); logo-512.png is the CurseForge project image.
import sys, math
from PIL import Image, ImageDraw, ImageFilter

S = 2048  # master size; everything below is in master pixels

def vgrad(size, top, bottom):
    w, h = size
    img = Image.new("RGBA", size)
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        c = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(w):
            px[x, y] = c
    return img

def rounded_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return m

# background: near-black with a soft violet glow behind the die
bg = vgrad((S, S), (24, 22, 38), (11, 11, 17))
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse([S * 0.12, S * 0.10, S * 0.88, S * 0.86], fill=(140, 105, 245, 120))
glow = glow.filter(ImageFilter.GaussianBlur(S * 0.11))
bg = Image.alpha_composite(bg, glow)

# the die: a violet rounded square, tilted, five pips
D = int(S * 0.60)
die = Image.new("RGBA", (D, D), (0, 0, 0, 0))
face = vgrad((D, D), (190, 170, 255), (118, 86, 224))
die.paste(face, (0, 0), rounded_mask((D, D), int(D * 0.20)))
d = ImageDraw.Draw(die)
# a light rim on the top edge, a darker one below, for a little depth
rim = Image.new("RGBA", (D, D), (0, 0, 0, 0))
ImageDraw.Draw(rim).rounded_rectangle([0, 0, D - 1, D - 1], radius=int(D * 0.20), outline=(255, 255, 255, 90), width=int(D * 0.018))
die = Image.alpha_composite(die, rim)
d = ImageDraw.Draw(die)
r = D * 0.085
for cx, cy in [(0.27, 0.27), (0.73, 0.27), (0.5, 0.5), (0.27, 0.73), (0.73, 0.73)]:
    x, y = cx * D, cy * D
    d.ellipse([x - r, y - r + D * 0.012, x + r, y + r + D * 0.012], fill=(70, 48, 150, 110))  # soft shadow
    d.ellipse([x - r, y - r, x + r, y + r], fill=(250, 249, 255, 255))

pad = int(D * 0.25)
canvas = Image.new("RGBA", (D + 2 * pad, D + 2 * pad), (0, 0, 0, 0))
canvas.paste(die, (pad, pad), die)
canvas = canvas.rotate(12, resample=Image.BICUBIC)

shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
shadow.paste((0, 0, 0, 150), (0, 0), canvas.split()[3])
shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.022))

ox, oy = int(S * 0.44 - canvas.size[0] / 2), int(S * 0.45 - canvas.size[1] / 2)
img = bg.copy()
img.alpha_composite(shadow, (ox, oy + int(S * 0.03)))
img.alpha_composite(canvas, (ox, oy))

# the "recorded" badge: a green disc with a white tick, bottom right
B = int(S * 0.40)
bx, by = int(S * 0.555), int(S * 0.555)
badge = Image.new("RGBA", (S, S), (0, 0, 0, 0))
bd = ImageDraw.Draw(badge)
bd.ellipse([bx - S * 0.022, by - S * 0.022, bx + B + S * 0.022, by + B + S * 0.022], fill=(13, 13, 20, 255))  # ring in the background colour
disc = vgrad((B, B), (92, 232, 150), (38, 176, 100))
m = Image.new("L", (B, B), 0)
ImageDraw.Draw(m).ellipse([0, 0, B - 1, B - 1], fill=255)
badge.paste(disc, (bx, by), m)
bd = ImageDraw.Draw(badge)
pts = [(bx + B * 0.27, by + B * 0.53), (bx + B * 0.44, by + B * 0.69), (bx + B * 0.74, by + B * 0.34)]
w = int(B * 0.115)
bd.line(pts, fill=(255, 255, 255, 255), width=w, joint="curve")
for x, y in (pts[0], pts[2]):
    bd.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=(255, 255, 255, 255))
img = Image.alpha_composite(img, badge)

out = sys.argv[1]
img.convert("RGB").resize((512, 512), Image.LANCZOS).save(out + "/logo-512.png")
img.convert("RGB").resize((400, 400), Image.LANCZOS).save(out + "/logo-400.png")
small = img.resize((64, 64), Image.LANCZOS)
small.save(out + "/Icon.tga")                      # 32-bit, uncompressed, power of two: what the game reads
small.resize((256, 256), Image.NEAREST).convert("RGB").save(out + "/preview-64-enlarged.png")
img.resize((128, 128), Image.LANCZOS).convert("RGB").save(out + "/preview-128.png")
print("ok")

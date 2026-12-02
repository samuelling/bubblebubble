import math, random
from PIL import Image, ImageDraw
random.seed(11)
S = 2048
img = Image.new("RGB", (S, S), (185, 150, 107))
d = ImageDraw.Draw(img, "RGBA")
for _ in range(5200):
    x, y = random.uniform(0, S), random.uniform(0, S)
    a = random.uniform(-0.25, 0.25); l = random.uniform(10, 46)
    col = (120, 88, 52, 34) if random.random() < 0.5 else (228, 204, 166, 30)
    d.line([(x, y), (x + math.cos(a) * l, y + math.sin(a) * l)], fill=col, width=2)
cs = []
def place():
    if not cs:
        r = 46
        return (r + 70, r + 70, r)
    best, bs = None, 1e9
    for _ in range(90):
        p = random.choice(cs[-60:] if random.random() < 0.7 else cs)
        r = 26 + (random.random() ** 1.8) * 78
        gap = random.uniform(10, 20); a = random.uniform(0, math.tau)
        x = p[0] + math.cos(a) * (p[2] + r + gap); y = p[1] + math.sin(a) * (p[2] + r + gap)
        if x - r < 56 or y - r < 56: continue
        if any((c[0]-x)**2 + (c[1]-y)**2 < (c[2] + r + 8)**2 for c in cs): continue
        s = math.hypot(x, y) + random.uniform(0, 110)
        if s < bs: bs, best = s, (x, y, r)
    return best
while True:
    c = place()
    if c is None or math.hypot(c[0], c[1]) > 1560: break
    cs.append(c)
for (cx, cy, r) in cs:
    a0 = -math.pi/2 + random.uniform(-0.6, 0.6); sw = math.tau + random.uniform(0.15, 0.65)
    w1, w2 = random.uniform(-0.04, 0.04), random.uniform(-0.03, 0.03)
    p1, p2 = random.uniform(0, math.tau), random.uniform(0, math.tau)
    dr = random.uniform(-0.07, 0.07) * r
    n = max(40, int(sw * r / 4)); pts = []
    for i in range(n + 1):
        u = i / n; a = a0 - u * sw
        rr = r * (1 + w1 * math.sin(a + p1) + w2 * math.sin(2 * a + p2)) + dr * u
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    alpha = random.randint(150, 215)
    d.line(pts, fill=(48, 44, 42, alpha), width=random.choice([8, 9, 10]), joint="curve")
img = img.resize((1024, 1024), Image.LANCZOS)
out = "bubblebubble/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
img.save(out)
print(len(cs), "circles", img.mode, img.size)

# Makes icon.png, icon.ico and icon.icns.  Run: tkpy assets/make_icon.py
import math, pathlib
from PIL import Image, ImageDraw
here = pathlib.Path(__file__).parent
S = 2048
im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
d.rounded_rectangle([S*.09, S*.09, S*.91, S*.91], radius=S*.19, fill="#1F6FEB")
cx, cy = S*.40, S*.38
for a in (135, 180, 225, 270, 315):
    r = math.radians(a)
    p = [(cx + math.cos(r)*S*k, cy + math.sin(r)*S*k) for k in (.09, .19)]
    d.line(p, fill="white", width=int(S*.04))
    for x, y in p: d.ellipse([x-S*.02, y-S*.02, x+S*.02, y+S*.02], fill="white")
u = S*.030
d.polygon([(cx+x*u, cy+y*u) for x, y in [(0,0),(0,13.5),(3.1,10.6),(5.3,15.6),(7.8,14.5),(5.6,9.6),(9.8,9.6)]], fill="white")
im = im.resize((1024, 1024), Image.LANCZOS)
im.save(here/"icon.png")
im.save(here/"icon.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
im.save(here/"icon.icns")

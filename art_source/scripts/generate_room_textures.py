"""Generate the original, seamless room surface textures (NumPy and Pillow)."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
import math

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "godot/assets/versailles/refined"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(1919)


def noise(x, y, nx, ny):
    grid = rng.random((ny, nx))
    px, py = (x % 1) * nx, (y % 1) * ny
    ix, iy = px.astype(int), py.astype(int)
    tx, ty = px - ix, py - iy
    tx, ty = tx*tx*(3-2*tx), ty*ty*(3-2*ty)
    return ((1-tx)*(1-ty)*grid[iy % ny, ix % nx]
            + tx*(1-ty)*grid[iy % ny, (ix+1) % nx]
            + (1-tx)*ty*grid[(iy+1) % ny, ix % nx]
            + tx*ty*grid[(iy+1) % ny, (ix+1) % nx])


def save(name, rgb):
    Image.fromarray(np.uint8(np.clip(rgb, 0, 255))).save(OUT / name, optimize=True)


n = 1024
y, x = np.mgrid[0:n, 0:n].astype(float) / n
warp = x + 0.012*(noise(x, y, 7, 4)-0.5) + 0.004*np.sin(2*np.pi*(y*3+x*2))
growth = noise(warp, y, 95, 5)-0.5
fibers = noise(warp, y, 410, 23)-0.5
broad = noise(warp, y, 19, 3)-0.5
pores = np.maximum(0, noise(warp, y, 500, 60)-0.72)
board = np.floor(x*6).astype(int)
board_tone = np.array([-2, 3, 0, -4, 2, 1])[board]
edge = np.minimum((x*6) % 1, 1-(x*6) % 1)
tone = 10*growth + 7*fibers + 9*broad - 13*pores + board_tone - 5*np.exp(-edge*160)
wood = np.stack([112+tone*1.1, 76+tone*0.86, 51+tone*0.65], axis=-1)
save("walnut_vertical.png", wood)
Image.open(OUT / "walnut_vertical.png").transpose(Image.Transpose.ROTATE_90).save(
    OUT / "walnut_horizontal.png", optimize=True)

n = 512
y, x = np.mgrid[0:n, 0:n].astype(float) / n
grain = (noise(x, y, 110, 110)-0.5)*2 + (noise(x, y, 14, 14)-0.5)*3
save("warm_plaster.png", np.stack([177+grain, 160+grain, 133+grain], axis=-1))

# A hazy daylight view with irregular distant hills and thin cloud bands.
sky = np.zeros((n, n, 3))
for channel, (top, horizon) in enumerate(((143, 207), (173, 207), (191, 195))):
    sky[:, :, channel] = top+(horizon-top)*np.minimum(y/0.70, 1)
cloud = (0.55*noise(x, y, 5, 23) + 0.30*noise(x, y, 12, 41)
         + 0.15*noise(x, y, 25, 68))
cloud = np.clip((cloud-0.42)*2.1, 0, 1)*(1-np.minimum(y/0.78, 1))
sky += cloud[:, :, None]*np.array((19, 17, 13))
for level, color, frequency in ((0.73, (174, 182, 170), 5),
                                (0.82, (153, 167, 153), 8),
                                (0.91, (135, 153, 138), 13)):
    horizon = (level + 0.028*(noise(x, y*0, frequency, 2)-0.5)
               + 0.012*(noise(x, y*0, frequency*4, 2)-0.5))
    haze = np.clip((y-horizon)*90, 0, 1)
    detail = (noise(x, y, 55, 75)-0.5)*5
    for channel in range(3):
        sky[:, :, channel] = sky[:, :, channel]*(1-haze) + (color[channel]+detail)*haze
save("daylight.png", sky)

# Four fictional paintings, composed at the same hanging size.
for variant in range(4):
    w, h = 384, 512
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    xx, yy = xx/w, yy/h
    palettes = [
        ((122, 147, 156), (203, 180, 145), (85, 111, 104), (56, 76, 65)),
        ((147, 153, 153), (205, 180, 145), (117, 118, 94), (73, 83, 68)),
        ((124, 145, 159), (192, 175, 149), (88, 108, 114), (57, 78, 80)),
        ((150, 151, 142), (207, 183, 147), (115, 115, 93), (72, 83, 67)),
    ]
    top, horizon, distance, foreground = palettes[variant]
    rgb = np.stack([top[c]+(horizon[c]-top[c])*np.minimum(yy/0.55, 1)
                    for c in range(3)], axis=-1)
    rgb += ((noise(xx, yy, 9, 18)-0.5)*7)[:, :, None]
    canvas = Image.fromarray(np.uint8(np.clip(rgb, 0, 255)))
    draw = ImageDraw.Draw(canvas)
    for layer in range(3):
        points = []
        for i in range(w+1):
            u = i/w
            v = (0.45+layer*0.13 + 0.035*math.sin(u*(7+variant*2)+layer*2)
                 + 0.015*math.sin(u*19+variant))
            points.append((i, int(v*h)))
        color = distance if layer == 0 else tuple(
            round(distance[c]*(1-layer/2)+foreground[c]*layer/2) for c in range(3))
        draw.polygon(points+[(w, h), (0, h)], fill=color)
    if variant in (0, 2):
        # A river valley and a distant group of trees.
        points = [(int(w*(0.50+0.07*math.sin(t*5+variant))), int(h*t))
                  for t in np.linspace(0.65, 1, 50)]
        draw.polygon(points+[(w*0.72, h), (w*0.52, h*0.72)], fill=(124, 144, 143))
    else:
        # A quiet architectural study with an irregular roofline.
        left, base = int(w*(0.20 if variant == 1 else 0.42)), int(h*0.76)
        draw.rectangle((left, base-58, left+100, base), fill=(157, 126, 91))
        draw.polygon([(left-8, base-58), (left+48, base-87), (left+108, base-58)], fill=(89, 78, 66))
        for col in range(4):
            draw.rectangle((left+11+col*23, base-41, left+18+col*23, base-27), fill=(85, 86, 73))
    pixels = np.asarray(canvas).astype(float)
    pixels += ((noise(xx, yy, 190, 240)-0.5)*5)[:, :, None]
    save("painting_%d.png" % variant, pixels)

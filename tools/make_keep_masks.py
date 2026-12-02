#!/usr/bin/env python3
"""Робить маски «не перефарбовувати» (обличчя, шкіра) для персонажів, яких перефарбовує bazaar.gd (_tint_model).
Маска = трикутники моделі, більшість текселів яких мають колір шкіри + овал обличчя (очі, брови, вуса, щоки).
Запуск з папки проєкту:  python3 tools/make_keep_masks.py   (потрібні numpy і Pillow)"""
import json, struct, sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC = {  # ім'я: (glb, текстура)
    "bz_seller_bread": ("assets/models/bazaar/bz_seller_bread.glb", "assets/models/bazaar/bz_seller_bread_texture_0.png"),
    "bz_seller_m1": ("assets/models/bazaar/bz_seller_m1.glb", "assets/models/bazaar/bz_seller_m1_texture_0.png"),
    "bz_seller_w2": ("assets/models/bazaar/bz_seller_w2.glb", "assets/models/bazaar/bz_seller_w2_texture_0.png"),
    "bz_seller_girl": ("assets/models/bazaar/bz_seller_girl.glb", "assets/models/bazaar/bz_seller_girl_Image_0.png"),
    "verka": ("assets/models/verka.glb", "assets/models/verka_texture_0.jpg"),
    "vakula": ("assets/models/vakula.glb", "assets/models/vakula_texture_0.jpg"),
    "tymofii": ("assets/models/tymofii.glb", "assets/models/tymofii_texture_0.jpg"),
}
OUT = "assets/models/keep/%s.png"
N = 1024


def load_glb(path):
    d = open(path, "rb").read()
    l = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + l]); b = d[20 + l + 8:]
    def acc(i):
        a = j["accessors"][i]; bv = j["bufferViews"][a["bufferView"]]
        ct = {5126: "f4", 5123: "u2", 5125: "u4"}[a["componentType"]]
        nc = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        o = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(b, dtype=ct, count=a["count"] * nc, offset=o).reshape(-1, nc)
    P, UV, I = [], [], []
    base = 0
    for m in j["meshes"]:
        for p in m["primitives"]:
            pos = acc(p["attributes"]["POSITION"]); uv = acc(p["attributes"]["TEXCOORD_0"])
            idx = acc(p["indices"]).reshape(-1, 3) if "indices" in p else np.arange(len(pos)).reshape(-1, 3)
            P.append(pos); UV.append(uv); I.append(idx + base); base += len(pos)
    return np.concatenate(P), np.concatenate(UV), np.concatenate(I)


def sm(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def rgb2hsv(c):
    mx = c.max(-1); mn = c.min(-1); d = mx - mn; r, g, b = c[..., 0], c[..., 1], c[..., 2]
    hr = np.where(mx == r, ((g - b) / (d + 1e-10)) % 6, np.where(mx == g, (b - r) / (d + 1e-10) + 2, (r - g) / (d + 1e-10) + 4))
    return np.stack([np.where(d > 1e-6, hr / 6, 0), d / (mx + 1e-10), mx], -1)


def is_skin(c):
    h = rgb2hsv(c); hd = np.minimum(h[..., 0], 1 - h[..., 0])
    return (h[..., 0] > 0.015) & (h[..., 0] < 0.085) & (h[..., 1] > 0.2) & (h[..., 1] < 0.65) & (h[..., 2] > 0.45)


def build(name):
    glb, tex = SRC[name]
    P, UV, I = load_glb(glb)
    im = np.asarray(Image.open(tex).convert("RGB")) / 255.0
    H = im.shape[0]
    rng = np.random.default_rng(1)
    w = rng.dirichlet([1, 1, 1], size=24)
    tri_uv = UV[I]                       # (T,3,2)
    pts = np.einsum("sk,tkc->tsc", w, tri_uv)  # (T,S,2)
    px = np.clip((pts * (H - 1)).astype(int), 0, H - 1)
    col = im[px[..., 1], px[..., 0]]
    frac = is_skin(col).mean(1)
    keep = frac >= 0.6
    # овал обличчя: голова = верхні 25% зросту; перед визначаємо за положенням шкіри
    y = P[:, 1]; ymin, ymax = y.min(), y.max(); hh = ymax - ymin
    cen = P[I].mean(1)
    head = cen[:, 1] > ymax - 0.25 * hh
    xc = (cen[head][:, 0].min() + cen[head][:, 0].max()) / 2
    zc = cen[head][:, 2].mean()
    sk_z = cen[head & keep][:, 2].mean() - zc
    front = 1.0 if sk_z > 0 else -1.0
    fy = ymax - 0.135 * hh               # центр обличчя (рівень очей-носа)
    ell = head & (((cen[:, 0] - xc) / (0.075 * hh)) ** 2 + ((cen[:, 1] - fy) / (0.085 * hh)) ** 2 < 1.0) & ((cen[:, 2] - zc) * front > 0)
    sel = keep | ell
    img = Image.new("L", (N, N), 0); dr = ImageDraw.Draw(img)
    for t in np.where(sel)[0]:
        dr.polygon([tuple((tri_uv[t][k] * (N - 1)).tolist()) for k in range(3)], fill=255)
    img = img.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1.0))
    os.makedirs(os.path.dirname(OUT % name), exist_ok=True)
    img.save(OUT % name)
    print(name, "front", front, "skin tris", int(keep.sum()), "face-oval tris", int((ell & ~keep).sum()), "of", len(I))


if __name__ == "__main__":
    for n in (sys.argv[1:] or SRC):
        build(n)

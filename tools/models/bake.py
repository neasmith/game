"""Делает лёгкую копию модели: склеивает швы, упрощает геометрию, заново
раскладывает UV и переносит цвет с тяжёлой модели в новую текстуру.

bake.py in.glb out.glb target_tris tex_size
"""
import sys
import numpy as np
import trimesh
import meshoptimizer as mo
import xatlas
from scipy.spatial import cKDTree
from PIL import Image

src, dst, target, size = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
sc = trimesh.load(src)
hi = list(sc.geometry.values())[0]
tex = np.asarray(hi.visual.material.baseColorTexture.convert("RGB")).astype(np.float32) / 255.0
th, tw = tex.shape[:2]


def sample(uv):
    x = uv[:, 0] * (tw - 1)
    y = (1.0 - uv[:, 1]) * (th - 1)
    x0 = np.clip(np.floor(x).astype(int), 0, tw - 2)
    y0 = np.clip(np.floor(y).astype(int), 0, th - 2)
    fx = (x - x0)[:, None]
    fy = (y - y0)[:, None]
    c = (tex[y0, x0] * (1 - fx) * (1 - fy) + tex[y0, x0 + 1] * fx * (1 - fy)
         + tex[y0 + 1, x0] * (1 - fx) * fy + tex[y0 + 1, x0 + 1] * fx * fy)
    return c


# Цвет в точках тяжёлой модели: вершины и центры треугольников (гуще, точнее).
hv = hi.vertices
huv = hi.visual.uv
pts = [hv, hv[hi.faces].mean(axis=1)]
cols = [sample(huv), sample(huv[hi.faces].mean(axis=1))]
tree = cKDTree(np.vstack(pts))
tree_col = np.vstack(cols)

# Геометрия без швов: вершины с одинаковым положением склеиваются.
weld = trimesh.Trimesh(hv.copy(), hi.faces.copy(), process=True)
weld.merge_vertices()
pos = np.ascontiguousarray(weld.vertices, dtype=np.float32)
idx = np.ascontiguousarray(weld.faces.reshape(-1), dtype=np.uint32)
out = np.zeros_like(idx)
n = mo.simplify(out, idx, pos, target_index_count=target * 3, target_error=0.5)
f = out[:n].reshape(-1, 3)
used = np.unique(f)
remap = np.full(len(pos), -1)
remap[used] = np.arange(len(used))
lo_v = pos[used].astype(np.float64)
lo_f = remap[f]
print(f"{src}: {len(hi.faces)} -> {len(lo_f)} tris")

# Новая раскладка UV.
vmap, faces_uv, uvs = xatlas.parametrize(lo_v.astype(np.float32), lo_f.astype(np.uint32))
v2 = lo_v[vmap]

# Запекание: для каждого пикселя треугольника в UV — точка на лёгкой модели,
# ближайшая точка тяжёлой — её цвет.
img = np.zeros((size, size, 3), np.float32)
mask = np.zeros((size, size), bool)
for tri in faces_uv:
    t_uv = uvs[tri] * (size - 1)
    t_p = v2[tri]
    mn = np.floor(t_uv.min(axis=0)).astype(int)
    mx = np.ceil(t_uv.max(axis=0)).astype(int)
    xs, ys = np.meshgrid(np.arange(mn[0], mx[0] + 1), np.arange(mn[1], mx[1] + 1))
    P = np.stack([xs.ravel() + 0.5, ys.ravel() + 0.5], axis=1)
    a, b, c = t_uv
    v0, v1 = b - a, c - a
    d = v0[0] * v1[1] - v1[0] * v0[1]
    if abs(d) < 1e-12:
        continue
    w = P - a
    l1 = (w[:, 0] * v1[1] - v1[0] * w[:, 1]) / d
    l2 = (v0[0] * w[:, 1] - w[:, 0] * v0[1]) / d
    l0 = 1 - l1 - l2
    eps = -0.02
    inside = (l0 >= eps) & (l1 >= eps) & (l2 >= eps)
    if not inside.any():
        continue
    bc = np.stack([l0, l1, l2], axis=1)[inside]
    world = bc @ t_p
    _, nn = tree.query(world, k=3)
    col = tree_col[nn].mean(axis=1)
    px = np.clip(xs.ravel()[inside], 0, size - 1)
    py = np.clip(ys.ravel()[inside], 0, size - 1)
    img[py, px] = col
    mask[py, px] = True

# Расширяем острова на несколько пикселей, чтобы на швах не было чёрных полос.
for _ in range(6):
    grown = img.copy()
    gmask = mask.copy()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        sh_img = np.roll(np.roll(img, dy, axis=0), dx, axis=1)
        sh_mask = np.roll(np.roll(mask, dy, axis=0), dx, axis=1)
        fill = sh_mask & ~gmask
        grown[fill] = sh_img[fill]
        gmask |= fill
    img, mask = grown, gmask

texture = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)[::-1])
# xatlas даёт v вверх, картинка — сверху вниз: отражаем по вертикали, а UV — нет.
mesh = trimesh.Trimesh(v2, faces_uv, process=False,
                       visual=trimesh.visual.TextureVisuals(uv=uvs, material=trimesh.visual.material.PBRMaterial(baseColorTexture=texture, roughnessFactor=0.9, metallicFactor=0.0)))
mesh.export(dst)
print("saved", dst, len(v2), "verts")

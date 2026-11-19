"""Animated crowd model: bakes a skinned walk cycle into a texture.

A crowd of hundreds is drawn with one MultiMesh, and a MultiMesh cannot play
skeletal animation. So the walk is baked ahead of time: for every frame of the
cycle we store the position and normal of every vertex in a float texture
(a "vertex animation texture"). The shader reads the row for the current
frame, so each person walks without any bones at run time.

vat.py in.glb out_dir name clips target_tris tex_size [frames] [height]

clips: comma-separated clip names, e.g. "Walking,Running". Every clip is one
loop of `frames` frames; the first clip's first frame is the shape that gets
simplified and textured.

Writes into out_dir:
  <name>.glb       light static mesh (first frame), new UVs, baked colour
                   texture; UV2.x points at the vertex column in the
                   animation texture
  <name>_vat.bin   header (int32 width, int32 frames, int32 clips) + float16
                   RGBA rows: positions of clip c frame f at row c*F + f,
                   normals at row (C + c)*F + f
"""
import json
import struct
import sys
from io import BytesIO

import meshoptimizer as mo
import numpy as np
import trimesh
import xatlas
from PIL import Image
from scipy.spatial import cKDTree

src, out_dir, name = sys.argv[1], sys.argv[2], sys.argv[3]
clips = sys.argv[4].split(",")
target, size = int(sys.argv[5]), int(sys.argv[6])
frames = int(sys.argv[7]) if len(sys.argv) > 7 else 24
height = float(sys.argv[8]) if len(sys.argv) > 8 else 1.0

# --- glTF reading -----------------------------------------------------------
data = open(src, "rb").read()
jlen = struct.unpack("<I", data[12:16])[0]
gl = json.loads(data[20:20 + jlen])
blob = data[20 + jlen + 8:]
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
DT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}


def acc(i):
    a = gl["accessors"][i]
    bv = gl["bufferViews"][a["bufferView"]]
    n, c = a["count"], NCOMP[a["type"]]
    dt = np.dtype(DT[a["componentType"]])
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride", 0) or c * dt.itemsize
    raw = np.frombuffer(blob, np.uint8, count=stride * (n - 1) + c * dt.itemsize, offset=off)
    rows = np.lib.stride_tricks.as_strided(raw, (n, c * dt.itemsize), (stride, 1))
    out = np.ascontiguousarray(rows).view(dt).reshape(n, c)
    if a.get("normalized"):
        out = out.astype(np.float32) / np.iinfo(dt).max
    return out


prim = gl["meshes"][0]["primitives"][0]
at = prim["attributes"]
P = acc(at["POSITION"]).astype(np.float64)
UV = acc(at["TEXCOORD_0"]).astype(np.float64)
JNT = acc(at["JOINTS_0"]).astype(np.int64)
WGT = acc(at["WEIGHTS_0"]).astype(np.float64)
WGT /= WGT.sum(axis=1, keepdims=True)
F_HI = acc(prim["indices"]).reshape(-1, 3).astype(np.int64)
img_info = gl["images"][gl["materials"][prim["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
bv = gl["bufferViews"][img_info["bufferView"]]
tex_img = Image.open(BytesIO(blob[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]])).convert("RGB")
tex = np.asarray(tex_img).astype(np.float32) / 255.0
skin = gl["skins"][0]
IBM = acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(np.float64)
joints = skin["joints"]

nodes = gl["nodes"]
parent = {}
for i, n in enumerate(nodes):
    for c in n.get("children", []):
        parent[c] = i


def quat_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def trs(t, r, s):
    m = np.eye(4)
    m[:3, :3] = quat_mat(r) * np.asarray(s)
    m[:3, 3] = t
    return m


def load_clip(clip):
    anim = next(a for a in gl["animations"] if a.get("name") == clip)
    tr = {}
    dur = 0.0
    for ch in anim["channels"]:
        smp = anim["samplers"][ch["sampler"]]
        tms = acc(smp["input"])[:, 0].astype(np.float64)
        tr[(ch["target"]["node"], ch["target"]["path"])] = (tms, acc(smp["output"]).astype(np.float64))
        dur = max(dur, tms[-1])
    return tr, dur


tracks = {}


def sample(track, t, path):
    times, vals = track
    if t <= times[0]:
        return vals[0]
    if t >= times[-1]:
        return vals[-1]
    k = np.searchsorted(times, t) - 1
    f = (t - times[k]) / (times[k + 1] - times[k])
    a, b = vals[k], vals[k + 1]
    if path == "rotation":
        if np.dot(a, b) < 0:
            b = -b
        q = a * (1 - f) + b * f
        return q / np.linalg.norm(q)
    return a * (1 - f) + b * f


def pose(t):
    local = []
    for i, n in enumerate(nodes):
        tt = n.get("translation", [0, 0, 0])
        rr = n.get("rotation", [0, 0, 0, 1])
        ss = n.get("scale", [1, 1, 1])
        if (i, "translation") in tracks:
            tt = sample(tracks[(i, "translation")], t, "translation")
        if (i, "rotation") in tracks:
            rr = sample(tracks[(i, "rotation")], t, "rotation")
        if (i, "scale") in tracks:
            ss = sample(tracks[(i, "scale")], t, "scale")
        local.append(trs(tt, rr, ss))
    glob = [None] * len(nodes)

    def g(i):
        if glob[i] is None:
            glob[i] = local[i] if i not in parent else g(parent[i]) @ local[i]
        return glob[i]

    for i in range(len(nodes)):
        g(i)
    return glob


def skinned(t):
    glob = pose(t)
    J = np.stack([glob[j] @ IBM[k] for k, j in enumerate(joints)])  # (24,4,4)
    ph = np.c_[P, np.ones(len(P))]
    out = np.zeros((len(P), 3))
    for k in range(JNT.shape[1]):
        M = J[JNT[:, k]]
        out += WGT[:, k:k + 1] * np.einsum("nij,nj->ni", M, ph)[:, :3]
    return out


# One loop of each clip. Any steady drift of the hips (root motion) is removed,
# so the figure moves on the spot and the game moves it.
hips = joints[0]
loops = []
for clip in clips:
    tracks, duration = load_clip(clip)
    times = np.arange(frames) * duration / frames
    posed = np.stack([skinned(t) for t in times])  # (F, N, 3)
    hip_xz = np.stack([pose(t)[hips][[0, 2], 3] for t in list(times) + [duration]])
    drift = (hip_xz[-1] - hip_xz[0]) / duration
    posed[:, :, 0] -= (times * drift[0])[:, None]
    posed[:, :, 2] -= (times * drift[1])[:, None]
    print(f"{clip}: {duration:.3f} s, hips drift {drift} per s")
    loops.append(posed)
posed = np.concatenate(loops)  # (C*F, N, 3)
C = len(clips)

# Normalise: feet on the ground, centred, given height (standing first frame).
lo_y = posed[:, :, 1].min()
hi_y = posed[0, :, 1].max()
k = height / (hi_y - lo_y)
cx, cz = posed[0, :, 0].mean(), posed[0, :, 2].mean()
posed[:, :, 0] = (posed[:, :, 0] - cx) * k
posed[:, :, 1] = (posed[:, :, 1] - lo_y) * k
posed[:, :, 2] = (posed[:, :, 2] - cz) * k

# --- reduce (frame 0 as the shape) -----------------------------------------
rest = posed[0]
# Weld UV seams in bind space, but only between vertices with the same skin:
# a cloak vertex touching the arm must not end up following the arm.
skin_key = np.zeros((len(P), 4), np.int64)
order = np.argsort(-WGT, axis=1)
skin_key[:, :2] = np.take_along_axis(JNT, order[:, :2], axis=1)
skin_key[:, 2:] = np.round(np.take_along_axis(WGT, order[:, :2], axis=1) * 8)
key = np.c_[np.round(P / (np.abs(P).max() * 1e-5)).astype(np.int64), skin_key]
_, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
inv = inv.reshape(-1)
wf = inv[F_HI]
wpos = np.ascontiguousarray(rest[first], dtype=np.float32)
idx = np.ascontiguousarray(wf.reshape(-1), dtype=np.uint32)
out = np.zeros_like(idx)
n = mo.simplify(out, idx, wpos, target_index_count=target * 3, target_error=0.5)
f = out[:n].reshape(-1, 3)
used = np.unique(f)
remap = np.full(len(wpos), -1)
remap[used] = np.arange(len(used))
lo_f = remap[f]
orig_of_lo = first[used]  # an original vertex for every light vertex
print(f"{src}: {len(F_HI)} -> {len(lo_f)} tris")

vmap, faces_uv, uvs = xatlas.parametrize(rest[orig_of_lo].astype(np.float32), lo_f.astype(np.uint32))
final_orig = orig_of_lo[vmap]
V = len(vmap)


def smooth_normals(pos, faces):
    fn = np.cross(pos[faces[:, 1]] - pos[faces[:, 0]], pos[faces[:, 2]] - pos[faces[:, 0]])
    nrm = np.zeros_like(pos)
    for c in range(3):
        np.add.at(nrm, faces[:, c], fn)
    return nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-12)


# Animation texture: per frame, positions of the light vertices, smooth normals
# from the light (welded) mesh so lighting matches the shape the player sees.
vat_pos = np.zeros((C * frames, V, 4), np.float32)
vat_nrm = np.zeros((C * frames, V, 4), np.float32)
for fi in range(C * frames):
    lp = posed[fi][orig_of_lo]
    ln = smooth_normals(lp, lo_f)
    vat_pos[fi, :, :3] = lp[vmap]
    vat_pos[fi, :, 3] = 1.0
    vat_nrm[fi, :, :3] = ln[vmap]

# --- bake colour onto new UVs (as in bake.py, in the rest pose) -----------
th, tw = tex.shape[:2]


def tex_at(uv):
    x = np.clip(uv[:, 0] % 1.0, 0, 1) * (tw - 1)
    # Raw glTF UVs: v already runs from the top of the image down.
    y = np.clip(uv[:, 1] % 1.0, 0, 1) * (th - 1)
    x0 = np.clip(np.floor(x).astype(int), 0, tw - 2)
    y0 = np.clip(np.floor(y).astype(int), 0, th - 2)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    return (tex[y0, x0] * (1 - fx) * (1 - fy) + tex[y0, x0 + 1] * fx * (1 - fy)
            + tex[y0 + 1, x0] * (1 - fx) * fy + tex[y0 + 1, x0 + 1] * fx * fy)


tree = cKDTree(np.vstack([rest, rest[F_HI].mean(axis=1)]))
tree_col = np.vstack([tex_at(UV), tex_at(UV[F_HI].mean(axis=1))])
v2 = vat_pos[0, :, :3].astype(np.float64)
img = np.zeros((size, size, 3), np.float32)
mask = np.zeros((size, size), bool)
for tri in faces_uv:
    t_uv = uvs[tri] * (size - 1)
    t_p = v2[tri]
    mn = np.floor(t_uv.min(axis=0)).astype(int)
    mx = np.ceil(t_uv.max(axis=0)).astype(int)
    xs, ys = np.meshgrid(np.arange(mn[0], mx[0] + 1), np.arange(mn[1], mx[1] + 1))
    Pp = np.stack([xs.ravel() + 0.5, ys.ravel() + 0.5], axis=1)
    a, b, c = t_uv
    e0, e1 = b - a, c - a
    d = e0[0] * e1[1] - e1[0] * e0[1]
    if abs(d) < 1e-12:
        continue
    w = Pp - a
    l1 = (w[:, 0] * e1[1] - e1[0] * w[:, 1]) / d
    l2 = (e0[0] * w[:, 1] - w[:, 0] * e0[1]) / d
    l0 = 1 - l1 - l2
    inside = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
    if not inside.any():
        continue
    world = np.stack([l0, l1, l2], axis=1)[inside] @ t_p
    _, nn = tree.query(world, k=3)
    px = np.clip(xs.ravel()[inside], 0, size - 1)
    py = np.clip(ys.ravel()[inside], 0, size - 1)
    img[py, px] = tree_col[nn].mean(axis=1)
    mask[py, px] = True
for _ in range(6):
    grown, gmask = img.copy(), mask.copy()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        si = np.roll(np.roll(img, dy, axis=0), dx, axis=1)
        sm = np.roll(np.roll(mask, dy, axis=0), dx, axis=1)
        fill = sm & ~gmask
        grown[fill] = si[fill]
        gmask |= fill
    img, mask = grown, gmask
texture = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)[::-1])

# --- write ------------------------------------------------------------------
uv2 = np.stack([(np.arange(V) + 0.5) / V, np.zeros(V)], axis=1)
mesh = trimesh.Trimesh(v2, faces_uv, vertex_normals=vat_nrm[0, :, :3], process=False,
                       visual=trimesh.visual.TextureVisuals(
                           uv=uvs, material=trimesh.visual.material.PBRMaterial(
                               baseColorTexture=texture, roughnessFactor=0.9, metallicFactor=0.0)))
glb_path = f"{out_dir}/{name}.glb"
mesh.export(glb_path)

# trimesh does not write UV2: add TEXCOORD_1 to the file by hand.
d = open(glb_path, "rb").read()
jl = struct.unpack("<I", d[12:16])[0]
g2 = json.loads(d[20:20 + jl])
b2 = bytearray(d[20 + jl + 8:])
while len(b2) % 4:
    b2.append(0)
extra = uv2.astype(np.float32).tobytes()
g2["bufferViews"].append({"buffer": 0, "byteOffset": len(b2), "byteLength": len(extra)})
b2 += extra
g2["accessors"].append({"bufferView": len(g2["bufferViews"]) - 1, "componentType": 5126,
                        "count": V, "type": "VEC2"})
for p in g2["meshes"][0]["primitives"]:
    p["attributes"]["TEXCOORD_1"] = len(g2["accessors"]) - 1
g2["buffers"][0]["byteLength"] = len(b2)
js = json.dumps(g2, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
glb = (struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(b2))
       + struct.pack("<II", len(js), 0x4E4F534A) + js
       + struct.pack("<II", len(b2), 0x004E4942) + bytes(b2))
open(glb_path, "wb").write(glb)

rows = np.concatenate([vat_pos, vat_nrm], axis=0).astype(np.float16)
with open(f"{out_dir}/{name}_vat.bin", "wb") as fh:
    fh.write(struct.pack("<iii", V, frames, C))
    fh.write(rows.tobytes())
print(f"saved {glb_path}: {V} verts, {len(faces_uv)} tris; vat {V}x{2 * C * frames}")

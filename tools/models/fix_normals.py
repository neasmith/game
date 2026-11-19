"""Добавляет гладкие нормали, посчитанные по склеенным вершинам (без швов на разрезах UV).

fix_normals.py in.glb out.glb
"""
# usage: fix_normals.py in.glb out.glb
# Adds smooth vertex normals computed on welded positions (no seams at UV splits).
import sys, numpy as np, trimesh
src, dst = sys.argv[1], sys.argv[2]
sc = trimesh.load(src, process=False)
name, m = list(sc.geometry.items())[0]
v = np.asarray(m.vertices, dtype=np.float64)
f = np.asarray(m.faces)
key = np.round(v / 1e-5).astype(np.int64)
_, inv = np.unique(key, axis=0, return_inverse=True)
inv = inv.reshape(-1)
fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])  # area-weighted
acc = np.zeros((inv.max() + 1, 3))
for k in range(3):
    np.add.at(acc, inv[f[:, k]], fn)
n = acc[inv]
ln = np.linalg.norm(n, axis=1, keepdims=True)
n = np.where(ln > 1e-12, n / np.maximum(ln, 1e-12), np.array([0.0, 1.0, 0.0]))
m2 = trimesh.Trimesh(vertices=v, faces=f, vertex_normals=n, visual=m.visual, process=False)
out = trimesh.Scene()
out.add_geometry(m2, geom_name=name)
out.export(dst, include_normals=True)
chk = list(trimesh.load(dst, process=False).geometry.values())[0]
print(dst, 'verts', len(chk.vertices), 'faces', len(chk.faces), 'normals ok', np.allclose(np.linalg.norm(chk.vertex_normals, axis=1), 1, atol=1e-3))

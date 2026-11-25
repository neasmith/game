"""Уменьшает число треугольников в GLB, сохраняя UV, нормали и текстуру.  reduce.py in.glb out.glb target_tris [error]"""
import sys, numpy as np, trimesh, meshoptimizer as mo
src, dst, target = sys.argv[1], sys.argv[2], int(sys.argv[3])
err = float(sys.argv[4]) if len(sys.argv) > 4 else 0.05
sc = trimesh.load(src, process=False)
g = list(sc.geometry.values())[0]
normals = np.array(g.vertex_normals)
pos = np.ascontiguousarray(g.vertices, dtype=np.float32)
idx = np.ascontiguousarray(g.faces.reshape(-1), dtype=np.uint32)
out = np.zeros_like(idx)
n = mo.simplify(out, idx, pos, target_index_count=target * 3, target_error=err)
f = out[:n].reshape(-1, 3)
used = np.unique(f)
remap = np.full(len(pos), -1); remap[used] = np.arange(len(used))
mesh = trimesh.Trimesh(pos[used], remap[f], vertex_normals=normals[used], process=False,
    visual=trimesh.visual.TextureVisuals(uv=g.visual.uv[used], material=g.visual.material))
# Без нормалей Godot не соберёт массовку крыс (и свет на модели будет плоским).
mesh.export(dst, include_normals=True)
print(f"{src}: {len(g.faces)} -> {len(f)} tris, {len(used)} verts")

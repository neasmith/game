"""Makes a GLB from Meshy light enough for the phone without touching its
geometry or skeleton: keeps only the colour texture, shrunk to tex_size, and
drops the normal, roughness and other maps (our shaders do not use them).

Optionally (only for models without a skeleton) it also puts the model on the
ground and scales it: --height H makes it H tall, --width W makes it W wide;
x and z are centred.

slim.py in.glb out.glb tex_size [--height H | --width W]
"""
import json
import struct
import sys
from io import BytesIO

import numpy as np
from PIL import Image

src, dst, size = sys.argv[1], sys.argv[2], int(sys.argv[3])
target = None
if "--height" in sys.argv:
    target = ("height", float(sys.argv[sys.argv.index("--height") + 1]))
if "--width" in sys.argv:
    target = ("width", float(sys.argv[sys.argv.index("--width") + 1]))

data = open(src, "rb").read()
jlen = struct.unpack("<I", data[12:16])[0]
gl = json.loads(data[20:20 + jlen])
blob = data[20 + jlen + 8:]
views = [bytearray(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in gl["bufferViews"]]

# Only the base colour textures stay.
keep = set()
for mat in gl.get("materials", []):
    pbr = mat.get("pbrMetallicRoughness", {})
    if "baseColorTexture" in pbr:
        keep.add(gl["textures"][pbr["baseColorTexture"]["index"]]["source"])
    pbr.pop("metallicRoughnessTexture", None)
    for key in ("normalTexture", "occlusionTexture", "emissiveTexture"):
        mat.pop(key, None)
    pbr["metallicFactor"] = 0.0
    pbr["roughnessFactor"] = 0.9
tiny = BytesIO()
Image.new("RGB", (1, 1)).save(tiny, "PNG")
for i, img in enumerate(gl.get("images", [])):
    out = BytesIO()
    if i in keep:
        im = Image.open(BytesIO(bytes(views[img["bufferView"]]))).convert("RGB")
        im = im.resize((size, size), Image.LANCZOS)
        im.save(out, "PNG", optimize=True)
    else:
        out = tiny
    views[img["bufferView"]] = bytearray(out.getvalue())
    img["mimeType"] = "image/png"

if target is not None:
    if gl.get("skins"):
        sys.exit("refusing to move a skinned model")
    # All POSITION accessors of all meshes: one common transform.
    pos_acc = sorted({p["attributes"]["POSITION"] for m in gl["meshes"] for p in m["primitives"]})
    arrays = {}
    for a in pos_acc:
        acc = gl["accessors"][a]
        bv = gl["bufferViews"][acc["bufferView"]]
        assert bv.get("byteStride", 12) == 12, "interleaved positions not supported"
        off = acc.get("byteOffset", 0)
        arrays[a] = np.frombuffer(bytes(views[acc["bufferView"]][off:off + acc["count"] * 12]), np.float32).reshape(-1, 3).copy()
    allp = np.vstack(list(arrays.values()))
    lo, hi = allp.min(axis=0), allp.max(axis=0)
    k = target[1] / ((hi[1] - lo[1]) if target[0] == "height" else (hi[0] - lo[0]))
    shift = np.array([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])
    for a, p in arrays.items():
        p = ((p + shift) * k).astype(np.float32)
        acc = gl["accessors"][a]
        off = acc.get("byteOffset", 0)
        views[acc["bufferView"]][off:off + p.nbytes] = p.tobytes()
        acc["min"] = p.min(axis=0).tolist()
        acc["max"] = p.max(axis=0).tolist()
    # The mesh nodes must not move it again.
    for n in gl["nodes"]:
        if "mesh" in n:
            for key in ("translation", "rotation", "scale", "matrix"):
                n.pop(key, None)
    print(f"scaled ×{k:.3f}, size {((hi - lo) * k).round(3).tolist()}")

new = bytearray()
for v, b in zip(gl["bufferViews"], views):
    while len(new) % 4:
        new.append(0)
    v["byteOffset"] = len(new)
    v["byteLength"] = len(b)
    v["buffer"] = 0
    new += b
while len(new) % 4:
    new.append(0)
gl["buffers"] = [{"byteLength": len(new)}]
js = json.dumps(gl, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
open(dst, "wb").write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(new))
                      + struct.pack("<II", len(js), 0x4E4F534A) + js
                      + struct.pack("<II", len(new), 0x004E4942) + bytes(new))
print(f"saved {dst}: {len(new) // 1024} KB")

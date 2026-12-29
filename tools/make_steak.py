"""Haifischsteak, roh und gebraten, für dieses Spiel gebaut: python3 tools/make_steak.py [models-Ordner]

Braucht numpy und Pillow. Eine Scheibe quer durch den Hai: außen graue Haut, innen Muskelringe um den Knorpel,
an den Seiten das dunkle Fleisch. Sie liegt auf y = 0, ist 0,24 breit und 0,045 dick.
Im Bild oben links die Schnittfläche, darunter der Rand mit der Haut.
"""
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

SIZE, FACE = 1024, 880           # Bild und Seite der Schnittfläche darin
N, RINGS = 72, 14
R, THICK = 0.12, 0.045


def smooth(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def noise(shape, cells, seed):
	r = np.random.default_rng(seed).random((cells[1] + 1, cells[0] + 1)).astype(np.float32)
	return np.asarray(Image.fromarray(r).resize((shape[1], shape[0]), Image.BICUBIC)) * 2 - 1


def outline(a):
	"""Umriss: unten der flachere Bauch, oben der Rücken, leicht unregelmäßig"""
	return R * (0.93 + 0.05 * np.cos(2 * a) - 0.05 * np.sin(a) - 0.035 * np.cos(3 * a + 0.4) + 0.012 * np.sin(5 * a + 1.0))


def paint(cooked):
	v, u = np.mgrid[0:FACE, 0:FACE] / (FACE - 1) * 2 - 1
	x, y = u * R * 1.05, -v * R * 1.05
	a = np.arctan2(y, x)
	t = np.hypot(x, y) / outline(a)                     # 0 in der Mitte, 1 am Rand
	big, fine = noise(t.shape, (9, 9), 3), noise(t.shape, (150, 150), 4)
	flesh = np.array([0.72, 0.44, 0.39]) + (big * 0.035 + fine * 0.02)[..., None]
	# Muskelringe: W-förmig gefaltete Schichten mit hellen Häuten dazwischen
	fold = t * 9.5 + 0.55 * np.cos(4 * a) + 0.3 * np.cos(2 * a + 0.5) + big * 0.35
	seam = np.exp(-((fold % 1.0 - 0.5) / 0.09) ** 2) * smooth(0.16, 0.3, t)
	flesh = flesh * (1 - seam[..., None] * 0.6) + np.array([0.84, 0.66, 0.59]) * seam[..., None] * 0.6
	fibre = noise(t.shape, (260, 60), 5) * 0.03
	flesh += fibre[..., None]
	# Dunkles Fleisch an beiden Flanken
	red = smooth(0.62, 0.9, t) * np.exp(-(np.abs(np.abs(a) - np.pi / 2) - np.pi / 2) ** 2 / 0.05)
	flesh = flesh * (1 - red[..., None] * 0.8) + np.array([0.42, 0.09, 0.09]) * red[..., None] * 0.8
	# Trennhaut zwischen links und rechts, Wirbel aus Knorpel in der Mitte
	mid = np.exp(-(x / 0.0016) ** 2) * smooth(0.1, 0.2, t) * 0.7
	flesh = flesh * (1 - mid[..., None]) + np.array([0.84, 0.68, 0.61]) * mid[..., None]
	bone = 1 - smooth(0.13, 0.155, t + big * 0.012)
	rings = 0.78 + 0.05 * np.cos(t * 190)
	flesh = flesh * (1 - bone[..., None]) + np.stack([rings, rings * 0.93, rings * 0.84], -1) * bone[..., None]
	core = 1 - smooth(0.03, 0.045, t)
	flesh = flesh * (1 - core[..., None]) + np.array([0.6, 0.3, 0.26]) * core[..., None]
	if cooked:
		grey = flesh.mean(-1, keepdims=True)
		flesh = (flesh * 0.45 + grey * 0.55) * np.array([1.28, 0.95, 0.6])
		brown = np.clip(0.35 + noise(t.shape, (14, 14), 8) * 0.4 + noise(t.shape, (50, 50), 9) * 0.18 + smooth(0.6, 1.0, t) * 0.4, 0, 1)
		flesh = flesh * (1 - brown[..., None] * 0.55) + np.array([0.36, 0.17, 0.06]) * brown[..., None] * 0.55
		stripe = np.abs(((x * 0.8 + y * 0.6) / 0.033 + big * 0.06) % 1.0 - 0.5)
		char = (1 - smooth(0.1, 0.17, stripe)) * (0.72 + 0.28 * noise(t.shape, (40, 40), 10))
		flesh = flesh * (1 - char[..., None] * 0.82) + np.array([0.07, 0.04, 0.025]) * char[..., None] * 0.82
	edge = smooth(0.955, 0.975, t)
	skin = np.array([0.2, 0.13, 0.09]) if cooked else np.array([0.34, 0.37, 0.4])
	flesh = flesh * (1 - edge[..., None]) + skin * edge[..., None]
	img = np.zeros((SIZE, SIZE, 3))
	img[:] = skin
	img[:FACE, :FACE] = flesh
	# Rand: oben am Rücken dunkle Haut, am Bauch hell, dazu die feine Körnung
	h, w = SIZE - FACE, SIZE
	s = np.linspace(0, 2 * np.pi, w)
	belly = smooth(0.35, 0.85, -np.sin(s))[None, :]
	grain = (noise((h, w), (300, 40), 11) * 0.05 + noise((h, w), (40, 4), 12) * 0.05)[..., None]
	side = (np.array([0.33, 0.36, 0.39]) * (1 - belly[..., None]) + np.array([0.78, 0.76, 0.72]) * belly[..., None]) * (1 + grain * 2)
	if cooked:
		side = side * np.array([0.62, 0.42, 0.26])
	img[FACE:] = side
	out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
	return out.resize((512, 512), Image.LANCZOS)


def mesh(cooked):
	pos, uv, idx = [], [], []
	ang = np.arange(N + 1) / N * 2 * np.pi
	bump = np.random.default_rng(7).random(8) * 6.28

	def lift(x, z):
		return 0.0022 * np.sin(x * 70 + bump[0]) * np.cos(z * 62 + bump[1]) + (0.0015 * np.sin(x * 130 + bump[2]) if cooked else 0)

	def face(up):
		first = len(pos)
		for r in range(RINGS + 1):
			q = r / RINGS
			for a in ang:
				o = outline(a) * q
				x, z = o * np.cos(a), -o * np.sin(a)
				round_ = 0.007 * smooth(0.82, 1.0, q) ** 2
				y = THICK - round_ + lift(x, z) if up else round_
				pos.append((x, y, z))
				uv.append(((x / (R * 1.05) + 1) / 2 * FACE / SIZE, (z / (R * 1.05) + 1) / 2 * FACE / SIZE))
		for r in range(RINGS):
			for i in range(N):
				a, b = first + r * (N + 1) + i, first + (r + 1) * (N + 1) + i
				q = [(a, b, b + 1), (a, b + 1, a + 1)] if up else [(a, b + 1, b), (a, a + 1, b + 1)]
				idx.extend(q)
		return first + RINGS * (N + 1)
	top, low = face(True), face(False)
	first = len(pos)
	for k in range(5):   # leicht gewölbter Rand
		q = k / 4
		for i, a in enumerate(ang):
			lo, hi = np.array(pos[low + i]), np.array(pos[top + i])
			p = lo * (1 - q) + hi * q
			out = 1 + 0.035 * np.sin(np.pi * q)
			pos.append((p[0] * out, p[1], p[2] * out))
			uv.append((i / N, (FACE + 6 + (1 - q) * (SIZE - FACE - 12)) / SIZE))
	for k in range(4):
		for i in range(N):
			a, b = first + k * (N + 1) + i, first + (k + 1) * (N + 1) + i
			idx.extend([(a, a + 1, b + 1), (a, b + 1, b)])
	pos, uv, idx = np.array(pos, np.float32), np.array(uv, np.float32), np.array(idx, np.uint32)
	nor = np.zeros_like(pos)
	f = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]])
	for c in range(3):
		np.add.at(nor, idx[:, c], f)
	for start in (0, (RINGS + 1) * (N + 1)):   # in der Mitte liegen alle Punkte aufeinander
		nor[start:start + N + 1] = nor[start:start + N + 1].sum(0)
	for start in range(0, len(pos), N + 1):   # Naht
		both = nor[start] + nor[start + N]
		nor[start] = nor[start + N] = both
	nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
	return pos, nor, uv, idx


def write(path, name, cooked):
	pos, nor, uv, idx = mesh(cooked)
	jpg = io.BytesIO()
	paint(cooked).save(jpg, "JPEG", quality=90)
	blobs = [pos.tobytes(), nor.tobytes(), uv.tobytes(), idx.astype(np.uint16).tobytes(), jpg.getvalue()]
	views, data = [], b""
	for i, b in enumerate(blobs):
		data += b"\0" * (-len(data) % 4)
		views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(b)} | ({"target": 34963 if i == 3 else 34962} if i < 4 else {}))
		data += b
	data += b"\0" * (-len(data) % 4)
	acc = [{"bufferView": 0, "componentType": 5126, "count": len(pos), "type": "VEC3", "min": pos.min(0).tolist(), "max": pos.max(0).tolist()},
		{"bufferView": 1, "componentType": 5126, "count": len(pos), "type": "VEC3"}, {"bufferView": 2, "componentType": 5126, "count": len(pos), "type": "VEC2"},
		{"bufferView": 3, "componentType": 5123, "count": idx.size, "type": "SCALAR"}]
	g = {"asset": {"version": "2.0", "generator": "make_steak.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
		"meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
		"materials": [{"name": name, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 0.6 if cooked else 0.38}}],
		"textures": [{"source": 0}], "images": [{"bufferView": 4, "mimeType": "image/jpeg"}], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(data)}]}
	j = json.dumps(g).encode()
	j += b" " * (-len(j) % 4)
	path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(data)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(data), b"BIN\0") + data)
	print(path.name, len(idx), "Dreiecke")


out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "models")
write(out / "steak.glb", "steak", False)
write(out / "steak_cooked.glb", "steak_cooked", True)

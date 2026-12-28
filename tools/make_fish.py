"""Die Zierfische der Schwärme, für dieses Spiel gebaut: python3 tools/make_fish.py [models-Ordner]

Braucht numpy und Pillow. Jeder Fisch ist 1 lang, das Maul bei z = -0.5, oben ist +y. Der Rumpf entsteht aus Umrissen,
jede Flosse aus Ansatz und Rand. Die Farben sind gemalt: oben im Bild der Rumpf von der Seite, darunter die Flossen
(längs s, nach außen t) und das Auge. Eckpunktfarbe r: wie stark die Flosse schlägt.
"""
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

W, H = 1024, 1024
BODY_H = 640                     # Zeilen für den Rumpf
Y0, Y1 = -0.34, 0.34             # Höhe, die sie abdecken
STRIP = 128                      # Zeilen je Flosse
SLOTS = {"dorsal": (0, 0), "caudal": (1, 0), "anal": (0, 1), "pectoral": (1, 1), "pelvic": (0, 2), "eye": (1, 2)}


def curve(points, x):
	"""Glatte Kurve durch die Punkte, ohne Überschwingen."""
	px, py = np.array(points, float).T
	h = np.diff(px)
	d = np.diff(py) / h
	m = np.zeros(len(px))
	for i in range(1, len(px) - 1):
		if d[i - 1] * d[i] > 0:
			a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
			m[i] = (a + b) / (a / d[i - 1] + b / d[i])
	m[0], m[-1] = d[0], d[-1]
	x = np.clip(x, px[0], px[-1])
	i = np.clip(np.searchsorted(px, x, "right") - 1, 0, len(h) - 1)
	t = (x - px[i]) / h[i]
	return ((1 + 2 * t) * (1 - t) ** 2 * py[i] + t * (1 - t) ** 2 * h[i] * m[i]
		+ t * t * (3 - 2 * t) * py[i + 1] + t * t * (t - 1) * h[i] * m[i + 1])


def smooth(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def mix(a, b, k):
	return a + (np.asarray(b, float) - a) * np.asarray(k)[..., None]


def noise(shape, cells, seed):
	"""Weiches Rauschen von -1 bis 1"""
	r = np.random.default_rng(seed).random((cells[1] + 1, cells[0] + 1)).astype(np.float32)
	im = Image.fromarray(r).resize((shape[1], shape[0]), Image.BICUBIC)
	return np.asarray(im) * 2 - 1


def rgb(h):
	return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255


class Mesh:
	def __init__(self):
		self.p, self.uv, self.c, self.n, self.i = [], [], [], [], []

	def grid(self, p, uv, flap, wrap=False, flat=False):
		"""Gitter aus (Zeilen, Spalten), wrap: geschlossener Ring, flat: Blatt mit der Seite nach außen"""
		rows, cols = p.shape[:2]
		base = sum(len(a) for a in self.p)
		idx = np.arange(rows * cols).reshape(rows, cols)
		a, b, c, d = idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel()
		tri = np.concatenate([np.stack([a, b, c], 1), np.stack([b, d, c], 1)])
		q = p.reshape(-1, 3)
		f = np.cross(q[tri[:, 1]] - q[tri[:, 0]], q[tri[:, 2]] - q[tri[:, 0]])
		n = np.zeros_like(q)
		for k in range(3):
			np.add.at(n, tri[:, k], f)
		if wrap:
			g = n.reshape(rows, cols, 3)
			g[:, 0] = g[:, -1] = g[:, 0] + g[:, -1]
		n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
		self.p.append(q)
		self.uv.append(uv.reshape(-1, 2))
		self.c.append(np.broadcast_to(np.asarray(flap, float), (rows, cols)).ravel())
		self.n.append(n)
		self.i.append(tri[np.linalg.norm(f, axis=1) > 1e-10] + base)


def slot_uv(name, s, t):
	cx, cy = SLOTS[name]
	x = (cx * 512 + 4 + s * 504) / W
	y = (BODY_H + cy * STRIP + 4 + t * (STRIP - 8)) / H
	return np.stack([x, y], -1)


def build(f):
	m = Mesh()
	# Rumpf
	end = f["top"][-1][0]
	z = end * (0.5 - 0.5 * np.cos(np.linspace(0, 1, 34) * np.pi)) ** 0.9
	a = np.linspace(0, 2 * np.pi, 19)
	top, bot, wide = curve(f["top"], z), curve(f["bot"], z), curve(f["wide"], z)
	s, c = np.sin(a), np.cos(a)
	# oben und unten schmal, in der Mitte rund. Kopf und Rücken laufen spitzer zu
	x = wide[:, None] * np.sign(s) * np.abs(s) ** 1.15
	y = (top + bot)[:, None] / 2 + (top - bot)[:, None] / 2 * c
	p = np.stack([x, y, np.repeat(z[:, None] - 0.5, len(a), 1)], -1)
	uv = np.stack([p[..., 2] + 0.5, (Y1 - p[..., 1]) / (Y1 - Y0) * BODY_H / H], -1)
	m.grid(p, uv, 0.0, wrap=True)
	# Unpaare Flossen: vom Ansatz im Rumpf zum Rand
	for name in ("dorsal", "anal"):
		fin = f[name]
		k = np.linspace(0, 1, 22)
		zb = fin["from"] + (fin["to"] - fin["from"]) * k
		line = curve(f["top"] if name == "dorsal" else f["bot"], zb)
		sign = 1 if name == "dorsal" else -1
		high = curve(fin["high"], k)
		lean = curve(fin["lean"], k)
		t = np.linspace(0, 1, 9)[:, None]
		yy = line - sign * 0.012 + sign * (high + 0.012) * t
		zz = zb + lean * t ** 1.3 - 0.5
		q = np.stack([np.zeros_like(yy), yy, zz], -1)
		m.grid(q, slot_uv(name, np.repeat(k[None], 9, 0), np.repeat(t, 22, 1)), 0.0)
	# Schwanzflosse
	fin = f["caudal"]
	k = np.linspace(0, 1, 15)
	t = np.linspace(0, 1, 7)[:, None]
	yb = curve(f["bot"], end) + (curve(f["top"], end) - curve(f["bot"], end)) * k
	ye = fin["span"] * (k * 2 - 1)
	ze = curve(fin["edge"], np.abs(k * 2 - 1))
	yy = yb + (ye - yb) * t ** 0.85
	zz = end - 0.015 + (ze - end + 0.015) * t - 0.5
	m.grid(np.stack([np.zeros_like(yy), yy, zz], -1), slot_uv("caudal", np.repeat(k[None], 7, 0), np.repeat(t, 15, 1)), 0.0)
	# Brust- und Bauchflossen, auf beiden Seiten
	for name in ("pectoral", "pelvic"):
		fin = f[name]
		k = np.linspace(0, 1, 9)
		t = np.linspace(0, 1, 6)[:, None]
		ang = np.radians(fin["up"] + (fin["down"] - fin["up"]) * k)
		long = fin["long"] * curve(fin["shape"], k)
		by = fin["at"][1] + fin["base"] * (0.5 - k)
		bz = fin["at"][0] + 0.012 * np.sin(k * np.pi)
		half = (curve(f["top"], bz) - curve(f["bot"], bz)) / 2
		rel = np.clip((by - (curve(f["top"], bz) + curve(f["bot"], bz)) / 2) / half, -0.97, 0.97)
		bx = curve(f["wide"], bz) * (1 - rel ** 2) ** 0.575 - 0.004
		o = np.radians(fin["out"])
		dy, dz = np.sin(ang) * long, np.cos(ang) * long
		xx = bx + (np.sin(o) * dz + 0.25 * np.abs(dy) * np.sin(o)) * t - 0.15 * long * t ** 2 * np.sin(o)
		yy = by + dy * t
		zz = bz + dz * np.cos(o) * t - 0.5
		w = slot_uv(name, np.repeat(k[None], 6, 0), np.repeat(t, 9, 1))
		for side in (1, -1):
			flap = np.repeat(t ** 1.2, 9, 1) * (1.0 if name == "pectoral" else 0.25)
			m.grid(np.stack([xx * side, yy, zz], -1), w, flap)
	# Augen als flache Kuppeln
	ez, ey, er = f["eye"]
	mid, half = (curve(f["top"], ez) + curve(f["bot"], ez)) / 2, (curve(f["top"], ez) - curve(f["bot"], ez)) / 2
	r = np.linspace(0, 1, 5)[:, None]
	b = np.linspace(0, 2 * np.pi, 15)
	py, pz = ey + er * r * np.sin(b), ez + er * r * np.cos(b)
	hull = curve(f["wide"], pz.ravel()).reshape(pz.shape) * (1 - np.clip((py - mid) / half, -0.99, 0.99) ** 2) ** 0.575
	px = hull + er * 0.38 * np.sqrt(np.maximum(1 - r ** 2, 0)) - er * 0.05 * r
	cx, cy = SLOTS["eye"]
	u = np.stack([(cx * 512 + 64 + 58 * r * np.cos(b)) / W, (BODY_H + cy * STRIP + 64 - 58 * r * np.sin(b)) / H], -1)
	for side in (1, -1):
		m.grid(np.stack([px * side, py, pz - 0.5], -1)[:, ::-side], u[:, ::-side], 0.0)
	return m


def paint(f, seed):
	img = np.zeros((H, W, 3))
	z, y = np.meshgrid((np.arange(W) + 0.5) / W, Y1 - (np.arange(BODY_H) + 0.5) / BODY_H * (Y1 - Y0))
	end = f["top"][-1][0]
	top, bot = curve(f["top"], z), curve(f["bot"], z)
	v = np.clip((y - (top + bot) / 2) / ((top - bot) / 2), -1.3, 1.3)    # -1 Bauch, 1 Rücken
	warp = noise(z.shape, (14, 9), seed) * 0.006
	col = f["body"](z + warp, y + warp, v)
	# Licht und Schatten wie am lebenden Fisch: Bauch heller, Rücken satter
	col = col * (1 + 0.05 * noise(z.shape, (40, 26), seed + 1) + 0.035 * noise(z.shape, (170, 110), seed + 2))[..., None]
	col = col * (1 - 0.13 * smooth(0.35, 1.0, v))[..., None]
	# Schuppen: versetzte Bögen, am Kopf keine
	sc = f.get("scale", 0.0125)
	row = np.floor(y / sc * 1.25)
	fx = (z / sc + 0.5 * (row % 2)) % 1 - 0.5
	fy = (y / sc * 1.25) % 1 - 0.5
	arc = np.hypot(fx + 0.35, fy * 0.95)
	mask = smooth(f["gill"] - 0.01, f["gill"] + 0.05, z) * (1 - smooth(0.8, 1.0, np.abs(v)))
	col = col * (1 + f.get("scales", 0.1) * mask * (smooth(0.75, 0.45, arc) - 0.65))[..., None]
	# Seitenlinie
	line = curve([(f["gill"], 0.42), (0.45, 0.5), (end - 0.1, 0.05), (end, 0.0)], z)
	col = col * (1 - 0.13 * np.exp(-((v - line) * (top - bot) / 2 / 0.0022) ** 2) * mask)[..., None]
	# Kiemendeckel, Maul
	ez, ey, er = f["eye"]
	gz = f["gill"] - 0.055 * np.clip(v + 0.1, -1, 1) ** 2 - 0.02 * np.clip(-v, 0, 1)
	edge = (z - gz) * (np.abs(v + 0.1) < 0.72)
	dark = np.where(edge > 0, np.exp(-edge / 0.009), np.exp(-(edge / 0.0025) ** 2)) * smooth(0.72, 0.45, np.abs(v + 0.1))
	col = col * (1 - 0.42 * dark)[..., None]
	pre = z - (gz - 0.038)
	col = col * (1 - 0.13 * np.exp(-(pre / 0.003) ** 2) * smooth(0.5, 0.2, np.abs(v + 0.25)))[..., None]
	mz, my = f["mouth"]
	lip = np.exp(-((y - my - (mz - z) * -0.25) / 0.0028) ** 2) * smooth(mz, mz - 0.012, z)
	col = col * (1 - 0.6 * lip)[..., None]
	col = col * (1 - 0.22 * np.exp(-((np.hypot(z - ez, y - ey) - er * 1.08) / (er * 0.14)) ** 2))[..., None]
	if "after" in f:
		col = f["after"](col, z, y, v)
	img[:BODY_H] = col
	# Flossen mit Strahlen
	for i, name in enumerate(("dorsal", "caudal", "anal", "pectoral", "pelvic")):
		s, t = np.meshgrid(np.clip((np.arange(512) - 3.5) / 504, 0, 1), np.clip((np.arange(STRIP) - 3.5) / (STRIP - 8), 0, 1))
		c = f["fins"][name](s, t)
		rays = f["rays"].get(name, 24)
		w = np.abs(((s + 0.004 * noise(s.shape, (9, 3), seed + i)) * rays) % 1 - 0.5) * 2
		c = c * (1.04 - 0.26 * smooth(0.55, 1.0, w) * smooth(0.02, 0.25, t))[..., None]
		if name != "dorsal":     # nach außen teilen sich die Strahlen
			w = np.abs((s * rays * 2) % 1 - 0.5) * 2
			c = c * (1 - 0.12 * smooth(0.6, 1.0, w) * smooth(0.45, 0.8, t))[..., None]
		c = c * (0.86 + 0.14 * smooth(0.0, 0.2, t) + 0.05 * noise(s.shape, (30, 6), seed + 9 + i))[..., None]
		cx, cy = SLOTS[name]
		img[BODY_H + cy * STRIP:BODY_H + (cy + 1) * STRIP, cx * 512:cx * 512 + 512] = c
	# Auge
	xx, yy = np.meshgrid((np.arange(STRIP) - 63.5) / 58, (np.arange(STRIP) - 63.5) / 58)
	r = np.hypot(xx, yy)
	e = np.broadcast_to(rgb(f["iris"][0]), r.shape + (3,)).copy()
	e = mix(e, rgb(f["iris"][1]), smooth(0.6, 0.92, r))
	e = e * (1 + 0.14 * np.sin(np.arctan2(yy, xx) * 37 + r * 9))[..., None]
	e = mix(e, rgb("c9a45a"), np.exp(-((r - 0.58) / 0.035) ** 2) * 0.7)
	e = mix(e, rgb("060708"), smooth(0.58, 0.52, r))
	e = mix(e, rgb("0a0b0c"), smooth(0.9, 1.0, r) * 0.75)
	e = mix(e, rgb("ffffff"), smooth(0.17, 0.08, np.hypot(xx + 0.2, yy + 0.24)) * 0.85)
	cx, cy = SLOTS["eye"]
	img[BODY_H + cy * STRIP:BODY_H + (cy + 1) * STRIP, cx * 512:cx * 512 + STRIP] = e
	return Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))


def write(path, m, img):
	pic = io.BytesIO()
	img.save(pic, "JPEG", quality=91, subsampling=0)
	p, n = np.concatenate(m.p).astype("<f4"), np.concatenate(m.n).astype("<f4")
	c = np.concatenate(m.c)
	col = np.stack([c, 0 * c, 0 * c, 0 * c + 1], 1).astype("<f4")
	parts = [p, n, np.concatenate(m.uv).astype("<f4"), col, np.concatenate(m.i).astype("<u2").ravel()]
	blob, views = b"", []
	for q in [a.tobytes() for a in parts] + [pic.getvalue()]:
		views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(q)})
		blob += q + b"\0" * (-len(q) % 4)
	acc = [{"bufferView": i, "componentType": 5126, "count": len(p), "type": t} for i, t in enumerate(("VEC3", "VEC3", "VEC2", "VEC4"))]
	acc[0].update(min=p.min(0).tolist(), max=p.max(0).tolist())
	acc.append({"bufferView": 4, "componentType": 5123, "count": parts[4].size, "type": "SCALAR"})
	name = path.stem
	doc = {
		"asset": {"version": "2.0", "generator": "tools/make_fish.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
		"nodes": [{"name": name, "mesh": 0}],
		"meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "COLOR_0": 3}, "indices": 4, "material": 0}]}],
		"materials": [{"name": name, "doubleSided": True, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 0.4}}],
		"textures": [{"source": 0}], "images": [{"name": "0", "mimeType": "image/jpeg", "bufferView": 5}],
		"accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}],
	}
	j = json.dumps(doc).encode()
	j += b" " * (-len(j) % 4)
	path.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)) + struct.pack("<II", len(j), 0x4E4F534A) + j
		+ struct.pack("<II", len(blob), 0x004E4942) + blob)
	print(name, parts[4].size // 3, "Dreiecke,", path.stat().st_size // 1024, "KB")


def plain(c, edge=None, at=0.88, root=None):
	"""Flossenfarbe mit Saum am Rand und eigener Farbe am Ansatz"""
	def f(s, t):
		o = np.broadcast_to(rgb(c), s.shape + (3,)).copy()
		if root:
			o = mix(o, rgb(root), smooth(0.45, 0.0, t))
		if edge:
			o = mix(o, rgb(edge), smooth(at - 0.04, at + 0.04, t))
		return o
	return f


ROUND = [(0, 0.8), (0.25, 1.0), (0.6, 0.85), (1, 0.45)]


def yellow_tang():
	def body(z, y, v):
		c = np.broadcast_to(rgb("f7cf0a"), z.shape + (3,)).copy()
		c = mix(c, rgb("e0a404"), smooth(0.3, 1.0, v) * 0.55)
		c = mix(c, rgb("ffe75a"), smooth(0.1, -0.8, v) * 0.55)
		c = mix(c, rgb("e8b010"), smooth(0.16, 0.02, z) * 0.6)
		return mix(c, rgb("fff6c0"), np.exp(-(y / 0.007) ** 2) * smooth(0.5, 0.75, z) * 0.35)

	def after(c, z, y, v):   # der weiße Stachel am Schwanzstiel
		return mix(c, rgb("fdfdf4"), np.exp(-((y - 0.002) / 0.0055) ** 2) * smooth(0.765, 0.78, z) * smooth(0.835, 0.82, z))
	return {
		"top": [(0, -0.03), (0.03, -0.008), (0.08, 0.026), (0.14, 0.085), (0.21, 0.158), (0.3, 0.212), (0.42, 0.234), (0.55, 0.21), (0.68, 0.136), (0.77, 0.062), (0.82, 0.043), (0.87, 0.048)],
		"bot": [(0, -0.05), (0.03, -0.066), (0.08, -0.084), (0.14, -0.115), (0.21, -0.162), (0.3, -0.207), (0.42, -0.229), (0.55, -0.206), (0.68, -0.134), (0.77, -0.06), (0.82, -0.043), (0.87, -0.048)],
		"wide": [(0, 0.008), (0.03, 0.017), (0.08, 0.028), (0.16, 0.052), (0.28, 0.072), (0.42, 0.074), (0.6, 0.052), (0.77, 0.021), (0.87, 0.007)],
		"dorsal": {"from": 0.25, "to": 0.79, "high": [(0, 0.015), (0.08, 0.075), (0.25, 0.118), (0.6, 0.15), (0.82, 0.14), (0.95, 0.09), (1, 0.03)], "lean": [(0, 0.05), (0.6, 0.085), (1, 0.05)]},
		"anal": {"from": 0.42, "to": 0.79, "high": [(0, 0.02), (0.12, 0.085), (0.55, 0.125), (0.82, 0.118), (0.95, 0.075), (1, 0.025)], "lean": [(0, 0.05), (0.6, 0.075), (1, 0.05)]},
		"caudal": {"span": 0.135, "edge": [(0, 0.975), (0.6, 0.98), (1, 1.0)]},
		"pectoral": {"at": (0.285, -0.035), "base": 0.042, "long": 0.15, "up": 28, "down": -48, "out": 38, "shape": ROUND},
		"pelvic": {"at": (0.31, -0.19), "base": 0.02, "long": 0.12, "up": -28, "down": -62, "out": 14, "shape": [(0, 1.0), (0.4, 0.9), (1, 0.4)]},
		"eye": (0.178, 0.062, 0.0235), "gill": 0.262, "mouth": (0.028, -0.04), "iris": ("8a6a12", "e3b414"), "scale": 0.0085, "scales": 0.07,
		"body": body, "after": after, "rays": {"dorsal": 30, "caudal": 18, "anal": 22, "pectoral": 15, "pelvic": 6},
		"fins": {"dorsal": plain("f6cc10", "e2a808", 0.95), "anal": plain("f6cc10", "e2a808", 0.95), "caudal": plain("f8d52a", "fbe886", 0.94), "pectoral": plain("fbe468"), "pelvic": plain("f3c60c")},
	}


def powder_blue():
	def body(z, y, v):
		c = np.broadcast_to(rgb("3f86d6"), z.shape + (3,)).copy()
		c = mix(c, rgb("2766bd"), smooth(0.2, 1.0, v) * 0.7)
		c = mix(c, rgb("7db4ea"), smooth(0.1, -0.9, v) * 0.6)
		face = z - 0.232 + 0.05 * np.clip(-y / 0.2, 0, 1) - 0.028 * np.sin(np.clip((y + 0.2) / 0.36, 0, 1) * np.pi)
		white = smooth(0.012, -0.004, z - 0.31 - y * 0.55) * smooth(0.02, -0.06, y)      # weiße Kehle hinter dem dunklen Gesicht
		c = mix(c, rgb("f4f7fa"), white)
		c = mix(c, rgb("0b0f1c"), smooth(0.005, -0.005, face))
		c = mix(c, rgb("f2f5f8"), smooth(0.006, -0.002, np.abs(y + 0.062 + (z - 0.03) * 0.25) - 0.007) * smooth(0.075, 0.055, z))   # heller Ring ums Maul
		c = mix(c, rgb("0d1a3c"), smooth(0.93, 1.0, v) * smooth(0.22, 0.27, z) * 0.8)
		return mix(c, rgb("f3cf1f"), smooth(0.014, -0.004, np.hypot((z - 0.8) * 0.55, y * 0.9) - 0.024))
	yell = "f5cd14"

	def tail(s, t):
		k = np.abs(s * 2 - 1)
		c = np.broadcast_to(rgb("e9f0f6"), s.shape + (3,)).copy()
		c = mix(c, rgb("10182c"), smooth(0.8, 0.86, k))
		c = mix(c, rgb("10182c"), smooth(0.03, 0.0, np.abs(t - 0.87) - 0.035))
		return mix(c, rgb("3f86d6"), smooth(0.22, 0.05, t))

	def back(s, t):
		c = plain(yell, "f0f6fc", 0.95)(s, t)
		return mix(c, rgb("12203f"), smooth(0.025, 0.0, np.abs(t - 0.885) - 0.02))
	d = yellow_tang()
	d.pop("after")
	d.update({
		"top": [(0, -0.042), (0.02, -0.012), (0.06, 0.052), (0.115, 0.118), (0.19, 0.17), (0.3, 0.205), (0.42, 0.22), (0.55, 0.198), (0.68, 0.135), (0.77, 0.066), (0.82, 0.042), (0.87, 0.05)],
		"bot": [(0, -0.072), (0.02, -0.096), (0.06, -0.126), (0.115, -0.155), (0.19, -0.182), (0.3, -0.206), (0.42, -0.216), (0.55, -0.195), (0.68, -0.132), (0.77, -0.064), (0.82, -0.042), (0.87, -0.05)],
		"wide": [(0, 0.012), (0.03, 0.026), (0.08, 0.043), (0.16, 0.063), (0.28, 0.078), (0.42, 0.078), (0.6, 0.055), (0.77, 0.022), (0.87, 0.007)],
		"dorsal": {"from": 0.24, "to": 0.79, "high": [(0, 0.015), (0.08, 0.052), (0.3, 0.078), (0.75, 0.09), (0.93, 0.075), (1, 0.025)], "lean": [(0, 0.04), (0.6, 0.06), (1, 0.06)]},
		"anal": {"from": 0.42, "to": 0.79, "high": [(0, 0.015), (0.12, 0.05), (0.75, 0.072), (0.93, 0.06), (1, 0.02)], "lean": [(0, 0.04), (0.6, 0.05), (1, 0.055)]},
		"caudal": {"span": 0.15, "edge": [(0, 0.955), (0.6, 0.965), (1, 1.0)]},
		"eye": (0.172, 0.082, 0.021), "gill": 0.275, "mouth": (0.03, -0.055), "iris": ("3a2a1a", "2a3350"), "body": body,
		"fins": {"dorsal": back, "anal": plain("eef3f8", "9db9d8", 0.93), "caudal": tail, "pectoral": plain("f7da58"), "pelvic": plain("eef3f8")},
	})
	return d


def moorish_idol():
	def body(z, y, v):
		c = np.broadcast_to(rgb("f6f3e6"), z.shape + (3,)).copy()
		c = mix(c, rgb("f6d53a"), smooth(0.44, 0.6, z + 0.05 * v) * 0.8)
		bow = 0.03 * v * v
		one = smooth(0.006, -0.006, np.maximum(0.155 + 0.03 * v - z, z - (0.315 + bow + 0.035 * np.clip(-v, 0, 1))))
		two = smooth(0.006, -0.006, np.maximum(0.545 - bow * 0.6 - z, z - (0.705 - bow)))
		c = mix(c, rgb("0c0c10"), np.maximum(one, two))
		for at in (0.324, 0.537):      # feine helle Linien in den schwarzen Bändern
			c = mix(c, rgb("8fb0cc"), np.exp(-((z - at + (0.022 if at < 0.4 else -0.022) - (bow if at < 0.4 else -bow * 0.6)) / 0.0024) ** 2) * 0.75 * smooth(0.95, 0.7, np.abs(v)))
		c = mix(c, rgb("f2f0e6"), smooth(0.705, 0.715, z + bow) * 0.9)
		snout = smooth(0.006, -0.006, np.maximum(np.abs(z - 0.085 - (y + 0.02) * 0.4) - 0.028, 0.0 - y - 0.034))      # orange Sattel auf der Schnauze
		c = mix(c, rgb("e8842a"), snout)
		return mix(c, rgb("16151a"), smooth(0.03, 0.02, z) * 0.85)
	d = yellow_tang()
	d.pop("after")

	def back(s, t):
		c = np.broadcast_to(rgb("f8f5ea"), s.shape + (3,)).copy()
		c = mix(c, rgb("f4d23a"), smooth(0.42, 0.55, s) * 0.8 * smooth(0.95, 0.6, t))
		return mix(c, rgb("0c0c10"), smooth(0.01, -0.01, np.abs(s - 0.79 + t * 0.03) - 0.14))

	def under(s, t):
		c = np.broadcast_to(rgb("f4e08a"), s.shape + (3,)).copy()
		c = mix(c, rgb("0c0c10"), smooth(0.01, -0.01, np.abs(s - 0.62 + t * 0.03) - 0.24))
		return mix(c, rgb("f3efe0"), smooth(0.93, 0.97, t))
	d.update({
		"top": [(0, -0.026), (0.04, -0.012), (0.085, 0.012), (0.13, 0.075), (0.2, 0.17), (0.3, 0.238), (0.42, 0.262), (0.55, 0.225), (0.66, 0.145), (0.75, 0.066), (0.8, 0.047), (0.85, 0.052)],
		"bot": [(0, -0.05), (0.04, -0.064), (0.085, -0.084), (0.13, -0.122), (0.2, -0.182), (0.3, -0.236), (0.42, -0.255), (0.55, -0.22), (0.66, -0.142), (0.75, -0.064), (0.8, -0.047), (0.85, -0.052)],
		"wide": [(0, 0.009), (0.04, 0.019), (0.085, 0.028), (0.16, 0.052), (0.28, 0.07), (0.42, 0.068), (0.6, 0.046), (0.75, 0.02), (0.85, 0.007)],
		# Die dritte Strahlspitze läuft als langes Band nach hinten aus
		"dorsal": {"from": 0.27, "to": 0.77, "high": [(0, 0.03), (0.1, 0.2), (0.17, 0.33), (0.24, 0.3), (0.34, 0.17), (0.55, 0.115), (0.85, 0.075), (1, 0.025)], "lean": [(0, 0.06), (0.1, 0.28), (0.17, 0.62), (0.24, 0.44), (0.34, 0.19), (0.55, 0.1), (1, 0.05)]},
		"anal": {"from": 0.42, "to": 0.77, "high": [(0, 0.02), (0.1, 0.12), (0.25, 0.155), (0.5, 0.115), (0.85, 0.07), (1, 0.02)], "lean": [(0, 0.05), (0.25, 0.15), (0.6, 0.09), (1, 0.05)]},
		"caudal": {"span": 0.13, "edge": [(0, 0.968), (0.6, 0.972), (1, 1.0)]},
		"pelvic": {"at": (0.29, -0.215), "base": 0.018, "long": 0.15, "up": -30, "down": -58, "out": 10, "shape": [(0, 1.0), (0.4, 0.8), (1, 0.4)]},
		"eye": (0.178, 0.072, 0.0215), "gill": 0.262, "mouth": (0.022, -0.038), "iris": ("4a2c12", "15120f"), "body": body,
		"fins": {"dorsal": back, "anal": under, "caudal": lambda s, t: mix(mix(np.broadcast_to(rgb("0c0c10"), s.shape + (3,)).copy(), rgb("f3efe0"), smooth(0.9, 0.94, t)), rgb("f3efe0"), smooth(0.14, 0.06, t)), "pectoral": plain("e9e3cc"), "pelvic": plain("0c0c10")},
	})
	return d


def clownfish():
	def bands(z, y, v):
		bulge = np.exp(-(v / 0.45) ** 2)
		return [z - (0.272 + 0.012 * v), z - (0.515 - 0.035 * bulge), z - 0.795], [0.032 + 0.004 * bulge, 0.036 + 0.03 * bulge, 0.02]

	def body(z, y, v):
		c = np.broadcast_to(rgb("f26a0c"), z.shape + (3,)).copy()
		c = mix(c, rgb("cc4604"), smooth(0.25, 1.0, v) * 0.65)
		c = mix(c, rgb("ff9a34"), smooth(0.0, -0.95, v) * 0.6)
		c = mix(c, rgb("f98a24"), smooth(0.2, 0.03, z) * 0.6)
		for d, w in zip(*bands(z, y, v)):
			c = mix(c, rgb("140a06"), smooth(0.004, -0.003, np.abs(d) - w - 0.011))
			c = mix(c, rgb("f5f5f1"), smooth(0.003, -0.003, np.abs(d) - w))
		return c

	def rim(s, t, white=None):
		c = np.broadcast_to(rgb("f07410"), s.shape + (3,)).copy()
		if white:
			k = np.abs(s - white[0]) - white[1]
			c = mix(c, rgb("140a06"), smooth(0.02, 0.0, k - 0.02))
			c = mix(c, rgb("f5f5f1"), smooth(0.01, -0.01, k))
		c = mix(c, rgb("140a06"), smooth(0.8, 0.88, t))
		return c

	def side(s, t):
		c = rim(s, t)
		return mix(c, rgb("ffa552"), smooth(0.7, 0.2, t) * 0.3)
	return {
		"top": [(0, -0.004), (0.015, 0.028), (0.05, 0.068), (0.11, 0.112), (0.21, 0.15), (0.36, 0.168), (0.5, 0.158), (0.63, 0.122), (0.74, 0.08), (0.8, 0.068), (0.85, 0.07)],
		"bot": [(0, -0.034), (0.015, -0.06), (0.05, -0.088), (0.11, -0.12), (0.21, -0.148), (0.36, -0.166), (0.5, -0.158), (0.63, -0.122), (0.74, -0.08), (0.8, -0.068), (0.85, -0.07)],
		"wide": [(0, 0.022), (0.015, 0.038), (0.05, 0.06), (0.14, 0.086), (0.28, 0.097), (0.42, 0.094), (0.6, 0.064), (0.75, 0.032), (0.85, 0.009)],
		"dorsal": {"from": 0.25, "to": 0.77, "high": [(0, 0.015), (0.1, 0.052), (0.3, 0.066), (0.5, 0.05), (0.62, 0.075), (0.8, 0.102), (0.94, 0.075), (1, 0.025)], "lean": [(0, 0.03), (0.5, 0.035), (0.8, 0.075), (1, 0.06)]},
		"anal": {"from": 0.53, "to": 0.77, "high": [(0, 0.02), (0.25, 0.075), (0.6, 0.105), (0.88, 0.08), (1, 0.025)], "lean": [(0, 0.04), (0.6, 0.07), (1, 0.06)]},
		"caudal": {"span": 0.12, "edge": [(0, 1.0), (0.5, 0.988), (0.85, 0.955), (1, 0.915)]},
		"pectoral": {"at": (0.335, -0.035), "base": 0.07, "long": 0.17, "up": 38, "down": -58, "out": 42, "shape": [(0, 0.75), (0.3, 1.0), (0.7, 0.95), (1, 0.6)]},
		"pelvic": {"at": (0.34, -0.14), "base": 0.03, "long": 0.14, "up": -25, "down": -75, "out": 16, "shape": [(0, 0.95), (0.4, 1.0), (1, 0.5)]},
		"eye": (0.135, 0.04, 0.025), "gill": 0.232, "mouth": (0.045, -0.024), "iris": ("a8541a", "d8741c"), "scale": 0.017, "scales": 0.12,
		"body": body, "rays": {"dorsal": 24, "caudal": 15, "anal": 14, "pectoral": 17, "pelvic": 6},
		"fins": {"dorsal": lambda s, t: rim(s, t, (0.44, 0.07)), "anal": rim, "caudal": rim, "pectoral": side, "pelvic": rim},
	}


if __name__ == "__main__":
	out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "models")
	for n, (name, make) in enumerate({"tang_yellow": yellow_tang, "tang_blue": powder_blue, "idol": moorish_idol, "clownfish": clownfish}.items()):
		f = make()
		write(out / f"{name}.glb", build(f), paint(f, 10 + n * 20))

"""Die Meeresschildkröte, für dieses Spiel gebaut: python3 tools/make_turtle.py [models-Ordner]

Braucht numpy und Pillow. Sie ist gut 1,3 m lang, der Kopf zeigt nach -z, oben ist +y. Eckpunktfarbe r: wie weit außen ein Punkt
auf der Vorderflosse sitzt, g: dasselbe hinten, b: wie sehr er dem Kopf folgt. Danach bewegt sie das Spiel (scripts/turtles.gd).
Bild: links oben der Panzer von oben, rechts oben der Bauch, unten links Kopf und Hals von der Seite, unten rechts die Flossen.
"""
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from make_fish import curve, mix, noise, rgb, smooth

S = 2048
Q = S // 2
LONG, HALF = 0.92, 0.37      # Panzer: Länge und halbe Breite
Z0 = -0.40                   # vorderer Rand
OUTLINE = [(0, 0.0), (0.012, 0.17), (0.04, 0.34), (0.1, 0.56), (0.2, 0.83), (0.32, 0.97), (0.42, 1.0), (0.56, 0.94), (0.7, 0.77), (0.84, 0.5), (0.94, 0.25), (0.985, 0.1), (1, 0.0)]
SEAMS = 0.0075
PULL = 0.06                  # so weit steckt der Hals tiefer im Panzer als gezeichnet


def half(k):
	return HALF * np.maximum(curve(OUTLINE, k), 0)


class Mesh:
	def __init__(self):
		self.p, self.uv, self.c, self.n, self.i = [], [], [], [], []

	def grid(self, p, uv, col, ring=False, turn=False):
		rows, cols = p.shape[:2]
		base = sum(len(a) for a in self.p)
		idx = np.arange(rows * cols).reshape(rows, cols)
		a, b, c, d = idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel()
		tri = np.concatenate([np.stack([a, b, c], 1), np.stack([b, d, c], 1)])
		if turn:
			tri = tri[:, ::-1]
		q = p.reshape(-1, 3)
		f = np.cross(q[tri[:, 1]] - q[tri[:, 0]], q[tri[:, 2]] - q[tri[:, 0]])
		n = np.zeros_like(q)
		for k in range(3):
			np.add.at(n, tri[:, k], f)
		if ring:
			g = n.reshape(rows, cols, 3)
			g[:, 0] = g[:, -1] = g[:, 0] + g[:, -1]
		n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
		self.p.append(q)
		self.uv.append(uv.reshape(-1, 2))
		self.c.append(np.broadcast_to(np.asarray(col, float), (rows, cols, 3)).reshape(-1, 3))
		self.n.append(n)
		self.i.append(tri[np.linalg.norm(f, axis=1) > 1e-11] + base)


# ---------- Orte im Bild ----------
def uv_shell(x, z, under=False):
	u = 0.5 + x / 0.8
	v = (z - Z0 + 0.04) / 1.0
	return np.stack([(u + (1 if under else 0)) / 2, v / 2], -1)


def uv_head(z, a):
	"""a: 0 oben, 1 unten, beide Seiten gleich"""
	return np.stack([((z + 0.78) / 0.62) / 2 * 0.98 + 0.005, 0.5 + (0.01 + a * 0.98) / 2], -1)


def uv_fin(s, t, hind=False, under=False):
	"""s: quer über die Flosse, t: zur Spitze. Oben, unten, hinten je ein Streifen"""
	row = 2 if hind else int(under)
	return np.stack([0.5 + (0.01 + t * 0.98) / 2, 0.5 + (row + 0.03 + s * 0.94) / 6], -1)


# ---------- Netz ----------
def build():
	m = Mesh()
	k = (0.5 - 0.5 * np.cos(np.linspace(0, 1, 45) * np.pi))
	z = Z0 + k * LONG
	w = half(k)
	# Panzer: über die Breite gewölbt, vorn steiler, nach hinten auslaufend, mit leichtem Kiel und gezacktem Rand
	s = np.sin(np.linspace(-1, 1, 41) * np.pi / 2)
	tall = curve([(0, 0.0), (0.02, 0.045), (0.08, 0.105), (0.2, 0.17), (0.38, 0.2), (0.6, 0.165), (0.8, 0.095), (0.94, 0.03), (1, 0.0)], k)
	dome = (1 - np.abs(s) ** 2.3) ** 0.72
	rim = curve([(0, 0.0), (0.4, -0.012), (1, 0.012)], k)
	y = rim[:, None] + tall[:, None] * dome[None] + 0.007 * np.exp(-(s[None] / 0.07) ** 2) * smooth(0.05, 0.4, k)[:, None]
	jag = 1 + 0.018 * np.abs(np.sin(k * np.pi * 11))[:, None] * smooth(0.45, 0.95, k)[:, None] * smooth(0.8, 1, np.abs(s))[None]
	x = w[:, None] * s[None] * jag
	zz = np.repeat(z[:, None], len(s), 1)
	m.grid(np.stack([x, y, zz], -1), uv_shell(x, zz), 0.0, turn=True)
	# Bauch: flach, der Rand läuft unter den Panzer
	deep = curve([(0, 0.0), (0.03, 0.04), (0.12, 0.085), (0.35, 0.105), (0.7, 0.085), (0.92, 0.04), (1, 0.0)], k)
	y = rim[:, None] - deep[:, None] * (1 - np.abs(s) ** 3.4)[None] ** 0.8 - 0.004 * (1 - np.abs(s) ** 8)[None]
	m.grid(np.stack([w[:, None] * s[None] * jag, y, zz], -1), uv_shell(x * 0.98, zz, True), 0.0)
	# Hals und Kopf: ein Körper aus Ringen, z läuft vom Schnabel in den Panzer
	kz = np.concatenate([[0, 0.004, 0.012, 0.025], np.linspace(0.045, 1, 26)])
	hz = -0.75 + kz * 0.55
	hw = curve([(0, 0.004), (0.012, 0.022), (0.05, 0.036), (0.13, 0.054), (0.25, 0.073), (0.36, 0.077), (0.46, 0.071), (0.6, 0.078), (0.8, 0.115), (1, 0.15)], kz)
	ht = curve([(0, 0.012), (0.012, 0.028), (0.05, 0.05), (0.13, 0.078), (0.25, 0.1), (0.36, 0.1), (0.46, 0.085), (0.6, 0.07), (0.8, 0.075), (1, 0.08)], kz)
	hb = curve([(0, -0.012), (0.012, -0.026), (0.05, -0.036), (0.13, -0.045), (0.25, -0.055), (0.36, -0.06), (0.46, -0.058), (0.6, -0.06), (0.8, -0.075), (1, -0.08)], kz)
	a = np.linspace(0, 2 * np.pi, 33)
	sx = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.9
	cy = np.cos(a)
	lift = curve([(0, 0.022), (0.3, 0.024), (0.6, 0.01), (1, 0.0)], kz)
	px = hw[:, None] * sx
	py = lift[:, None] + np.where(cy > 0, ht[:, None] * np.maximum(cy, 0) ** 0.92, hb[:, None] * np.maximum(-cy, 0) ** 0.8)
	# Schläfen über dem Auge treten vor, darunter liegt es in einer Mulde
	brow = np.exp(-((hz[:, None] + 0.655) / 0.03) ** 2)
	px = px * (1 + 0.05 * brow * np.exp(-((cy - 0.72) / 0.16) ** 2) - 0.045 * brow * np.exp(-((cy - 0.38) / 0.2) ** 2))
	pz = np.repeat(hz[:, None], len(a), 1)
	fold = np.abs(a / np.pi - 1)       # 1 oben, 0 unten
	col = np.zeros(px.shape + (3,))
	col[..., 2] = smooth(-0.3, -0.52, pz)
	m.grid(np.stack([px, py, pz + PULL], -1), uv_head(pz, 1 - np.repeat(fold[None], len(kz), 0)), col, ring=True, turn=True)
	# Augen: Kuppeln mit schwerem Lid
	r = np.linspace(0, 1, 7)[:, None]
	b = np.linspace(0, 2 * np.pi, 19)
	er, ez, ey = 0.0165, -0.655, 0.066
	for side in (1, -1):
		q = np.stack([side * (0.0485 + er * 0.75 * np.sqrt(np.maximum(1 - r ** 2, 0)) + 0 * b), ey + er * r * np.sin(b) * 0.88, ez + PULL + er * r * np.cos(b)], -1)
		u = np.stack([0.5 * (0.93 + 0.055 * r * np.cos(b)), 0.5 + 0.5 * (0.93 - 0.055 * r * np.sin(b))], -1)
		m.grid(q, u, (0, 0, 1), turn=side > 0)
	# Flossen: Mittellinie und Breite, Querschnitt wie ein Flügel
	fins = {
		False: dict(root=(0.235, 0.004, -0.235), line=[(0, 0, 0), (0.25, 0.13, -0.075), (0.5, 0.27, -0.07), (0.75, 0.405, 0.035), (1, 0.5, 0.185)],
			wide=[(0, 0.075), (0.15, 0.082), (0.35, 0.085), (0.55, 0.08), (0.8, 0.055), (0.94, 0.03), (1, 0.004)], thick=0.03, drop=-0.035, n=33),
		True: dict(root=(0.15, 0.0, 0.33), line=[(0, 0, 0), (0.3, 0.065, 0.055), (0.65, 0.115, 0.135), (1, 0.145, 0.225)],
			wide=[(0, 0.05), (0.3, 0.056), (0.6, 0.07), (0.85, 0.058), (1, 0.008)], thick=0.017, drop=-0.02, n=15),
	}
	for hind, f in fins.items():
		t = np.linspace(0, 1, f["n"])
		cx = curve([(q[0], q[1]) for q in f["line"]], t)
		cz = curve([(q[0], q[2]) for q in f["line"]], t)
		for _ in range(12):     # die Mittellinie glätten, sonst knickt die Hinterkante
			cx[1:-1], cz[1:-1] = (cx[:-2] + 2 * cx[1:-1] + cx[2:]) / 4, (cz[:-2] + 2 * cz[1:-1] + cz[2:]) / 4
		dx, dz = np.gradient(cx, t), np.gradient(cz, t)
		for _ in range(12):
			dx[1:-1], dz[1:-1] = (dx[:-2] + 2 * dx[1:-1] + dx[2:]) / 4, (dz[:-2] + 2 * dz[1:-1] + dz[2:]) / 4
		ln = np.hypot(dx, dz)
		nx, nz = -dz / ln, dx / ln          # quer zur Flosse, nach hinten
		wd = curve(f["wide"], t)
		c = 0.5 - 0.5 * np.cos(np.linspace(0, 1, 13) * np.pi)      # 0 Vorderkante, 1 Hinterkante
		prof = 2.6 * (np.sqrt(c) * 0.62 - 0.28 * c - 0.34 * c ** 2)
		th = f["thick"] * (1 - 0.72 * t) * (1 - smooth(0.93, 1.0, t))
		jag = 1 + 0.018 * np.sin(t * 42) * smooth(0.1, 0.3, t)
		for under in (False, True):
			off = (c[None] - 0.42) * 2 * wd[:, None]
			off = np.where(c[None] > 0.8, off * jag[:, None], off)
			xx = f["root"][0] + cx[:, None] + nx[:, None] * off
			zz2 = f["root"][2] + cz[:, None] + nz[:, None] * off
			yy = f["root"][1] + f["drop"] * t[:, None] ** 1.5 + th[:, None] * prof[None] * (-0.7 if under else 1.0)
			col = np.zeros(xx.shape + (3,))
			col[..., 1 if hind else 0] = t[:, None]
			for side in (1, -1):
				m.grid(np.stack([xx * side, yy, zz2], -1), uv_fin(np.repeat(c[None], len(t), 0), np.repeat(t[:, None], len(c), 1), hind, under), col, turn=(side > 0) == under)
	# Schwanz
	t = np.linspace(0, 1, 8)
	a = np.linspace(0, 2 * np.pi, 11)
	r = 0.032 * (1 - t) ** 0.8
	q = np.stack([r[:, None] * np.sin(a), -0.012 - 0.015 * t[:, None] + 0.7 * r[:, None] * np.cos(a), np.repeat((0.44 + 0.15 * t)[:, None], len(a), 1)], -1)
	m.grid(q, uv_fin(np.repeat((0.2 + 0.6 * np.abs(a / np.pi - 1))[None], 8, 0), np.repeat(t[:, None] * 0.6, len(a), 1), True), 0.0, ring=True, turn=True)
	return m


# ---------- Bild ----------
def cells(x, y, seeds, warp=0.0, seed=0):
	"""Abstand zur nächsten Naht und Nummer der Zelle"""
	if warp:
		x = x + warp * noise(x.shape, (26, 26), seed)
		y = y + warp * noise(x.shape, (26, 26), seed + 1)
	d = np.full((2,) + x.shape, 9.0, np.float32)
	who = np.zeros(x.shape, np.int32)
	for i, (sx, sy) in enumerate(seeds):
		e = np.hypot(x - sx, y - sy)
		near = e < d[0]
		d[1] = np.where(near, d[0], np.minimum(d[1], e))
		who[near] = i
		d[0] = np.where(near, e, d[0])
	return (d[1] - d[0]) / 2, who


def skin(x, y, size, seed, dark, pale, line=0.16, spread=0.35):
	"""Schuppenhaut: dunkle Platten mit hellen Nähten. x und y in Metern, size: Größe der Schuppen, auch als Feld"""
	gx, gy = x / size, y / size
	ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
	r = np.random.default_rng(seed)
	tab = r.random((3, 64, 64)).astype(np.float32)
	d1, d2, tone = np.full(x.shape, 9.0), np.full(x.shape, 9.0), np.zeros(x.shape)
	for a in (-1, 0, 1):
		for b in (-1, 0, 1):
			cx, cy = ix + a, iy + b
			px = cx + 0.5 + (tab[0, cx % 64, cy % 64] - 0.5) * 0.7
			py = cy + 0.5 + (tab[1, cx % 64, cy % 64] - 0.5) * 0.7
			e = np.hypot(gx - px, gy - py)
			near = e < d1
			d2 = np.where(near, d1, np.minimum(d2, e))
			tone = np.where(near, tab[2, cx % 64, cy % 64], tone)
			d1 = np.where(near, e, d1)
	seam = (d2 - d1) / 2
	plate = smooth(line * 0.35, line, seam)
	c = mix(np.broadcast_to(rgb(pale), x.shape + (3,)), rgb(dark), plate)
	c = c * (1 + spread * (tone - 0.5) * plate)[..., None]
	return c, plate * 0.7 + 0.3 * smooth(0, 0.45, seam)


def paint():
	img = np.zeros((S, S, 3))
	hgt = np.zeros((S, S))
	g = (np.arange(Q) + 0.5) / Q
	u, v = np.meshgrid(g, g)
	x, z = (u - 0.5) * 0.8, v + Z0 - 0.04
	k = np.clip((z - Z0) / LONG, 0, 1)
	w = np.maximum(half(k), 1e-4)
	rel = np.abs(x) / w
	# Hornplatten: fünf in der Mitte, vier auf jeder Seite, dahinter der Kranz am Rand
	mid = [(0, Z0 + a * LONG) for a in (0.10, 0.27, 0.46, 0.65, 0.82)]
	side = [(b * sx, Z0 + a * LONG) for a, b in ((0.18, 0.205), (0.36, 0.245), (0.56, 0.235), (0.74, 0.165)) for sx in (1, -1)]
	seeds = mid + side
	seam, who = cells(x, z, seeds, 0.004, 3)
	ring = 0.84 - 0.05 * smooth(0.0, 0.15, 0.15 - k)
	rimm = smooth(ring - 0.008, ring + 0.008, rel)
	# Randplatten: gleich lange Stücke des Umrisses
	kk = np.linspace(0, 1, 800)
	arc = np.concatenate([[0], np.cumsum(np.hypot(np.diff(half(kk)), np.diff(kk) * LONG))])
	part = np.interp(k, kk, arc / arc[-1]) * 12
	seg = np.abs(part - np.round(part)) * arc[-1] / 12
	edge = np.minimum(np.where(rel > ring, seg, seam), np.abs(rel - ring) * w * 0.9)
	pid = np.where(rel > ring, 20 + np.floor(part).astype(int) + 13 * (x > 0), who)
	r = np.random.default_rng(5)
	off = r.random((60, 6))
	cx = np.array([q[0] for q in seeds] + [0] * 60)[np.minimum(pid, 59)]
	cz = np.array([q[1] for q in seeds] + [0] * 60)[np.minimum(pid, 59)] + 0.05      # Strahlen gehen vom hinteren Rand aus
	mxz = np.interp((np.floor(part) + 0.5) / 12, arc / arc[-1], kk)
	cx = np.where(rel > ring, np.sign(x) * half(mxz) * 0.72, cx)
	cz = np.where(rel > ring, Z0 + mxz * LONG, cz)
	ang = np.arctan2(z - cz, x - cx)
	dist = np.hypot(x - cx, z - cz)
	o = off[np.minimum(pid, 59)]
	wob = noise(x.shape, (60, 60), 11)
	fine = noise(x.shape, (260, 260), 12)
	soft = noise(x.shape, (18, 18), 13)
	bent = ang + 0.22 * soft + 0.1 * wob     # Strahlen, die nie ganz gerade laufen
	ray = 0.46 + 0.13 * np.sin(bent * 5 + o[..., 0] * 40) + 0.17 * np.sin(bent * 13 + o[..., 1] * 40 + 1.5 * wob) + 0.14 * np.sin(bent * 31 + o[..., 2] * 40 + wob * 2) + 0.1 * np.sin(bent * 67 + o[..., 4] * 40)
	ray = np.clip(ray + 0.2 * fine + 0.26 * soft, 0, 1)
	c = mix(np.broadcast_to(rgb("241910"), x.shape + (3,)), rgb("553c1f"), smooth(0.2, 0.6, ray))
	c = mix(c, rgb("94703a"), smooth(0.58, 0.95, ray) * (0.25 + 0.65 * smooth(0.02, 0.09, dist)))
	c = mix(c, rgb("41481f"), 0.42 * smooth(-0.3, 0.8, soft))
	c = c * (0.86 + 0.3 * o[..., 3])[..., None]
	# Wachstumsringe, helle Naht mit dunklem Saum
	c = c * (1 - 0.1 * (0.5 + 0.5 * np.sin(edge * 900)) * smooth(0.03, 0.006, edge))[..., None]
	c = c * (1 - 0.35 * np.exp(-((edge - 0.006) / 0.003) ** 2))[..., None]
	c = mix(c, rgb("a98f5e"), smooth(0.003, 0.0014, edge) * 0.8)
	c = mix(c, rgb("bfa672"), smooth(0.97, 0.99, rel) * 0.7)
	# Algen und ein paar Seepocken
	c = mix(c, rgb("55603a"), 0.35 * smooth(0.35, 0.9, noise(x.shape, (34, 34), 21) + 0.4 * fine) * smooth(0.2, 0.9, k))
	h = smooth(0, SEAMS, edge) * 0.8 + 0.06 * ray + 0.05 * fine
	for _ in range(16):
		bx, bz, br = r.uniform(-0.25, 0.25), r.uniform(-0.2, 0.4), r.uniform(0.004, 0.009)
		e = np.hypot(x - bx, z - bz) / br
		c = mix(c, rgb("cfc6b2"), smooth(1.05, 0.9, e))
		c = mix(c, rgb("5a5146"), smooth(0.42, 0.3, e))
		h = h + 0.6 * smooth(1.1, 0.5, e) * smooth(0.2, 0.5, e)
	img[:Q, :Q] = c
	hgt[:Q, :Q] = h * 1.0
	# Bauchpanzer: hell, Mittelnaht und Querfugen
	c = mix(np.broadcast_to(rgb("d9c48e"), x.shape + (3,)), rgb("c0a266"), smooth(-0.4, 0.8, soft))
	lines = [np.abs(x + 0.003 * wob)] + [np.abs(z - (Z0 + a * LONG) + 0.12 * np.abs(x) * (a - 0.45) + 0.004 * wob) for a in (0.2, 0.34, 0.48, 0.62, 0.77)] + [np.abs(rel - 0.68) * w]
	e = np.min(lines, 0)
	c = c * (1 - 0.4 * smooth(0.005, 0.001, e))[..., None] * (1 + 0.07 * fine)[..., None]
	scal, sh = skin(x + 0.5, z + 1, 0.03, 31, "8c7a55", "dccb9c", 0.2)
	c = mix(c, scal, smooth(0.8, 0.86, rel) * 0.8)
	img[:Q, Q:] = c
	hgt[:Q, Q:] = smooth(0, 0.006, e) * 0.5 + 0.05 * fine
	# Kopf und Hals von der Seite. a: 0 Scheitel, 1 Kehle
	z = ((u - 0.01) / 0.98) * 0.62 - 0.78
	a = (v - 0.01) / 0.98
	neck = smooth(-0.55, -0.46, z)
	size = 0.034 * (1 - neck) + 0.021 * neck
	big, bh = skin(z + 2, a * 0.30 + 1, 0.034, 41, "3f2c18", "d9c08a", 0.13, 0.5)
	small, sh = skin(z + 2, a * 0.36 + 1, 0.017, 42, "5a4a30", "bfa878", 0.22, 0.4)
	c = mix(big, small, neck)
	h = bh * (1 - neck) + sh * neck * 0.7
	# große Platten auf dem Scheitel, nach unten heller, Kehle fast ohne Zeichnung
	under = smooth(0.52, 0.78, a)
	c = mix(c, rgb("dcc996"), under * 0.82)
	h = h * (1 - 0.7 * under)
	# Schnabel: glattes Horn
	beak = smooth(-0.712, -0.726, z + 0.02 * (a - 0.4))
	c = mix(c, mix(np.broadcast_to(rgb("6b5330"), a.shape + (3,)), rgb("c9b07a"), smooth(0.35, 0.75, a)), beak)
	h = h * (1 - beak) + 0.8 * beak
	# Maulspalte, leicht nach unten gezogen
	my = 0.585 + 0.45 * (z + 0.75) * smooth(-0.75, -0.66, z)
	lip = np.exp(-((a - my) / 0.007) ** 2) * smooth(-0.632, -0.645, z)
	c = c * (1 - 0.8 * lip)[..., None]
	h = h - 0.8 * lip
	# Nasenloch
	c = c * (1 - 0.8 * smooth(1.0, 0.5, np.hypot((z + 0.739) / 0.0045, (a - 0.32) / 0.022)))[..., None]
	# Haut um das Auge
	e = np.hypot((z + 0.655) / 0.021, (a - 0.385) / 0.075)
	c = mix(c, rgb("3a2a1a"), smooth(1.25, 1.0, e) * 0.85)
	c = c * (1 + 0.25 * np.exp(-((e - 1.35) / 0.12) ** 2))[..., None]
	c = c * (1 + 0.08 * fine + 0.08 * soft)[..., None]
	# Auge, liegt rechts unten im Feld, wo sonst nur Kehle im Panzer wäre
	p, q = (u - 0.93) / 0.055, (v - 0.93) / 0.055
	rr = np.hypot(p, q)
	eye = mix(np.broadcast_to(rgb("1c120a"), a.shape + (3,)), rgb("3a2714"), smooth(0.62, 0.8, rr))
	eye = mix(eye, rgb("070606"), smooth(0.6, 0.52, rr))
	eye = mix(eye, rgb("2b1f14"), smooth(-0.42, -0.6, q))      # Lid
	eye = mix(eye, rgb("ffffff"), smooth(0.14, 0.07, np.hypot(p + 0.22, q + 0.24)) * 0.9)
	mask = smooth(1.24, 1.2, rr)
	c = mix(c, eye, mask)
	h = h * (1 - mask) + mask * 0.5
	img[Q:, :Q] = c
	hgt[Q:, :Q] = h * 0.8
	# Flossen: große Schuppen an der Vorderkante, feine dahinter, heller Saum
	rows = Q // 3
	for row in range(3):
		vv = ((np.arange(Q)[row * rows:(row + 1) * rows + (Q - 3 * rows) * (row == 2)] - row * rows + 0.5) / (Q / 3))
		t, s = np.meshgrid((g - 0.01) / 0.98, np.clip((vv - 0.03) / 0.94, 0, 1))
		hind = row == 2
		lx, ly = t * (0.3 if hind else 0.62), s * (0.12 if hind else 0.165)
		big, bh = skin(lx + 1, ly * 1.0 + 1, 0.03, 51 + row, "35261a", "d2ba86", 0.13, 0.5)
		small, sh = skin(lx + 1, ly + 1, 0.0155, 61 + row, "46361f", "b59c68", 0.2, 0.45)
		mx = smooth(0.34, 0.24, np.abs(s - 0.14 + 0.03 * np.sin(t * 9))) if not hind else smooth(0.3, 0.1, s)
		c = mix(small, big, mx)
		h = sh * (1 - mx) * 0.7 + bh * mx
		c = mix(c, rgb("dcc892"), smooth(0.93, 0.985, s) * 0.8 + smooth(0.04, 0.0, s) * 0.5)
		if row == 1:
			c = mix(c, rgb("dccb98"), 0.72 - 0.35 * smooth(0.55, 0.95, t))
		c = c * (1 + 0.07 * noise(t.shape, (90, 30), 71 + row) + 0.1 * noise(t.shape, (9, 4), 81 + row))[..., None]
		img[Q + row * rows:Q + row * rows + len(vv), Q:] = c
		hgt[Q + row * rows:Q + row * rows + len(vv), Q:] = h * 0.7
	# Höhen zu Normalen (Bild oben ist in Godot und glTF grün = nach oben)
	dy, dx = np.gradient(hgt)
	n = np.stack([-dx * 5.0, dy * 5.0, np.ones_like(hgt)], -1)
	n /= np.linalg.norm(n, axis=-1, keepdims=True)
	pic = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
	return pic(img), pic(n * 0.5 + 0.5).resize((Q, Q), Image.LANCZOS)


def write(path, m, pics):
	p, n = np.concatenate(m.p).astype("<f4"), np.concatenate(m.n).astype("<f4")
	c = np.concatenate(m.c)
	col = np.concatenate([c, np.ones((len(c), 1))], 1).astype("<f4")
	parts = [p, n, np.concatenate(m.uv).astype("<f4"), col, np.concatenate(m.i).astype("<u2").ravel()]
	files = []
	for i in pics:
		b = io.BytesIO()
		i.save(b, "JPEG", quality=90, subsampling=0)
		files.append(b.getvalue())
	blob, views = b"", []
	for q in [a.tobytes() for a in parts] + files:
		views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(q)})
		blob += q + b"\0" * (-len(q) % 4)
	acc = [{"bufferView": i, "componentType": 5126, "count": len(p), "type": t} for i, t in enumerate(("VEC3", "VEC3", "VEC2", "VEC4"))]
	acc[0].update(min=p.min(0).tolist(), max=p.max(0).tolist())
	acc.append({"bufferView": 4, "componentType": 5123, "count": parts[4].size, "type": "SCALAR"})
	name = path.stem
	doc = {
		"asset": {"version": "2.0", "generator": "tools/make_turtle.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
		"nodes": [{"name": name, "mesh": 0}],
		"meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "COLOR_0": 3}, "indices": 4, "material": 0}]}],
		"materials": [{"name": name, "doubleSided": True, "normalTexture": {"index": 1}, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 0.55}}],
		"textures": [{"source": 0}, {"source": 1}], "images": [{"name": str(i), "mimeType": "image/jpeg", "bufferView": 5 + i} for i in range(2)],
		"accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}],
	}
	j = json.dumps(doc).encode()
	j += b" " * (-len(j) % 4)
	path.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)) + struct.pack("<II", len(j), 0x4E4F534A) + j
		+ struct.pack("<II", len(blob), 0x004E4942) + blob)
	print(name, parts[4].size // 3, "Dreiecke,", path.stat().st_size // 1024, "KB")


if __name__ == "__main__":
	out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "models")
	write(out / "turtle.glb", build(), paint())

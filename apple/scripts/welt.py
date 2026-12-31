"""Die Dinge der Welt: Bäume, Häuser, Tiere, Wolken, Schilder, alles rund und weich wie der Fuchs (Wunsch von Lukas, 30.12.2026).
Baut EINE Datei für beide Apps: apple/Wattbuch/Dinge.bin und src/buehne/welt/dinge.bin.
  blender -b -P apple/scripts/welt.py            (etwa eine Minute)
Maße in Metern, y hoch, vorn = +z, Ursprung am Boden in der Mitte. Jede Ecke trägt Ort, Richtung, Farbe (mit weichem
Schatten in den Kehlen) und vier Merkmale: Glut (leuchtet nachts), Wiegen (im Wind), Fach (0 fest, 1 und 2 = wird in der App
eingefärbt, z. B. Laub oder Dach), frei. Wo etwas steht, entscheidet die App (Welt/Bau.swift, welt/bau.ts)."""
import bpy, json, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
HIER = os.path.dirname(os.path.abspath(__file__)); APPLE = os.path.dirname(HIER); REPO = os.path.dirname(APPLE)
A = lambda *x: np.array(x, float)
rng = np.random.default_rng(7)
def rgb(h): return A((h >> 16) & 255, (h >> 8) & 255, h & 255) / 255
WEISS, HOLZ, RINDE, CREME, DUNKEL = rgb(0xFFFFFF), rgb(0xB98052), rgb(0x8A5A44), rgb(0xFFF3DF), rgb(0x4A3A4C)
ROT, GELB, PETROL, GLUT = rgb(0xD8574A), rgb(0xF5B64C), rgb(0x3E9C97), rgb(0xFFE29A)

# ---------- Körper: (Ecken, Flächen) ----------
def leere(): [bpy.data.objects.remove(o) for o in list(bpy.data.objects)]; [bpy.data.meshes.remove(m) for m in list(bpy.data.meshes)]
def obj(v, f):
  me = bpy.data.meshes.new('n'); me.from_pydata([tuple(map(float, p)) for p in v], [], [tuple(map(int, x)) for x in f]); o = bpy.data.objects.new('n', me); bpy.context.collection.objects.link(o); return o
def aus(o):
  dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); v = np.array([p.co[:] for p in me.vertices]); f = [tuple(p.vertices) for p in me.polygons]; bpy.data.objects.remove(o); return v, f
def mod(o, art, **k): m = o.modifiers.new(art, art); [setattr(m, a, b) for a, b in k.items()]; return m
def kugel(m, r, n=2):
  import bmesh; bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=n, radius=1); me = bpy.data.meshes.new('k'); bm.to_mesh(me); bm.free(); v = np.array([p.co[:] for p in me.vertices]) * (A(r, r, r) if np.isscalar(r) else A(*r)) + A(*m); return v, [tuple(p.vertices) for p in me.polygons]
def zusammen(*t):
  V, F, o = [], [], 0
  for v, f in t: V.append(v); F += [tuple(i + o for i in x) for x in f]; o += len(v)
  return np.vstack(V), F
def weich(t, voxel, glatt=6, ziel=None):
  """Körper verschmelzen, glätten und auf eine Zahl Dreiecke bringen"""
  o = obj(*zusammen(*t)); mod(o, 'REMESH', mode='VOXEL', voxel_size=voxel); mod(o, 'SMOOTH', factor=.6, iterations=glatt); v, f = aus(o)
  if ziel: o = obj(v, f); n = sum(len(x) - 2 for x in f); mod(o, 'DECIMATE', ratio=min(1, ziel / n)); v, f = aus(o)
  return v, f
def drehe(profil, n=16, welle=0, wn=7, zu=True):
  """Drehkörper um y: Profil [(r, y)] von unten nach oben; welle = der Saum wellt sich"""
  V, F = [], []; p = [(max(r, .0), y) for r, y in profil]
  for r, y in p:
    for i in range(n): w = 2 * math.pi * i / n; q = r * (1 + welle * math.cos(w * wn) * min(1, r)); V.append((math.cos(w) * q, y, math.sin(w) * q))
  for j in range(len(p) - 1):
    for i in range(n): a, b = j * n + i, j * n + (i + 1) % n; F.append((a, a + n, b + n, b))
  if zu: F.append(tuple(range(n))); F.append(tuple(reversed(range((len(p) - 1) * n, len(p) * n))))
  return np.array(V, float), F
def kasten(w, h, t, r=.06, m=(0, 0, 0), seg=2, spitz=None):
  """Kasten, Mitte unten in m, Kanten gerundet; spitz = (sx, sz) macht ihn oben schmaler"""
  x, z = w / 2, t / 2; sx, sz = spitz or (1, 1); v = [(-x, 0, -z), (x, 0, -z), (x, 0, z), (-x, 0, z), (-x * sx, h, -z * sz), (x * sx, h, -z * sz), (x * sx, h, z * sz), (-x * sx, h, z * sz)]
  o = obj(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
  if r: mod(o, 'BEVEL', width=min(r, w * .49, h * .49, t * .49), segments=seg, limit_method='NONE')
  v, f = aus(o); return v + A(*m), f
def prisma(b, h, t, r=.05, m=(0, 0, 0)):
  """Giebel: Dreieck in x/y, tief in z"""
  o = obj([(-b, 0, -t), (b, 0, -t), (0, h, -t), (-b, 0, t), (b, 0, t), (0, h, t)], [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)]); mod(o, 'BEVEL', width=r, segments=2, limit_method='NONE') if r else 0; v, f = aus(o); return v + A(*m), f
def rohr(p, r, n=8, zu=True):
  p = np.array(p, float); r = np.broadcast_to(r, len(p)).astype(float); V, F = [], []; t0 = p[1] - p[0]; q = np.cross(t0, A(0, 1, 0) if abs(t0[1]) < .9 * np.linalg.norm(t0) else A(1, 0, 0)); q /= np.linalg.norm(q)
  for i in range(len(p)):
    t = p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]; t /= np.linalg.norm(t); q = q - t * (q @ t); q /= np.linalg.norm(q); b = np.cross(t, q)
    for j in range(n): w = 2 * math.pi * j / n; V.append(p[i] + (q * math.cos(w) + b * math.sin(w)) * r[i])
  for i in range(len(p) - 1):
    for j in range(n): a, b = i * n + j, i * n + (j + 1) % n; F.append((a, b, b + n, a + n))
  if zu: F.append(tuple(reversed(range(n)))); F.append(tuple(range((len(p) - 1) * n, len(p) * n)))
  return np.array(V), F
def torus(R, r, n=24, k=8, von=0, bis=2 * math.pi, hoch=1):
  zu = abs(bis - von - 2 * math.pi) < 1e-6; p = [(math.cos(w) * R, math.sin(w) * R * hoch, 0) for w in np.linspace(von, bis, n + (0 if zu else 1), endpoint=not zu)]
  if not zu: return rohr(p, r, k)
  v, f = rohr(p, r, k, zu=False); a = (n - 1) * k; return v, f + [(a + j, a + (j + 1) % k, (j + 1) % k, j) for j in range(k)]
def um(t, x=0, y=0, z=0, weg=(0, 0, 0), mal=1):
  v, f = t; c, s = math.cos, math.sin; Rx = np.array([[1, 0, 0], [0, c(x), -s(x)], [0, s(x), c(x)]]); Ry = np.array([[c(y), 0, s(y)], [0, 1, 0], [-s(y), 0, c(y)]]); Rz = np.array([[c(z), -s(z), 0], [s(z), c(z), 0], [0, 0, 1]]); return (v * (A(mal, mal, mal) if np.isscalar(mal) else A(*mal))) @ (Rz @ Ry @ Rx).T + A(*weg), f
def beule(t, k, f=1.0, saat=0):
  """sanfte Unregelmäßigkeit"""
  v, g = t; m = v.mean(0); d = v - m; a = np.random.default_rng(saat).uniform(0, 6.28, 9); w = np.sin(v[:, 0] * f * 1.7 + a[0]) * np.sin(v[:, 1] * f * 1.9 + a[1]) + np.sin(v[:, 2] * f * 2.1 + a[2]) * .7; return m + d * (1 + w[:, None] * k), g

# ---------- Ding: Teile mit Farbe ----------
DINGE = {}
class Ding:
  def __init__(s, name, boden=True, kehle=1.0, weit=2.2): s.name, s.boden, s.kehle, s.weit, s.t = name, boden, kehle, weit, []; DINGE[name] = s
  def teil(s, netz, farbe, unten=None, glut=0, wiegt=0, fach=0, kante=35, malt=None):
    """unten = Farbe am unteren Rand (weicher Verlauf); wiegt = 1 oben ganz, am Fuß nicht; malt(v, n) → Farbe je Ecke"""
    s.t.append((netz, farbe, farbe if unten is None else unten, glut, wiegt, fach, kante, malt)); return s
KIPP = [Vector(v) for v in (lambda u, w: np.stack([np.sqrt(1 - u) * np.cos(w), np.sqrt(u), np.sqrt(1 - u) * np.sin(w)], 1))((np.arange(40) + .5) / 40, np.arange(40) * 2.399963)]
def fertig(d):
  ecken, alle, F, o = [], [], [], 0
  for netz, farbe, unten, glut, wiegt, fach, kante, malt in d.t:
    ob = obj(*netz); me = ob.data; me.calc_loop_triangles(); me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(kante)); v = np.array([p.co[:] for p in me.vertices]); t = np.array([x.vertices[:] for x in me.loop_triangles]); l = np.array([x.loops[:] for x in me.loop_triangles]).ravel()
    cn = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get('vector', cn); n = cn.reshape(-1, 3)[l]; p = v[t.ravel()]; fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]); gut = np.linalg.norm(fn, axis=1) > 1e-9; g3 = np.repeat(gut, 3); p, n = p[g3], n[g3]
    y0, y1 = v[:, 1].min(), max(v[:, 1].max(), v[:, 1].min() + 1e-6); h = ((p[:, 1] - y0) / (y1 - y0))[:, None]; h = h * h * (3 - 2 * h)
    c = malt(p, n) if malt else unten * (1 - h) + farbe * h; alle.append(v); F += [tuple(x + o) for x in t[gut]]; o += len(v)
    w = np.clip(p[:, 1:2] / 6, 0, 1) * wiegt; ecken.append(np.hstack([p, n, np.broadcast_to(c, p.shape), np.full((len(p), 1), glut), w, np.full((len(p), 1), fach / 255)])); bpy.data.objects.remove(ob)
  V = np.vstack(alle); baum = BVHTree.FromPolygons([tuple(x) for x in V], F); E = np.vstack(ecken)
  if d.kehle:
    # gemessen wird ein Stück innerhalb jeder Fläche, nicht genau an der Ecke: Die steckt oft in einem Nachbarteil
    k = np.round(E[:, :6], 4); u, wo = np.unique(k, axis=0, return_inverse=True); wo = wo.reshape(-1); P3 = E[:, :3].reshape(-1, 3, 3); innen = (P3 * .66 + P3.mean(1, keepdims=True) * .34).reshape(-1, 3); roh = np.empty(len(E))
    for i, x in enumerate(E):
      n = Vector(x[3:6]).normalized(); p = Vector(innen[i]) + n * .02; q = Vector((0, 1, 0)).rotation_difference(n); frei = 0
      for r in KIPP:
        s = q @ r; tr = baum.ray_cast(p, s, d.weit)[3]; b = -p.y / s.y if d.boden and s.y < -.01 and p.y > 0 else None; w = min(tr if tr is not None else d.weit, b if b is not None and b < d.weit else d.weit); frei += (w / d.weit) ** .6
      roh[i] = frei / len(KIPP)
    ao = np.bincount(wo, roh) / np.bincount(wo); a = ao[wo][:, None]; a = 1 - (1 - a) * d.kehle; E[:, 6:9] = E[:, 6:9] * (a * .80 + .20) * (A(1, 1, 1) - (1 - a) * A(.10, .16, .02))   # Kehlen dunkler und etwas kühler
  return E
def schreibe():
  kopf, roh = {}, b''
  for name, d in DINGE.items():
    E = fertig(d); q = np.hstack([np.round(E[:, :3] * 4096), np.rint(E[:, 3:6] * 127), np.rint(np.clip(E[:, 6:12], 0, 1) * 255)]).astype(np.int64); ecken, inv = np.unique(q, axis=0, return_inverse=True); f = {}
    for n, a in (('pos', (ecken[:, :3] / 4096).astype('<f4')), ('nor', np.hstack([ecken[:, 3:6], np.zeros((len(ecken), 1), int)]).astype('i1')), ('farbe', np.hstack([ecken[:, 6:9], np.full((len(ecken), 1), 255)]).astype('u1')), ('mal', np.hstack([ecken[:, 9:12], np.zeros((len(ecken), 1), int)]).astype('u1')), ('idx', inv.reshape(-1).astype('<u2'))):
      assert len(ecken) < 65536, name; f[n] = [len(roh), a.size]; b = a.tobytes(); roh += b + b'\0' * (-len(b) % 4)
    kopf[name] = f; print(f'{name:16s} {len(inv) // 3:6d} Dreiecke {len(ecken):6d} Ecken')
  j = json.dumps(kopf, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4); b = len(j).to_bytes(4, 'little') + j + roh
  for z in (os.path.join(APPLE, 'Wattbuch', 'Dinge.bin'), os.path.join(REPO, 'src', 'buehne', 'welt', 'dinge.bin')):
    with open(z, 'wb') as f: f.write(b)
  print('GESCHRIEBEN', len(b) // 1024, 'KB', len(DINGE), 'Dinge')

# ========== Bäume ==========
HELL, TIEF = WEISS, A(.62, .70, .70)          # Laub: Helligkeit, die Farbe kommt in der App dazu (Fach 1)
STAMM, FUSS = rgb(0x9A6A50), rgb(0x6E4A40)
def krone(baelle, ziel, voxel=.24): return beule(weich([kugel(m, r, 3) for m, r in baelle], voxel, 3, ziel), .02, .9, 3)
def baum(name, baelle, hoch, dick, ziel=660, rinde=STAMM, fuss=FUSS):
  d = Ding(name); y = hoch; d.teil(rohr([(0, -.4, 0), (0, .15, 0), (.04, y * .5, .02), (0, y + .5, 0)], [dick * 1.7, dick * 1.25, dick, dick * .8], 9), rinde, fuss)
  d.teil(krone(baelle, ziel), HELL, TIEF, wiegt=1, fach=1, kante=180)
  w = Ding(name + '_fern', kehle=.6); w.teil(rohr([(0, -.4, 0), (0, y + .5, 0)], [dick * 1.3, dick], 5), rinde, fuss); M = np.array([m for m, r in baelle], float); R = np.array([np.mean(r) for m, r in baelle]); lo, hi = (M - R[:, None]).min(0), (M + R[:, None]).max(0)
  w.teil(beule(kugel((lo + hi) / 2, (hi - lo) / 2 * .95, 2), .05, 1.0, 5), HELL, TIEF, wiegt=1, fach=1, kante=180)
baum('baum1', [((0, 4.6, 0), 1.95), ((1.25, 4.0, .35), 1.35), ((-1.2, 4.15, -.2), 1.4), ((.2, 3.95, 1.2), 1.3), ((-.25, 4.0, -1.2), 1.3), ((.35, 5.9, .1), 1.3)], 2.5, .27)
baum('baum2', [((0, 4.6, 0), (1.75, 1.9, 1.75)), ((.35, 6.6, .1), 1.45), ((-.9, 5.6, .4), 1.15), ((.8, 3.9, -.6), 1.2)], 2.8, .25)
baum('baum3', [((-1.0, 3.5, .1), 1.35), ((1.05, 3.7, -.1), 1.45), ((0, 4.6, .15), 1.45), ((.1, 3.4, .9), 1.1), ((0, 3.4, -.9), 1.1)], 2.0, .25)
baum('birke', [((0, 5.2, 0), (1.3, 1.9, 1.3)), ((.55, 4.1, .3), 1.05), ((-.55, 4.4, -.2), 1.0), ((.1, 6.7, 0), .95)], 3.0, .16, 440, rgb(0xF6EDE2), rgb(0xCDBFB8))
d = Ding('pappel'); PP = [(.0, 1.0), (.55, 1.05), (.92, 1.7), (1.08, 2.9), (1.05, 4.6), (.86, 6.6), (.55, 8.4), (.24, 9.5), (.0, 9.9)]
d.teil(rohr([(0, -.4, 0), (0, 1.6, 0)], [.26, .2], 8), STAMM, FUSS).teil(beule(drehe(PP, 14, zu=False), .03, .8), HELL, TIEF, wiegt=1, fach=1, kante=180)
Ding('pappel_fern', kehle=.6).teil(drehe([PP[i] for i in (0, 2, 4, 6, 8)], 8, zu=False), HELL, TIEF, wiegt=1, fach=1, kante=180)
def tanne(name, stufen, hoch, breit, n=16):
  """weiche Röcke übereinander, unten breit, der Saum leicht gewellt"""
  d = Ding(name); d.teil(rohr([(0, -.4, 0), (0, 1.4, 0)], [.34, .24], 8), STAMM, FUSS); w = Ding(name + '_fern', kehle=.6); y0 = 1.0; fern = [(0, y0 + .1)]
  for i in range(stufen):
    u = i / stufen; r = breit * (1 - u * .72); a = y0 + (hoch - y0) * u * .86; h = (hoch - y0) / stufen * (1.75 if i < stufen - 1 else 1.55); d.teil(um(drehe([(r * .35, a + .16), (r * .86, a), (r, a + h * .10), (r * .90, a + h * .26), (r * .55, a + h * .62), (r * .20, a + h * .92), (0, a + h)], n, .045, 5 + i % 2, zu=False), y=i * .7), HELL, TIEF, wiegt=1, fach=1, kante=180); fern += [(r * .95, a + h * .08), (r * .5, a + h * .55)]
  fern[-1] = (0, hoch + .4); w.teil(drehe(fern, 8, zu=False), HELL, TIEF, wiegt=1, fach=1, kante=70)
tanne('tanne1', 3, 7.6, 2.3); tanne('tanne2', 4, 9.6, 2.0); tanne('tanne3', 2, 4.0, 1.5, 14)

# ========== Büsche, Steine, Blumen ==========
Ding('busch1').teil(krone([((0, .45, 0), .85), ((.75, .35, .1), .62), ((-.7, .38, -.1), .66), ((.1, .85, -.1), .55)], 200, .16), HELL, TIEF, wiegt=1, fach=1, kante=180)
d = Ding('busch2'); K = [((0, .5, 0), .8), ((.55, .4, .35), .55), ((-.5, .45, .3), .55), ((0, .5, -.5), .55)]; kr = krone(K, 170, .16); d.teil(kr, HELL, TIEF, wiegt=1, fach=1, kante=180); haut = BVHTree.FromPolygons([tuple(x) for x in kr[0]], kr[1])
for i in range(16):
  w = i * 2.4; ri = Vector((math.cos(w), .15 + 1.1 * ((i * .618) % 1), math.sin(w))).normalized(); tr = haut.ray_cast(Vector((0, .45, 0)) + ri * 3, -ri)[0]
  if tr is not None: d.teil(kugel(tr + ri * .02, .085, 1), WEISS, fach=2, wiegt=1, kante=180)
def stein(name, b, ziel, saat):
  def malt(p, n): m = np.clip((n[:, 1:2] - .55) * 3.2, 0, 1); g = .86 + .14 * np.clip(p[:, 1:2], 0, 1); return rgb(0xC9BFBC) * g * (1 - m) + rgb(0xA8C46A) * m
  Ding(name).teil(beule(weich([kugel(m, r, 2) for m, r in b], .14, 4, ziel), .05, 1.3, saat), WEISS, kante=180, malt=malt)
stein('stein1', [((0, .25, 0), (.95, .75, .8)), ((.6, .1, .3), .5)], 160, 1); stein('stein2', [((0, .5, 0), (.8, 1.1, .75)), ((-.7, .15, .2), (.6, .5, .55)), ((.55, .1, -.3), .42)], 220, 2); stein('stein3', [((0, 0, 0), .42), ((.5, -.05, .2), .28), ((-.35, -.05, .35), .24)], 110, 4)
d = Ding('gras', kehle=0)
for i in range(7):
  w = i * 2.4; r = .10 + .05 * (i % 3); h = .42 + .22 * ((i * .618) % 1); a = A(math.cos(w), 0, math.sin(w)); d.teil(rohr([a * r - A(0, .06, 0), a * (r + .05) + A(0, h * .55, 0), a * (r + .20) + A(0, h, 0)], [.045, .036, .004], 3, zu=False), WEISS, A(.72, .82, .74), wiegt=6, fach=1, kante=180)
def blume(name, bluete, n=3):
  d = Ding(name, kehle=.4, weit=.4)
  for i in range(n):
    w = i * 2.1 + .4; r = .24; h = .42 + .12 * (i % 2); a = A(math.cos(w) * r, 0, math.sin(w) * r); d.teil(rohr([a - A(0, .05, 0), a + A(.02, h * .5, 0), a + A(0, h, 0)], [.018, .016, .014], 4, zu=False), rgb(0x7DB45C), wiegt=5, kante=180); bluete(d, a + A(0, h, 0), i)
def rad(d, m, i):
  for j in range(5): w = j / 5 * 6.283 + i; d.teil(um(kugel((0, 0, 0), (.085, .03, .055), 1), y=-w, weg=m + A(math.cos(w) * .085, .01, math.sin(w) * .085)), WEISS, fach=1, wiegt=5, kante=180)
  d.teil(kugel(m + A(0, .025, 0), .05, 1), rgb(0xFFD257), wiegt=5, kante=180)
def glocke(d, m, i): d.teil(um(drehe([(.0, 0), (.075, .02), (.10, .09), (.085, .17), (.05, .19)], 7, zu=False), weg=m - A(0, .03, 0)), WEISS, A(.86, .86, .86), fach=1, wiegt=5, kante=180)
blume('blume1', rad); blume('blume2', glocke)
d = Ding('sonnenblume', weit=.6); d.teil(rohr([(0, -.1, 0), (.03, .9, 0), (0, 1.75, .05)], [.05, .042, .035], 6), rgb(0x7DB45C), wiegt=2, kante=180)
for j in range(12): w = j / 12 * 6.283; d.teil(um(kugel((0, 0, 0), (.20, .085, .035), 1), z=w, weg=(math.cos(w) * .30, 1.78 + math.sin(w) * .30, .12)), rgb(0xFFC53D), rgb(0xF2A531), wiegt=2, kante=180)
d.teil(kugel((0, 1.78, .14), (.21, .21, .08), 2), rgb(0x7A4A32), wiegt=2, kante=180)
for s in (-1, 1): d.teil(um(kugel((0, 0, 0), (.26, .04, .11), 1), z=s * .5, weg=(s * .24, .8 + s * .12, 0)), rgb(0x86BE62), wiegt=2, kante=180)
d = Ding('pilz', weit=.5)
for m, g in (((0, 0, 0), 1), ((.28, 0, .12), .62), ((-.2, 0, .2), .5)): d.teil(um(drehe([(.09, -.05), (.075, .12), (.06, .26)], 8), weg=m, mal=g), CREME); d.teil(um(drehe([(.05, .22), (.20, .20), (.235, .25), (.19, .36), (.09, .43), (0, .445)], 12, zu=False), weg=m, mal=g), ROT, kante=180); [d.teil(kugel(A(*m) + A(math.cos(w) * .15, .36, math.sin(w) * .15) * g, .034 * g, 1), CREME, kante=180) for w in (0, 1.6, 3.1, 4.7)]

# ========== Häuser ==========
FENSTER = rgb(0xFFE9B8); RAHMEN = rgb(0xFFF8EC); TUER = rgb(0x4F8F8C)
def fenster(d, x, y, z, b=.8, h=1.0, y_dreh=0, laden=None, kasten_=None):
  v = lambda t: um(t, y=y_dreh, weg=(x, y, z)); d.teil(v(kasten(b + .22, h + .22, .12, .05, (0, -.11, 0))), RAHMEN); d.teil(v(kasten(b, h, .08, .03, (0, 0, .05))), FENSTER, glut=1); d.teil(v(kasten(.06, h, .05, .02, (0, 0, .09))), RAHMEN); d.teil(v(kasten(b, .06, .05, .02, (0, h * .52, .09))), RAHMEN)
  if laden is not None: [d.teil(v(kasten(.36, h + .1, .08, .04, (s * (b / 2 + .32), -.05, .04))), laden) for s in (-1, 1)]
  if kasten_ is not None: d.teil(v(kasten(b + .3, .2, .3, .06, (0, -.34, .14))), HOLZ); [d.teil(v(kugel((q, -.10, .16), .13, 1)), kasten_ if i % 2 else rgb(0x86BE62), kante=180) for i, q in enumerate(np.linspace(-b / 2, b / 2, 5))]
def dach(d, b, h, t, y, ueber=.45, dick=.26, fach=2):
  """Satteldach, First entlang z, dicke gerundete Platten"""
  l = math.hypot(b + ueber, h * (b + ueber) / b); w = math.atan2(h, b)
  for s in (-1, 1): d.teil(um(kasten(l + .12, dick, 2 * (t + ueber), .11, (0, 0, 0), 3), z=-s * w, weg=(s * (b + ueber) / 2, y + h - h * (b + ueber) / b / 2 + .02, 0)), WEISS, A(.86, .86, .88), fach=fach)
  d.teil(um(rohr([(0, 0, -t - ueber), (0, 0, t + ueber)], .19, 8), weg=(0, y + h + dick * .9, 0)), A(.92, .92, .92), fach=fach)
def tuer(d, x, z, farbe=TUER, b=.95, h=1.95): d.teil(kasten(b + .28, h + .16, .14, .07, (x, 0, z)), RAHMEN); d.teil(kasten(b, h, .10, .06, (x, 0, z + .07)), farbe); d.teil(kugel((x + b * .32, h * .48, z + .15), .055, 1), GELB); d.teil(kasten(b + .7, .16, .8, .06, (x, 0, z + .3)), rgb(0xD9CCC4))
def schornstein(d, x, z, y, h=1.5): d.teil(kasten(.62, h, .62, .08, (x, y, z)), rgb(0xD98E72)); d.teil(kasten(.78, .2, .78, .07, (x, y + h - .05, z)), rgb(0xF0DCCB))
d = Ding('haus1', kehle=.35, weit=2.5); d.teil(kasten(6.4, 7, 7.2, .14, (0, -4, 0), 3), WEISS, A(.95, .93, .92), fach=1); d.teil(prisma(3.1, 2.75, 3.5, .06, (0, 2.9, 0)), WEISS, fach=1); d.teil(kasten(6.6, 4.35, 7.4, .12, (0, -4, 0)), rgb(0xCDBDB6)); dach(d, 3.2, 2.8, 3.6, 3.0); tuer(d, -1.2, 3.6)
fenster(d, 1.35, 1.0, 3.62, 1.0, 1.1, 0, PETROL, rgb(0xF08AA0)); fenster(d, 0, 3.6, 3.6, .8, .9); [fenster(d, 3.22, 1.1, z, .85, 1.0, math.pi / 2) for z in (-1.7, 1.7)]; [fenster(d, -3.22, 1.1, z, .85, 1.0, -math.pi / 2) for z in (-1.7, 1.7)]; fenster(d, 0, 1.1, -3.62, .9, 1.0, math.pi); schornstein(d, 1.7, -1.5, 4.2)
d = Ding('haus2', kehle=.35, weit=2.5); d.teil(kasten(5.6, 9.4, 5.6, .14, (0, -4, 0), 3), WEISS, A(.95, .93, .92), fach=1); d.teil(prisma(2.7, 2.6, 2.7, .06, (0, 5.3, 0)), WEISS, fach=1); d.teil(kasten(5.8, 4.35, 5.8, .12, (0, -4, 0)), rgb(0xCDBDB6)); dach(d, 2.8, 2.6, 2.8, 5.4); tuer(d, 0, 2.8, ROT)
[fenster(d, s * 1.7, 1.05, 2.82, .8, 1.0) for s in (-1, 1)]; [fenster(d, s * 1.45, 3.4, 2.82, .85, 1.05, 0, rgb(0x7FA65A), rgb(0xF7D05A)) for s in (-1, 1)]; [[fenster(d, s * 2.82, y, z, .8, 1.0, s * math.pi / 2) for z in (-1.2, 1.2)] for s in (-1, 1) for y in (1.05, 3.4)]; schornstein(d, -1.4, 1.0, 6.4, 1.6)
d = Ding('laden', kehle=.35, weit=2.5); d.teil(kasten(7.2, 7.4, 6.0, .14, (0, -4, 0), 3), WEISS, A(.95, .93, .92), fach=1); d.teil(prisma(3.5, 2.3, 2.9, .06, (0, 3.3, 0)), WEISS, fach=1); d.teil(kasten(7.4, 4.35, 6.2, .12, (0, -4, 0)), rgb(0xCDBDB6)); dach(d, 3.6, 2.35, 3.0, 3.4); fenster(d, -1.3, .75, 3.02, 2.7, 1.35); tuer(d, 1.9, 3.0, rgb(0xE0823F))
for i in range(10): d.teil(um(kasten(.62, .12, 1.5, .05), x=.42, weg=(-2.85 + i * .62, 2.62, 3.65)), ROT if i % 2 else CREME)
fenster(d, 0, 4.0, 3.0, .9, .85); [fenster(d, s * 3.62, 1.2, z, .9, 1.0, s * math.pi / 2) for s in (-1, 1) for z in (-1.3, 1.3)]
d.teil(kasten(1.0, .5, .5, .06, (-2.4, .1, 3.5)), HOLZ); [d.teil(kugel((-2.7 + i * .2, .66, 3.42 + .16 * (i % 2)), .13, 1), (ROT, GELB, rgb(0xE98A3C))[i % 3], kante=180) for i in range(4)]
d = Ding('scheune', kehle=.35, weit=3); d.teil(kasten(8.4, 7.6, 10.5, .14, (0, -4, 0), 3), rgb(0xCB5A4B), rgb(0xB24B42)); d.teil(prisma(4.1, 3.2, 5.15, .06, (0, 3.5, 0)), rgb(0xCB5A4B)); dach(d, 4.2, 3.2, 5.25, 3.6, .5, .28, 0); [d.t.__setitem__(i, (d.t[i][0], rgb(0x8C7A86), rgb(0x7B6A78), *d.t[i][3:])) for i in range(len(d.t) - 3, len(d.t))]
d.teil(kasten(3.6, 3.3, .16, .07, (0, 0, 5.24)), CREME); d.teil(kasten(3.2, 3.05, .14, .05, (0, 0, 5.32)), rgb(0xB24B42)); [d.teil(um(kasten(.24, 4.1, .12, .05, (0, -2.05, 0)), z=s * .80, weg=(0, 1.55, 5.42)), CREME) for s in (-1, 1)]; fenster(d, 0, 4.4, 5.22, .9, .9)
d = Ding('kirche', kehle=.35, weit=3); d.teil(kasten(6.0, 9.2, 10, .14, (0, -4, -4), 3), WEISS, A(.95, .93, .92), fach=1); d.teil(prisma(2.9, 3.4, 4.9, .06, (0, 5.1, -4)), WEISS, fach=1); n0 = len(d.t); dach(d, 3.0, 3.4, 5.0, 5.2); d.t[n0:] = [(um(x[0], weg=(0, 0, -4)), *x[1:]) for x in d.t[n0:]]
d.teil(kasten(3.6, 14, 3.6, .16, (0, -4, 2.4), 3), WEISS, A(.95, .93, .92), fach=1); d.teil(kasten(4.0, .4, 4.0, .12, (0, 9.8, 2.4)), rgb(0xE9D9CB)); d.teil(um(drehe([(2.75, 0), (2.45, .5), (1.7, 2.0), (.8, 4.4), (.12, 6.6), (0, 6.7)], 4, zu=False), y=math.pi / 4, weg=(0, 10.1, 2.4)), WEISS, A(.86, .86, .88), fach=2); d.teil(kugel((0, 16.95, 2.4), .24, 2), GELB)
d.teil(um(drehe([(.95, 0), (.95, .1), (0, .1)], 20), x=math.pi / 2, weg=(0, 7.7, 4.2)), CREME, glut=.6); d.teil(kasten(.10, .66, .06, .02, (0, 7.7, 4.33)), DUNKEL); d.teil(um(kasten(.10, .46, .06, .02), z=-1.9, weg=(0, 7.7, 4.33)), DUNKEL); tuer(d, 0, 4.2, rgb(0x9A6440), 1.3, 2.3)
[fenster(d, s * 3.02, 1.6, z, .8, 2.0, s * math.pi / 2) for s in (-1, 1) for z in (-6.8, -4.2, -1.6)]
d = Ding('muehle', kehle=.35, weit=3); d.teil(drehe([(3.2, -3), (3.1, 0), (2.5, 4.5), (2.05, 8.0), (2.0, 8.3)], 22), rgb(0xFFF3E2), rgb(0xE9D6C8), kante=50); d.teil(um(drehe([(2.35, 0), (2.4, .25), (2.1, 1.0), (1.4, 1.9), (.5, 2.4), (0, 2.5)], 22, zu=False), weg=(0, 8.2, 0)), rgb(0xD0644C), rgb(0xB8513F), kante=60); tuer(d, 0, 3.02, TUER, 1.0, 1.9); fenster(d, 0, 4.0, 2.55, .75, .95); fenster(d, 0, 6.3, 2.24, .6, .75); d.teil(rohr([(0, 9.0, 1.4), (0, 9.0, 3.0)], .22, 8), HOLZ)
d = Ding('muehlrad', boden=False, weit=1)
for j in range(4):
  t = [rohr([(0, .2, 0), (0, 6.2, 0)], [.13, .09], 6)] + [kasten(.09, 4.7, .06, .02, (x, 1.4, 0)) for x in (.5, 1.05)] + [kasten(1.05, .08, .06, .02, (.55, 1.45 + k * .66, 0)) for k in range(8)]; [d.teil(um(x, z=j * math.pi / 2), CREME if i else HOLZ) for i, x in enumerate(t)]; d.teil(um(kasten(.5, 4.6, .03, .01, (.77, 1.45, -.02)), z=j * math.pi / 2), rgb(0xF4D9B4))
d.teil(kugel((0, 0, .05), .38, 2), ROT)

# ========== Am Weg ==========
d = Ding('laterne', weit=1); d.teil(rohr([(0, -.3, 0), (0, .5, 0), (0, 3.7, 0), (.12, 4.15, 0), (.5, 4.4, 0), (.95, 4.3, 0)], [.13, .10, .065, .06, .055, .05], 8), PETROL); d.teil(um(drehe([(.05, .22), (.20, .12), (.30, -.06)], 12), weg=(1.0, 4.18, 0)), PETROL); d.teil(kugel((1.0, 4.08, 0), .19, 2), GLUT, glut=1)
d = Ding('zaun', weit=.8); [d.teil(kasten(.16, 1.45, .16, .06, (x, -.35, 0), 2, (.8, .8)), CREME, rgb(0xE6D3C2)) for x in (-1.2, 1.2)]; [d.teil(kasten(2.5, .15, .09, .04, (0, y, 0)), CREME) for y in (.35, .75)]
d = Ding('bank', weit=.8); [d.teil(kasten(1.8, .08, .14, .03, (0, .46, z)), HOLZ) for z in (-.17, 0, .17)]; [d.teil(um(kasten(1.8, .13, .07, .03, (0, y, 0)), x=-.18, weg=(0, 0, -.12)), HOLZ) for y in (.66, .86)]; [d.teil(kasten(.10, .5, .5, .04, (x, -.02, 0)), PETROL) for x in (-.7, .7)]
d = Ding('wegweiser', weit=.8); d.teil(rohr([(0, -.3, 0), (0, 2.3, 0)], [.09, .075], 8), HOLZ, RINDE); d.teil(kugel((0, 2.34, 0), .12, 1), ROT)
for y, w, f in ((1.85, .5, GELB), (1.45, -2.2, CREME)): d.teil(um(zusammen(kasten(1.0, .28, .08, .05, (.45, 0, .05)), um(prisma(.14, .22, .04, .02), z=-math.pi / 2, weg=(.94, .14, .05))), y=w, weg=(0, y, 0)), f)
d = Ding('pfosten', weit=.5); d.teil(kasten(.17, 1.45, .13, .05, (0, -.35, 0), 3, (.85, .7)), CREME, rgb(0xE9DCCF)); d.teil(kasten(.175, .17, .135, .04, (0, .76, 0)), DUNKEL); [d.teil(kasten(.09, .11, .03, .02, (0, .79, s * .065)), rgb(0xFFB84A), glut=1) for s in (-1, 1)]
for name, zu in (('tafel', 1), ('tafel_links', -1)):   # Winkel zeigen nach rechts oder links
  d = Ding(name, weit=.8); d.teil(rohr([(0, -.3, 0), (0, 1.0, 0)], .06, 8), DUNKEL); d.teil(kasten(1.5, .95, .10, .14, (0, .9, 0), 4), CREME); d.teil(kasten(1.36, .81, .06, .11, (0, .97, .04), 4), ROT)
  for q in (-.36, 0, .36): [d.teil(um(kasten(.13, .42, .04, .03, (0, -.21, 0)), z=s * zu * .62, weg=(q, 1.375 + s * .15, .09)), CREME) for s in (-1, 1)]
d = Ding('stamm', weit=1); d.teil(rohr([(-3.4, .45, 0), (-1, .52, .04), (1.5, .46, -.05), (3.4, .42, 0)], [.46, .42, .38, .34], 12), HOLZ, RINDE, kante=60); [d.teil(um(drehe([(r * .99, 0), (r * .97, .02), (0, .025)], 12), z=-s * math.pi / 2, weg=(s * 3.4, y, 0)), rgb(0xF2D2A2)) for s, r, y in ((-1, .46, .45), (1, .34, .42))]; d.teil(rohr([(-1.2, .8, .1), (-1.0, 1.25, .3), (-1.05, 1.6, .5)], [.15, .11, .07], 7), HOLZ); d.teil(krone([((-1.1, 1.75, .55), .42), ((-.8, 1.6, .7), .3)], 90, .12), HELL, TIEF, fach=1, wiegt=1, kante=180)
d = Ding('kegel', weit=.5); d.teil(kasten(.46, .07, .46, .03), ROT); d.teil(drehe([(.17, .05), (.135, .22)], 14), rgb(0xF28A3E)); d.teil(drehe([(.135, .22), (.095, .42)], 14), CREME); d.teil(drehe([(.095, .42), (.045, .64), (.02, .67)], 14), rgb(0xF28A3E))
d = Ding('schranke', weit=.8); [d.teil(kasten(.1, 1.2, .1, .04, (x, 0, 0)), PETROL) for x in (-1.0, 1.0)]; [d.teil(kasten(.6, .08, .5, .03, (x, 0, 0)), PETROL) for x in (-1.0, 1.0)]; [d.teil(kasten(.43, .24, .09, .05, (-1.03 + i * .412, y, .07)), CREME if i % 2 else ROT) for i in range(6) for y in (.45, .85)]; [d.teil(kugel((x, 1.32, 0), .13, 2), rgb(0xFFC04A), glut=1) for x in (-1.0, 1.0)]
Ding('erde').teil(weich([kugel((0, .1, 0), (1.3, .75, 1.5), 3), kugel((.7, 0, .5), (.8, .5, .8), 3)], .16, 5, 160), rgb(0xC08A5E), rgb(0xA06F4C), kante=180)
d = Ding('ballen', weit=1); v, f = um(drehe([(.55, -.78), (.98, -.74), (1.05, -.62), (1.05, .62), (.98, .74), (.55, .78)], 22), x=math.pi / 2, weg=(0, 1.05, 0)); d.teil((v, f), rgb(0xF2CB6C), rgb(0xD9A84E), kante=50); [d.teil(um(torus(r, .035, 20, 5), weg=(0, 1.05, s * .79)), rgb(0xCF9C48)) for s in (-1, 1) for r in (.25, .5, .78)]; [d.teil(um(torus(1.05, .025, 24, 5), weg=(0, 1.05, z)), CREME) for z in (-.35, .35)]
d = Ding('gitter', weit=.6); d.teil(rohr([(-1.5, 1.0, 0), (1.5, 1.0, 0)], .05, 8), GELB); d.teil(rohr([(-1.5, .25, 0), (1.5, .25, 0)], .035, 6), CREME); [d.teil(rohr([(x, -.2, 0), (x, 1.0, 0)], .035, 6), CREME) for x in np.linspace(-1.45, 1.45, 7)]
for name, f0, f1 in (('bogen', WEISS, CREME),):
  d = Ding(name, weit=1.5)
  for i in range(17): a, b = math.pi * i / 17, math.pi * (i + 1.02) / 17; v, f = torus(6.7, .85, 3, 14, a, b, .97); d.teil((v + A(0, .1, 0), f), f1 if i % 2 else f0, fach=0 if i % 2 else 1, kante=60)
  [d.teil(kasten(2.2, .5, 2.2, .2, (s * 6.7, -.2, 0), 3), DUNKEL) for s in (-1, 1)]; d.teil(kasten(5.4, 1.15, .22, .10, (0, 7.55, .85), 3), CREME); [d.teil(kasten(.26, .26, .05, .03, (-2.34 + i * .26 * 1.5, 7.72 + .32 * (i % 2), .97)), DUNKEL) for i in range(13)]

# ========== Tiere und Leute ==========
AUGE = rgb(0x2B1B24); NASE = rgb(0xF2A0A0)
def augen(d, x, y, z, r=.035): [(d.teil(kugel((s * x, y, z), (r, r * 1.25, r * .6), 1), AUGE, kante=180), d.teil(kugel((s * x + r * .3, y + r * .5, z + r * .5), r * .34, 1), WEISS, kante=180)) for s in (-1, 1)]
d = Ding('schaf', weit=1); d.teil(krone([((0, .72, 0), (.42, .36, .5)), ((.2, .85, .2), .28), ((-.2, .85, .1), .28), ((.18, .82, -.25), .28), ((-.18, .84, -.28), .28), ((0, .62, -.42), .27), ((0, .66, .3), .32)], 420, .10), rgb(0xFFF7EA), rgb(0xE9D8CC), kante=180)
d.teil(kugel((0, .95, .60), (.17, .20, .22), 2), rgb(0x6A5260), kante=180); d.teil(krone([((0, 1.12, .50), .15), ((.1, 1.08, .52), .11), ((-.1, 1.08, .52), .11)], 90, .06), rgb(0xFFF7EA), kante=180); [d.teil(um(kugel((0, 0, 0), (.15, .045, .075), 1), z=-s * .35, weg=(s * .23, 1.0, .53)), rgb(0x6A5260), kante=180) for s in (-1, 1)]; augen(d, .085, 1.0, .785, .032); [d.teil(rohr([(x, 0, z), (x, .5, z)], [.075, .065], 8), rgb(0x6A5260)) for x in (-.18, .18) for z in (-.26, .26)]
d = Ding('kuh', weit=1.2); FL = lambda p, n: np.where((np.sin(p[:, 0:1] * 4.1 + 1) + np.sin(p[:, 1:2] * 3.7) + np.sin(p[:, 2:3] * 3.3 + 2) > .75), rgb(0x9A6048), rgb(0xFFF6EA)); d.teil(weich([kugel((0, 1.05, 0), (.46, .44, .82), 3), kugel((0, 1.1, .55), (.40, .42, .4), 3), kugel((0, 1.05, -.55), (.44, .44, .4), 3)], .10, 5, 420), WEISS, kante=180, malt=FL)
d.teil(weich([kugel((0, 1.45, 1.12), (.23, .25, .27), 3), kugel((0, 1.33, 1.34), (.19, .14, .17), 3)], .06, 4, 240), rgb(0xFFF6EA), kante=180); d.teil(kugel((0, 1.32, 1.41), (.185, .13, .12), 2), rgb(0xF4B7AE), kante=180); augen(d, .13, 1.52, 1.335, .042); [d.teil(um(kugel((0, 0, 0), (.17, .05, .09), 1), z=-s * .3, weg=(s * .33, 1.5, 1.05)), rgb(0x9A6048), kante=180) for s in (-1, 1)]; [d.teil(rohr([(s * .14, 1.64, 1.08), (s * .22, 1.80, 1.10)], [.05, .02], 6), rgb(0xE9D2B0)) for s in (-1, 1)]; [d.teil(rohr([(x, 0, z), (x, .8, z)], [.10, .12], 8), rgb(0xFFF6EA), rgb(0x6A5260)) for x in (-.26, .26) for z in (-.55, .55)]; d.teil(rohr([(0, 1.3, -.88), (0, .95, -1.05), (.03, .55, -1.05)], [.04, .03, .03], 6), rgb(0xFFF6EA)); d.teil(kugel((.03, .5, -1.05), (.07, .12, .07), 1), rgb(0x9A6048), kante=180)
d = Ding('vogel', boden=False, weit=.3); d.teil(weich([kugel((0, .17, 0), (.12, .12, .19), 3), kugel((0, .28, .13), .10, 3)], .035, 4, 160), rgb(0x5C86C4), rgb(0xFFF3DF), kante=180); d.teil(rohr([(0, .275, .22), (0, .265, .32)], [.035, .004], 6), GELB); augen(d, .06, .31, .195, .018); d.teil(um(kasten(.10, .02, .2, .01), x=.25, weg=(0, .17, -.26)), rgb(0x3E649C))
Ding('fluegel', boden=False, kehle=0).teil(beule(kugel((.2, 0, 0), (.22, .02, .11), 2), 0), rgb(0x3E649C), kante=180)
def fan(name, fell, hell, ohren, schnauze=.10):
  """steht am Straßenrand und jubelt: runder Kopf, Trikot (Fach 1), Arme hoch"""
  d = Ding(name, weit=1); d.teil(drehe([(.0, .10), (.20, .13), (.27, .30), (.26, .52), (.19, .74), (.10, .82), (0, .84)], 16, zu=False), WEISS, A(.88, .88, .9), fach=1, kante=180); [d.teil(rohr([(s * .11, 0, .0), (s * .11, .24, 0)], [.085, .09], 8), fell) for s in (-1, 1)]; [d.teil(kugel((s * .11, .03, .05), (.09, .06, .14), 1), DUNKEL, kante=180) for s in (-1, 1)]
  d.teil(kugel((0, 1.05, 0), (.30, .275, .27), 3), fell, kante=180); d.teil(kugel((0, .98, .18), (.15, .11, schnauze + .03), 2), hell, kante=180); d.teil(kugel((0, 1.02, .19 + schnauze), (.042, .03, .03), 1), AUGE, kante=180); augen(d, .115, 1.09, .245, .036); [d.teil(kugel((s * .19, 1.0, .19), (.05, .035, .02), 1), NASE, kante=180) for s in (-1, 1)]
  for s in (-1, 1): d.teil(rohr([(s * .20, .66, 0), (s * .36, .82, .03), (s * .42, 1.10, .05)], [.075, .07, .06], 8), WEISS, fach=1, kante=180); d.teil(kugel((s * .43, 1.17, .05), .078, 2), fell, kante=180)
  ohren(d, fell, hell); return d
def rund(d, a, b): [(d.teil(kugel((s * .21, 1.27, -.02), (.10, .10, .06), 2), a, kante=180), d.teil(kugel((s * .21, 1.27, .025), (.06, .06, .03), 1), b, kante=180)) for s in (-1, 1)]
def lang(d, a, b): [(d.teil(um(kugel((0, .22, 0), (.075, .25, .05), 2), z=-s * .16, weg=(s * .11, 1.20, 0)), a, kante=180), d.teil(um(kugel((0, .22, .03), (.04, .18, .03), 1), z=-s * .16, weg=(s * .11, 1.20, 0)), NASE, kante=180)) for s in (-1, 1)]
def spitz(d, a, b): [d.teil(um(drehe([(.12, 0), (.08, .12), (.03, .22), (0, .24)], 8, zu=False), z=-s * .35, weg=(s * .17, 1.21, 0), mal=(1, 1, .6)), a, kante=180) for s in (-1, 1)]
fan('fan1', rgb(0xB07A56), rgb(0xF3DCC0), rund); fan('fan2', rgb(0xF6EADC), rgb(0xFFFFFF), lang, .05); fan('fan3', rgb(0x8E8AA8), rgb(0xEDE8F2), spitz, .06); fan('fan4', rgb(0xF2B8A8), rgb(0xF9D5C8), spitz, .11)
d = Ding('fahne', kehle=0); d.teil(rohr([(0, .6, 0), (0, 2.3, 0)], .022, 6), HOLZ); V_ = [(x, y, .05 * math.sin(x * 9)) for x in np.linspace(.02, .72, 8) for y in (1.72, 2.24)]; F_ = [(i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1) for i in range(7)]; d.teil((V_, F_), WEISS, fach=1, kante=180); d.teil((V_, [tuple(reversed(x)) for x in F_]), WEISS, fach=1, kante=180)

# ========== Himmel, Bahn, Wasser ==========
def wolke(name, b): Ding(name, boden=False, kehle=.5, weit=3).teil(weich([kugel(m, r, 3) for m, r in b], .20, 3, 620), WEISS, A(.80, .82, .92), kante=180)
wolke('wolke1', [((0, .7, 0), (1.7, 1.2, 1.2)), ((1.6, .45, .1), (1.2, .8, .9)), ((-1.6, .5, 0), (1.3, .9, .95)), ((.5, 1.4, -.1), 1.0), ((-2.7, .25, 0), (.8, .5, .6)), ((2.7, .2, 0), (.7, .45, .55))]); wolke('wolke2', [((0, .6, 0), (1.4, 1.0, 1.0)), ((1.1, .35, 0), (1.0, .65, .8)), ((-1.0, .4, .1), (.95, .7, .8)), ((-.2, 1.2, 0), .8)]); wolke('wolke3', [((0, .4, 0), (2.4, .7, .9)), ((1.4, .65, 0), (1.1, .8, .8)), ((-1.2, .6, 0), (1.2, .75, .8)), ((3.0, .2, 0), (.9, .4, .5)), ((-3.0, .2, 0), (.9, .4, .5))])
def turm(name, saat, b, lagen, ziel, tief=.62):
  """Große Quellwolke (Wunsch von Lukas, 31.12.2026): Lagen von dicken Ballen übereinander, darauf kleinere wie Blumenkohl, unten flach.
  lagen = [(Höhe, halbe Breite, Ballen, Radius)], b = wie weit die Lagen verrutschen. Eigener Würfel, damit die übrigen Modelle bleiben, wie sie sind"""
  z = np.random.default_rng(saat); k = []
  for y, w, n, r in lagen:
    schief = z.uniform(-b, b)
    for i in range(n):
      u = (i + .5) / n * 2 - 1; m = A(u * w + schief + z.uniform(-.2, .2), y + z.uniform(-.15, .25) * r, z.uniform(-.5, .5) * w * tief); g = r * (1 - .35 * u * u) * z.uniform(.85, 1.15); k.append((m, g))
      for _ in range(9): d = z.normal(size=3); d[1] = abs(d[1]) * .8 + .1; d /= np.linalg.norm(d); q = z.uniform(.26, .46); k.append((m + d * g * .86, g * q))
  v, f = weich([kugel(tuple(m), r, 2) for m, r in k], .13, 2, ziel); v[:, 1] = np.where(v[:, 1] < 0, v[:, 1] * .22, v[:, 1])
  Ding(name, boden=False, kehle=.75, weit=2.4).teil((v, f), WEISS, A(.70, .75, .90), kante=180)
turm('turm1', 3, .5, [(.35, 4.2, 6, 1.15), (1.6, 2.7, 4, 1.25), (3.0, 1.6, 3, 1.15), (4.3, .7, 2, 1.0)], 5200)
turm('turm2', 8, .7, [(.35, 5.4, 8, 1.05), (1.4, 3.6, 5, 1.10), (2.5, 1.5, 2, 1.05)], 4800)
turm('turm3', 21, .9, [(.3, 3.2, 5, 1.05), (1.5, 2.2, 3, 1.25), (2.9, 1.5, 3, 1.20), (4.3, 1.2, 2, 1.10), (5.5, .5, 1, 1.05)], 5200)
d = Ding('ballon', boden=False, weit=4); BP = [(.55, 0), (1.1, .9), (2.6, 2.9), (4.2, 5.3), (5.05, 7.8), (4.9, 9.9), (3.9, 11.8), (2.2, 13.0), (0, 13.4)]; n = 32; v, f = drehe(BP, n, zu=False)
for q in range(2): d.teil((v + A(0, 3.2, 0), [x for i, x in enumerate(f) if ((i % n) // 4) % 2 == q]), WEISS if q else CREME, A(.90, .88, .92) if q else rgb(0xE9D8CC), fach=1 if q else 0, kante=180)
d.teil(um(torus(.62, .10, 20, 6), x=math.pi / 2, weg=(0, 3.2, 0)), DUNKEL); [d.teil(rohr([(x * .6, 1.2, z * .6), (x * .42, 3.2, z * .42)], .025, 4), DUNKEL) for x in (-1, 1) for z in (-1, 1)]; d.teil(kasten(1.5, 1.15, 1.5, .22, (0, 0, 0), 3, (1.1, 1.1)), HOLZ, RINDE); d.teil(um(torus(.80, .10, 4, 6), x=math.pi / 2, y=0, weg=(0, 1.2, 0), mal=(1.15, 1, 1.15)), rgb(0xE9C08E)); d.teil(kugel((0, 2.7, 0), (.22, .45, .22), 2), rgb(0xFFC45A), glut=1)
RAD = lambda d, z, r=.46: [d.teil(um(drehe([(r, -.08), (r, .08)], 14), z=math.pi / 2, weg=(s * .95, r, z)), DUNKEL) for s in (-1, 1)]
d = Ding('lok', weit=2); d.teil(kasten(2.2, .5, 7.8, .14, (0, .55, 0)), DUNKEL); [RAD(d, z) for z in (3.0, 1.9, .6)]; RAD(d, -1.9, .72); RAD(d, -3.2, .72); d.teil(um(drehe([(.0, -.1), (.85, -.08), (.98, .05), (.98, 5.0), (.0, 5.0)], 20, zu=False), x=math.pi / 2, weg=(0, 1.95, -1.3)), PETROL, kante=50); [d.teil(um(torus(.99, .05, 20, 6), weg=(0, 1.95, z)), GELB) for z in (.2, 1.8, 3.2)]; d.teil(um(drehe([(.80, 0), (.74, .12), (0, .16)], 18), x=math.pi / 2, weg=(0, 1.95, 3.7)), DUNKEL); d.teil(kugel((0, 2.0, 3.95), .24, 2), GLUT, glut=1)
d.teil(drehe([(.24, 2.8), (.22, 3.7), (.36, 4.1), (.40, 4.35), (.30, 4.37)], 14), DUNKEL); d.t[-1] = (um(d.t[-1][0], weg=(0, 0, 2.6)), *d.t[-1][1:]); d.teil(kugel((0, 2.95, .9), (.38, .34, .38), 2), GELB); d.teil(kasten(2.3, 2.7, 2.6, .18, (0, 1.0, -2.6), 3), ROT); d.teil(kasten(2.7, .26, 3.1, .12, (0, 3.7, -2.6), 3), CREME); [d.teil(kasten(.06, .9, 1.4, .02, (s * 1.16, 2.4, -2.6)), FENSTER, glut=1) for s in (-1, 1)]
d = Ding('wagen', weit=2); d.teil(kasten(2.2, .4, 8.4, .12, (0, .6, 0)), DUNKEL); [RAD(d, z) for z in (-3.1, -2.0, 2.0, 3.1)]; d.teil(kasten(2.45, 2.4, 8.4, .26, (0, .95, 0), 4), WEISS, A(.9, .9, .92), fach=1); d.teil(kasten(2.7, .32, 8.7, .15, (0, 3.3, 0), 3), CREME); d.teil(kasten(2.5, .16, 8.44, .06, (0, 1.65, 0)), GELB); [d.teil(kasten(.06, .95, 1.05, .02, (s * 1.22, 2.05, z)), FENSTER, glut=1) for s in (-1, 1) for z in np.linspace(-3.2, 3.2, 5)]
d = Ding('boot', weit=1.5); o = weich([kugel((0, .25, 0), (.8, .55, 2.3), 3)], .12, 3, 260); d.teil((o[0] * A(1, 1, 1) - A(0, .1, 0), o[1]), rgb(0xE2654F), CREME, kante=180); d.teil(rohr([(0, .5, .3), (0, 5.4, .3)], [.07, .05], 6), HOLZ)
def segel(p, dick=.05): V = [(x + s * dick, y, z) for s in (-1, 1) for x, y, z in p]; n = len(p); return V, [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
d.teil(segel([(0, 1.0, .18), (.05, 1.0, -2.2), (.18, 2.6, -1.5), (.10, 4.2, -.5), (0, 5.2, .18)]), CREME, rgb(0xF6D9B8)); d.teil(segel([(0, 1.0, .45), (0, 4.6, .45), (.12, 2.2, 1.5), (0, 1.0, 2.0)]), WEISS, fach=1)
d = Ding('mast', weit=2); d.teil(drehe([(1.15, -3), (.95, 0), (.52, 34)], 16), WEISS, rgb(0xEDE2DC), kante=60)
d = Ding('gondel', boden=False, weit=1); d.teil(weich([kugel((0, 0, -.6), (.85, .8, 2.0), 3)], .22, 3, 200), WEISS, rgb(0xE3D8D6), kante=180); d.teil(kugel((0, 0, 1.35), (.62, .62, .5), 2), ROT, kante=180)
d = Ding('blatt', boden=False, kehle=0); pr = [(.0, .30), (1.0, .55), (3.0, .85), (7.0, .60), (11.5, .32), (13.6, .12), (13.9, 0)]; V_, F_ = [], []
for y, b in pr: V_ += [(-.25 * b, y, .10), (b * .9, y, 0), (-.25 * b, y, -.10)]
for j in range(len(pr) - 1): F_ += [tuple(j * 3 + x for x in q) for q in ((0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5))]
d.teil((V_, F_), WEISS, kante=60, malt=lambda p, n: np.where(p[:, 1:2] > 10.5, ROT, rgb(0xFFF7EE)))
schreibe()

"""Der Fuchs auf dem Rennrad (Wunsch von Lukas, 30.12.2026: rund und freundlich wie eine Spielzeugfigur, in Blender gebaut).

  blender -b -P apple/scripts/fuchs.py                 baut apple/Wattbuch/Fuchs.usdz und für die Mac-App src/buehne/welt/fuchs.bin und fuchs.jpg
  blender -b -P apple/scripts/fuchs.py -- bilder       dazu Ansichten nach apple/bilder/fuchs/ (bleiben lokal)
  blender -b -P apple/scripts/fuchs.py -- skizze       nur Ansichten, grob und schnell

Maße in Metern wie in Fahrer.swift: x zur Seite, y hoch, z nach vorn. Der Leib hängt an Gelenken ohne Eltern und ohne
Drehung in der Ruhelage: Fahrer.swift und src/buehne/welt/fahrer.ts stellen jedes Gelenk jedes Bild einzeln (Ort und Drehung im Raum der Figur).
Wer hier ein Maß der Gelenke ändert, ändert es auch dort (`Fuchsmass`, `MASS`)."""
import bpy, bmesh, math, os, sys, tempfile
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HIER = os.path.dirname(os.path.abspath(__file__)); APPLE = os.path.dirname(HIER)
ARG = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
SKIZZE = 'skizze' in ARG; BILDER = SKIZZE or 'bilder' in ARG
A = lambda *p: np.array(p, float)

# ---------- Farben (wie der Entwurf) ----------
def rgb(h): return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255], float) / 255
FELL, HELL, DUNKEL, TRIKOT, HOSE = rgb(0xE2752F), rgb(0xFFF1DE), rgb(0x3A2A33), rgb(0xF6ECDD), rgb(0x5A3150)
HELM, SCHAL, RAHMEN, METALL, REIFEN, AUGE = rgb(0xF2A640), rgb(0xA62B4C), rgb(0x2B7F86), rgb(0x6A6064), rgb(0x2E262C), rgb(0x23141C)

# ---------- Gelenke in der Ruhelage ----------
BB, KURBEL = A(0, .30, -.05), .15
HUEFTE, HALS = A(0, 1.02, -.23), A(0, 1.44, .12)
SCHULTER, HAND, OBERARM, UNTERARM = A(.175, 1.335, .10), A(.2, 1.07, .50), .265, .265
BEINANSATZ, SCHENKEL, WADE = A(.10, .99, -.20), .40, .40
KNOECHEL = A(0, .10, -.045)                       # über der Pedalachse
OHR = A(.165, 1.885, .10)
SCHWANZ, SGLIED, SN = A(0, 1.03, -.36), .08, 10
FAHNE, FGLIED, FN = A(.05, 1.44, .0), .09, 5
VORN, HINTEN, RAD = A(0, .353, .53), A(0, .353, -.50), .353

def norm(v): return v / max(np.linalg.norm(v), 1e-9)
def glatt(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def beuge(a, b, la, lb, pol):
  """Zwei Glieder von a nach b; das Gelenk dazwischen weicht zum Pol aus."""
  d = b - a; D = min(np.linalg.norm(d), (la + lb) * .995); n = norm(d); k = (D * D + la * la - lb * lb) / (2 * D)
  return a + n * k + norm(pol - n * np.dot(pol, n)) * math.sqrt(max(la * la - k * k, 0))
def seite(v, s): return v * A(s, 1, 1)
KNIEPOL, ELLPOL = A(.10, .25, 1), A(.75, -.75, -.25)
def bein(s, hueft, ped):
  h = hueft; f = ped + KNOECHEL; return h, beuge(h, f, SCHENKEL, WADE, seite(KNIEPOL, s)), f
PED0 = lambda s: A(s * .125, BB[1], BB[2] + KURBEL)
RUHE = {}
for s, n in ((1, 'L'), (-1, 'R')):
  h, k, f = bein(s, seite(BEINANSATZ, s), PED0(s)); RUHE['obein' + n] = (h, k); RUHE['ubein' + n] = (k, f); RUHE['fuss' + n] = (f, f + A(0, 0, .1))
  sh, ha = seite(SCHULTER, s), seite(HAND, s); e = beuge(sh, ha, OBERARM, UNTERARM, seite(ELLPOL, s))
  RUHE['oarm' + n] = (sh, e); RUHE['uarm' + n] = (e, ha); RUHE['hand' + n] = (ha, ha + A(0, 0, .1)); RUHE['ohr' + n] = (seite(OHR, s), seite(OHR, s) + A(0, .1, 0))
RUHE['leib'] = (HUEFTE, HUEFTE + A(0, .1, 0)); RUHE['kopf'] = (HALS, HALS + A(0, .1, 0))
for i in range(SN): RUHE[f'schwanz{i}'] = (SCHWANZ - A(0, 0, i * SGLIED), SCHWANZ - A(0, 0, (i + 1) * SGLIED))
for i in range(FN): RUHE[f'fahne{i}'] = (FAHNE - A(0, 0, i * FGLIED), FAHNE - A(0, 0, (i + 1) * FGLIED))
KOPFMASS = 1.08                                   # der Kopf wird nach dem Bau um den Hals vergrößert
for n in 'LR': RUHE['ohr' + n] = tuple(HALS + (p - HALS) * KOPFMASS for p in RUHE['ohr' + n])
KOPFTEILE = {'kopf', 'auge', 'glanz', 'braue', 'nase', 'ohr', 'ohrinnen', 'helm', 'helminnen', 'riemen'}
GELENKE = ['leib', 'kopf'] + [g + n for g in ('ohr', 'oarm', 'uarm', 'hand', 'obein', 'ubein', 'fuss') for n in 'LR'] + [f'schwanz{i}' for i in range(SN)] + [f'fahne{i}' for i in range(FN)]

# ---------- Körper aus Ringen ----------
def ellipsoid(c, r, n=36, m=22, dreh=None):
  c, r = np.array(c, float), np.array(r, float) * np.ones(3); V = [A(0, 1, 0)]; F = []
  for i in range(1, m):
    w = math.pi * i / m
    for j in range(n): u = 2 * math.pi * j / n; V.append(A(math.sin(w) * math.cos(u), math.cos(w), math.sin(w) * math.sin(u)))
  V.append(A(0, -1, 0)); V = np.array(V) * r
  if dreh is not None: V = V @ np.array(dreh).T
  for j in range(n): F.append((0, 1 + (j + 1) % n, 1 + j)); F.append((len(V) - 1, 1 + (m - 2) * n + j, 1 + (m - 2) * n + (j + 1) % n))
  for i in range(m - 2):
    for j in range(n): a, b = 1 + i * n + j, 1 + i * n + (j + 1) % n; F.append((a, b, b + n, a + n))
  return V + c, F
def kurve(P, n):
  """Weiche Linie durch die Punkte (Catmull-Rom), n Punkte."""
  P = np.array(P, float); P = P if P.ndim > 1 else P[:, None]; k = len(P); Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]]); out = []
  for x in np.linspace(0, k - 1, n):
    i = min(int(x), k - 2); t = x - i; a, b, c, d = Q[i], Q[i + 1], Q[i + 2], Q[i + 3]
    out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
  return np.array(out)
def schlauch(P, R, n=20, auf=(0, 1, 0), kappe=(1, 1), form=2.0, dreh=None):
  """Ringe längs P mit Halbachsen R (quer, hoch). kappe: 0 flach, sonst Wölbung der Enden in Radien."""
  P = np.array(P, float); R = np.array(R, float); R = np.tile(R, (len(P), 1)) if R.ndim == 1 and len(R) == 2 and len(P) != 2 else R
  R = np.stack([R, R], 1) if R.ndim == 1 else R; dr = np.zeros(len(P)) if dreh is None else np.array(dreh, float)
  T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]
  def ende(i, vor):
    k = kappe[0 if vor else 1]
    if not k: return []
    r = R[i].min() * k; z = -T[i] if vor else T[i]; ws = [w for w in (.92, .75, .5, .25)]
    lst = [(P[i] + z * r * math.sin(w * math.pi / 2), R[i] * max(math.cos(w * math.pi / 2), .02), T[i], dr[i]) for w in ws]
    return lst if vor else lst[::-1]
  ringe = ende(0, True) + list(zip(P, R, T, dr)) + ende(len(P) - 1, False); V, F = [], []; q0 = None
  for p, r, t, d in ringe:
    q0 = norm(np.cross(np.array(auf, float), t) if q0 is None else q0 - t * np.dot(q0, t)); q = q0; o = np.cross(t, q);   # der Rahmen wandert mit, sonst kippt er, wo der Weg senkrecht wird
    q, o = q * math.cos(d) + o * math.sin(d), o * math.cos(d) - q * math.sin(d)
    for j in range(n):
      u = 2 * math.pi * j / n; c, s = math.cos(u), math.sin(u); V.append(p + q * r[0] * np.sign(c) * abs(c) ** (2 / form) + o * r[1] * np.sign(s) * abs(s) ** (2 / form))
  k = len(ringe)
  for i in range(k - 1):
    for j in range(n): a, b = i * n + j, i * n + (j + 1) % n; F.append((a, b, b + n, a + n))
  F.append(tuple(range(n))[::-1]); F.append(tuple((k - 1) * n + j for j in range(n)))
  return np.array(V), F
def rohr(a, b, r0, r1=None, n=14, kappe=(1, 1)): return schlauch([a, a * .5 + b * .5, b], [r0, (r0 + (r1 or r0)) / 2, r1 or r0], n=n, kappe=kappe, auf=(1, 0, 0) if abs(norm(b - a)[1]) > .95 else (0, 1, 0))
def reif(c, R, r, nu=56, nv=12, breit=None):
  """Ring um die x-Achse."""
  V, F = [], []; breit = breit or r
  for i in range(nu):
    a = 2 * math.pi * i / nu
    for j in range(nv): b = 2 * math.pi * j / nv; V.append(c + A(math.sin(b) * breit, math.cos(a) * (R + math.cos(b) * r), math.sin(a) * (R + math.cos(b) * r)))
  for i in range(nu):
    for j in range(nv): a, b = i * nv, ((i + 1) % nu) * nv; k = (j + 1) % nv; F.append((a + j, b + j, b + k, a + k))
  return np.array(V), F
def zusammen(teile):
  V, F, o = [], [], 0
  for v, f in teile: V.append(v); F += [tuple(i + o for i in q) for q in f]; o += len(v)
  return np.vstack(V), F
def spiegel(t): v, f = t; return v * A(-1, 1, 1), [q[::-1] for q in f]

# ---------- Blender ----------
nach = lambda V: np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1)       # Figur → Blender
zurueck = lambda V: np.stack([V[:, 0], V[:, 2], -V[:, 1]], 1)
def netz(name, V, F):
  me = bpy.data.meshes.new(name); me.from_pydata(nach(np.asarray(V)).tolist(), [], F); bm = bmesh.new(); bm.from_mesh(me)
  bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
def fest(o):
  dg = bpy.context.evaluated_depsgraph_get(); dg.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); alt = o.data; o.data = me; bpy.data.meshes.remove(alt); return o
def verschmelze(name, teile, voxel, weich, ecken, minus=None, weich2=0):
  """Alles zu einer Haut: aus überlappenden Körpern wird ein durchgehender mit weichen Kehlen."""
  o = netz(name, *zusammen(teile)); voxel *= 1.6 if SKIZZE else 1
  m = o.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = voxel
  if weich: m = o.modifiers.new('s', 'SMOOTH'); m.factor = .5; m.iterations = weich
  fest(o)
  if minus:
    c = netz('weg', *zusammen(minus)); m = o.modifiers.new('b', 'BOOLEAN'); m.operation = 'DIFFERENCE'; m.object = c; m.solver = 'EXACT'; m.use_self = True; fest(o); bpy.data.objects.remove(c)
    m = o.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = voxel * .85; m = o.modifiers.new('s', 'SMOOTH'); m.factor = .5; m.iterations = weich2; fest(o)
  dreiecke = sum(len(p.vertices) - 2 for p in o.data.polygons)
  if dreiecke > ecken: m = o.modifiers.new('d', 'DECIMATE'); m.ratio = ecken / dreiecke; fest(o)
  return o
TEILE = []                                     # (Name, Gruppe, Objekt, Farbe, Gewichte, scharfe Kante ab Grad)
def teil(name, gruppe, o, farbe, gewichte=None, kante=50): TEILE.append((name, gruppe, o, farbe, gewichte, kante)); return o
def an(g): return lambda P: {g: np.ones(len(P))}
def laengs(P, a, b): d = norm(b - a); q = P - a; s = q @ d; return s, np.linalg.norm(q - s[:, None] * d, axis=1)

# ========== Kopf ==========
KM = A(0, 1.69, .165)
schaedel = [ellipsoid(KM, (.292, .262, .268)), ellipsoid(A(0, 1.605, .20), (.255, .165, .215))]
schnauze = [ellipsoid(A(0, 1.605, .36), (.135, .095, .155)), ellipsoid(A(0, 1.608, .445), (.072, .056, .105))]
backen = [schlauch(kurve([A(s * .19, 1.63, .14), A(s * .285, 1.595, .105), A(s * .372, 1.585, .050)], 8), kurve([[.060, .095], [.052, .072], [.016, .018]], 8), auf=(0, 1, 0)) for s in (1, -1)]
kopf = verschmelze('kopf', schaedel + schnauze + backen, .011, 9, 4200)
def kopffarbe(P):
  x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
  # Creme: von der Nase über die Backen, vorn schmal zwischen den Augen, hinten spitz auslaufend
  rand = 1.628 + .030 * glatt(.40, .50, z) - .030 * glatt(.02, .10, x) * glatt(.46, .36, z) + .052 * np.sin(np.clip((x - .09) / .20, 0, 1) * np.pi) * glatt(.02, .30, z) - .11 * glatt(.20, .06, z)
  c = glatt(-.0022, .0022, rand - y)[:, None]; f = FELL * (1 - c) + HELL * c
  f = f * (1 - .10 * glatt(.055, .0, np.hypot(x - .205, y - 1.60))[:, None] * A(0, .55, .7))              # ein Hauch Rot auf der Backe
  mund = 1.560 + 1.0 * np.clip(x - .012, 0, 1) ** 1.35 + .010 * glatt(.018, 0, x); m = glatt(.0042, .0022, np.abs(y - mund)) * glatt(.090, .084, x) * glatt(.33, .36, z)
  s = glatt(.0040, .0022, x) * glatt(1.575, 1.58, y) * glatt(1.612, 1.606, y) * glatt(.50, .52, z); m = np.maximum(m, s)[:, None]; return f * (1 - m) + AUGE * m
teil('kopf', 'fuchs', kopf, kopffarbe, an('kopf'), 80)
bvh = BVHTree.FromPolygons([v.co.copy() for v in kopf.data.vertices], [tuple(p.vertices) for p in kopf.data.polygons])
def haut(p, m=KM, hub=0.0):
  """Stelle auf der Kopfhaut in Richtung p, von m aus gesehen."""
  d = norm(np.array(p, float) - m); q = nach((m + d * 1.2)[None])[0]; t = nach(-d[None])[0]; h = bvh.ray_cast(Vector(q), Vector(t)); return (zurueck(np.array(h[0])[None])[0] if h[0] else np.array(p, float)) + d * hub
for s in (1, -1):
  a = haut(A(s * .120, 1.684, .45)); d = norm(a - KM); q = norm(np.cross(A(0, 1, 0), d)); M = np.stack([q, np.cross(d, q), d], 1)
  teil('auge', 'fuchs', netz('auge', *ellipsoid(a + d * .001, (.031, .046, .017), 20, 12, M)), lambda P: np.tile(AUGE, (len(P), 1)), an('kopf'), 80)
  teil('glanz', 'fuchs', netz('glanz', *ellipsoid(a + d * .013 + A(-.008, .019, 0), (.0095, .012, .006), 12, 8, M)), lambda P: np.ones((len(P), 3)), an('kopf'), 80)
  b = [haut(A(s * x, y, .45), hub=.001) for x, y in ((.090, 1.757), (.120, 1.768), (.153, 1.756))]
  teil('braue', 'fuchs', netz('braue', *schlauch(kurve(b, 8), kurve([[.005, .005], [.0085, .007], [.004, .004]], 8), n=10)), lambda P: np.tile(FELL * .62, (len(P), 1)), an('kopf'), 80)
teil('nase', 'fuchs', netz('nase', *ellipsoid(A(0, 1.632, .545), (.037, .028, .030), 20, 14)), lambda P: np.tile(AUGE, (len(P), 1)), an('kopf'), 80)

# ---------- Ohren ----------
for s, n in ((1, 'L'), (-1, 'R')):
  fuss, spitze = seite(A(.158, 1.83, .10), s), seite(A(.245, 2.175, .055), s); mitte = (fuss + spitze) / 2 + A(s * .014, .0, .008); W = kurve([fuss, mitte, spitze], 14); T = np.linspace(0, 1, 14)
  breit = .124 * (1 - T ** 2.0) + .012; tief = .060 * (1 - T ** 1.7) + .010; aussen = schlauch(W, np.stack([breit, tief], 1), n=26, auf=(0, 0, 1), kappe=(0, 1))
  I = W + A(0, 0, .040) + np.outer(np.linspace(0, 1, 14), A(0, 0, -.012)); innen = schlauch(I[:12], np.stack([breit[:12] * .66, tief[:12] * .72], 1), n=20, auf=(0, 0, 1), kappe=(0, 1))
  o = verschmelze('ohr', [aussen], .009, 4, 700, [innen], 4)
  def ohrfarbe(P, s=s):
    u = glatt(2.085, 2.135, P[:, 1])[:, None]; return FELL * (1 - .55 * u) + DUNKEL * .55 * u
  teil('ohr', 'fuchs', o, ohrfarbe, an('ohr' + n), 70)
  J = W + A(0, 0, .010); teil('ohrinnen', 'fuchs', netz('ohrinnen', *schlauch(J[:12], np.stack([breit[:12] * .60, tief[:12] * .62], 1), n=20, auf=(0, 0, 1), kappe=(0, 1))), lambda P: np.tile(HELL, (len(P), 1)), an('ohr' + n), 70)

# ---------- Helm ----------
HM, HR = A(0, 1.728, .148), A(.324, .286, .336)
ebene = lambda z: 1.738 + .20 * (z - .15)
def kuppel(c, r, tiefer=0.0, n=48, m=16):
  """Halbkugel über der schrägen Ebene, unten geschlossen."""
  V, F = [c + A(0, r[1], 0)], []
  for i in range(1, m + 1):
    for j in range(n):
      u = 2 * math.pi * j / n; lo, hi = 0.0, math.pi
      for _ in range(30):
        w = (lo + hi) / 2; y = c[1] + math.cos(w) * r[1]; z = c[2] + math.sin(w) * math.sin(u) * r[2]
        if y > ebene(z) - (tiefer(z) if callable(tiefer) else tiefer): lo = w
        else: hi = w
      w = lo * i / m; V.append(c + A(math.sin(w) * math.cos(u) * r[0], math.cos(w) * r[1], math.sin(w) * math.sin(u) * r[2]))
  for j in range(n): F.append((0, 1 + (j + 1) % n, 1 + j))
  for i in range(m - 1):
    for j in range(n): a, b = 1 + i * n + j, 1 + i * n + (j + 1) % n; F.append((a, b, b + n, a + n))
  F.append(tuple(1 + (m - 1) * n + j for j in range(n))); return np.array(V), F
schale = kuppel(HM, HR); RV = schale[0][-48:]; lippe = []
for p in RV: v = p - HM; vorn = glatt(.12, .34, v[2]); lippe.append(p + norm(v * A(1, 0, 1)) * (-.002 + .016 * vorn) + A(0, .010 - .004 * vorn, 0))
L2 = np.array(lippe + lippe[:2]); Lr = schlauch(L2, np.tile([.015, .015], (len(L2), 1)), n=12)
def schlitz(x, w0, w1, r):
  """Rille längs über den Helm: von Winkel w0 bis w1 (0 = oben, + nach vorn)."""
  P = [];
  for w in np.linspace(w0, w1, 9): k = math.sqrt(max(1 - (x(w) / HR[0]) ** 2, 0)); P.append(HM + A(x(w), math.cos(w) * HR[1] * k, math.sin(w) * HR[2] * k) * 1.0)
  t = np.linspace(-1, 1, 9); return schlauch(np.array(P), np.stack([r * (1 - .35 * t * t), np.full(9, .042)], 1), n=14, auf=norm((P[4] - HM) / HR ** 2))   # senkrecht in die Schale, nicht schräg an ihr entlang
G = math.pi / 180; rillen = [schlitz(lambda w: 0, 20 * G, 62 * G, .025), schlitz(lambda w: 0, -72 * G, -14 * G, .025)]
for s in (1, -1):
  rillen += [schlitz(lambda w, s=s: s * (.088 + .020 * abs(w)), 34 * G, 66 * G, .024), schlitz(lambda w, s=s: s * (.094 + .016 * abs(w)), -74 * G, -26 * G, .025)]
  rillen += [schlitz(lambda w, s=s: s * (.185 + .012 * abs(w)), 42 * G, 68 * G, .022), schlitz(lambda w, s=s: s * (.186 + .006 * abs(w)), -72 * G, -38 * G, .024)]
teil('helm', 'fuchs', verschmelze('helm', [schale, Lr], .010, 5, 5000, rillen, 4), lambda P: np.tile(HELM, (len(P), 1)), an('kopf'), 80)
teil('helminnen', 'fuchs', netz('helminnen', *kuppel(HM, HR - .031, lambda z: .040 * float(glatt(.16, .02, z)) - .004)), lambda P: np.tile(DUNKEL * .8, (len(P), 1)), an('kopf'), 80)
for s in (1, -1):
  band = [haut(q, hub=.003) for q in kurve([A(s * .30, 1.750, .185), A(s * .30, 1.68, .175), A(s * .27, 1.58, .175), A(s * .19, 1.50, .19), A(s * .06, 1.44, .21)], 16)]
  teil('riemen', 'fuchs', netz('riemen', *schlauch(band, [.016, .006], n=10, auf=(0, 0, 1), kappe=(0, 0), form=3)), lambda P: np.tile(DUNKEL, (len(P), 1)), an('kopf'), 80)

# ========== Leib ==========
rumpf = schlauch(kurve([A(0, 1.015, -.215), A(0, 1.09, -.185), A(0, 1.20, -.115), A(0, 1.31, -.02), A(0, 1.39, .06), A(0, 1.45, .115)], 22),
                 kurve([[.198, .168], [.203, .176], [.200, .172], [.186, .155], [.150, .125], [.095, .085]], 22), n=36, auf=(0, 1, 0), kappe=(0, 1), form=2.15)
aermel = []
for s, n in ((1, 'L'), (-1, 'R')):
  sh, e = RUHE['oarm' + n]; ha = RUHE['uarm' + n][1]; bund = e + (ha - e) * .34
  aermel.append(schlauch(kurve([sh + A(-s * .06, .012, -.03), sh, (sh + e) / 2, e, bund], 18), kurve([[.085, .092], [.086, .088], [.074, .074], [.066, .066], [.064, .064]], 18), n=24, kappe=(1, 0)))
trikot = verschmelze('trikot', [rumpf] + aermel, .011, 10, 3200)
def trikotfarbe(P):
  s, _ = laengs(P, HUEFTE, HALS); x = np.abs(P[:, 0]); n = norm(HALS - HUEFTE); q = (P - HUEFTE) @ norm(np.cross(A(1, 0, 0), n)); hinten = q > .03 if np.mean((P[:, 2] - HUEFTE[2]) * (q > 0)) < 0 else q < -.03
  vorn = ~hinten; linie = np.zeros(len(P)); L = lambda d, b=.0022: glatt(b + .0012, b - .0006, np.abs(d))
  linie = np.maximum(linie, L(x) * vorn * glatt(.10, .12, s))                                                                                  # Reißverschluss
  linie = np.maximum(linie, L(s - .150) * hinten * (x < .150)); linie = np.maximum(linie, np.maximum(L(x - .052), L(x - .150)) * hinten * (s < .150) * (s > .02))   # drei Taschen
  f = np.tile(TRIKOT, (len(P), 1)); return f * (1 - .20 * linie[:, None] * A(.75, .9, 1))
def trikotlast(P):
  w = {'leib': np.ones(len(P))}
  for n in 'LR':
    sh, e = RUHE['oarm' + n]; ha = RUHE['uarm' + n][1]; s, d = laengs(P, sh, e); u, du = laengs(P, e, ha); arm = glatt(.005, .115, s) * glatt(.145, .100, np.minimum(d, np.where(u > 0, du, 9))); arm = np.maximum(arm, glatt(.0, .06, u) * glatt(.115, .09, du))
    unten = arm * glatt(-.055, .055, u); w['oarm' + n] = arm - unten; w['uarm' + n] = unten; w['leib'] = w['leib'] - arm
  return w
teil('trikot', 'fuchs', trikot, trikotfarbe, trikotlast, 70)

schenkel = []
for s, n in ((1, 'L'), (-1, 'R')):
  h, k = RUHE['obein' + n]; schenkel.append(schlauch(kurve([h + A(-s * .01, .01, -.035), h + (k - h) * .30, h + (k - h) * .55, h + (k - h) * .76], 14), kurve([[.112, .125], [.110, .118], [.102, .106], [.097, .099]], 14), n=28, kappe=(1, 0)))
hose = verschmelze('hose', [ellipsoid(A(0, 1.045, -.225), (.187, .125, .185)), ellipsoid(A(0, .995, -.235), (.165, .075, .15))] + schenkel, .011, 9, 2600)
def hosenlast(P):
  w = {'leib': np.ones(len(P))}
  for s, n in ((1, 'L'), (-1, 'R')): h, k = RUHE['obein' + n]; t, _ = laengs(P, h, k); b = glatt(-.03, .15, t) * glatt(-.012, .045, P[:, 0] * s); w['obein' + n] = b; w['leib'] = w['leib'] - b
  return w
teil('hose', 'fuchs', hose, lambda P: np.tile(HOSE, (len(P), 1)), hosenlast, 70)

for s, n in ((1, 'L'), (-1, 'R')):
  h, k = RUHE['obein' + n]; f = RUHE['ubein' + n][1]
  def beinlast(P, n=n):
    h, k = RUHE['obein' + n]; f = RUHE['ubein' + n][1]; u, _ = laengs(P, k, f); o, _ = laengs(P, h, k); b = glatt(-.095, .095, (u + o - SCHENKEL) / 2); fu = glatt(WADE - .05, WADE + .03, u); return {'obein' + n: 1 - b, 'ubein' + n: b * (1 - fu), 'fuss' + n: b * fu}
  P = kurve([h + (k - h) * .55, h + (k - h) * .80, k + A(0, .0, .004), k + (f - k) * .28, k + (f - k) * .62, f + (k - f) * .10], 26)
  teil('bein', 'fuchs', netz('bein', *schlauch(P, kurve([[.080, .082], [.082, .084], [.078, .080], [.073, .078], [.060, .062], [.050, .050]], 26), n=24, kappe=(0, 0))), lambda P: np.tile(FELL, (len(P), 1)), beinlast, 80)
  P = kurve([k + (f - k) * .60, k + (f - k) * .66, k + (f - k) * .82, f, f + A(0, -.03, .004)], 14)
  socke = schlauch(P, kurve([[.066, .069], [.066, .069], [.060, .062], [.058, .062], [.056, .062]], 14), n=24, kappe=(0, 0))
  teil('socke', 'fuchs', netz('socke', *socke), lambda P: np.tile(DUNKEL, (len(P), 1)), beinlast, 60)
  P = kurve([f + A(0, -.030, -.075), f + A(0, -.034, -.03), f + A(0, -.038, .04), f + A(0, -.050, .11), f + A(0, -.058, .165)], 16)
  schuh = [schlauch(P, kurve([[.040, .042], [.052, .052], [.054, .046], [.058, .036], [.042, .024]], 16), n=24), ellipsoid(f + A(0, -.012, -.005), (.056, .045, .062))]
  def schuhfarbe(P, f=f): u = glatt(-.0015, .0015, (f[1] - .073) - P[:, 1])[:, None]; r = glatt(.004, .002, np.abs(np.abs((P[:, 2] - f[2]) - .052) - .012))[:, None] * (1 - u); c = DUNKEL * (1 - u) + rgb(0x57474F) * u; return c * (1 - .45 * r) + rgb(0x8A7480) * .45 * r
  teil('schuh', 'fuchs', verschmelze('schuh', schuh, .008, 5, 800), schuhfarbe, an('fuss' + n), 60)
  # Unterarm und Handschuh
  e, ha = RUHE['uarm' + n]; teil('arm', 'fuchs', netz('arm', *schlauch(kurve([e + (ha - e) * .30, e + (ha - e) * .55, e + (ha - e) * .92], 10), kurve([[.052, .052], [.051, .051], [.044, .044]], 10), n=20, kappe=(0, 0))), lambda P: np.tile(FELL, (len(P), 1)), an('uarm' + n), 80)
  r = norm(ha - e); hs = [schlauch(kurve([e + (ha - e) * .74, e + (ha - e) * .86, ha - r * .005, ha + A(0, -.004, .035)], 10), kurve([[.056, .054], [.053, .050], [.054, .046], [.046, .036]], 10), n=20, kappe=(0, 1))]
  for i in range(4): z = -.018 + i * .0245; hs.append(schlauch(kurve([ha + A(s * .020, .020 - .003 * i, z + .012), ha + A(s * .052, -.004, z + .016), ha + A(s * .040, -.040, z + .014), ha + A(s * .012, -.052, z + .010)], 9), [.0165, .0165], n=12, auf=(0, 0, 1)))
  hs.append(schlauch(kurve([ha + A(-s * .025, .010, -.015), ha + A(-s * .048, -.006, .018), ha + A(-s * .036, -.024, .046)], 8), [.0165, .0165], n=12))
  def handlast(P, n=n): e, ha = RUHE['uarm' + n]; u, _ = laengs(P, e, ha); b = glatt(UNTERARM - .055, UNTERARM - .01, u); return {'uarm' + n: 1 - b, 'hand' + n: b}
  teil('handschuh', 'fuchs', verschmelze('handschuh', hs, .0065, 3, 1000), lambda P: np.tile(DUNKEL, (len(P), 1)), handlast, 70)

# ---------- Schal ----------
def wickel(c, rx, rz, dick, kipp, n=40):
  P = [];
  for i in range(n + 2): u = 2 * math.pi * i / n; P.append(c + A(math.cos(u) * rx, kipp * math.sin(u) * rz + .010 * math.sin(3 * u + c[1] * 40), math.sin(u) * rz))
  return schlauch(np.array(P), np.tile(dick, (n + 2, 1)), n=16, auf=(0, 1, 0))
knoten = ellipsoid(FAHNE + A(.03, -.005, .0), (.060, .046, .055))
teil('schal', 'fuchs', verschmelze('schal', [wickel(A(0, 1.412, .092), .172, .162, [.056, .050], .16), wickel(A(0, 1.452, .118), .150, .145, [.046, .040], -.04), knoten], .010, 4, 1700), lambda P: np.tile(SCHAL, (len(P), 1)), lambda P: {'leib': np.full(len(P), .65), 'kopf': np.full(len(P), .35)}, 80)
def kettenlast(name, a, glied, n):
  def f(P):
    s = np.clip((a[2] - P[:, 2]) / glied - .5, 0, n - 1.0); w = {}
    for i in range(n): w[f'{name}{i}'] = np.clip(1 - np.abs(s - i), 0, 1)
    return w
  return f
t = np.linspace(0, 1, 26); P = np.stack([FAHNE[0] + .02 * np.sin(t * 5), np.full(26, FAHNE[1]) + .012 * np.sin(t * 9), FAHNE[2] + .03 - t * (FN * FGLIED + .03)], 1)
breit = .040 + .030 * glatt(0, .35, t) + .008 * t
V, F = schlauch(P, np.stack([breit, np.full(26, .0125)], 1), n=20, kappe=(0, 0), form=3.2, dreh=.75 + .5 * np.sin(t * 4)); mitte = np.repeat(P, 20, 0); q = np.linalg.norm(V - mitte, axis=1) / np.repeat(breit, 20); V[:, 2] += -.055 * np.repeat(glatt(.82, 1, t), 20) * (q - .45)
teil('fahne', 'fuchs', netz('fahne', V, F), lambda P: np.tile(SCHAL, (len(P), 1)), kettenlast('fahne', FAHNE, FGLIED, FN), 60)

# ---------- Schwanz: gerade nach hinten gebaut, die Glieder biegen ihn ----------
t = np.linspace(0, 1, 34); r = np.interp(t, np.linspace(0, 1, 200), np.interp(np.linspace(0, 1, 200), [0, .08, .2, .35, .5, .62, .74, .84, .92, .97, 1], [.050, .060, .098, .142, .166, .168, .150, .114, .070, .036, .012])); r[1:-1] = (r[:-2] + 2 * r[1:-1] + r[2:]) / 4
teil('schwanz', 'fuchs', netz('schwanz', *schlauch(np.stack([np.zeros(34), np.full(34, SCHWANZ[1]), SCHWANZ[2] + .03 - t * (SN * SGLIED + .03)], 1), r, n=28)), None, kettenlast('schwanz', SCHWANZ, SGLIED, SN), 80)
def schwanzfarbe(P):
  t = (SCHWANZ[2] - P[:, 2]) / (SN * SGLIED); w = np.arctan2(P[:, 0], P[:, 1] - SCHWANZ[1]) / (2 * np.pi) * 6; zack = np.abs((w % 1) - .5) * 2; tiefe = .11 * (1 + .35 * np.sin(np.floor(w) * 2.4))
  c = glatt(-.004, .004, t - (.66 - tiefe / 2 + zack ** .85 * tiefe))[:, None]; return FELL * (1 - c) + HELL * c
TEILE[-1] = TEILE[-1][:3] + (schwanzfarbe,) + TEILE[-1][4:]

# ========== Rad ==========
eins = lambda f: (lambda P: np.tile(f, (len(P), 1)))
SC, HT, HB, SD, BAR = A(0, .80, -.205), A(0, .905, .335), A(0, .735, .378), A(0, .925, -.243), A(0, .985, .415)
rahmen = [rohr(BB, SC, .030, .025), rohr(SC, SC + (SD - SC) * .25, .025), rohr(SC + A(0, -.02, .004), HT + A(0, -.03, .004), .024, .029), rohr(BB, HB, .041, .034), rohr(HB, HT, .040, .034), rohr(BB + A(-.04, 0, 0), BB + A(.04, 0, 0), .046)]
for s in (1, -1):
  rahmen += [rohr(BB + A(s * .028, 0, 0), HINTEN + A(s * .058, 0, 0), .020, .014), rohr(SC + A(s * .016, -.03, 0), HINTEN + A(s * .058, 0, 0), .015, .012), ellipsoid(HINTEN + A(s * .058, 0, 0), (.012, .030, .030), 16, 10),
             schlauch(kurve([HB + A(s * .010, -.005, .004), HB + A(s * .052, -.055, .016), (HB + VORN) / 2 + A(s * .056, -.02, .012), VORN + A(s * .054, 0, 0)], 12), kurve([[.026, .030], [.020, .026], [.015, .021], [.012, .016]], 12), n=14, auf=(1, 0, 0)), ellipsoid(VORN + A(s * .054, 0, 0), (.012, .026, .026), 16, 10)]
teil('rahmen', 'rad', verschmelze('rahmen', rahmen, .0075, 5, 3600), eins(RAHMEN), None, 70)
P = kurve([A(0, .952, -.375), A(0, .950, -.31), A(0, .943, -.23), A(0, .943, -.14), A(0, .936, -.095)], 16)
schwarz = [schlauch(P, kurve([[.066, .018], [.074, .024], [.050, .022], [.024, .017], [.018, .012]], 16), n=20, form=2.4), rohr(SC, SD + A(0, .01, 0), .0155), rohr(HT, HT + A(0, .035, -.008), .026), schlauch(kurve([HT + A(0, .02, -.005), HT + A(0, .055, .012), BAR], 8), [.021, .019], n=14, auf=(1, 0, 0))]
for s in (1, -1):
  schwarz += [schlauch(kurve([BAR, BAR + A(s * .10, 0, .002), A(s * .180, .985, .425), A(s * .200, .990, .465), A(s * .200, .985, .525), A(s * .200, .945, .562), A(s * .200, .885, .548), A(s * .200, .850, .495), A(s * .200, .848, .435)], 34), [.0165, .0165], n=12, auf=(0, .3, 1)),
              schlauch(kurve([A(s * .2, 1.000, .455), A(s * .2, 1.015, .510), A(s * .2, 1.045, .560), A(s * .2, 1.062, .572)], 10), kurve([[.018, .018], [.021, .023], [.020, .023], [.015, .015]], 10), n=14),
              schlauch(kurve([A(s * .2, 1.035, .580), A(s * .204, .965, .598), A(s * .207, .890, .588)], 9), kurve([[.011, .008], [.010, .007], [.008, .006]], 9), n=10)]
teil('lenker', 'rad', verschmelze('lenker', schwarz, .0062, 3, 3400), eins(DUNKEL), None, 70)
fl = BB + (HB - BB) * .47 + A(0, .070, -.028); r = norm(HB - BB); fv = [-.095, -.09, .035, .058, .064, .085, .088]; fr = [.030, .034, .034, .026, .018, .018, .012]
teil('flasche', 'rad', netz('flasche', *schlauch([fl + r * x for x in fv], fr, n=20, kappe=(0, 0))), lambda P: np.where((np.abs((P - fl) @ r + .02) < .022)[:, None], SCHAL, rgb(0x4A3A44)), None, 40)
kette = [rohr(BB + A(-.045, .082, 0), HINTEN + A(-.045, .036, .0), .0048, n=8), rohr(BB + A(-.045, -.082, 0), HINTEN + A(-.045, -.105, .045), .0048, n=8), rohr(HINTEN + A(-.045, -.105, .045), HINTEN + A(-.045, -.05, .028), .0048, n=8), rohr(HINTEN + A(-.056, -.02, .012), HINTEN + A(-.056, -.105, .045), .011, .009, n=10)]
for i in range(5): kette.append(schlauch([HINTEN + A(-.030 - i * .0055, 0, 0), HINTEN + A(-.0335 - i * .0055, 0, 0)], [.050 - i * .0058] * 2, n=22, auf=(0, 1, 0), kappe=(0, 0)))
for y, z in ((-.05, .028), (-.105, .045)): kette.append(schlauch([HINTEN + A(-.041, y, z), HINTEN + A(-.049, y, z)], [.014] * 2, n=14, kappe=(0, 0)))
teil('kette', 'rad', netz('kette', *zusammen(kette)), eins(METALL * .75), None, 40)
teil('licht', 'licht', netz('licht', *ellipsoid(A(0, .872, -.262), (.020, .030, .014), 16, 10)), eins(rgb(0xFF4A4A)), None, 80)

lauf = A(0, .353, .53); O = lauf
teil('reifen', 'lauf', netz('reifen', *reif(O, .3205, .0325, 56, 9, .030)), eins(REIFEN), None, 80)
teil('felge', 'lauf', netz('felge', *reif(O, .272, .030, 56, 7, .0165)), eins(rgb(0x4B3F47)), None, 80)
speichen = [rohr(O + A(-.040, 0, 0), O + A(.040, 0, 0), .024), ]
for s in (1, -1): speichen.append(schlauch([O + A(s * .028, 0, 0), O + A(s * .034, 0, 0)], [.036] * 2, n=18, kappe=(0, 0)))
for i in range(16): w = 2 * math.pi * i / 16; s = 1 if i % 2 else -1; d = A(0, math.cos(w), math.sin(w)); speichen.append(rohr(O + A(s * .026, 0, 0) + d * .03, O + A(s * .004, 0, 0) + d * .250, .0040, .0034, n=6, kappe=(0, 0)))
teil('speichen', 'lauf', netz('speichen', *zusammen(speichen)), eins(rgb(0x9A8E92)), None, 50)
teil('scheibe', 'lauf', netz('scheibe', *reif(O + A(.040, 0, 0), .060, .011, 40, 8, .0022)), eins(METALL), None, 50)

kurbel = [reif(BB + A(-.045, 0, 0), .078, .0085, 48, 8, .0040), rohr(BB + A(-.066, 0, 0), BB + A(.066, 0, 0), .020)]
for i in range(5): w = 2 * math.pi * (i + .5) / 5; kurbel.append(rohr(BB + A(-.046, 0, 0), BB + A(-.045, math.cos(w) * .076, math.sin(w) * .076), .012, .008, n=8))
for s in (1, -1): kurbel += [schlauch(kurve([BB + A(s * .062, 0, 0), BB + A(s * .066, 0, s * KURBEL * .5), BB + A(s * .068, 0, s * KURBEL)], 8), kurve([[.021, .0095], [.016, .0085], [.0145, .0085]], 8), n=14, auf=(1, 0, 0)), rohr(BB + A(s * .070, 0, s * KURBEL), BB + A(s * .092, 0, s * KURBEL), .007, n=8)]
teil('kurbel', 'kurbel', netz('kurbel', *zusammen(kurbel)), eins(METALL * .8), None, 50)
PM = PED0(1); teil('pedal', 'pedal', netz('pedal', *schlauch([PM + A(-.040, 0, 0), PM + A(0, 0, 0), PM + A(.040, 0, 0)], [[.036, .0105]] * 3, n=16, auf=(0, 1, 0), form=5, kappe=(0, 0))), eins(REIFEN), None, 40)

# ========== Alles in ein Netz: Abwicklung, Farbe und weicher Schatten in den Kehlen als ein Bild ==========
def daten(o, kante):
  me = o.data; me.calc_loop_triangles(); me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(kante)); n = len(me.vertices); V = np.empty(n * 3); me.vertices.foreach_get('co', V)
  T = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get('vertices', T); L = np.empty(len(T), int); me.loop_triangles.foreach_get('loops', L)
  N = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get('vector', N); return zurueck(V.reshape(-1, 3)), T.reshape(-1, 3), zurueck(N.reshape(-1, 3))[L]
V, T, N, NR, o = [], [], [], [], 0
for i, (name, gruppe, ob, farbe, last, kante) in enumerate(TEILE):
  v, d, n = daten(ob, kante); v = HALS + (v - HALS) * KOPFMASS if name in KOPFTEILE else v; V.append(v); T.append(d + o); N.append(n); NR.append(np.full(len(d), i)); o += len(v); bpy.data.objects.remove(ob)
V, T, N, NR = np.vstack(V), np.vstack(T), np.vstack(N), np.concatenate(NR); ECKTEIL = np.zeros(len(V), int); ECKTEIL[T.ravel()] = np.repeat(NR, 3)
# entartete Dreiecke weg, leere Normalen aus der Fläche (sonst einzelne schwarze Bildpunkte)
fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]); flaeche = np.linalg.norm(fn, axis=1); gut = flaeche > 2e-9; T, NR, fn, N = T[gut], NR[gut], fn[gut] / flaeche[gut][:, None], N.reshape(-1, 3, 3)[gut]
schlecht = (np.linalg.norm(N, axis=2) < .5) | (np.einsum('ijk,ik->ij', N, fn) < -.2); N[schlecht] = np.repeat(fn[:, None], 3, 1)[schlecht]; N = N.reshape(-1, 3); print('NORMALEN', int(schlecht.sum()), 'ENTARTET', int((~gut).sum()))
print('JE TEIL', {t[0] + str(i): int((NR == i).sum()) for i, t in enumerate(TEILE)}); print('DREIECKE', len(T), {g: int(sum((NR == i).sum() for i, t in enumerate(TEILE) if t[1] == g)) for g in ('fuchs', 'rad', 'lauf', 'kurbel', 'pedal', 'licht')})

for ob in list(bpy.data.objects): bpy.data.objects.remove(ob)
me = bpy.data.meshes.new('alles'); me.from_pydata(nach(V).tolist(), [], T.tolist()); me.normals_split_custom_set(nach(N).tolist()); alles = bpy.data.objects.new('alles', me); bpy.context.collection.objects.link(alles)
bpy.context.view_layer.objects.active = alles; alles.select_set(True); me.uv_layers.new(name='st')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.average_islands_scale(); bpy.ops.object.mode_set(mode='OBJECT')
uv = np.empty(len(me.loops) * 2); me.uv_layers['st'].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
fein = {'kopf': 1.7, 'schwanz': 1.15, 'trikot': 1.25, 'auge': .8, 'reifen': .35, 'felge': .35, 'speichen': .4, 'kette': .5, 'rahmen': .7, 'lenker': .5, 'helminnen': .4, 'kurbel': .6}
uv *= np.repeat([fein.get(TEILE[i][0], 1.0) for i in NR], 3)[:, None]; me.uv_layers['st'].data.foreach_set('uv', uv.ravel())
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.pack_islands(margin=.0025, rotate=True); bpy.ops.object.mode_set(mode='OBJECT')
uv = np.empty(len(me.loops) * 2); me.uv_layers['st'].data.foreach_get('uv', uv); UV = uv.reshape(-1, 2)

GR = 1024 if SKIZZE else 2048; sc = bpy.context.scene; sc.render.engine = 'CYCLES'
try:
  pr = bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type = 'METAL'; pr.get_devices(); [setattr(d, 'use', True) for d in pr.devices]; sc.cycles.device = 'GPU'
except Exception as e: print('ohne Grafikkarte', e)
at = me.attributes.new('nr', 'FLOAT', 'FACE'); at.data.foreach_set('value', NR.astype(float))
def backe(name, bau, proben):
  bild = bpy.data.images.new(name, GR, GR, float_buffer=True, is_data=True); mt = bpy.data.materials.new(name); mt.use_nodes = True; nt = mt.node_tree; nt.nodes.clear(); aus = nt.nodes.new('ShaderNodeOutputMaterial'); em = nt.nodes.new('ShaderNodeEmission'); nt.links.new(em.outputs[0], aus.inputs[0])
  nt.links.new(bau(nt), em.inputs[0]); tx = nt.nodes.new('ShaderNodeTexImage'); tx.image = bild; nt.nodes.active = tx; me.materials.clear(); me.materials.append(mt); sc.cycles.samples = proben; sc.cycles.use_denoising = False
  bpy.ops.object.bake(type='EMIT', margin=6, use_clear=True); px = np.empty(GR * GR * 4, np.float32); bild.pixels.foreach_get(px); return px.reshape(GR, GR, 4)
def ort(nt): return nt.nodes.new('ShaderNodeNewGeometry').outputs['Position']
def nummer(nt): a = nt.nodes.new('ShaderNodeAttribute'); a.attribute_name = 'nr'; return a.outputs['Color']
def kehle(nt): a = nt.nodes.new('ShaderNodeAmbientOcclusion'); a.inputs['Distance'].default_value = .16; a.samples = 16; return a.outputs['AO']
wo, nr, ao = backe('ort', ort, 1), backe('nr', nummer, 1), backe('kehle', kehle, 4 if SKIZZE else 24)
da = wo[:, :, 3] > 0; P = zurueck(wo[:, :, :3].reshape(-1, 3).astype(float)); I = np.rint(nr[:, :, 0].reshape(-1)).astype(int); BILD = np.tile(FELL, (GR * GR, 1)); D = da.reshape(-1)
for i, t in enumerate(TEILE):
  m = D & (I == i)
  if m.any(): BILD[m] = t[3](HALS + (P[m] - HALS) / KOPFMASS if t[0] in KOPFTEILE else P[m])
k = np.clip(ao[:, :, 0].reshape(-1), 0, 1); k = np.where(D, k, 1); k = np.where(np.isin(I, [i for i, t in enumerate(TEILE) if t[0] == 'bein']), np.maximum(k, .85), k); weich = (.50 + .50 * k ** .8)[:, None]; BILD = np.clip(BILD * (weich * (1 - .10 * (1 - k[:, None]) * A(0, .4, .2))), 0, 1)   # Kehlen dunkler und etwas wärmer
ordner = tempfile.mkdtemp(prefix='fuchs-'); farbbild = os.path.join(ordner, 'fuchs.jpg'); fertig = bpy.data.images.new('farbe', GR, GR); fertig.pixels.foreach_set(np.hstack([BILD, np.ones((GR * GR, 1))]).astype(np.float32).ravel()); fertig.file_format = 'JPEG'; fertig.filepath_raw = farbbild; sc.render.image_settings.quality = 92; fertig.save(quality=92)

# ---------- Gewichte: höchstens vier Gelenke je Ecke ----------
W = np.zeros((len(V), len(GELENKE)))
for i, t in enumerate(TEILE):
  if t[1] != 'fuchs': continue
  m = ECKTEIL == i
  for g, w in t[4](V[m]).items(): W[np.where(m)[0], GELENKE.index(g)] = np.clip(w, 0, 1)
W4 = np.argsort(-W, axis=1)[:, :4]; G4 = np.take_along_axis(W, W4, 1); G4 /= np.maximum(G4.sum(1), 1e-9)[:, None]

# ---------- USD ----------
def schreibe(ziel):
  from pxr import Usd, UsdGeom, UsdSkel, UsdShade, UsdUtils, Sdf, Gf, Vt
  usd = os.path.join(ordner, 'Fuchs.usdc'); st = Usd.Stage.CreateNew(usd); UsdGeom.SetStageUpAxis(st, UsdGeom.Tokens.y); UsdGeom.SetStageMetersPerUnit(st, 1.0); st.SetDefaultPrim(UsdGeom.Xform.Define(st, '/Fuchs').GetPrim()); w = UsdSkel.Root.Define(st, '/Fuchs/Leib')   # RealityKit legt Haut und Gelenke auf diese Ebene
  mt = UsdShade.Material.Define(st, '/Fuchs/Stoff'); sh = UsdShade.Shader.Define(st, '/Fuchs/Stoff/S'); sh.CreateIdAttr('UsdPreviewSurface'); sh.CreateInput('roughness', Sdf.ValueTypeNames.Float).Set(.6); sh.CreateInput('metallic', Sdf.ValueTypeNames.Float).Set(0)
  rd = UsdShade.Shader.Define(st, '/Fuchs/Stoff/UV'); rd.CreateIdAttr('UsdPrimvarReader_float2'); rd.CreateInput('varname', Sdf.ValueTypeNames.String).Set('st'); tx = UsdShade.Shader.Define(st, '/Fuchs/Stoff/Farbe'); tx.CreateIdAttr('UsdUVTexture'); tx.CreateInput('file', Sdf.ValueTypeNames.Asset).Set('./fuchs.jpg')
  tx.CreateInput('sourceColorSpace', Sdf.ValueTypeNames.Token).Set('sRGB'); tx.CreateInput('st', Sdf.ValueTypeNames.Float2).ConnectToSource(rd.CreateOutput('result', Sdf.ValueTypeNames.Float2)); sh.CreateInput('diffuseColor', Sdf.ValueTypeNames.Color3f).ConnectToSource(tx.CreateOutput('rgb', Sdf.ValueTypeNames.Float3)); mt.CreateSurfaceOutput().ConnectToSource(sh.CreateOutput('surface', Sdf.ValueTypeNames.Token))
  def netzteil(name, gruppe, null):
    m = np.isin(NR, [i for i, t in enumerate(TEILE) if t[1] == gruppe]); d = T[m]; ids, inv = np.unique(d, return_inverse=True); pts = V[ids] - null; e = np.repeat(m, 3)
    g = UsdGeom.Mesh.Define(st, '/Fuchs/' + name); g.CreatePointsAttr(Vt.Vec3fArray.FromNumpy(pts.astype(np.float32))); g.CreateFaceVertexCountsAttr(Vt.IntArray.FromNumpy(np.full(len(d), 3, np.int32))); g.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(inv.reshape(-1).astype(np.int32)))
    g.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(N.reshape(-1, 3)[e].astype(np.float32))); g.SetNormalsInterpolation('faceVarying'); g.CreateSubdivisionSchemeAttr('none'); g.CreateExtentAttr(Vt.Vec3fArray.FromNumpy(np.array([pts.min(0) - .5 * (gruppe == 'fuchs'), pts.max(0) + .5 * (gruppe == 'fuchs')], np.float32)))
    UsdGeom.PrimvarsAPI(g).CreatePrimvar('st', Sdf.ValueTypeNames.TexCoord2fArray, 'faceVarying').Set(Vt.Vec2fArray.FromNumpy(UV[e].astype(np.float32))); UsdShade.MaterialBindingAPI.Apply(g.GetPrim()).Bind(mt); return g, ids
  g, ids = netzteil('Leib/Haut', 'fuchs', 0); sk = UsdSkel.Skeleton.Define(st, '/Fuchs/Leib/Skelett'); sk.CreateJointsAttr(GELENKE); orte = [Gf.Matrix4d().SetTranslate(Gf.Vec3d(*RUHE[j][0])) for j in GELENKE]; sk.CreateBindTransformsAttr(Vt.Matrix4dArray(orte)); sk.CreateRestTransformsAttr(Vt.Matrix4dArray(orte))
  b = UsdSkel.BindingAPI.Apply(g.GetPrim()); b.CreateSkeletonRel().SetTargets([sk.GetPath()]); b.CreateJointIndicesPrimvar(False, 4).Set(Vt.IntArray.FromNumpy(W4[ids].astype(np.int32).ravel())); b.CreateJointWeightsPrimvar(False, 4).Set(Vt.FloatArray.FromNumpy(G4[ids].astype(np.float32).ravel())); b.CreateGeomBindTransformAttr(Gf.Matrix4d(1)); UsdSkel.BindingAPI.Apply(w.GetPrim())
  netzteil('Rad', 'rad', 0); netzteil('Lauf', 'lauf', lauf); netzteil('Kurbel', 'kurbel', BB); netzteil('Pedal', 'pedal', PM); netzteil('Licht', 'licht', 0); st.GetRootLayer().Save()
  if os.path.exists(ziel): os.remove(ziel)
  UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(usd), ziel); print('GESCHRIEBEN', ziel, os.path.getsize(ziel) // 1024, 'KB')
def schreibe_mac(ordner):
  """Dieselbe Figur für die Welt der Mac-App (three.js): Länge und Kopf als JSON, dahinter die Felder am Stück. Liest src/buehne/welt/fuchs.ts."""
  kopf, roh = {'gelenke': GELENKE, 'orte': [[round(float(x), 5) for x in RUHE[j][0]] for j in GELENKE], 'teile': {}}, b''
  for gruppe, null in (('fuchs', 0), ('rad', 0), ('lauf', lauf), ('kurbel', BB), ('pedal', PM), ('licht', 0)):
    m = np.isin(NR, [i for i, t in enumerate(TEILE) if t[1] == gruppe]); e = np.repeat(m, 3); ids = T[m].ravel(); nn = np.rint(N.reshape(-1, 3)[e] * 127).astype(np.int64); uu = np.rint(np.clip(UV[e], 0, 1) * 65535).astype(np.int64)
    ecken, inv = np.unique(np.hstack([ids[:, None], nn, uu]), axis=0, return_inverse=True); v = ecken[:, 0]; q = {}
    g = np.rint(G4[v] * 255).astype(np.int64); g[:, 0] += 255 - g.sum(1)
    felder = [('pos', (V[v] - null).astype('<f4')), ('nor', np.hstack([ecken[:, 1:4], np.zeros((len(v), 1), int)]).astype('i1')), ('uv', ecken[:, 4:6].astype('<u2')), ('idx', inv.reshape(-1).astype('<u4' if len(v) > 65535 else '<u2'))] + ([('gel', W4[v].astype('u1')), ('gew', g.astype('u1'))] if gruppe == 'fuchs' else [])
    for n, f in felder: q[n] = [len(roh), f.size]; b = f.tobytes(); roh += b + b'\0' * (-len(b) % 4)
    q['breit'] = 4 if len(v) > 65535 else 2; kopf['teile'][gruppe] = q
  import json, shutil
  j = json.dumps(kopf, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
  with open(os.path.join(ordner, 'fuchs.bin'), 'wb') as f: f.write(len(j).to_bytes(4, 'little') + j + roh)
  shutil.copy(farbbild, os.path.join(ordner, 'fuchs.jpg')); print('GESCHRIEBEN', ordner, (len(j) + len(roh)) // 1024, 'KB')
if not SKIZZE: schreibe(os.path.join(APPLE, 'Wattbuch', 'Fuchs.usdz')); schreibe_mac(os.path.join(os.path.dirname(APPLE), 'src', 'buehne', 'welt'))
if not BILDER: sys.exit()

# ========== Ansichten: dieselbe Bewegung wie in Fahrer.swift, hier nur zum Ansehen ==========
def drehung(achse, w): a = norm(np.array(achse, float)); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]]); return np.eye(3) + math.sin(w) * K + (1 - math.cos(w)) * K @ K
def von_nach(a, b):
  a, b = norm(a), norm(b); v = np.cross(a, b); c = np.dot(a, b); K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]]); return np.eye(3) + K + K @ K / (1 + c)
def stelle(ph=0., tempo=.7, steh=0., kopfdreh=0., uhr=0.):
  J = {}; wieg = math.sin(ph) * (.03 + steh * .06); oP = HUEFTE + A(wieg * .7, steh * .05, steh * .13); oQ = drehung((1, 0, 0), steh * .12 + tempo * .1) @ drehung((0, 0, 1), wieg); leib = lambda p: oP + oQ @ (p - HUEFTE)
  J['leib'] = (oQ, oP); kQ = drehung((0, 1, 0), kopfdreh) @ drehung((0, 0, 1), -wieg * .4) @ drehung((1, 0, 0), tempo * .04); kP = leib(HALS); J['kopf'] = (kQ, kP)
  for s, n in ((1, 'L'), (-1, 'R')):
    J['ohr' + n] = (kQ @ drehung((1, 0, 0), -tempo * .30), kP + kQ @ (RUHE['ohr' + n][0] - HALS)); sh, ha = leib(seite(SCHULTER, s)), seite(HAND, s); e = beuge(sh, ha, OBERARM, UNTERARM, seite(ELLPOL, s)); r = RUHE['oarm' + n]; J['oarm' + n] = (von_nach(r[1] - r[0], e - sh), sh); r = RUHE['uarm' + n]; J['uarm' + n] = (von_nach(r[1] - r[0], ha - e), e); J['hand' + n] = (np.eye(3), ha)
    a = ph + (0 if s > 0 else math.pi); ped = A(s * .125, BB[1] + KURBEL * math.sin(a), BB[2] + KURBEL * math.cos(a)); fQ = drehung((1, 0, 0), .10 + math.sin(a) * .2); h, k, f = bein(s, leib(seite(BEINANSATZ, s)), ped + fQ @ KNOECHEL - KNOECHEL); r = RUHE['obein' + n]; J['obein' + n] = (von_nach(r[1] - r[0], k - h), h); r = RUHE['ubein' + n]; J['ubein' + n] = (von_nach(r[1] - r[0], f - k), k); J['fuss' + n] = (fQ, f)
  def kette(name, a, glied, n, winkel):
    p = a
    for i in range(n): x, y = winkel(i); r = A(math.sin(x) * math.cos(y), math.sin(y), -math.cos(x) * math.cos(y)); J[f'{name}{i}'] = (von_nach(A(0, 0, -1), r), p); p = p + r * glied
  kette('schwanz', leib(SCHWANZ), SGLIED, SN, lambda i: (.10 * math.sin(ph - i * .3), .15 + (.95 - tempo * .45) * math.sin(min(1, i / 5) * math.pi / 2) - max(0, i - 6) * .10)); kette('fahne', leib(FAHNE), FGLIED, FN, lambda i: (.18 + .12 * math.sin(uhr * 9 - i * .95), -.75 + tempo * 1.05 + .12 * math.sin(uhr * 11 - i * 1.1))); return J, ph
def gestellt(J, ph):
  Q = V.copy(); M = ECKTEIL; f = np.isin(M, [i for i, t in enumerate(TEILE) if t[1] == 'fuchs']); X = np.zeros((f.sum(), 3)); F0 = V[f]
  for j, g in enumerate(GELENKE): R, p = J[g]; X += W[f][:, j:j + 1] * ((F0 - RUHE[g][0]) @ R.T + p)
  Q[f] = X / np.maximum(W[f].sum(1), 1e-9)[:, None]; k = np.isin(M, [i for i, t in enumerate(TEILE) if t[1] == 'kurbel']); Q[k] = (V[k] - BB) @ drehung((1, 0, 0), -ph).T + BB
  ex_v, ex_t, ex_uv = [Q], [T], [UV]; o = len(Q)
  def kopie(gruppe, verschiebe, weg=False):
    nonlocal o
    m = np.isin(NR, [i for i, t in enumerate(TEILE) if t[1] == gruppe]); ids, inv = np.unique(T[m], return_inverse=True); ex_v.append(V[ids] + verschiebe); ex_t.append(inv.reshape(-1, 3) + o); ex_uv.append(UV[np.repeat(m, 3)]); o += len(ids)
  kopie('lauf', HINTEN - VORN); pe = lambda s, a: A(s * .125, BB[1] + KURBEL * math.sin(a), BB[2] + KURBEL * math.cos(a)); kopie('pedal', pe(-1, ph + math.pi) - PM); q = np.isin(M, [i for i, t in enumerate(TEILE) if t[1] == 'pedal']); Q[q] = V[q] + pe(1, ph) - PM
  return np.vstack(ex_v), np.vstack(ex_t), np.vstack(ex_uv)
def ansicht(datei, von, auf, brenn, breite=1200, hoehe=900, **lage):
  for ob in list(bpy.data.objects): bpy.data.objects.remove(ob)
  Q, D, U = gestellt(*stelle(**lage)); me = bpy.data.meshes.new('bild'); me.from_pydata(nach(Q).tolist(), [], D.tolist()); l = me.uv_layers.new(name='st'); l.data.foreach_set('uv', U.ravel()); me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(60)); ob = bpy.data.objects.new('bild', me); bpy.context.collection.objects.link(ob)
  mt = bpy.data.materials.new('s'); mt.use_nodes = True; b = mt.node_tree.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = .55; tx = mt.node_tree.nodes.new('ShaderNodeTexImage'); tx.image = bpy.data.images.load(farbbild, check_existing=True); mt.node_tree.links.new(tx.outputs[0], b.inputs['Base Color']); me.materials.append(mt)
  bo = bpy.data.meshes.new('boden'); bo.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)]); bm = bpy.data.materials.new('b'); bm.use_nodes = True; bm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.72, .56, .42, 1); bo.materials.append(bm); bpy.context.collection.objects.link(bpy.data.objects.new('boden', bo))
  def licht(p, kraft, gr, f): d = bpy.data.lights.new('l', 'AREA'); d.energy = kraft; d.size = gr; d.color = f; q = bpy.data.objects.new('l', d); q.location = p; q.rotation_euler = (Vector((0, 0, 1)) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); bpy.context.collection.objects.link(q)
  vb, ab = nach(np.array([von], float))[0], nach(np.array([auf], float))[0]; r = norm(np.cross(ab - vb, A(0, 0, 1))); licht(tuple(vb * .7 + r * 3 + A(0, 0, 3.2)), 150, 3.5, (1, .93, .84)); licht(tuple(vb * .7 - r * 3.4 + A(0, 0, 1.5)), 90, 3, (.86, .88, 1)); licht(tuple(-vb * .8 + A(0, 0, 3)), 130, 2, (1, .85, .75))
  wl = bpy.data.worlds.new('w'); wl.use_nodes = True; wl.node_tree.nodes['Background'].inputs[0].default_value = (.95, .85, .74, 1); wl.node_tree.nodes['Background'].inputs[1].default_value = .55; sc.world = wl
  ca = bpy.data.cameras.new('k'); ca.lens = brenn; c = bpy.data.objects.new('k', ca); c.location = vb; c.rotation_euler = Vector(ab - vb).to_track_quat('-Z', 'Y').to_euler(); bpy.context.collection.objects.link(c); sc.camera = c
  sc.render.resolution_x, sc.render.resolution_y = breite, hoehe; sc.cycles.samples = 24 if SKIZZE else 64; sc.cycles.use_denoising = True; sc.view_settings.view_transform = 'Standard'; sc.render.image_settings.file_format = 'JPEG'; sc.render.filepath = os.path.join(APPLE, 'bilder', 'fuchs', datei); bpy.ops.render.render(write_still=True)
os.makedirs(os.path.join(APPLE, 'bilder', 'fuchs'), exist_ok=True)
ansicht('blender-hinten.jpg', (-2.6, 1.9, -4.0), (0, 1.10, -.08), 55, ph=.4, uhr=.3)
ansicht('blender-seite.jpg', (-5.2, 1.25, 0.0), (0, 1.12, -.06), 58, ph=.4, uhr=.3)
ansicht('blender-vorn.jpg', (-2.7, 1.55, 4.0), (0, 1.12, 0), 55, ph=.4, uhr=.3, kopfdreh=-.25)
if not SKIZZE:
  ansicht('blender-fahrt.jpg', (.4, 2.45, -5.6), (0, 1.1, 0), 40, ph=2.2, uhr=.9); ansicht('blender-steht.jpg', (3.6, 1.5, -3.2), (0, 1.1, 0), 60, ph=-1.3, uhr=.9, steh=1)
  ansicht('blender-gesicht.jpg', (-1.0, 1.75, 2.6), (0, 1.72, .15), 80, ph=0, kopfdreh=-.1)

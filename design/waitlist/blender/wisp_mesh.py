"""Inflates Wisp's flat outline into a soft 3D body and writes it for three.js.
Run: Blender -b -P wisp_mesh.py -- <out.js>"""
import bpy, re, sys, json, base64, numpy as np
out = sys.argv[sys.argv.index('--') + 1]
BODY = "M7.9 90C16 85.7 21.3 77.6 22.8 62.5C24.9 40.8 40.2 24.6 58.1 24.6C71 24.6 81.8 31.8 86 44.5C90.9 38.2 97.7 39.4 97 45.8C99 49.2 96.2 52.5 93.1 53.8Q92.4 57.1 90.6 59.1C92.8 74.3 89.2 94.1 84.4 100.9C79.4 108.3 71.8 109 65 103.1Q61 99.2 57 103C50.6 109.1 42 110.7 35.5 101.4Q32.7 97.1 27.4 99.4C20.4 102 13.3 101 7.3 93.8Q5.3 91.4 7.9 90Z"
def outline(d, n=24):
    pts, cur = [], None
    for cmd, args in re.findall(r'([MLQCZ])([^MLQCZ]*)', d):
        v = np.array([float(x) for x in re.findall(r'-?[\d.]+', args)]).reshape(-1, 2)
        t = np.linspace(0, 1, n + 1)[1:, None]
        if cmd in 'ML': cur = v[0]; pts.append(cur)
        elif cmd == 'Q': pts.extend((1-t)**2*cur + 2*t*(1-t)*v[0] + t*t*v[1]); cur = v[1]
        elif cmd == 'C': pts.extend((1-t)**3*cur + 3*t*(1-t)**2*v[0] + 3*t*t*(1-t)*v[1] + t**3*v[2]); cur = v[2]
    return np.array(pts)
P = outline(BODY)
step = 0.5
xs, ys = np.arange(0, 110, step), np.arange(18, 114, step)
X, Y = np.meshgrid(xs, ys)
inside = np.zeros(X.shape, bool)
x0, y0 = P[:, 0], P[:, 1]; x1, y1 = np.roll(x0, -1), np.roll(y0, -1)
for a, b, c, d in zip(x0, y0, x1, y1):
    if b == d: continue
    hit = ((b > Y) != (d > Y)) & (X < (c - a) * (Y - b) / (d - b) + a)
    inside ^= hit
u = np.zeros(X.shape)
for i in range(24000):                       # soap-film height over the outline
    n = (np.roll(u, 1, 0) + np.roll(u, -1, 0) + np.roll(u, 1, 1) + np.roll(u, -1, 1) + step * step * 4) / 4
    u = np.where(inside, u + 1.0 * (n - u), 0)
h = np.sqrt(np.maximum(u, 0)) * 1.22
h = h / h.max() * 27
# front and back share the rim, so the skin is closed
full = inside & np.roll(inside,1,0) & np.roll(inside,-1,0) & np.roll(inside,1,1) & np.roll(inside,-1,1)
verts, faces, front, back = [], [], -np.ones(X.shape, int), -np.ones(X.shape, int)
for r, c in np.argwhere(inside):
    x, y, z = (X[r, c] - 55) / 50, (66 - Y[r, c]) / 50, h[r, c] / 50
    front[r, c] = len(verts)
    if full[r, c]:
        verts.append((x, y, z)); back[r, c] = len(verts); verts.append((x, y, -z))
    else: back[r, c] = front[r, c]; verts.append((x, y, 0))
for idx, flip in ((front, False), (back, True)):
    a, b, c_, d = idx[:-1, :-1], idx[:-1, 1:], idx[1:, 1:], idx[1:, :-1]
    ok = (a >= 0) & (b >= 0) & (c_ >= 0) & (d >= 0)
    q = np.stack([a[ok], d[ok], c_[ok], b[ok]], 1)
    if flip: keep = [i for i, f in enumerate(q.tolist()) if any(f[j] != g for j, g in enumerate(f0[i]))]; q = q[keep][:, ::-1]
    else: f0 = q.tolist()
    faces += q.tolist()
bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new('w'); me.from_pydata(verts, [], faces); ob = bpy.data.objects.new('w', me)
bpy.context.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob; ob.select_set(True)
print('CLOSED', len(verts), len(faces), inside.sum(), h.max())
m = ob.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = 0.022
m = ob.modifiers.new('s', 'SMOOTH'); m.factor = .5; m.iterations = 14
bpy.ops.object.convert(target='MESH')
me = ob.data; me.calc_loop_triangles()
v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get('co', v)
t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get('vertices', t)
q = np.round(v / 1.4 * 32767).astype('<i2')
e = lambda a: base64.b64encode(a.tobytes()).decode()
open(out, 'w').write('// Made by blender/wisp_mesh.py\nexport const wispMesh=' + json.dumps({'scale': 1.4, 'v': e(q), 'i': e(t.astype('<u4' if len(v)//3 > 65535 else '<u2')), 'wide': len(v)//3 > 65535}) + ';\n')
print('VERTS', len(v)//3, 'TRIS', len(t)//3)

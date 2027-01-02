"""The aluminum drawer, rendered as a scroll sequence.
Run: Blender -b -P drawer.py -- <pictures> <out> <font.ttf> [frame,frame]"""
import bpy, sys, os, math, random
from mathutils import Vector
a = sys.argv[sys.argv.index('--') + 1:]
PICS, OUT, FONT = a[:3]
ONLY = [int(x) for x in a[3].split(',')] if len(a) > 3 else None
N = 100
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene; C = bpy.context.collection
def link(o): C.objects.link(o); return o
def mat(name, base, metal=0, rough=.5, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*base, 1); b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    for k, v in kw.items(): b.inputs[k.replace('_', ' ')].default_value = v
    return m
def hexc(h): return tuple(((int(h[i:i+2], 16) / 255) ** 2.2) for i in (0, 2, 4))
def box(name, size, loc, m, bevel=.02, seg=6, parent=None):
    me = bpy.data.meshes.new(name); x, y, z = [s / 2 for s in size]
    v = [(sx*x, sy*y, sz*z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    me.from_pydata(v, [], [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)])
    o = link(bpy.data.objects.new(name, me)); o.location = loc; me.materials.append(m)
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = seg; b.harden_normals = True
    for p in me.polygons: p.use_smooth = True
    if parent: o.parent = parent
    return o
# bead-blasted aluminum: a little grain in the normal and the roughness
alu = mat('alu', (.60, .62, .66), 1, .34); nt = alu.node_tree; b = nt.nodes['Principled BSDF']
n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = 900; n.inputs['Detail'].default_value = 2
tc = nt.nodes.new('ShaderNodeTexCoord'); nt.links.new(tc.outputs['Object'], n.inputs['Vector'])
bp = nt.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = .05; bp.inputs['Distance'].default_value = .01
nt.links.new(n.outputs['Fac'], bp.inputs['Height']); nt.links.new(bp.outputs['Normal'], b.inputs['Normal'])
dark = mat('dark', (.006, .007, .009), 0, .6)
ink = mat('ink', (.02, .022, .028), 0, .5)
felt = mat('felt', hexc('12233C'), 0, .95)
red = mat('red', hexc('E0432B'), 0, .42, Coat_Weight=.25)
floor = mat('floor', (.012, .0135, .017), 0, .28)
W, H, D = 3.1, 1.52, 2.9; T = .075
# the case, with a hole for the drawer
case = box('case', (W, D, H), (0, D/2, H/2), alu, .13, 12)
hole = box('hole', (W-.34, D, H-.34), (0, D/2 - .2, H/2), dark, .05, 6); hole.hide_render = True; hole.display_type = 'WIRE'
bo = case.modifiers.new('h', 'BOOLEAN'); bo.object = hole; bo.operation = 'DIFFERENCE'; bo.solver = 'EXACT'
lip = case.modifiers.new('l', 'BEVEL'); lip.width = .008; lip.segments = 3; lip.limit_method = 'ANGLE'; lip.angle_limit = math.radians(50)
box('inside', (W-.345, .02, H-.345), (0, D-.25, H/2), dark, 0)
# the drawer
dr = link(bpy.data.objects.new('drawer', None))
fw, fh = W-.37, H-.37; L = 2.45
front = box('front', (fw, .13, fh), (0, .065, H/2), alu, .045, 8, dr)
dish = link(bpy.data.objects.new('dish', bpy.data.meshes.new('dish')))
import bmesh
bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=320, v_segments=160, radius=.34); bm.to_mesh(dish.data); bm.free()
dish.scale = (1, .28, 1); dish.location = (0, -.022, H/2 - .03); dish.parent = dr; dish.hide_render = True
bo = front.modifiers.new('d', 'BOOLEAN'); bo.object = dish; bo.operation = 'DIFFERENCE'; bo.solver = 'EXACT'
fb = front.modifiers.new('f', 'BEVEL'); fb.width = .008; fb.segments = 4; fb.limit_method = 'ANGLE'; fb.angle_limit = math.radians(40)
base = .2 + .03
for sx in (-1, 1): box('side', (.05, L, .78), (sx*(fw/2-.03), .1+L/2, base+.39), alu, .016, 4, dr)
box('back', (fw, .05, .78), (0, .1+L, base+.39), alu, .016, 4, dr)
box('bed', (fw-.06, L, .04), (0, .1+L/2, base+.02), felt, 0, parent=dr)
font = bpy.data.fonts.load(FONT)
tx = bpy.data.curves.new('t', 'FONT'); tx.body = 'Somewhere'; tx.font = font; tx.size = .135; tx.align_x = 'LEFT'; tx.extrude = .0015
to = link(bpy.data.objects.new('word', tx)); to.data.materials.append(ink); to.rotation_euler = (math.radians(90), 0, 0); to.location = (-fw/2+.13, -.0012, H/2+fh/2-.215); to.parent = dr
# the saves, each a thin card with its picture on both faces
def picture(path, words):
    m = mat(os.path.basename(path), (1, 1, 1), 0, .62, Coat_Weight=.0, Specular_IOR_Level=.25); nt = m.node_tree
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(path); t.extension = 'EXTEND'
    b = nt.nodes['Principled BSDF']; nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    if words: nt.links.new(t.outputs['Color'], b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value = .16  # keeps white type white
    return m, t.image.size
edge = mat('edge', (.85, .87, .9), 0, .3)
def card(path, w, h, top=False):
    m, (iw, ih) = picture(path, top); r = .045; d = .012; n = 8
    pts = []
    for cx, cz, s in ((w/2-r, h-r, 0), (-w/2+r, h-r, 1), (-w/2+r, r, 2), (w/2-r, r, 3)):
        for i in range(n+1):
            t = math.pi/2*(s+i/n); pts.append((cx+r*math.cos(t), cz+r*math.sin(t)))
    k = len(pts); me = bpy.data.meshes.new('card')
    v = [(x, -d/2, z) for x, z in pts] + [(x, d/2, z) for x, z in pts]
    f = [list(range(k))[::-1], list(range(k, 2*k))] + [[i, (i+1) % k, k+(i+1) % k, k+i] for i in range(k)]
    me.from_pydata(v, [], f); me.materials.append(m); me.materials.append(edge)
    uv = me.uv_layers.new(); ia, ca = iw/ih, w/h
    su, sv = (ca/ia, 1) if ia > ca else (1, ia/ca)
    mid = 1-sv/2 if top else .5  # a page shows its top, a picture its middle
    for p in me.polygons:
        p.material_index = 0 if p.index < 2 else 1
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (.5+(co.x/w)*su*(1 if p.index != 1 else -1), mid+(co.z/h-.5)*sv)
    return link(bpy.data.objects.new('card', me))
HERO = 'l-drawer'  # the article that gets asked for
order = ['t-seneca','see-america','t-plants','t-rent','t-dad','one-red-boat','t-sleep','t-soup',
 HERO,'t-austen','t-kitchen','t-words','t-lease','triangular-facade-panels','t-pasta','t-dickinson','t-tides',
 't-cabin','t-memory','praia-do-camilo','t-attention','t-chat','t-ticket','t-idea','orange-over-teal','t-thoreau']
random.seed(4); cards = []
for i, s in enumerate(order):
    h = .92 if s == HERO else random.uniform(.84, .98); w = 1.38 if s == HERO else random.uniform(1.25, 2.05)
    words = s[:2] in ('t-', 'l-')
    if words and s != HERO: w = random.uniform(1.2, 1.5)
    o = card(f"{PICS}/{s}.{'png' if words else 'jpg'}", w, h, words); o.parent = dr
    x = 0 if s == HERO else random.uniform(-1, 1) * max(0, (fw-.16-w)/2)
    o.location = (x, .24+i*.086, base+.045); cards.append((o, i, s == HERO, o.location.copy()))
hero = next(c for c in cards if c[2])
# the bookmark clipped to the one being looked for
bk = bpy.data.meshes.new('bk'); bw, bh = .115, .34
pts = [(-bw, 0), (0, .075), (bw, 0), (bw, bh), (-bw, bh)]
bk.from_pydata([(x, y, z) for y in (-.011, .011) for x, z in pts], [], [(0,1,2,3,4), (9,8,7,6,5)] + [(i, (i+1) % 5 + 0, (i+1) % 5+5, i+5) for i in range(5)])
bko = link(bpy.data.objects.new('bk', bk)); bk.materials.append(red); bko.parent = hero[0]; bko.location = (.44, 0, .80)
bv = bko.modifiers.new('b', 'BEVEL'); bv.width = .006; bv.segments = 3
# studio
box('floor', (60, 60, .1), (0, 0, -.05), floor, 0)
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.010, .012, .017, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 1
def area(loc, tgt, sx, sy, e, col=(1, 1, 1)):
    l = bpy.data.lights.new('a', 'AREA'); l.shape = 'RECTANGLE'; l.size = sx; l.size_y = sy; l.energy = e; l.color = col
    o = link(bpy.data.objects.new('a', l)); o.location = loc; o.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o
area((0, 1.2, 5.2), (0, .6, 0), 5.5, 2.2, 210)
area((-5.2, -2.2, 2.4), (0, 0, .7), 1.2, 4.5, 190, (.80, .88, 1))
area((5.4, .6, 2.0), (0, .4, .7), .6, 4, 150, (1, .93, .88))
area((0, -6.5, 3.4), (0, -.6, .9), 5, 1.3, 120)
area((-1.5, -9, .9), (0, -2, .8), 7, .7, 70, (.86, .91, 1))
area((0, 7, 1.6), (0, 2, 1), 9, .5, 45, (.62, .74, 1))
cam = bpy.data.cameras.new('c'); co = link(bpy.data.objects.new('c', cam)); sc.camera = co; cam.lens = 54; cam.sensor_width = 36
cam.dof.use_dof = True; cam.dof.aperture_fstop = 3.2
S = lambda t: max(0, min(1, t)); ease = lambda t: (lambda x: x*x*x*(x*(x*6-15)+10))(S(t)); seg = lambda t, a, b: ease((t-a)/(b-a))
mix = lambda p, q, t: Vector(p).lerp(Vector(q), t)
def pose(t):
    o = seg(t, .08, .52); dr.location.y = -2.05*o
    lift = seg(t, .56, .84); turn = seg(t, .62, .92)
    for ob, i, is_hero, p in cards:
        ob.location = p
        wave = math.exp(-((i-(-6+t_wave(t)*22))/2.6)**2)*(1-seg(t, .60, .74))
        rest = -.07 + .03*math.sin(i*2.1)
        ob.rotation_euler = (rest-.30*wave, 0, 0); ob.location.z = p.z+.05*wave
        # the cards either side lean away from the gap
        g = seg(t, .54, .70)
        if not is_hero: ob.rotation_euler.x += g*(.24 if i < hero[1] else -.16)*math.exp(-abs(i-hero[1])/2.2)
    h = hero[0]; p = hero[3]
    h.location = p + Vector((0, -.55*lift, 1.34*lift)); h.rotation_euler = (-.07-.24*turn, 0, math.radians(-10)*math.sin(math.pi*turn)*1.1+math.radians(5)*turn)
    k = seg(t, 0, .5); e = seg(t, .5, .95)
    co.location = mix(mix((2.6, -7.4, 1.75), (1.5, -6.9, 4.3), k), (.35, -6.6, 3.55), e)
    tgt = mix(mix((0, .3, 1.02), (0, -.9, 1.02), k), (0, -1.2, 1.72), e)
    co.rotation_euler = (tgt-co.location).to_track_quat('-Z', 'Y').to_euler()
    cam.shift_x = -.17*seg(t, .06, .46); cam.shift_y = .05*(1-k)+.02*e
    f = mix(mix((0, 0, .8), (0, -1.5, .9), k), (0, -1.75, 1.9), e); cam.dof.focus_distance = (f-co.location).length
def t_wave(t): return seg(t, .30, .66)
sc.render.engine = 'CYCLES'; pr = bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type = 'METAL'; pr.get_devices()
for d in pr.devices: d.use = d.type == 'METAL'
sc.cycles.device = 'GPU'; sc.cycles.samples = 110; sc.cycles.use_denoising = True; sc.cycles.denoiser = 'OPENIMAGEDENOISE'; sc.cycles.max_bounces = 7
sc.render.resolution_x, sc.render.resolution_y = 1920, 1200; sc.render.use_persistent_data = True
sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'; sc.view_settings.exposure = .35
sc.render.image_settings.file_format = 'PNG'
for fr in (ONLY or range(N)):
    pose(fr/(N-1)); sc.render.filepath = f'{OUT}/{fr:03d}.png'; bpy.ops.render.render(write_still=True)

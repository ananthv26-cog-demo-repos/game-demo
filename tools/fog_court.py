"""Author Fog Court in Blender 4.3: run from project root with blender -b -P tools/fog_court.py."""
from math import sin, cos, pi, tau
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
slots = {}


class Mesh:
    def __init__(self):
        self.points, self.faces, self.slots = [], [], []

    def sweep(self, material, rings):
        start = len(self.points)
        for i, ring in enumerate(rings):
            n = len(ring)
            self.points.extend((x - 108, 56 - z, y - 65.2) for x, y, z in ring)
            k = start + i * n
            if i:
                for j in range(n):
                    a, b = k+j, k+(j+1) % n
                    self.faces.append((a-n, b-n, b, a))
        self.faces.extend([tuple(range(start, start+n)), tuple(range(k, k+n))])
        self.slots.extend([slots.setdefault(material, len(slots))] * (len(self.faces)-len(self.slots)))

    def export(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        for mat in slots:
            mesh.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        uv = mesh.uv_layers.new()
        for poly, slot in zip(mesh.polygons, self.slots):
            poly.material_index = slot
            for i, idx in enumerate(poly.loop_indices):
                uv.data[idx].uv = [(0, 0), (1, 0), (1, 1), (0, 1)][i % 4]
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))


skin, shell = Mesh(), Mesh()


def loft(mat, rings, solid=False):
    skin.sweep(mat, rings)
    if solid:
        shell.sweep('Stone', rings)


def beam(mat, path, width, height, solid=False):
    rings = []
    for i, point in enumerate(path):
        v = Vector(path[min(len(path)-1, i+1)]) - Vector(path[max(0, i-1)])
        side = Vector((v.z, 0, -v.x)).normalized() if v.x or v.z else Vector((1, 0, 0))
        across = side.cross(v).normalized()
        rings.append([Vector(point)+side*w*width/2+across*h*height/2
                      for w, h in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
    loft(mat, rings, solid)


def rail(path):
    for mat, dy, w, h in [('Ink', .1, .18, .22), ('Mint', .19, .19, .03),
                          ('Glass', .6, .04, .84), ('Ink', 1.04, .1, .09), ('Brass', 1.1, .09, .04)]:
        beam(mat, [(x, y+dy, z) for x, y, z in path], w, h, mat == 'Glass')
    for a, b in zip(path, path[1:]):
        count = max(1, round((Vector(a)-Vector(b)).length/1.6))
        for i in range(count):
            p = Vector(a).lerp(Vector(b), i/count)
            beam('Ink', [p, p+Vector((0, 1.06, 0))], .07, .07)


def deck(rows, east=False, end_crossfall=0):
    # Sections are station, finished elevation, left and right edges.
    if end_crossfall:
        # Keep the inlaid guide strips on the twisting surface.
        start, end = rows[-2:]
        rows = rows[:-1] + [tuple(a+(b-a)*i/32 for a, b in zip(start, end)) for i in range(1, 33)]

    def xyz(t, y, x):
        if end_crossfall and t >= start[0]:
            # Bank the last span into Chestnut's eastward slope.
            t_end, _, left, right = end
            y -= (x-(left+right)/2)*end_crossfall*(t-start[0])/(t_end-start[0])
        return (t, y, x) if east else (x, y, t)
    for mat, drop, inset, thickness in [('Stone', 0, 0, .22), ('Ink', .22, .06, .57),
                                        ('Amber', .38, 0, .075), ('Oak', .79, .32, .1)]:
        loft(mat, [[xyz(t, y-drop-h, x) for h, x in
                    [(0, l+inset), (0, r-inset), (thickness, r-inset), (thickness, l+inset)]]
                   for t, y, l, r in rows], mat == 'Stone')
    for s in [-1, 1]:
        path = [xyz(t, y, (l+.11 if s < 0 else r-.11)) for t, y, l, r in rows]
        rail(path)
        for dx, w, mat in [(1.4, .12, 'Brass'), (1.27, .032, 'Mint')]:
            beam(mat, [xyz(t, y+.006, (l+r)/2+s*dx) for t, y, l, r in rows], w, .012)


# Leavenworth apron, rise behind shop, viewing landing and return to Chestnut.
loft('Stone', [[(x, y-h, z) for h, z in [(0, 30), (0, 39), (1.4, 39), (1.4, 30)]]
               for x, y in [(136, 52.1), (137, 52.1), (141, 50.85)]], True)
deck([(127, 52.1, 32.5, 36.5), (110.5, 60.7, 32.5, 36.5)], True)
beam('Stone', [(108, 60.37, 32), (108, 60.37, 37)], 5, .66, True)
rail([(110.5, 60.7, 32.45), (110.5, 60.7, 32.1), (105.6, 60.7, 32.1), (105.6, 60.7, 37)])
deck([(37, 60.7, 105.5, 110.5), (48, 65.2, 105.5, 110.5)]
     + [(48+i/2, 65.2, 108-w, 108+w) for i in range(1, 33)
        for w in [2.5+6.6*sin(pi*i/32)**2]]
     + [(78, 69.65, 105.5, 110.5), (91, 69.65, 105.5, 110.5), (99, 68.98, 105.5, 110.5)],
     end_crossfall=.36)

# Copper sun screen along the neighbouring rear walls. Spacing follows the climb.
for i in range(42):
    x = 126.75-i*.39
    y = 52.1+(127-x)*8.6/16.5
    beam('Copper', [(x, y-.35, 32.53), (x-.13, y+3+.5*sin(i*.31), 32.14)], .12, .21)
    if i%3 == 0:
        beam('Mint', [(x-.11, y+1.9, 32.34), (x-.13, y+2.76+.5*sin(i*.31), 32.22)], .045, .065)
for h in [-.2, 1.3, 1.75]:
    beam('Ink', [(127, 52.1+h, 32.4), (110.5, 60.7+h, 32.4)], .24, .16)
for i in range(33):
    x = 127-i*.5
    y = 52.1+(127-x)*8.6/16.5
    for s in [-1, 1]:
        beam('Brass', [(x, y+.005, 34.5+s*w) for w in [1.45, 1.89]], .022, .02)

# Two inverted, twisted fog sails tensioned to a tilted, open collector.
for s in [-1, 1]:
    def spar(t, u):
        a = pi*t
        r = (1-u)*(2.32+6.4*sin(a)**2)+u*6.5
        return (108+s*r*cos(u*(a-pi/2)+.55*sin(pi*u)), 65.2+u*(11+4*cos(a)*sin(a)*s)+3*sin(pi*u),
                56+(1-u)*(16*t-8)+u*6.5*sin(a-pi/2))
    for j in range(33):
        path = [spar(j/32, i/28) for i in range(29)]
        beam('Ivory' if j%4 == 0 else 'Flow', path, .21 if j%4 == 0 else .085, .19)
        if j%4 == 0:
            beam('Mint' if s < 0 else 'Amber', [(x-.12*s, y, z) for x, y, z in path], .043, .09)
    for u in [.38, .8]:
        beam('Ink', [spar(j/64, u) for j in range(65)], .21, .23)
    for j in range(11):
        t = j/10
        x = 105.5 if s < 0 else 110.5
        z, y = 37+11*t, 60.5+t*4.5
        beam('Ivory', [(x, y, z), (x+s*.62, y+3.4, z)], .2, .22)
        beam('Copper', [(x+s*.62, y+3.4, z), (108+s*.9, y+4.5, z)], .15, .22)
        beam('Amber', [(108+s*1.38, y+4.12, z), (108+s*.89, y+4.39, z)], .06, .08)
for r, h, w, mat in [(6.5, 0, .53, 'Ivory'), (6.23, .1, .12, 'Mint'), (6.79, .01, .1, 'Amber')]:
    beam(mat, [(108+r*cos(a), 76.2+h-4*sin(a)*cos(a), 56+r*sin(a))
               for a in [tau*i/96 for i in range(97)]], w, w)

# Concentric hardwood seating terraces, soil beds and embedded grow lights.
for x in [103, 113]:
    for mat, r, y, w, h in [('Ink', 1.25, .22, 1.1, .44), ('Oak', 1.48, .47, .69, .08),
                            ('Stone', 1.04, .49, .22, .77), ('Amber', 1.04, .77, .24, .05),
                            ('Soil', .48, .63, .96, .12)]:
        beam(mat, [(x+r*cos(a), 65.2+y, 56+r*sin(a)) for a in [tau*i/48 for i in range(49)]], w, h)
    for j in range(60):
        a = tau*j/60
        beam('Oak', [(x+r*cos(a), 65.735, 56+r*sin(a)) for r in (1.17, 1.82)], .112, .05)

# Splayed supporting piers and occupied podiums below the public roof.
for z, y in [(46, 64), (66, 65)]:
    for s in [-1, 1]:
        beam('Stone', [(108+s*1.2, 51, z), (108+s*1.2, y-3, z), (108+s*2, y-.5, z)], .8, 1, True)
        beam('Ivory', [(108+s*1.2, y-3, z), (108+s*7.7, 64.65, 56)], .5, .69)
        beam('Amber', [(108+s*1.2, y-3.23, z), (108+s*7.7, 64.42, 56)], .53, .048)
for x, z, w, d, top, levels in [(131.5, 34.5, 8.98, 8.95, 62.64, 2),
                                   (108, 34.5, 5, 5, 60.1, 2), (108, 83, 10, 16, 68.7, 3)]:
    beam('Ink', [(x, top-levels*1.7, z-d/2), (x, top-levels*1.7, z+d/2)], w, levels*3.4, True)
    for i in range(levels):
        y = top-i*3.4
        for j in range(4):
            a = j*pi/2
            length, radius = (w, d/2) if j%2 == 0 else (d, w/2)

            def line(mat, span, height, offset, depth):
                beam(mat, [(x+s*cos(a)*span-sin(a)*radius, y-offset, z+s*sin(a)*span+cos(a)*radius)
                           for s in (-1, 1)], depth, height)
            line('Ivory', length/2+.28, .46, .23, .56)
            line('Copper', length/2+.07, .55, 3.1, .13)
            line('Amber', length/2+.2, .035, .48, .4)
            count = round(length/2.1)
            for k in range(count):
                beam('Room', [(x+v*cos(a)-sin(a)*radius, y-1.68, z+v*sin(a)+cos(a)*radius)
                              for v in [length*((k+f)/count-.5) for f in (.07, .93)]], .09, 2.12)

# Scalloped visor, projecting fins and narrow light wells on Leavenworth.
for j in range(31):
    z = 30.05+j*.296
    length = .85+.43*cos((z-34.5)*.67)
    beam('Copper', [(135.98, 55.95, z), (136+length, 56.17, z)], .094, .19)
    if j%3 == 0:
        beam('Ivory', [(136.08, 56.1, z), (136+length*.42, 62.84, z)], .1, .16)
        beam('Mint', [(136+length*.41, 62.52, z), (136+length*.44, 62.8, z)], .106, .19)
for s in [-1, 1]:
    for y in (68.68, 69.05):
        beam('Copper', [(108+s*3.77, y, 75), (108+s*3.77, y, 91)], 2.5, .36)
    beam('Mint', [(108+s*4.99, 69.02, 75), (108+s*4.99, 69.02, 91)], .11, .06)
    for j in range(45):
        z = 75+j*.355
        beam('Oak', [(108+s*2.5, 69.34, z), (108+s*5.1, 69.34, z)], .28, .22)

skin.export('FogCourt')
shell.export('Walk-colonly')
bpy.ops.export_scene.gltf(filepath=str(Path('assets/models/landmarks/fog_court.glb').resolve()),
                          export_format='GLB', export_cameras=False, export_yup=True)

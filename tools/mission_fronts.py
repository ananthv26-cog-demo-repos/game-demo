"""Rebuild the four 16th St lots with Blender 4.3 (metres, fronts face -Y).

uv run --python 3.11 --with bpy==4.3.0 --with 'numpy<2' python tools/mission_fronts.py
Use --save-blend /tmp/fronts.blend to keep an editable copy outside the project. Godot supplies the
shared PBR maps; vertex RGB is linear paint, alpha is the finish index.
"""
import sys
from math import cos, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
CREAM, INK, BRASS = "ffe6b9", "293436", "e2a454"
JADE, CHILE, AMBER = "226359", "9c3430", "ffad48"
PAINT, BRICK, METAL, NEON, TILE, LAP, ALLEY, CINEMA_TILE = range(8)
ROOM, SHOP, DOOR, PRODUCE, SIGN, PAPER = 8, 16, 24, 31, 32, 48


class Batch:
    """One mesh for the silhouette, another for close joinery and hardware."""

    def __init__(self):
        self.vertices, self.faces, self.tints, self.uv = [], [], [], []

    def prism(self, profile, x, y, z, depth, color, kind, angle=0):
        # Coordinates in the painter's elevation: x across, y up, z towards us.
        n = len(profile)
        start = len(self.vertices)
        for d in (0, -depth):
            for u, v in profile:
                self.vertices.append((x + u*cos(angle) - d*sin(angle),
                                      -z - u*sin(angle) - d*cos(angle), y+v))
        tint = tuple((b / 255)**2.2 for b in bytes.fromhex(color)) + (kind / 255,)
        self.tints.extend([tint] * (2*n))
        left, bottom = map(min, zip(*profile))
        right, top = map(max, zip(*profile))
        self.faces.append(tuple(range(start, start+n)))
        self.faces.append(tuple(reversed(range(start+n, start+2*n))))
        self.uv.extend([((u-left)/(right-left), (v-bottom)/(top-bottom))
                        if kind >= ROOM else (x+u, y+v) for u, v in profile])
        self.uv.extend([(x+u, y+v) for u, v in reversed(profile)])
        for i, (u, v) in enumerate(profile):
            j = (i+1) % n
            self.faces.append((start+i, start+i+n, start+j+n, start+j))
            a, b = profile[j]
            span = sqrt((a-u)**2 + (b-v)**2)
            self.uv.extend([(0, 0), (depth, 0), (depth, span), (0, span)])

    def box(self, x, y, z, w, h, depth, color, kind=PAINT, angle=0):
        a, b = w/2, h/2
        self.prism([(-a,-b), (a,-b), (a,b), (-a,b)], x, y, z, depth, color, kind, angle)

    def bake(self, name, bevel=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        uv = mesh.uv_layers.new()
        for loop, coord in zip(uv.data, self.uv, strict=True):
            loop.uv = coord
        colors = mesh.color_attributes.new(name="Paint", type="FLOAT_COLOR", domain="POINT")
        for point, tint in zip(colors.data, self.tints, strict=True):
            point.color = tint
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        if bevel:
            edge = obj.modifiers.new("Catch light on edges", "BEVEL")
            edge.width = .008
            edge.use_clamp_overlap = False
            edge.limit_method = 'ANGLE'


class Front:
    def __init__(self, name, width, height, depth, wall, finish=PAINT):
        self.name = name
        self.body, self.form, self.detail = Batch(), Batch(), Batch()
        self.body.box(0, height/2-1, 0, width, height+2, depth, wall, finish)
        self.form.box(0, height+.025, -.1, width-.2, .05, depth-.2, "555354")
        for side in (-1, 1):
            self.form.box(side*(width/2-.1), height+.17, 0, .2, .34, depth, wall)
            self.form.box(side*width*.31, height+.45, -depth*.55, 1.6, .9, 2.2, INK, METAL)
            for i in range(8):
                self.detail.box(side*width*.31, height+.1+i*.1, -depth*.55+.04, 1.5, .04, .06, "86928d", METAL)
        self.form.box(0, height+.16, -depth+.2, width, .32, .2, wall)
        self.form.box(0, height+.13, .1, width, .3, .3, wall)
        for i in range(4):
            self.form.box(0, height+.33, -depth*.29-i*1.22, width*.38, .43, 1.08, "475b66", METAL)
            for k in range(-2,3):
                self.detail.box(width*k*.074, height+.57, -depth*.29-i*1.22, .042, .065, 1.09, INK)

    def bake(self, x, z, yaw=0):
        self.body.bake(self.name+"Hull")
        self.form.bake(self.name)
        self.detail.bake(self.name+"Detail", True)
        for suffix in ("Hull", "", "Detail"):
            obj = bpy.data.objects[self.name+suffix]
            obj.location = (x, -z, 0)
            obj.rotation_euler.z = yaw
            if suffix == "Detail":
                # Godot culls by bounds center but fades by object origin.
                center = sum((Vector(v) for v in obj.bound_box), Vector()) / 8
                obj.data.transform(Matrix.Translation(-center))
                obj.location += obj.rotation_euler.to_matrix() @ center

    def pane(self, x, y, z, w, h, frame, slot, angle=0, bars=1):
        def part(batch, u, v, d, width, height, depth, tint, finish=PAINT):
            batch.box(x+u*cos(angle)-d*sin(angle), y+v, z+u*sin(angle)+d*cos(angle),
                      width, height, depth, tint, finish, angle)

        part(self.form, 0, 0, .065, w+.16, h+.16, .09, frame)
        part(self.form, 0, 0, .075, w, h, .02, INK, slot)
        for side in (-1, 1):
            part(self.detail, side*(w/2+.03), 0, .14, .095, h+.12, .085, frame)
            part(self.detail, 0, side*(h/2+.04), .19, w+.21, .12, .2, frame)
        part(self.detail, 0, h*.22, .125, w, .058, .055, frame)
        for i in range(bars):
            part(self.detail, w*((i+1)/(bars+1)-.5), 0, .12, .048, h, .055, frame)

    def blade(self, x, y, w, h, slot, light):
        offset = 1.15 if slot in (10, 11) else .46
        end = w+offset+.09
        for dy in (-h*.33, h*.33):
            self.form.box(x, y+dy, end-.15, .13, .14, end, INK, METAL)
        self.form.box(x, y, end, .31, h+.16, w+.18, INK, METAL)
        for side in (-1, 1):
            self.form.box(x+side*.17, y, w*.5+offset, w, h, .03, CREAM, SIGN+slot, -side*pi/2)
            self.form.box(x+side*.11, y, end+.03, .042, h, .04, light, NEON)

    def shop(self, width, frame, sign, displays, z=0):
        self.form.box(0, 1.32, z+.09, width, 4.95, .18, frame, TILE)
        pitch = (width-2.6)/len(displays)
        for i, slot in enumerate(displays):
            x = (i+.5-len(displays)/2)*pitch + (-1 if i<len(displays)/2 else 1)
            self.pane(x, 1.68, z+.1, pitch-.23, 2.23, INK, slot, bars=2)
        for side in (-1, 1):
            door = PRODUCE if displays[0] == PRODUCE else DOOR+sign
            self.pane(.46*side, 1.36, z+.11, .74, 2.54, frame, door, bars=0)
            self.detail.box(.13*side, 1.13, z+.36, .046, .56, .19, BRASS, METAL)
            self.detail.box(.46*side, .29, z+.25, .77, .39, .17, BRASS, METAL)
            self.detail.box(.46*side, 1.42, z+.24, .77, .045, .15, BRASS, METAL)
        self.form.box(0, 3.42, z+.32, width, .97, .35, frame)
        self.form.box(0, 3.42, z+.34, width-.32, .83, .04, CREAM, SIGN+sign)
        for y in (2.94, 3.92):
            self.detail.box(0, y, z+.43, width, .065, .41, BRASS, METAL)


def cinema():
    f = Front("Sol", 16.2, 11.6, 28.7, "cc8056")
    form, detail = f.form.box, f.detail.box
    # The old theatre projects three metres beyond the neighbouring shop line.
    f.body.box(0, 1.63, 2.05, 6.92, 5.1, 2.12, CHILE, TILE)
    f.shop(6.9, CHILE, 4, [SHOP, SHOP+1], 2.05)
    for side in (-1, 1):
        x = side*5.79
        form(3.47*side, 1.67, 1.1, 1.41, 2.29, .09, BRASS, METAL, -side*pi/2)
        form(3.53*side, 1.67, 1.1, 1.31, 2.19, .07, CREAM, SIGN+13, -side*pi/2)
        form(x, 1.53, .17, 4.6, 5, .22, JADE, TILE)
        f.pane(x, 1.64, .19, 3.84, 2.48, BRASS, SHOP+side+1, bars=3)
        form(x, 3.49, .25, 4.3, .74, .22, CREAM, SIGN+5)
        for i in range(3):
            px = side*(7.76-i*.54)
            form(px, 6, .32+i*.13, .51, 12.1+i*.38, .65, CREAM)
            form(px, 7.64, .36+i*.13, .09, 8.24+i*.15, .06, AMBER, NEON)
        for i in range(7):
            form(side*4.86, 6.4+i*.59, .19, 2.48, .18, .26, "ffce89")
    form(-8.14, 7.17, -12.2, 20.21, 7.36, .09, CREAM, SIGN+12, pi/2)
    for i in range(6):
        z = -2.65-i*4.01
        form(-8.19, 1.23, z, 3.93, 4.28, .21, JADE, CINEMA_TILE, pi/2)
        form(-8.25, 1.63, z, 1.74, 2.5, .12, BRASS, METAL, pi/2)
        poster = [PAPER, PAPER+1, SIGN+13, PAPER+2, PAPER+3, SIGN+14][i]
        form(-8.28, 1.63, z, 1.59, 2.35, .04, CREAM, poster, pi/2)
        form(-8.36, 3.06, z, 1.86, .08, .22, AMBER, NEON, pi/2)
    for i in range(5):
        form(0, 9, .3+i*.26, 7.1-i*1.16, 6.7+i*.94, .46, "ffd79e" if i%2 else CHILE)
    for i in range(13):
        angle = pi*(i+1)/14
        ray = [(r*cos(a), r*sin(a)) for r,a in
               ((1.2,angle-.035),(4.2,angle-.015),(4.2,angle+.015),(1.2,angle+.035))]
        f.form.prism(ray, 0, 6.26, 1.42, 1.44, BRASS, METAL)
    f.blade(0, 10.75, 1.76, 8.4, 8, "ff4826")
    form(0, 4.75, 3.18, 10.44, 1.78, 3.29, CHILE)
    for y, slot in [(4.37,0), (5.13,6)]:
        form(0, y, 3.2, 10.31, .71, .04, CREAM, SIGN+slot)
        for side in (-1, 1):
            form(side*5.24, y, 1.65, 2.98, .7, .04, CREAM, SIGN+slot, -side*pi/2)
    for y in (3.88, 4.75, 5.62):
        form(0, y, 3.31, 10.74, .113, 3.38, BRASS, METAL)
        for i in range(59):
            dead = (i + int(y*22)) % 73 in (8, 9, 37)
            detail((i-29)*.18, y, 3.36, .072, .072, .066, INK if dead else AMBER, PAINT if dead else NEON)
    for i in range(6):
        detail(0, 3.803, 3.1-i*.49, 10, .046, .048, AMBER, NEON)
    f.bake(-38.6, -.6)


def planter(batch, x, y, tint):
    batch.box(x, y, 1.31, 1.46, .25, .39, tint)
    batch.box(x, y+.11, 1.34, 1.52, .06, .45, "e4ad70")
    for i in range(13):
        dx = x+(i-6)*.105
        h = .28+.14*sin(i*7.32+x)
        lean = .19*cos(i*4.42)
        leaf = [(-.06,.12),(.06,.12),(lean+.07,h*.84),(lean,h+.15),(lean-.07,h*.86)]
        batch.prism(leaf, dx, y, 1.21+sin(i)*.08, .06, ["36592e","719140","527535"][i%3], PAINT, lean*4)
        if i % 3 == 1:
            bud = [(.078*cos(a*pi/4),.068*sin(a*pi/4)) for a in range(8)]
            batch.prism(bud, dx+lean, y+h+.1, 1.29, .08, "ff6342" if i%2 else AMBER, PAINT)


def flats(market):
    width, floors = (16,3) if market else (7.48,2)
    top = 4.14 + 3.33*floors
    wall, trim = ("eba665",JADE) if market else ("9689af","453e62")
    f = Front("Este" if market else "Burbuja", width, top, 26.32 if market else 18.24,
              wall, ALLEY if market else LAP)
    form, detail = f.form.box, f.detail.box
    f.shop(width, trim, 1 if market else 2, [PRODUCE]*4 if market else [SHOP+3, SHOP+7])
    f.blade(width*.43, 5.64, .91, 3.63, 11 if market else 10, AMBER if market else "4adfff")
    if market:
        for z in (-.47, -10.21, -11.52, -23.47):
            form(8.15, top/2, z, .102, top, .15, "776f5a", METAL, -pi/2)
            for y in (.45, 2.83, 6.91, 10.24):
                detail(8.18, y, z, .24, .047, .19, INK, METAL, -pi/2)
        for z in (-10.48, -11.19):
            detail(8.23, 1.44, z, .71, 1.06, .26, "737877", METAL, -pi/2)
            detail(8.25, 1.45, z, .63, .94, .04, "949893", METAL, -pi/2)
            for k in range(5):
                detail(8.27, 1.13+k*.054, z, .43, .026, .04, INK, METAL, -pi/2)
        for i in range(6):
            for j in range(3):
                f.pane(8, 5.88+3.33*j, -2.1-i*4.14, 1.62, 2.04, CREAM, ROOM+(i+j)%8, -pi/2)
        for i in range(44):
            x = (i-21.5)*.36
            color = ("5b8271" if i%2 else "ccb483") if 10 <= i <= 14 else (JADE if i%2 else "ffe3a6")
            f.form.prism([(-1.48,2.52),(-1.4,2.52),(-.31,2.88),(-.31,2.95),(-1.48,2.6)],
                         x+.18, 0, 0, .36, color, PAINT, -pi/2)
            valance = [(.18*cos(k*pi/10), .13*sin(k*pi/10)) for k in range(10,21)]
            f.detail.prism(valance+[(.18,.16),(-.18,.16)], x, 2.44, 1.48, .048, color, PAINT)
    else:
        for x in (-2.64,-1.78,1.78,2.64):
            form(x, 1.04, .29, .82, .97, .2, "d5dfdb", METAL)
            for radius,z,color in [(.327,.32,INK),(.28,.354,"7b898b"),(.24,.375,"1d2e3b")]:
                ring = [(radius*cos(i*pi/12),radius*sin(i*pi/12)) for i in range(24)]
                f.detail.prism(ring, x, 1, z, .04, color, METAL)
            detail(x+.22, 1.42, .32, .18, .047, .04, "77faff", NEON)
    for y in (4.08, top):
        form(0, y, .42, width, .24, .47, trim)
        form(0, y+.19, .57, width, .15, .6, CREAM)
        for i in range(int(width/.39)):
            detail(i*.39-width*.5+.28, y-.17, .36, .12, .25, .4, CREAM)
    for side in (-1,1):
        cx = side*(5.56 if market else 1.86)
        for j in range(floors):
            y = 5.87+3.33*j
            # Canted sashes, skirting and a projecting copper cap.
            form(cx, y, .85, 1.89, 3.33, .9, wall)
            f.pane(cx, y, .85, 1.53, 2.12, CREAM, ROOM+(j+side+4)%8)
            if (market, side, j) in [(True,1,0), (True,-1,1), (False,-1,0), (False,1,1)]:
                planter(f.detail, cx, y-1.07, "ae563d" if market else "286e79")
            for s in (-1,1):
                angle = -s*pi/4
                form(cx+s*1.37, y, .425, 1.205, 3.33, .86, wall, PAINT, angle)
                f.pane(cx+s*1.37, y, .425, .89, 2.12, CREAM, ROOM+(j+3+s)%8, angle, 0)
                detail(cx+s*.94, y, .92, .096, 3.26, .15, trim)
            form(cx, y+1.5, 1, 3.52, .21, 1.06, trim)
            for i in range(6):
                detail(cx-.75+i*.3, y-1.38, .89, .21, .24, .06, trim)
            if market:
                f.pane(side*2.43, y, .01, 1.65, 2.05, CREAM, ROOM+j+1)
        detail(side*(width/2-.12), top/2, .21, .102, top, .16, trim, METAL)
    if market:
        for x, y, w, h, tint in [(-1.12,5.65,.72,.91,"ec7b4a"),(-.37,5.65,.58,.76,"eef7d9"),
                                  (-.28,8.98,1.25,1.18,"307c96")]:
            form(x, y, 1.32, w, .08, .24, tint)
            form(x, y-h/2, 1.32, w, h, .066, tint)
            for dy in (.11,.19):
                detail(x, y-h+dy, 1.33, w, .04, .03, "eec266" if tint!="eef7d9" else CHILE)
            for i in range(4):
                detail(x+w*(i-1.5)*.24, y-h*.48, 1.35, .038, h*.96, .055, tint)
        for j in range(floors):
            y = 4.62+j*3.33
            f.pane(0, y+1.28, .02, 1.17, 2.37, trim, ROOM+j+3)
            form(0, y, 1.21, 3.42, .13, 1.28, INK, METAL)
            for h in (.12, 1.03):
                form(0, y+h, 1.22, 3.42, .053, .054, INK, METAL)
            for i in range(24):
                form(-1.67+i*.145, y+.55, 1.21, .027, 1.04, .03, INK, METAL)
            for s in (-1,1):
                form(1.68*s, y+1.03, 1.22, .056, .056, 1.24, INK, METAL)
                form(.96+.28*s, y+1.66, 1.36, .056, 3.38, .074, INK, METAL)
            for k in range(11):
                form(.96, y+.29+k*.3, 1.34, .58, .043, .047, INK, METAL)
    f.bake(-72.6 if market else -84.42, .08)


def hotel():
    f = Front("Orbital", 19, 17.72, 19.1, "ffe6ca", BRICK)
    form, detail = f.form.box, f.detail.box
    f.shop(18.98, INK, 3, [SHOP+i for i in (0,1,4,2,5,6)])
    f.blade(8.39, 11.1, 1.42, 9.65, 9, "ff6431")
    for side in (False, True):
        angle = -pi/2 if side else 0

        def wall(x, y, z, *args, batch=f.form, kind=PAINT):
            px, pz = (9.5+z,-9.55-x) if side else (x,z)
            batch.box(px,y,pz,*args,kind,angle)

        for y in (4.26, 14.49, 17.87):
            wall(0,y,.42,19.02,.34,.49,CREAM)
            wall(0,y+.23,.58,19.04,.12,.6,INK,kind=METAL)
        for i in range(6):
            x = (i-2.5)*3.09
            if side:
                f.pane(9.5,1.78,-9.55-x,2.61,2.77,INK,SHOP+(i+1)%8,angle,3)
            for j in range(4):
                y = 6+j*3.33
                px, pz = (9.5,-9.55-x) if side else (x,0)
                f.pane(px,y,pz,1.85,2.02,INK,ROOM+(i*3+j+side)%8,angle,2)
                wall(x,y-1.17,.28,2.21,.16,.31,CREAM)
                if (i*7+j*3+side) % 11 < 2:
                    wall(x-.41,y-.82,.55,.84,.43,.52,"aca696",batch=f.detail)
                    for k in range(6):
                        wall(x-.41,y-.95+k*.052,.57,.7,.029,.04,INK,batch=f.detail,kind=METAL)
                if j == 3:
                    arc = [(cos(k*pi/16)*1.08,sin(k*pi/16)*.62) for k in range(17)]
                    f.form.prism(arc,px+.18*side,y+.98,pz+.18*(not side),.2,CREAM,PAINT,angle)
                    wall(x,y+1.31,.24,.23,.62,.27,BRASS)
            wall(x-1.51,9.11,.19,.37,10.11,.21,"edc8a5",kind=BRICK)
            for k in range(4):
                wall(x-1.12+k*.74,17.55,.36,.22,.37,.42,CREAM,batch=f.detail)
        wall(0,4.03,1.64,19,.16,1.66,INK,kind=METAL)
        wall(0,3.96,1.67,19,.052,.07,"7bfff4",kind=NEON)
        for i in range(69):
            wall(i*.27-9.16,3.86,1.61,.068,.14,1.32,BRASS,batch=f.detail,kind=METAL)
    form(0,18.58,.21,10.4,1.49,.46,CREAM)
    form(0,18.6,.24,10.16,1.07,.04,INK,SIGN+7)
    f.bake(51.27, 23.04, pi)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cinema()
    flats(True)
    flats(False)
    hotel()
    if "--save-blend" in sys.argv:
        bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--save-blend")+1])
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/models/landmarks/mission_fronts.glb"),
                              export_apply=True, export_vertex_color='ACTIVE', export_materials='NONE')

#!/usr/bin/env python3
"""Static Blender assembly for the authored PR #33 Base tee, not a cloth solver."""
import hashlib
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

PATTERN_SHA256 = 'e209c38bc25542f74ae5befcc00bcc33b90ea88aad0cdb798a7f4b4e3a5239e7'
STEP = 0.022
TILES = {'front': (0, 1), 'back': (1, 1), 'sleeve-left': (2, 1), 'sleeve-right': (0, 0), 'neckband': (1, 0)}


def expect(condition, message):
    if not condition:
        raise ValueError(message)


def prefix_lengths(points):
    lengths = [0.0]
    for a, b in zip(points, points[1:]):
        lengths.append(lengths[-1] + math.dist(a, b))
    return lengths


def sample(points, lengths, distance):
    for index, end in enumerate(lengths[1:]):
        if distance <= end:
            weight = (distance - lengths[index]) / (end - lengths[index])
            return points[index].lerp(points[index + 1], weight)
    return points[-1].copy()


def piece_curves(piece):
    pts = {p['id']: Vector((p['x'], p['y'])) for p in piece['points']}
    result = {}
    for edge in piece['edges']:
        a, b = pts[edge['from']], pts[edge['to']]
        curve = [a, b]
        if edge['kind'] == 'cubic':
            c, d = (Vector(edge[f'control{i}']) for i in (1, 2))
            curve = [mathutils_bezier(a, c, d, b, i / 256) for i in range(257)]
        result[edge['id']] = curve, prefix_lengths(curve)
    return result


def mathutils_bezier(a, c, d, b, t):
    u = 1 - t
    return u**3 * a + 3*u*u*t * c + 3*u*t*t * d + t**3 * b


def torso_placement(xy, measurements, side):
    # Wrap developed horizontal lengths around the front/back of a standing guide.
    # The quarter-ellipse is sampled by arclength; y remains the measured pattern y.
    x, z = xy
    h = measurements['bodyLength']
    chest_y = h * 0.68
    w = (measurements['hemWidth'] + (measurements['chestWidth'] - measurements['hemWidth']) * min(1, z/chest_y)) / 2
    q = sample(TORSO_ARC, TORSO_LENGTHS, min(1, abs(x)/w) * TORSO_LENGTHS[-1]) * (w / TORSO_LENGTHS[-1])
    # Converge both panels at the shoulder line rather than moving either shoulder edge.
    shoulder_drop = max(0.0, h-z)
    depth = 0.0 if shoulder_drop < 1e-7 else math.sqrt(min(1.0, shoulder_drop/0.070))
    return Vector((math.copysign(q.x, x), side * q.y * depth, z))


TORSO_ARC = [Vector((math.sin(t * math.pi/128), 0.60 * math.cos(t * math.pi/128))) for t in range(65)]
TORSO_LENGTHS = prefix_lengths(TORSO_ARC)


def triangulate_panel(outline):
    # Blender's constrained Delaunay mesher retains the sampled stitch edges.
    count = len(outline)
    vertices = list(outline)
    lo_x, hi_x = min(p.x for p in outline), max(p.x for p in outline)
    lo_y, hi_y = min(p.y for p in outline), max(p.y for p in outline)
    for row in range(math.ceil((hi_y-lo_y)/STEP)):
        for column in range(math.ceil((hi_x-lo_x)/STEP)):
            vertices.append(Vector((lo_x + (column+0.31+0.5*(row%2))*STEP, lo_y + (row+0.49)*STEP)))
    fitted, _, triangles, original, _, _ = delaunay_2d_cdt(vertices, [(i, (i+1)%count) for i in range(count)],
                                                          [list(range(count))], 1, 1e-7)
    boundary = {source: index for index, sources in enumerate(original) for source in sources if source < count}
    expect(len(boundary) == count, 'A finished boundary vertex was lost in triangulation')
    return fitted, triangles, boundary


def grid_faces(columns, rows):
    for r in range(rows-1):
        for c in range(columns-1):
            i = r*columns+c
            yield (i, i+1, i+columns+1)
            yield (i, i+columns+1, i+columns)


def chain_concat(parts):
    result = list(parts[0])
    for part in parts[1:]:
        expect(result[-1] == part[0], 'Seam edges do not form an ordered chain')
        result.extend(part[1:])
    return result


class Tee:
    def __init__(self, pattern):
        self.pieces = {p['id']: p for p in pattern['pieces']}
        self.curves = {pid: piece_curves(p) for pid, p in self.pieces.items()}
        self.seams = {s['id']: s for s in pattern['seams']}
        self.measurements = pattern['measuredValues']
        self.positions, self.uvs, self.faces, self.panels = [], [], [], []
        self.chains = {}
        self.attachments = {}

    def panel(self, pid, rest, placed, triangles):
        base = len(self.positions)
        self.positions.extend(placed)
        lo_x, hi_x = min(p.x for p in rest), max(p.x for p in rest)
        lo_y, hi_y = min(p.y for p in rest), max(p.y for p in rest)
        col, row = TILES[pid]
        self.uvs.extend(((col+0.04+0.92*(p.x-lo_x)/(hi_x-lo_x))/3,
                         (row+0.04+0.92*(p.y-lo_y)/(hi_y-lo_y))/2) for p in rest)
        for face in triangles:
            self.faces.append(tuple(base+i for i in face))
            self.panels.append(pid)
        return base

    def world_chain(self, ref):
        return chain_concat([self.chains[ref['pieceId'], e] for e in ref['edgeIds']])

    def torso(self, pid, side):
        outline, definitions = [], {}
        for edge in self.pieces[pid]['edges']:
            key, role = edge['id'], edge['role']
            curve, lens = self.curves[pid][key]
            count = {'armhole': 12, 'neckline': 10}.get(role, math.ceil(lens[-1]/STEP))
            points = [sample(curve, lens, lens[-1]*i/count) for i in range(count+1)]
            definitions[key] = range(len(outline), len(outline)+count+1)
            outline.extend(points[:-1])
        rest, faces, ids = triangulate_panel(outline)
        base = self.panel(pid, rest, [torso_placement(p, self.measurements, side) for p in rest], faces)
        for key, indices in definitions.items():
            self.chains[pid, key] = [base+ids[i % len(outline)] for i in indices]

    def sleeve(self, pid):
        # A structured mesh follows actual cap curves and straight hem/underarm edges.
        prefix = 'right-' if self.pieces[pid]['mirrored'] else ''
        cap_edges = [prefix+'sleeve-cap-'+side for side in ('back', 'front')]
        cap2, cap3 = [], []
        for i, eid in enumerate(cap_edges):
            seam = next(s for s in self.seams.values() if s['a']['pieceId'] == pid and s['a']['edgeIds'] == [eid])
            target = self.world_chain(seam['b'])
            if seam['orientation'] == 'opposed':
                target.reverse()
            curve, lens = self.curves[pid][eid]
            cap2.extend(sample(curve, lens, lens[-1]*j/(len(target)-1)) for j in range(i, len(target)))
            cap3.extend(self.positions[j] for j in target[i:])
        columns, rows = len(cap2), 12
        hem_r = self.curves[pid][prefix+'sleeve-hem-right'][0][-1]
        hem_l = self.curves[pid][prefix+'sleeve-hem-left'][0][0]
        hem_length = math.dist(hem_l, hem_r)
        radius = hem_length / (2 * (columns-1) * math.sin(math.pi/(columns-1)))
        apex = cap3[columns//2]
        side = math.copysign(1, apex.x)
        angle = math.radians(44)
        axis = Vector((side*math.sin(angle), 0, -math.cos(angle)))
        radial = Vector((side*math.cos(angle), 0, math.sin(angle)))
        center = apex + axis*self.measurements['sleeveLength'] - radial*radius
        rest, placed = [], []
        for row in range(rows):
            t = row / (rows-1)
            for col, (a, b) in enumerate(zip(cap2, cap3)):
                frac = col / (columns-1)
                theta = math.pi * (1-2*frac)
                cuff = center + radial*(radius*math.cos(theta)) + Vector((0, radius*math.sin(theta), 0))
                rest.append(hem_r.lerp(hem_l, frac).lerp(a, t))
                placed.append(cuff.lerp(b, t))
        base = self.panel(pid, rest, placed, grid_faces(columns, rows))
        cap = list(range(base+(rows-1)*columns, base+rows*columns))
        self.chains[pid, cap_edges[0]] = cap[:columns//2+1]
        self.chains[pid, cap_edges[1]] = cap[columns//2:]
        self.chains[pid, prefix+'sleeve-underarm-right'] = [base+i*columns for i in range(rows)]
        self.chains[pid, prefix+'sleeve-underarm-left'] = [base+i*columns+columns-1 for i in reversed(range(rows))]

    def band(self):
        # Lower and reflected upper attachment plies project to a single visible ply.
        pid = 'neckband'
        fold_y = self.pieces[pid]['fold']['line']['from'][1]
        path, strip_x, segments = [], [], []
        for name in ('front', 'back'):
            seam = self.seams['neckband-'+name+'-lower']
            target = self.world_chain(seam['a'])
            if seam['orientation'] == 'opposed':
                target.reverse()
            key = 'band-'+name+'-attachment'
            curve, lengths = self.curves[pid][key]
            segments.append((key, max(0, len(path)-1), len(target)))
            skip = int(bool(path))
            path.extend(self.positions[i] for i in target[skip:])
            strip_x.extend(sample(curve, lengths, lengths[-1]*i/(len(target)-1)).x for i in range(skip, len(target)))
        center_y = (min(p.y for p in path)+max(p.y for p in path))/2
        rise = fold_y * 0.6
        inward = math.sqrt(fold_y**2-rise**2)
        fold = [p + Vector((-p.x, center_y-p.y, 0)).normalized()*inward + Vector((0, 0, rise)) for p in path]
        cols = len(path)
        base = self.panel(pid, [Vector((x, y)) for y in (0, fold_y) for x in strip_x],
                          path+fold, grid_faces(cols, 2))
        for key, start, count in segments:
            self.chains[pid, key] = list(range(base+start, base+start+count))
        self.chains[pid, 'band-side'] = [base+cols-1, base+2*cols-1]
        self.chains[pid, 'band-join'] = [base+cols, base]

    def weld(self):
        parents = list(range(len(self.positions)))

        def root(index):
            while parents[index] != index:
                index, parents[index] = parents[index], parents[parents[index]]
            return index

        for sid, seam in self.seams.items():
            a, b = seam['a'], seam['b']
            a_length, b_length = (sum(self.curves[ref['pieceId']][e][1][-1] for e in ref['edgeIds']) for ref in (a, b))
            expect(abs(a_length*seam['ratio']-b_length) <= seam['toleranceM'], f'{sid}: invalid authored seam length')
            if sid.endswith('-upper'):
                self.attachments[sid] = {'sourceLengthsM': [a_length, b_length], 'visiblePly': sid.replace('-upper', '-lower')}
                continue
            aa, bb = self.world_chain(a), self.world_chain(b)
            if seam['orientation'] == 'opposed':
                bb.reverse()
            links = list(zip(aa, bb, strict=True))
            gap = max(math.dist(self.positions[i], self.positions[j]) for i, j in links)
            expect(gap <= 1e-6, f'{sid}: stitch gap {gap:.6f} m')
            for i, j in links:
                parents[root(i)] = root(j)
            self.attachments[sid] = {'sourceLengthsM': [a_length, b_length], 'weldedPairs': len(links), 'preWeldGapM': gap}
        roots, xyz = {}, []
        faces = []
        for face in self.faces:
            indices = []
            for i in face:
                j = root(i)
                if j not in roots:
                    roots[j] = len(xyz)
                    xyz.append(self.positions[j])
                indices.append(roots[j])
            expect(len(set(indices)) == 3, 'Sewing collapsed a triangle')
            faces.append(indices)
        return xyz, faces


def make_mesh(tee, xyz, faces):
    mesh = bpy.data.meshes.new('Welded finished-seam panels')
    mesh.from_pydata(xyz, [], faces)
    uv = mesh.uv_layers.new(name='Pattern Atlas')
    for poly, source in zip(mesh.polygons, tee.faces, strict=True):
        poly.use_smooth = True
        for i, li in zip(source, poly.loop_indices, strict=True):
            uv.data[li].uv = tee.uvs[i]
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if sum(f.normal.y * f.calc_area() for f in bm.faces if tee.panels[f.index] == 'front') > 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    boundary = {v for v in bm.verts if v.is_boundary}
    loops = []
    while boundary:
        todo = [boundary.pop()]
        edges = 0
        while todo:
            v = todo.pop()
            near = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            expect(len(near) == 2, 'A boundary is not a closed loop')
            edges += 1
            for other in near:
                if other in boundary:
                    boundary.remove(other)
                    todo.append(other)
        loops.append(edges)
    seen = {next(iter(bm.verts))}
    pending = list(seen)
    while pending:
        for edge in pending.pop().link_edges:
            for v in edge.verts:
                if v not in seen:
                    seen.add(v)
                    pending.append(v)
    expect(len(seen) == len(bm.verts) and len(loops) == 4 and all(e.is_manifold or e.is_boundary for e in bm.edges),
           'Expected one sewn shell with only neck, body hem and two cuffs open')
    expect(all(f.calc_area() > 1e-10 for f in bm.faces), 'A sewn triangle has zero area')
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return mesh, sorted(loops)


def render_views(obj, output):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.render.resolution_x = scene.render.resolution_y = 560
    scene.render.resolution_percentage = 100
    shading = scene.display.shading
    shading.color_type = 'OBJECT'
    shading.show_cavity = True
    obj.color = (0.12, 0.50, 0.58, 1)
    lens = bpy.data.cameras.new('Inspection')
    lens.type, lens.ortho_scale = 'ORTHO', 0.95
    camera = bpy.data.objects.new('Inspection', lens)
    scene.collection.objects.link(camera)
    scene.camera = camera
    view_target = Vector((0, 0, 0.37))
    for name, position in [('front', (0, -2, 0.40)), ('back', (0, 2, 0.40)), ('oblique', (1.2, -1.7, 0.80))]:
        camera.location = position
        camera.rotation_euler = (view_target-camera.location).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = str(output / (name+'.png'))
        bpy.ops.render.render(write_still=True)


def main(pattern, output):
    src = pattern.read_bytes()
    expect(hashlib.sha256(src).hexdigest() == PATTERN_SHA256, 'Expected the pinned CC0 2D Base pattern')
    tee = Tee(json.loads(src))
    tee.torso('front', -1)
    tee.torso('back', 1)
    tee.sleeve('sleeve-left')
    tee.sleeve('sleeve-right')
    tee.band()
    xyz, faces = tee.weld()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh, loops = make_mesh(tee, xyz, faces)
    obj = bpy.data.objects.new('Digitally sewn CC0 tee', mesh)
    bpy.context.collection.objects.link(obj)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    output.mkdir(parents=True, exist_ok=True)
    source = output / 'sewn-tee.obj'
    bpy.ops.wm.obj_export(filepath=str(source), export_selected_objects=True, export_uv=True, export_normals=True,
                          export_materials=False, export_triangulated_mesh=True, forward_axis='Y', up_axis='Z', global_scale=1000)
    tris = [set(p.vertices) for p in mesh.polygons]
    tree = BVHTree.FromPolygons([v.co for v in mesh.vertices], [p.vertices[:] for p in mesh.polygons], all_triangles=True)
    overlaps = sum(1 for a, b in tree.overlap(tree) if a < b and tris[a].isdisjoint(tris[b]))
    extents = [max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices) for i in (0, 2, 1)]
    report = {
        'blenderVersion': bpy.app.version_string, 'units': 'mm', 'axes': '+X,+Z,-Y',
        'origin': [0, 0, tee.measurements['bodyLength'] * 1000],
        'originDefinition': 'Spatial midpoint of the front left/right neckline-to-shoulder joins after panel placement',
        'extentsM': extents, 'vertices': len(mesh.vertices), 'triangles': len(mesh.polygons),
        'boundaryLoopEdges': loops, 'nonAdjacentOverlaps': overlaps, 'seams': tee.attachments,
        'objSha256': hashlib.sha256(source.read_bytes()).hexdigest(),
        'method': 'Static 2D stitch-line meshing and welded seam correspondence; no cloth physics or body collision solve',
    }
    (output / 'assembly.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(report), flush=True)
    render_views(obj, output)


if __name__ == '__main__':
    main(*(Path(value).resolve() for value in sys.argv[sys.argv.index('--')+1:]))

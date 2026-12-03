"""Read evaluated mesh topology and UVs in Blender for export_guides.py."""

import argparse
from collections import defaultdict
from itertools import product
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector


UV_AREA_TOL = 1e-12
UV_SEAM_TOL = 1e-7


def options(args):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument('--objects', nargs='+', help='Exact Blender object names. Defaults to selected mesh objects.')
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--uv-map', help='Name of a UV map present on every mesh. Defaults to the active UV map.')
    p.add_argument('--min-angle', type=float, default=20.0, help='Minimum absolute bend in degrees (default 20).')
    p.add_argument('--exclude-below-z', type=float, help='Exclude edges touching faces with local normal Z at or below this value. For flat soles try -0.98. Off by default.')
    p.add_argument('--weld-tolerance', type=float, help='Maximum distance between duplicate geometric vertices in scaled object-local Blender units. Default is bounding-box diagonal × 1e-7. Zero welds exact duplicates only.')
    opts=p.parse_args(args)
    if not 0 <= opts.min_angle <= 180:
        p.error('--min-angle must be in [0, 180]')
    if opts.exclude_below_z is not None and not -1 <= opts.exclude_below_z <= 1:
        p.error('--exclude-below-z must be in [-1, 1]')
    if opts.weld_tolerance is not None and (not math.isfinite(opts.weld_tolerance) or opts.weld_tolerance < 0):
        p.error('--weld-tolerance must be a finite nonnegative distance')
    return opts


def weld(points, tolerance):
    """Map coincident material/UV/normal splits onto a single comparison ID."""
    if tolerance == 0:
        seen = {}
        return [seen.setdefault(tuple(p), i) for i, p in enumerate(points)]
    cells = defaultdict(list)
    offsets = tuple(product((-1, 0, 1), repeat=3))
    result = []
    for i, p in enumerate(points):
        cell = tuple(math.floor(x / tolerance) for x in p)
        close = (j for shift in offsets
                 for j in cells.get(tuple(x+y for x, y in zip(cell, shift)), ())
                 if (points[j] - p).length <= tolerance)
        match = min(close, default=None)
        if match is None:
            cells[cell].append(i)
            match = i
        result.append(match)
    return result


def cross2(a, b, c):
    return (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])


def positive_uv_overlap(first, second):
    """Clip triangle one against two and measure intersection area."""
    polygon = first
    for i, a in enumerate(second):
        b = second[(i+1) % 3]
        previous = polygon[-1]
        dp = cross2(a, b, previous)
        output = []
        for current in polygon:
            dc = cross2(a, b, current)
            if (dc > 0) != (dp > 0):
                t = dp / (dp - dc)
                output.append((previous[0]+t*(current[0]-previous[0]),
                               previous[1]+t*(current[1]-previous[1])))
            if dc > 0:
                output.append(current)
            previous, dp = current, dc
        polygon = output
        if len(polygon) < 3:
            return False
    return abs(sum(cross2(polygon[0], polygon[i], polygon[i+1])
                   for i in range(1, len(polygon)-1))) * .5 > UV_AREA_TOL


def validate_atlas(objects):
    """Spatial bins limit triangle/triangle clipping to overlapping UV bounds."""
    rows = [(name, t['id'], t['uvs']) for name, obj in objects.items() for t in obj['triangles']]
    bins = min(256, max(1, math.ceil(math.sqrt(len(rows)))))
    cells = defaultdict(list)
    previous = []
    for name, face, uv in rows:
        ccw = uv if cross2(*uv)>0 else list(reversed(uv))
        xs, ys = zip(*ccw)
        bound = (min(xs), min(ys), max(xs), max(ys))
        x0,y0,x1,y1 = [min(bins-1, max(0, int(v*bins))) for v in bound]
        hits = set()
        for cell in product(range(x0,x1+1), range(y0,y1+1)):
            hits.update(cells[cell])
            cells[cell].append(len(previous))
        for j in sorted(hits):
            other, other_face, other_uv, old = previous[j]
            if old[2] <= bound[0] or old[3] <= bound[1] or old[0] >= bound[2] or old[1] >= bound[3]:
                continue
            if positive_uv_overlap(ccw, other_uv):
                raise ValueError(f'Overlapping atlas triangles: {name} face {face} and {other} face {other_face}. Pack unique islands across all input objects.')
        previous.append((name, face, ccw, bound))


def validate_shells(rows, edges, obj_name):
    neighbors = [[] for _ in rows]
    for e in edges:
        a,b=e['f'],e['g']
        neighbors[a].append(b)
        neighbors[b].append(a)
    seen=set()
    for seed in range(len(rows)):
        if seed in seen:
            continue
        seen.add(seed)
        pending=[seed]
        reference=Vector(rows[seed]['verts'][0])
        volume=0.
        while pending:
            face=pending.pop()
            a,b,c=(Vector(p)-reference for p in rows[face]['verts'])
            volume+=a.dot(b.cross(c))/6
            for neighbor in neighbors[face]:
                if neighbor not in seen:
                    pending.append(neighbor)
                    seen.add(neighbor)
        if volume <= 0:
            raise ValueError(f'{obj_name}: component containing triangle {seed} encloses zero or negative volume. Supply outward-wound solid shells.')


def match_edges(rows, occurrences, opts, obj_name):
    results=[]
    for index, (pair, incident) in enumerate(occurrences.items()):
        if len(incident)!=2:
            raise ValueError(f'{obj_name}: welded edge {pair} has {len(incident)} incident triangles. Supply a closed manifold or adjust --weld-tolerance.')
        left,right=incident
        f,g=left['face'],right['face']
        if left['start']!=right['end'] or left['end']!=right['start']:
            raise ValueError(f'{obj_name}: inconsistent winding between triangles {f} and {g} at welded edge {pair}.')
        sides=[]
        for half,reverse in ((left,False),(right,True)):
            k=half['corner']
            cs=[k,(k+1)%3,(k+2)%3]
            if reverse:
                cs[0],cs[1]=cs[1],cs[0]
            triangle=rows[half['face']]
            sides.append(dict(face=half['face'], corners=cs,
                              uv=[triangle['uvs'][c] for c in cs[:2]], opposite_uv=triangle['uvs'][cs[2]]))
        xyz=[rows[f]['verts'][c] for c in sides[0]['corners'][:2]]
        tangent=(Vector(xyz[1])-Vector(xyz[0])).normalized()
        na,nb=Vector(rows[f]['normal']),Vector(rows[g]['normal'])
        signed=math.degrees(math.atan2(tangent.dot(na.cross(nb)), na.dot(nb)))
        split=any(abs(a-b)>UV_SEAM_TOL for p,q in zip(sides[0]['uv'],sides[1]['uv']) for a,b in zip(p,q))
        internal=rows[f]['polygon_id']==rows[g]['polygon_id']
        under=opts.exclude_below_z is not None and min(na.z,nb.z)<=opts.exclude_below_z
        if internal or under:
            reason='triangulation' if internal else 'underside'
        elif abs(signed)>=opts.min_angle:
            reason='angle'
        else:
            reason='below_threshold'
        native_ids=sorted({n for n in (left['native_id'],right['native_id']) if n is not None})
        results.append(dict(id=index, f=f, g=g, angle_deg=abs(signed), convex=signed>0,
                            native_ids=native_ids, picked=left['picked'] or right['picked'],
                            uv_seam=split, reason=reason, sides=sides))
    return results


def extract_mesh(obj, mesh, opts):
    if not mesh.polygons:
        raise ValueError(f'{obj.name}: the evaluated mesh is empty.')
    layer=mesh.uv_layers.get(opts.uv_map) if opts.uv_map else mesh.uv_layers.active
    if layer is None:
        raise ValueError(f'{obj.name}: missing UV map {opts.uv_map or "(active)"}. Unwrap the mesh first.')
    transform=obj.matrix_world
    rotation=transform.to_quaternion().normalized().to_matrix()
    scale=rotation.transposed() @ transform.to_3x3()
    if scale.determinant()==0:
        raise ValueError(f'{obj.name}: singular object transform.')
    mirrored=scale.determinant()<0
    coords=[scale @ v.co for v in mesh.vertices]
    dim=Vector([max(p[j] for p in coords)-min(p[j] for p in coords) for j in range(3)]).length
    tolerance=opts.weld_tolerance if opts.weld_tolerance is not None else dim*1e-7
    if not all(math.isfinite(x) for p in coords for x in p):
        raise ValueError(f'{obj.name}: nonfinite position.')
    welded=weld(coords,tolerance)
    lines={tuple(sorted(e.vertices)):(e.index,bool(e.select)) for e in mesh.edges}
    mesh.calc_loop_triangles()
    occurrences={}
    rows=[]
    for face in mesh.loop_triangles:
        face_id=len(rows)
        loops=list(face.loops)
        if mirrored:
            loops[1],loops[2]=loops[2],loops[1]
        vi=[mesh.loops[k].vertex_index for k in loops]
        wid=[welded[k] for k in vi]
        uv=[list(layer.data[k].uv) for k in loops]
        a,b,c=[coords[k] for k in vi]
        normal=(b-a).cross(c-a)
        if len(set(wid))!=3 or normal.length<=dim*dim*1e-12:
            raise ValueError(f'{obj.name}: degenerate triangle {face_id} after position welding. Check scale and mesh geometry.')
        if not all(math.isfinite(v) and 0 <= v <= 1 for p in uv for v in p):
            raise ValueError(f'{obj.name}: triangle {face_id} has UVs outside the finite [0,1] atlas.')
        if abs(cross2(*uv))*.5<=UV_AREA_TOL:
            raise ValueError(f'{obj.name}: triangle {face_id} has zero or near-zero UV area.')
        rows.append(dict(id=face_id, polygon_id=face.polygon_index, verts=[list(a),list(b),list(c)],
                         uvs=uv, normal=list(normal.normalized())))
        for j in range(3):
            k=(j+1)%3
            native_id,picked=lines.get(tuple(sorted((vi[j],vi[k]))),(None,False))
            rec=dict(face=face_id,corner=j,start=wid[j],end=wid[k],native_id=native_id,picked=picked)
            occurrences.setdefault(tuple(sorted((wid[j],wid[k]))),[]).append(rec)
    edges=match_edges(rows,occurrences,opts,obj.name)
    validate_shells(rows,edges,obj.name)
    return dict(triangles=rows, edges=edges)


def main():
    opts=options(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    if opts.objects:
        missing=[name for name in opts.objects if name not in bpy.context.scene.objects]
        if missing:
            raise ValueError(f'Object names missing from this scene: {missing}')
        objects=[bpy.context.scene.objects[name] for name in dict.fromkeys(opts.objects)]
    else:
        objects=sorted((o for o in bpy.context.selected_objects if o.type=='MESH'),key=lambda o:o.name)
    if not objects:
        raise ValueError('Select one or more mesh objects or pass --objects.')
    items={}
    deps=bpy.context.evaluated_depsgraph_get()
    for obj in objects:
        if obj.type!='MESH':
            raise ValueError(f'{obj.name} is not a mesh object.')
        if obj.mode=='EDIT':
            obj.update_from_editmode()
        evaluated=obj.evaluated_get(deps)
        mesh=evaluated.to_mesh(preserve_all_data_layers=True,depsgraph=deps)
        try:
            items[obj.name]=extract_mesh(evaluated,mesh,opts)
        finally:
            evaluated.to_mesh_clear()
    validate_atlas(items)
    with opts.output.open('w',encoding='utf-8') as f:
        json.dump(items,f,separators=(',',':'),allow_nan=False)


if __name__=='__main__':
    main()

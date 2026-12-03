"""Export registered UV layout, edge guide and inspection wire from Blender."""
from collections import Counter, defaultdict
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import numpy as np
from PIL import Image, ImageDraw


PALETTE = [
    (49, 99, 193), (244, 190, 54), (38, 162, 146), (78, 60, 142),
    (233, 132, 54), (147, 197, 78), (136, 173, 212), (44, 98, 85),
]
PINK = (255, 10, 137)


def labs(colors):
    srgb = np.asarray(colors, dtype=float) / 255
    rgb = np.where(srgb <= .04045, srgb/12.92, ((srgb+.055)/1.055)**2.4)
    xyz = rgb @ np.array([[.4124564,.2126729,.0193339],
                          [.3575761,.7151522,.1191920],
                          [.1804375,.0721750,.9503041]])
    scaled = xyz / np.array([.95047, 1, 1.08883])
    f = np.where(scaled>(6/29)**3, np.cbrt(scaled), scaled/(3*(6/29)**2)+4/29)
    return np.stack((116*f[:,1]-16,500*(f[:,0]-f[:,1]),200*(f[:,1]-f[:,2])),axis=1)


def regions(item, limit):
    faces, edges=item['triangles'],item['edges']
    n=np.asarray([f['normal'] for f in faces])
    groups={i:{i} for i in range(len(faces))}
    owner=list(range(len(faces)))
    for e in sorted(edges, key=lambda e:(e['angle_deg'],e['id'])):
        if e['angle_deg']>limit:
            break
        a,b=owner[e['f']],owner[e['g']]
        if a==b:
            continue
        # Complete-link angular limit prevents bridging a whole rounded form
        # through a chain of small individually acceptable dihedral angles.
        if np.min(n[sorted(groups[a])] @ n[sorted(groups[b])].T)<math.cos(math.radians(limit)):
            continue
        for i in groups[b]:
            owner[i]=a
        groups[a].update(groups.pop(b))
    neighbors={i:set() for i in groups}
    for e in edges:
        a,b=owner[e['f']],owner[e['g']]
        if a!=b:
            neighbors[a].add(b)
            neighbors[b].add(a)
    return owner,groups,neighbors


def assign(item, groups, neighbors):
    uv_area=lambda uv: abs((uv[1][0]-uv[0][0])*(uv[2][1]-uv[0][1])-(uv[1][1]-uv[0][1])*(uv[2][0]-uv[0][0]))/2
    areas={g:sum(uv_area(item['triangles'][i]['uvs']) for i in indices) for g,indices in groups.items()}
    colors={}
    used_area=Counter()
    lab=labs(PALETTE)
    delta=np.linalg.norm(lab[:,None,:]-lab[None,:,:],axis=2)
    unseen=set(groups)
    while unseen:
        def priority(g):
            assigned={colors[n] for n in neighbors[g] if n in colors}
            return len(assigned),len(neighbors[g]),areas[g],-g
        g=max(unseen,key=priority)
        prev={colors[n] for n in neighbors[g] if n in colors}
        def score(c):
            local=[delta[c,p] for p in prev]
            closest=min(local,default=75.)
            # Prefer clear differences between neighboring planes while giving
            # underrepresented categorical hues a chance to mark a new region.
            mean=np.mean(local) if local else 0
            return (c not in prev, min(closest,85)+.12*mean-52*used_area[c], -c)
        choice=max(range(len(PALETTE)),key=score)
        colors[g]=choice
        used_area[choice]+=areas[g]
        unseen.remove(g)
    edge_min=min((delta[c,colors[n]] for g,c in colors.items() for n in neighbors[g]),default=0)
    return colors,edge_min


def get_priorities(data,opt):
    priority=set()
    for native,values in ((False,opt.priority),(True,opt.native_edge)):
        for value in values:
            try:
                name,id_list=value.rsplit(':',1)
                ids={int(s) for s in id_list.split(',')}
            except ValueError as err:
                raise ValueError(f'Expected Object:edgeID,edgeID, received {value!r}.') from err
            if name not in data:
                raise ValueError(f'Priority object {name!r} is outside the current object selection.')
            for edge in data[name]['edges']:
                possible=edge['native_ids'] if native else [edge['id']]
                requested=ids.intersection(possible)
                if requested:
                    if edge['reason']=='triangulation':
                        raise ValueError(f'{name} edge {edge["id"]} lies inside a triangulated polygon. Pick a modeled edge.')
                    priority.add((name,edge['id']))
                    ids.difference_update(requested)
            if ids:
                raise ValueError(f'{name} has no matching {"Blender" if native else "guide"} edge IDs {sorted(ids)}.')
    if opt.picked:
        picked={(name,e['id']) for name,item in data.items() for e in item['edges']
                if e['picked'] and e['reason']!='triangulation'}
        if not picked:
            raise ValueError('No selected mesh edges found. Save the edge selection or omit --picked.')
        priority.update(picked)
    return priority


def draw_guides(data,opt,priority,stage):
    size=opt.size
    ss=2
    sheet=Image.new('RGB',(size*ss,size*ss),(110,111,117))
    draw=ImageDraw.Draw(sheet)
    direction=Image.new('L',sheet.size,105)
    gray_draw=ImageDraw.Draw(direction)
    wire=Image.new('RGBA',sheet.size,(0,0,0,0))
    wire_draw=ImageDraw.Draw(wire)
    edge_rows=[]
    stats={}
    def pix(uv):
        return [(round(u*(size*ss-1)),round((1-v)*(size*ss-1))) for u,v in uv]
    for name,item in data.items():
        owner,groups,neighbors=regions(item,opt.group_angle)
        colors,min_delta=assign(item,groups,neighbors)
        for f in item['triangles']:
            points=pix(f['uvs'])
            wire_draw.line(points+[points[0]],fill=(255,255,255,220),width=ss)
            draw.polygon(points,fill=PALETTE[colors[owner[f['id']]]])
            nx,ny,nz=f['normal']
            gray_draw.polygon(points,fill=round(131+51*nz-25*ny-13*nx))
        actual=[]
        for e in item['edges']:
            special=(name,e['id']) in priority
            if not special and (e['reason'] in ('underside','triangulation') or e['angle_deg']<opt.edge_angle):
                continue
            edge_rows.append((special,e['angle_deg'],e))
            actual.append(e)
        stats[name]=dict(plane_groups=len(groups),strokes=len(actual),
                         min_adjacent_deltaE76=round(float(min_delta),1))
    priority_joints=Counter()
    for special,_,edge in edge_rows:
        if special:
            for side in (edge['sides'] if edge['uv_seam'] else edge['sides'][:1]):
                priority_joints.update(pix(side['uv']))
    for special,angle,e in sorted(edge_rows,key=lambda row:(row[0],row[1])):
        if special:
            color=PINK; width=opt.priority_width
        else:
            color=(246,246,239) if e['convex'] else (25,28,34)
            weight=min(max((angle-opt.edge_angle)/50,0),1)
            width=opt.edge_width+(opt.major_width-opt.edge_width)*weight
        for side in (e['sides'] if e['uv_seam'] else e['sides'][:1]):
            a,b=pix(side['uv'])
            scaled_width=max(1,round(width*ss*size/2048))
            draw.line((a,b),fill=color,width=scaled_width)
            if special:
                # Round only genuine joins. A wide rounded end would bridge
                # separate ledges whose UV tips sit close to one another.
                rad=scaled_width/2
                for x,y in (a,b):
                    if opt.round_priority_ends or priority_joints[(x,y)]>1:
                        draw.ellipse((x-rad,y-rad,x+rad,y+rad),fill=color)
    for im,name in ((sheet,'edge-guide.png'),(direction,'uv-layout.png'),(wire,'uv-wire.png')):
        im.resize((size,size),Image.Resampling.LANCZOS).save(stage/name)
    return stats


def blender_path(explicit):
    if explicit:
        if not explicit.is_file():
            raise ValueError(f'Blender executable not found at {explicit}')
        return explicit
    found=shutil.which('blender')
    if found:
        return Path(found)
    root=Path(os.environ.get('ProgramFiles','C:/Program Files'))/'Blender Foundation'
    installed=[p for p in root.glob('Blender */blender.exe') if p.is_file()]
    if installed:
        return max(installed,key=lambda p:p.stat().st_mtime)
    raise ValueError('Blender was not found. Supply --blender with the path to blender.exe.')


def read_scene(opt,stage,edge_angle=20.,exclude_below_z=None):
    helper=Path(__file__).resolve().with_name('read_mesh.py')
    mesh_path=stage/'mesh.json'
    cmd=[str(blender_path(opt.blender)),'-b',str(opt.blend.resolve()),'--python-exit-code','1',
         '-P',str(helper),'--','--output',str(mesh_path),'--min-angle',str(edge_angle)]
    if opt.objects:
        cmd.extend(['--objects',*opt.objects])
    if opt.uv_map:
        cmd.extend(['--uv-map',opt.uv_map])
    if exclude_below_z is not None:
        cmd.extend(['--exclude-below-z',str(exclude_below_z)])
    subprocess.run(cmd,check=True)
    return json.loads(mesh_path.read_text(encoding='utf-8'))


def run():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('blend',type=Path,help='Saved .blend scene')
    parser.add_argument('--out',type=Path,required=True,help='Folder for the layout, edge guide and inspection wire')
    parser.add_argument('--objects',nargs='+',help='Mesh object names. Defaults to the saved object selection.')
    parser.add_argument('--uv-map',help='Use this named UV layer on every object. Default: active UV layer.')
    parser.add_argument('--priority',action='append',default=[],help='Object:guideID,guideID. IDs follow first triangle/edge encounter.')
    parser.add_argument('--native-edge',action='append',default=[],help='Object:edgeID,edgeID using evaluated Blender mesh edge indices')
    parser.add_argument('--picked',action='store_true',help='Use saved Blender edge selections as priority marks')
    parser.add_argument('--group-angle',type=float,default=16.,help='Maximum normal difference within one color area in degrees')
    parser.add_argument('--edge-angle',type=float,default=20.,help='Minimum 3D bend to draw a ridge or crease line')
    parser.add_argument('--edge-width',type=float,default=20.,help='Reference pixels at 2048 for the weakest drawn crease')
    parser.add_argument('--major-width',type=float,default=31.,help='Reference pixels at 2048 for the strongest crease')
    parser.add_argument('--priority-width',type=float,default=36.,help='Reference pixels at 2048 for pink priority marks')
    parser.add_argument('--round-priority-ends',action='store_true',help='Round the outside tips of pink strokes. Default square tips retain small gaps between ledges.')
    parser.add_argument('--exclude-below-z',type=float,help='Omit ordinary rim lines when a neighboring face normal Z is this low, e.g. -0.98')
    parser.add_argument('--size',type=int,default=2048,help='Square image size in pixels, 256 to 4096')
    parser.add_argument('--blender',type=Path,help='Full path to Blender executable')
    opt=parser.parse_args()
    if not opt.blend.is_file() or opt.blend.suffix.lower()!='.blend':
        parser.error('Provide an existing .blend file.')
    if not (256<=opt.size<=4096 and 0<=opt.group_angle<=90 and 0<=opt.edge_angle<=180):
        parser.error('Size must be 256–4096, group angle 0–90, and edge angle 0–180.')
    if opt.exclude_below_z is not None and not -1<=opt.exclude_below_z<=1:
        parser.error('--exclude-below-z must be between -1 and 1.')
    if not (0<opt.edge_width<=opt.major_width<=256 and 0<opt.priority_width<=256):
        parser.error('Edge widths must be positive and at most 256 reference pixels; major width must be at least edge width.')
    try:
        with tempfile.TemporaryDirectory(prefix='uv-reference-') as tmp:
            stage=Path(tmp)
            data=read_scene(opt,stage,opt.edge_angle,opt.exclude_below_z)
            priority=get_priorities(data,opt)
            stats=draw_guides(data,opt,priority,stage)
            opt.out.mkdir(parents=True,exist_ok=True)
            for name in ('edge-guide.png','uv-layout.png','uv-wire.png'):
                shutil.copyfile(stage/name,opt.out/name)
        print(json.dumps(dict(output=str(opt.out.resolve()),priority=sorted(priority),objects=stats),indent=2))
    except (ValueError,OSError,subprocess.CalledProcessError) as err:
        parser.exit(1,f'Guide export failed: {err}\n')


if __name__=='__main__':
    run()

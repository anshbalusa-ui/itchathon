#!/usr/bin/env python3
"""Convert one explicit triangulated OBJ into an On You v2 local preview package."""
from __future__ import annotations
import argparse, base64, hashlib, json, math, os, re, struct, sys, tempfile, zlib
from pathlib import Path

MAX_VERTICES, MAX_INDICES = 50_000, 300_000
MAX_GEOMETRY, MAX_PACKAGE, MAX_PNG = 3_145_728, 8_388_608, 4_194_304
UUID_RE = re.compile(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$')
HEX = re.compile(r'^#[0-9a-f]{6}$')

def digest(b): return hashlib.sha256(b).hexdigest()
def fail(message): raise ValueError(message)
def finite_triplet(parts, label):
    if len(parts) != 3: fail(f'{label} must have exactly 3 coordinates')
    try: v=tuple(float(x) for x in parts)
    except ValueError: fail(f'{label} must be numeric')
    if not all(math.isfinite(x) for x in v): fail(f'{label} must be finite')
    return v

def parse_obj(text, textured):
    positions=[]; uvs=[]; normals=[]; faces=[]
    for line_no, raw in enumerate(text.splitlines(),1):
        row=raw.strip()
        if not row or row.startswith('#'): continue
        fields=row.split(); tag=fields[0]
        if tag in ('mtllib','usemtl','o','g','s'): continue
        if tag=='v': positions.append(finite_triplet(fields[1:],f'OBJ vertex at line {line_no}'))
        elif tag=='vt':
            if len(fields)<3: fail(f'OBJ UV at line {line_no} needs u and v')
            try: uv=tuple(float(x) for x in fields[1:3])
            except ValueError: fail('OBJ UV coordinates must be numeric')
            if not all(math.isfinite(x) and 0<=x<=1 for x in uv): fail('OBJ UV coordinates must be finite and in [0,1]')
            uvs.append(uv)
        elif tag=='vn':
            n=finite_triplet(fields[1:],f'OBJ normal at line {line_no}')
            length=math.sqrt(sum(x*x for x in n))
            if length < 1e-12: fail('OBJ normal cannot be zero')
            normals.append(tuple(x/length for x in n))
        elif tag=='f':
            if len(fields)!=4: fail(f'Only triangulated OBJ faces are supported (line {line_no})')
            face=[]
            for item in fields[1:]:
                parts=item.split('/')
                if len(parts)!=3 or not parts[0] or not parts[2] or (textured and not parts[1]): fail('Faces must have v/vt/vn indices when textured, otherwise v//vn')
                def idx(s, n):
                    try: i=int(s)
                    except ValueError: fail('OBJ index must be an integer')
                    i=i-1 if i>0 else n+i
                    if i<0 or i>=n: fail('OBJ index out of range or forward reference')
                    return i
                pi=idx(parts[0],len(positions)); ni=idx(parts[2],len(normals))
                ti=idx(parts[1],len(uvs)) if parts[1] else None
                if textured and ti is None: fail('Texture requires UVs on every face corner')
                face.append((pi,ti,ni))
            faces.append(face)
        # Unrecognized records and external refs are ignored; never resolve any path/reference.
    if not positions or len(positions)>MAX_VERTICES or not faces: fail('OBJ mesh must contain 3..50000 vertices and triangles')
    if len(faces)*3>MAX_INDICES: fail('OBJ exceeds 300000 triangle indices')
    # Match OBJ position/normal/UV tuples without welding vertices or changing
    # face order. Duplicate shared positions only at an attribute seam.
    vertex_ids = {}
    rendered, rendered_normals, indices = [], [], []
    texcoords = [] if textured else None
    used_positions = set()
    for face in faces:
        for position, uv, normal in face:
            used_positions.add(position)
            key = (position, uv if textured else None, normal)
            index = vertex_ids.get(key)
            if index is None:
                index = len(rendered)
                if index == MAX_VERTICES:
                    fail('OBJ exceeds 50000 vertices after splitting attribute seams')
                vertex_ids[key] = index
                rendered.append(positions[position])
                rendered_normals.append(normals[normal])
                if texcoords is not None:
                    texcoords.append(uvs[uv])
            indices.append(index)
    if len(used_positions) != len(positions):
        fail('OBJ contains unreferenced positions')
    return rendered, rendered_normals, indices, texcoords

def png_info(data):
    if len(data)>MAX_PNG or len(data)<33 or data[:8]!=b'\x89PNG\r\n\x1a\n': fail('Texture must be a PNG no larger than 4 MiB')
    w,h,depth,color,compression,filter_method,interlace=struct.unpack('>IIBBBBB',data[16:29])
    if not 1<=w<=2048 or not 1<=h<=2048 or color not in (2,6) or depth != 8 or compression or filter_method or interlace: fail('PNG must be nonanimated 8-bit RGB/RGBA, 2048px maximum')
    pos=8; seen_end=False; seen_ihdr=False; seen_idat=False; ended_idat=False; compressed=bytearray()
    while pos<len(data):
        if pos+12>len(data): fail('Truncated PNG chunk')
        n=struct.unpack('>I',data[pos:pos+4])[0]; typ=data[pos+4:pos+8]
        if n>len(data)-pos-12: fail('Truncated PNG chunk')
        chunk=data[pos+4:pos+8+n]; crc=struct.unpack('>I',data[pos+8+n:pos+12+n])[0]
        if zlib.crc32(chunk)&0xffffffff != crc: fail('PNG chunk CRC mismatch')
        if typ in (b'acTL',b'fcTL',b'fdAT'): fail('Animated PNG is unsupported')
        if typ not in (b'IHDR',b'IDAT',b'IEND'): fail('PNG ancillary and metadata chunks are unsupported')
        if typ==b'IHDR':
            if seen_ihdr or pos!=8 or n!=13: fail('Invalid PNG header')
            seen_ihdr=True
        if typ==b'IDAT':
            if ended_idat: fail('PNG IDAT chunks must be consecutive')
            seen_idat=True
            compressed.extend(data[pos+8:pos+8+n])
        elif seen_idat and typ!=b'IEND': ended_idat=True
        pos+=n+12
        if typ==b'IEND':
            if n or pos!=len(data): fail('Invalid PNG end chunk')
            seen_end=True; break
    if not (seen_ihdr and seen_idat and seen_end): fail('PNG is incomplete')
    channels=3 if color==2 else 4
    stride=w*channels; expected=h*(stride+1)
    decoder=zlib.decompressobj()
    try: decoded=decoder.decompress(compressed,expected+1)
    except zlib.error: fail('PNG pixel stream is invalid')
    if len(decoded)!=expected or not decoder.eof or decoder.unused_data or len(decoder.unconsumed_tail): fail('PNG pixel stream is invalid or exceeds dimensions')
    if any(decoded[row*(stride+1)]>4 for row in range(h)): fail('PNG uses an invalid scanline filter')
    return w,h

def surface_sha256(positions, indices):
    count = len(positions) // 3
    if not 3 <= count <= MAX_VERTICES or not 3 <= len(indices) <= MAX_INDICES or len(indices) % 3:
        fail('Invalid garment vertex or index count')
    if not all(math.isfinite(value) and abs(value) <= 10 for value in positions):
        fail('Converted mesh is nonfinite or outside canonical ±10m bound')
    for axis in range(3):
        low = min(positions[i] for i in range(axis, len(positions), 3))
        high = max(positions[i] for i in range(axis, len(positions), 3))
        if high - low > 3:
            fail('Converted mesh exceeds the 3m extent limit; check units')
    # Validate the Float32 geometry the renderer actually receives.
    packed = struct.pack(f'<{len(positions)}f', *(0. if abs(x) <= 2 ** -150 else x for x in positions))
    points = struct.unpack(f'<{len(positions)}f', packed)
    edges = {}
    for offset in range(0, len(indices), 3):
        a, b, c = indices[offset:offset + 3]
        if not all(0 <= index < count for index in (a, b, c)) or len({a, b, c}) != 3:
            fail('Triangle uses invalid or repeated vertices')
        u = [points[b * 3 + i] - points[a * 3 + i] for i in range(3)]
        v = [points[c * 3 + i] - points[a * 3 + i] for i in range(3)]
        cross = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        if sum(value * value for value in cross) < 1e-24:
            fail('Triangle collapses under canonical Float32 conversion')
        for first, second in ((a, b), (b, c), (c, a)):
            key = (min(first, second), max(first, second))
            direction = 1 if first < second else 2
            mask = edges.get(key, 0)
            if mask & direction:
                fail('Inconsistent winding or non-manifold indexed edge')
            edges[key] = mask | direction
    surface = hashlib.sha256(b'onyou-surface-v1\0' + struct.pack('<II', count, len(indices)))
    surface.update(packed)
    surface.update(struct.pack(f'<{len(indices)}I', *indices))
    return surface.hexdigest()

def build_v2_package(args, mesh, material, source):
    inner=json.dumps(mesh,separators=(',',':'),ensure_ascii=False,allow_nan=False)
    encoded=inner.encode('utf8')
    if len(encoded)>MAX_GEOMETRY: fail('Geometry exceeds 3 MiB')
    positions=mesh['positions']; indices=mesh['indices']
    surface=surface_sha256(positions,indices)
    root={'format':'onyou-published-garment','schemaVersion':2,'id':args.package_id,'brand':{'id':args.brand_id,'name':args.brand_name},'product':{'id':args.product_id,'name':args.product_name,'garmentRevisionId':args.revision_id,'category':'tee'},'size':{'id':args.size_id,'label':args.size_label,'specificationRevisionId':args.specification_id},'coordinates':{'units':'m','handedness':'right','up':'+Y','front':'+Z','winding':'counter-clockwise','matrixOrder':'column-major','frameId':'onyou-y-up-m','garmentOrigin':'high-shoulder'},'geometry':{'id':args.geometry_id,'format':mesh['format'],'byteLength':len(encoded),'sha256':digest(encoded),'surfaceSha256':surface,'vertexCount':len(positions)//3,'indexCount':len(indices),'data':inner},'referencePose':'authored-standing-v1','anchors':{'highShoulder':[0,0,0]},'visualMaterial':material,'source':source,'preview':'visual-preview-v1'}
    output=(json.dumps(root,separators=(',',':'),ensure_ascii=False,allow_nan=False)+'\n').encode()
    if len(output)>MAX_PACKAGE: fail('Package exceeds 8 MiB')
    return output
def write_atomic(target, payload):
    target=Path(target)
    target.parent.mkdir(parents=True,exist_ok=True)
    fd,tmp=tempfile.mkstemp(prefix=f'.{target.name}.',dir=target.parent)
    try:
        with os.fdopen(fd,'wb') as stream:
            stream.write(payload); stream.flush(); os.fsync(stream.fileno())
        os.replace(tmp,target)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)

def read_bounded(path, limit):
    with open(path, 'rb') as handle:
        data = handle.read(limit + 1)
    if len(data) > limit:
        fail(f'Input exceeds {limit} bytes')
    return data


def make_package(args):
    for k in ('package_id','geometry_id','brand_id','product_id','revision_id','size_id','specification_id'):
        if not UUID_RE.fullmatch(getattr(args,k)): fail(f'{k} must be a UUID')
    for key in ('brand_name', 'product_name', 'size_label', 'source_label', 'tool', 'rights', 'material_name'):
        value = getattr(args, key)
        if key == 'material_name' and value is None:
            continue
        limit = 2000 if key == 'rights' else 100
        if not value or value != value.strip() or len(value.encode('utf-16-le')) // 2 > limit or any(not char.isprintable() for char in value):
            fail(f'{key} must be 1 to {limit} printable characters, without surrounding space')
    if not HEX.fullmatch(args.color): fail('Color must be lowercase #rrggbb')
    unit=args.units
    if unit not in ('m','cm','mm','in'): fail('Units must be explicitly m, cm, mm, or in')
    axes=args.axes.split(',')
    if len(axes)!=3 or any(a not in ('+X','-X','+Y','-Y','+Z','-Z') for a in axes) or len(set(a[-1] for a in axes))!=3: fail('Axes must be three distinct signed source axes in x,y,z order')
    vec=[tuple((1 if s[0]=='+' else -1) if axis==s[-1] else 0 for axis in 'XYZ') for s in axes]
    det=(vec[0][0]*(vec[1][1]*vec[2][2]-vec[1][2]*vec[2][1])-vec[0][1]*(vec[1][0]*vec[2][2]-vec[1][2]*vec[2][0])+vec[0][2]*(vec[1][0]*vec[2][1]-vec[1][1]*vec[2][0]))
    if det!=1: fail('Axis conversion must preserve handedness and winding')
    try: origin=tuple(float(x) for x in args.origin.split(','))
    except ValueError: fail('Origin must be numeric')
    if len(origin)!=3 or not all(math.isfinite(x) for x in origin): fail('Origin must be explicit finite x,y,z')
    scale={'m':1.,'cm':.01,'mm':.001,'in':.0254}[unit]
    png = read_bounded(args.texture, MAX_PNG) if args.texture else None
    if png is not None:
        png_info(png)
    positions, normals, indices, tex = parse_obj(read_bounded(args.obj, 16 << 20).decode('utf-8'), png is not None)
    # Each token names the source axis used for canonical x, y or z. The
    # high-shoulder datum is in source axes, before rotation.
    mapping = [('XYZ'.index(token[1]), 1 if token[0] == '+' else -1) for token in axes]
    converted, converted_normals = [], []
    for position, normal in zip(positions, normals):
        converted.extend(sign * (position[axis] - origin[axis]) * scale for axis, sign in mapping)
        converted_normals.extend(sign * normal[axis] for axis, sign in mapping)
    geo = dict(format='onyou-mesh-v1', positions=converted, normals=converted_normals, indices=indices)
    if tex is not None:
        geo['format'] = 'onyou-mesh-uv-v1'
        geo['texcoords'] = [coordinate for uv in tex for coordinate in uv]
    material={'color':args.color,'name':args.material_name or None,'texture':None}
    if png is not None: material['texture']={'format':'png','byteLength':len(png),'sha256':digest(png),'data':base64.b64encode(png).decode('ascii')}
    source={'kind':args.source_kind,'label':args.source_label,'sha256':args.source_sha256,'tool':args.tool,'rights':args.rights}
    if not re.fullmatch('[a-f0-9]{64}',args.source_sha256): fail('source-sha256 must be lowercase SHA-256')
    if args.source_kind=='licensed-pattern-fixture' and 'fixture' not in args.source_label.lower(): fail('Licensed-pattern fixtures must be labelled as fixtures')
    return build_v2_package(args,geo,material,source)

def parser():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--obj',required=True); p.add_argument('--output',required=True); p.add_argument('--texture'); p.add_argument('--units',required=True,choices=['m','cm','mm','in']); p.add_argument('--axes',required=True,help='signed source axis mapping for canonical x,y,z, e.g. +X,+Y,+Z'); p.add_argument('--origin',required=True,help='high-shoulder source coordinates x,y,z')
    for flag in ('package-id','geometry-id','brand-id','brand-name','product-id','product-name','revision-id','size-id','size-label','specification-id','color','source-kind','source-label','source-sha256','tool','rights'): p.add_argument('--'+flag,required=True,choices=['licensed-pattern-fixture','authorized-pattern'] if flag=='source-kind' else None)
    p.add_argument('--material-name'); return p

def main(argv=None):
    try:
        args=parser().parse_args(argv); payload=make_package(args); target=Path(args.output)
        write_atomic(target,payload)
        print(json.dumps({'output':str(target),'sha256':digest(payload),'bytes':len(payload)})); return 0
    except (ValueError,OSError,UnicodeError,json.JSONDecodeError,struct.error) as e:
        print(f'prepared-garment: {e}',file=sys.stderr); return 2
if __name__=='__main__': raise SystemExit(main())

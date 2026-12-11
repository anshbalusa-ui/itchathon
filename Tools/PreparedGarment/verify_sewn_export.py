#!/usr/bin/env python3
"""Convert and verify the exact CC0 Base tee assembled by assemble_tee.py."""
import argparse
import base64
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import zlib

from convert import surface_sha256
from verify_export import require, sha256

HERE = Path(__file__).resolve().parent
PATTERN_SHA256 = 'e209c38bc25542f74ae5befcc00bcc33b90ea88aad0cdb798a7f4b4e3a5239e7'
PUBLICATION = '40000000-0000-4000-8000-000000000041'
GEOMETRY = '40000000-0000-4000-8000-000000000042'
REVISION = '40000000-0000-4000-8000-000000000043'
PRODUCT = '40000000-0000-4000-8000-000000000044'
PRODUCT_NAME = 'Digitally sewn CC0 tee'
AXES = '+X,+Z,-Y'


def make_atlas():
    """Original CC0-1.0 test art. Top row: front/back/left; bottom: right/band/unused."""
    tile = 128
    width, height = 3 * tile, 2 * tile
    pixels = bytearray()
    for y in range(height):
        pixels.append(0)  # Unfiltered RGB scanline, PNG top first.
        v = 1 - (y % tile + 0.5) / tile
        for x in range(width):
            u = (x % tile + 0.5) / tile
            index = 3 * (y // tile) + x // tile
            color = (35, 122, 145)
            if index == 0 and 0.58 < u < 0.79 and 0.73 < v < 0.83:
                color = (250, 124, 25)
            elif index == 1 and 0.23 < u < 0.45 and 0.69 < v < 0.76:
                color = (133, 237, 165)
            elif index == 4 or (index in (2, 3) and v < 0.10):
                color = (23, 73, 92)
            pixels.extend(color)

    def chunk(kind, payload):
        return struct.pack('>I', len(payload)) + kind + payload + struct.pack('>I', zlib.crc32(kind + payload))

    header = struct.pack('>2I5B', width, height, 8, 2, 0, 0, 0)
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header) + chunk(b'IDAT', zlib.compress(pixels, 9)) + chunk(b'IEND', b'')


def source_corners(obj, origin):
    """Read the authoring export independently of the production OBJ importer's tuple packing."""
    records = {tag: [] for tag in ('v', 'vt', 'vn')}
    with obj.open(encoding='ascii') as source:
        for row in source:
            fields = row.split()
            if not fields:
                continue
            tag, *items = fields
            if tag in records:
                records[tag].append(tuple(map(float, items)))
            elif tag == 'f':
                require(len(items) == 3, 'Blender must export triangulated geometry')
                for corner in items:
                    v, vt, vn = map(int, corner.split('/'))
                    require(min(v, vt, vn) > 0, 'Expected positive Blender OBJ indices')
                    x, y, z = records['v'][v - 1]
                    nx, ny, nz = records['vn'][vn - 1]
                    length = math.hypot(nx, ny, nz)
                    yield (((x - origin[0]) / 1000, (z - origin[2]) / 1000, (origin[1] - y) / 1000),
                           (nx / length, nz / length, -ny / length), records['vt'][vt - 1])


def verify(pattern_path, directory):
    pattern_bytes = pattern_path.read_bytes()
    require(sha256(pattern_bytes) == PATTERN_SHA256, 'Only the pinned CC0 Base pattern may use this fixture identity')
    pattern = json.loads(pattern_bytes)
    assembly = json.loads((directory / 'assembly.json').read_bytes())
    obj = directory / 'sewn-tee.obj'
    origin = assembly['origin']
    require(assembly['units'] == 'mm' and assembly['axes'] == AXES, 'Unexpected authoring coordinates')
    require(len(origin) == 3 and all(map(math.isfinite, origin)), 'Expected an explicit high-shoulder datum')
    obj_sha = sha256(obj.read_bytes())
    require(obj_sha == assembly['objSha256'], 'OBJ does not match the Blender assembly receipt')
    png = make_atlas()
    atlas = directory / 'sewn-tee-atlas.png'
    atlas.write_bytes(png)
    package = directory / 'OnYou-Sewn-Tee.onyougarment'
    tool = f"Blender {assembly['blenderVersion']} / On You assisted tee assembly"
    subprocess.run([
        sys.executable, '-B', str(HERE / 'convert.py'), '--obj', str(obj), '--texture', str(atlas),
        '--output', str(package), '--units', 'mm', f'--axes={AXES}', '--origin=' + ','.join(map(str, origin)),
        '--package-id', PUBLICATION, '--geometry-id', GEOMETRY,
        '--brand-id', '30000000-0000-4000-8000-000000000001', '--brand-name', 'On You authored example',
        '--product-id', PRODUCT, '--product-name', PRODUCT_NAME, '--revision-id', REVISION,
        '--size-id', pattern['sizeId'], '--size-label', 'Base', '--specification-id', pattern['specificationRevisionId'],
        '--color', '#237a91', '--source-kind', 'licensed-pattern-fixture',
        '--source-label', 'Digitally sewn CC0 Studio Base tee fixture; not a retailer garment',
        '--source-sha256', PATTERN_SHA256, '--tool', tool,
        '--rights', 'CC0-1.0 authored PR #33 pattern and original CC0-1.0 preview atlas. No retailer content.',
    ], check=True, stdout=subprocess.DEVNULL)

    data = package.read_bytes()
    garment = json.loads(data)
    geometry = garment['geometry']
    mesh = json.loads(geometry['data'])
    positions, normals, indices, texcoords = (mesh[key] for key in ('positions', 'normals', 'indices', 'texcoords'))
    require(garment['id'] == PUBLICATION and garment['product']['id'] == PRODUCT
            and garment['product']['garmentRevisionId'] == REVISION and garment['product']['name'] == PRODUCT_NAME
            and garment['size'] == {'id': pattern['sizeId'], 'label': 'Base', 'specificationRevisionId': pattern['specificationRevisionId']},
            'The product, revision or exact size changed')
    require(garment['source']['sha256'] == PATTERN_SHA256 and garment['source']['tool'] == tool, 'Incorrect assembly provenance')
    require(garment['coordinates'] == {'units': 'm', 'handedness': 'right', 'up': '+Y', 'front': '+Z',
                                       'winding': 'counter-clockwise', 'matrixOrder': 'column-major',
                                       'frameId': 'onyou-y-up-m', 'garmentOrigin': 'high-shoulder'}
            and garment['anchors']['highShoulder'] == [0, 0, 0] and garment['referencePose'] == 'authored-standing-v1',
            'The expected orientation, reference pose or datum changed')
    require(geometry['vertexCount'] * 3 == len(positions) == len(normals)
            and geometry['vertexCount'] * 2 == len(texcoords) and geometry['indexCount'] == len(indices), 'Mesh count mismatch')
    inner = geometry['data'].encode('utf-8')
    require(geometry['byteLength'] == len(inner) and geometry['sha256'] == sha256(inner)
            and geometry['surfaceSha256'] == surface_sha256(positions, indices), 'Mesh or surface integrity mismatch')
    texture = garment['visualMaterial']['texture']
    require(texture['byteLength'] == len(png) and texture['sha256'] == sha256(png)
            and base64.b64decode(texture['data'], validate=True) == png, 'Atlas integrity mismatch')
    for number, ((point, normal, uv), index) in enumerate(zip(source_corners(obj, origin), indices, strict=True)):
        require(math.dist(point, positions[3*index:3*index+3]) <= 1e-7
                and math.dist(normal, normals[3*index:3*index+3]) <= 1e-7
                and uv == tuple(texcoords[2*index:2*index+2]), f'Ordered triangle corner {number} changed')
    extents = [max(axis) - min(axis) for axis in (positions[i::3] for i in range(3))]
    require(math.dist(extents, assembly['extentsM']) <= 1e-6, 'Canonical extents differ from the Blender mesh in meters')
    return {
        'publicationId': PUBLICATION, 'revisionId': REVISION, 'size': 'Base', 'sizeId': garment['size']['id'],
        'sourceSha256': PATTERN_SHA256, 'packageSha256': sha256(data), 'geometrySha256': geometry['sha256'],
        'surfaceSha256': geometry['surfaceSha256'], 'pngSha256': texture['sha256'], 'objSha256': obj_sha,
        'extentsM': [round(value, 9) for value in extents], 'vertices': geometry['vertexCount'],
        'triangles': len(indices) // 3,
    }


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('pattern', type=Path, help='pinned PR #33 pattern-definition.example.json')
    parser.add_argument('assembly_dir', type=Path, help='Blender output directory containing sewn-tee.obj and assembly.json')
    args = parser.parse_args()
    receipt = json.dumps(verify(args.pattern, args.assembly_dir), indent=2) + '\n'
    (args.assembly_dir / 'preview-receipt.json').write_text(receipt, encoding='utf-8')
    print(receipt, end='')

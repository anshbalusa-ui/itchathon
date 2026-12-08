#!/usr/bin/env python3
"""Export the licensed Roomy tee to OBJ, convert it, and verify the produced package."""
import argparse
import base64
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys


HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[1] / 'Shared/Contracts/Fixtures/prepared-tee-v2.onyougarment'
ATLAS = HERE / 'fixtures/author-owned-test-tee.png'
PUBLICATION_ID = '40000000-0000-4000-8000-000000000031'


def rows(values, width):
    return list(zip(*(iter(values),) * width, strict=True))


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def export_obj(path, points, normals, uv, faces):
    # Model a Z-up authoring export in mm, front -Y, with its shoulder
    # datum deliberately away from the source origin. Reverse the vt record
    # order to check that the importer follows face attributes, not v order.
    with path.open('w', encoding='ascii', newline='\n') as output:
        output.write('# CC0 pattern-derived verification fixture; not a retailer garment\n')
        output.write('o OnYou_Roomy_Verification_Tee\n')
        for x, y, z in points:
            output.write(f'v {125 + x * 1000:.17g} {-80 - z * 1000:.17g} {1500 + y * 1000:.17g}\n')
        for u, v in reversed(uv):
            output.write(f'vt {u:.17g} {v:.17g}\n')
        for x, y, z in normals:
            output.write(f'vn {x:.17g} {-z:.17g} {y:.17g}\n')
        for face in faces:
            output.write('f ' + ' '.join(f'{i + 1}/{len(uv) - i}/{i + 1}' for i in face) + '\n')


def verify_export(directory):
    seed = json.loads(SOURCE.read_bytes())
    mesh = json.loads(seed['geometry']['data'])
    points = rows(mesh['positions'], 3)
    normals = rows(mesh['normals'], 3)
    uv = rows(mesh['texcoords'], 2)
    faces = rows(mesh['indices'], 3)
    directory.mkdir(parents=True, exist_ok=True)
    obj = directory / 'roomy-z-up-mm.obj'
    package = directory / 'OnYou-MVP.onyougarment'
    export_obj(obj, points, normals, uv, faces)

    source = seed['source']
    brand = seed['brand']
    size = seed['size']
    material = seed['visualMaterial']
    subprocess.run([
        sys.executable, '-B', str(HERE / 'convert.py'),
        '--obj', str(obj), '--texture', str(ATLAS), '--output', str(package),
        '--units', 'mm', '--axes=+X,+Z,-Y', '--origin=125,-80,1500',
        '--package-id', PUBLICATION_ID, '--geometry-id', '40000000-0000-4000-8000-000000000032',
        '--brand-id', brand['id'], '--brand-name', brand['name'],
        '--product-id', seed['product']['id'], '--product-name', 'OBJ round-trip fixture tee',
        '--revision-id', '40000000-0000-4000-8000-000000000033',
        '--size-id', size['id'], '--size-label', size['label'], '--specification-id', size['specificationRevisionId'],
        '--color', material['color'], '--material-name', material['name'], '--source-kind', source['kind'],
        '--source-label', 'CC0 pattern-derived OBJ round-trip fixture; not a retailer garment',
        '--source-sha256', source['sha256'], '--tool', 'On You verification OBJ export v1', '--rights', source['rights'],
    ], check=True, stdout=subprocess.DEVNULL)

    data = package.read_bytes()
    admitted = json.loads(data)
    geometry = admitted['geometry']
    native_mesh = json.loads(geometry['data'])
    native_points = rows(native_mesh['positions'], 3)
    native_normals = rows(native_mesh['normals'], 3)
    native_uv = rows(native_mesh['texcoords'], 2)
    native_faces = rows(native_mesh['indices'], 3)
    require(admitted['id'] == PUBLICATION_ID and admitted['size'] == size, 'Publication or size changed')
    require(all(admitted[key] == seed[key] for key in ('coordinates', 'anchors', 'referencePose')),
            'Canonical axes, high-shoulder datum or reference pose changed')
    require(geometry['vertexCount'] == len(native_points) == len(native_normals) == len(native_uv)
            and geometry['indexCount'] == 3 * len(native_faces) == 3 * len(faces), 'Incorrect mesh counts')
    raw_geometry = geometry['data'].encode('utf-8')
    require(geometry['byteLength'] == len(raw_geometry) and geometry['sha256'] == sha256(raw_geometry),
            'Invalid geometry identity')
    png = ATLAS.read_bytes()
    texture = admitted['visualMaterial']['texture']
    require(texture['sha256'] == sha256(png) and base64.b64decode(texture['data']) == png,
            'The output atlas does not match the source bytes')

    # Compare the represented surface in ordered triangle corners, not raw
    # vertex indices. OBJ v/vt/vn tuple packing can legally reorder or split them.
    expected_normals = [tuple(v / math.hypot(*normal) for v in normal) for normal in normals]
    for number, (original, converted) in enumerate(zip(faces, native_faces, strict=True)):
        for old, new in zip(original, converted, strict=True):
            require(math.dist(points[old], native_points[new]) <= 1e-7, f'Triangle {number}: position or winding changed')
            require(math.dist(expected_normals[old], native_normals[new]) <= 1e-7, f'Triangle {number}: normal changed')
            require(uv[old] == native_uv[new], f'Triangle {number}: UV changed')
    extents = [max(axis) - min(axis) for axis in zip(*native_points)]
    require(all(math.isclose(extent, max(axis) - min(axis), rel_tol=0, abs_tol=1e-7)
                for extent, axis in zip(extents, zip(*points), strict=True)), 'Garment dimensions changed')
    print(json.dumps({
        'publicationId': admitted['id'], 'revisionId': admitted['product']['garmentRevisionId'],
        'size': size['label'], 'sizeId': size['id'], 'vertices': len(native_points), 'triangles': len(native_faces),
        'extentsM': [round(value, 9) for value in extents], 'objSha256': sha256(obj.read_bytes()),
        'packageSha256': sha256(data), 'geometrySha256': geometry['sha256'],
        'surfaceSha256': geometry['surfaceSha256'], 'pngSha256': texture['sha256'],
    }))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output_dir', type=Path)
    verify_export(parser.parse_args().output_dir)

#!/usr/bin/env python3
"""Reproduce the labelled v2 fixture from exact audited v1 golden geometry."""
import argparse
import base64
import json
import pathlib
from types import SimpleNamespace

import convert as converter

HERE=pathlib.Path(__file__).resolve().parent
ROOT=HERE.parents[1]

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--output',default=str(ROOT/'Shared/Contracts/Fixtures/prepared-tee-v2.onyougarment'))
    args=parser.parse_args()
    fixture_dir=HERE/'fixtures'
    old=json.loads((ROOT/'Shared/Contracts/Fixtures/published-garment-v1.onyougarment').read_bytes())
    template_bytes=(fixture_dir/'template.json').read_bytes()
    template=json.loads(template_bytes)
    if template['license']!='CC0-1.0' or converter.digest(template_bytes)!='4b323199f17e513bec2015b73ed4086f5a033b5255facf09717fa9bdf7930203':
        raise ValueError('Audited CC0 template bytes do not match the declared source digest')
    png=(fixture_dir/'author-owned-test-tee.png').read_bytes()
    converter.png_info(png)
    prior_mesh=json.loads(old['geometry']['data'])
    xs=prior_mesh['positions'][0::3]; ys=prior_mesh['positions'][1::3]
    xmin,xmax=min(xs),max(xs); ymin,ymax=min(ys),max(ys)
    uv=[value for x,y in zip(xs,ys) for value in ((x-xmin)/(xmax-xmin),(y-ymin)/(ymax-ymin))]
    mesh={'format':'onyou-mesh-uv-v1','positions':prior_mesh['positions'],'normals':prior_mesh['normals'],'indices':prior_mesh['indices'],'texcoords':uv}
    texture={'format':'png','byteLength':len(png),'sha256':converter.digest(png),'data':base64.b64encode(png).decode('ascii')}
    metadata=SimpleNamespace(package_id='40000000-0000-4000-8000-000000000011',geometry_id='40000000-0000-4000-8000-000000000012',brand_id=old['brand']['id'],brand_name='On You authored example',product_id=old['product']['id'],product_name='Pattern-derived test fixture tee',revision_id=old['product']['garmentRevisionId'],size_id=old['size']['id'],size_label=old['size']['label'],specification_id=old['size']['specificationRevisionId'])
    source={'kind':'licensed-pattern-fixture','label':'Pattern-derived test fixture; not a retailer design','sha256':converter.digest(template_bytes),'tool':'On You CC0 template.json v1.0.0','rights':'CC0-1.0 pattern template; test garment identity and texture are author-owned. No retailer affiliation or claim.'}
    material={'color':'#677361','name':'Author-owned asymmetric grid and chest badge','texture':texture}
    payload=converter.build_v2_package(metadata,mesh,material,source)
    if json.loads(payload)['geometry']['surfaceSha256'] != old['geometry']['surfaceSha256']:
        raise ValueError('Fixture conversion changed the reviewed garment surface')
    output=pathlib.Path(args.output)
    converter.write_atomic(output,payload)
    package=json.loads(payload)
    print(json.dumps({'path':str(output),'packageSha256':converter.digest(payload),'geometrySha256':package['geometry']['sha256'],'surfaceSha256':package['geometry']['surfaceSha256'],'pngSha256':texture['sha256'],'sourceSha256':source['sha256']}))
if __name__=='__main__': main()

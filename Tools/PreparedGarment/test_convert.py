import contextlib, importlib.util, io, json, pathlib, subprocess, sys, tempfile, unittest
from types import SimpleNamespace
HERE=pathlib.Path(__file__).parent
spec=importlib.util.spec_from_file_location('convert',HERE/'convert.py')
c=importlib.util.module_from_spec(spec); spec.loader.exec_module(c)
class ConverterTests(unittest.TestCase):
 def args(self,d,**kw):
  base=dict(obj=str(d/'in.obj'),output=str(d/'out.pkg'),texture=None,units='m',axes='+X,+Y,+Z',origin='0,0,0',package_id='40000000-0000-4000-8000-000000000001',geometry_id='40000000-0000-4000-8000-000000000002',brand_id='40000000-0000-4000-8000-000000000003',brand_name='Fixture',product_id='30000000-0000-4000-8000-000000000001',product_name='Fixture Tee',revision_id='30000000-0000-4000-8000-000000000002',size_id='30000000-0000-4000-8000-000000000003',size_label='Test',specification_id='30000000-0000-4000-8000-000000000004',color='#123456',material_name=None,source_kind='licensed-pattern-fixture',source_label='pattern-derived test fixture',source_sha256='a'*64,tool='test',rights='CC0-1.0 author-owned fixture')
  base.update(kw); return SimpleNamespace(**base)
 def obj(self,d,points=None,uv=False):
  pts=points or [(0,0,0),(1,0,0),(0,1,0)]; content='\n'.join('v %s %s %s'%p for p in pts)+'\n'
  if uv: content+='vt 0 0\nvt 1 0\nvt 0 1\n'
  content+='vn 0 0 1\nf '+('1/1/1 2/2/1 3/3/1' if uv else '1//1 2//1 3//1')+'\n'; (d/'in.obj').write_text(content)
 def test_mm_axes_and_origin(self):
  with tempfile.TemporaryDirectory() as td:
   d=pathlib.Path(td)
   self.obj(d, [(10,20,30), (110,20,30), (10,120,30)])
   args=self.args(d, units='mm', axes='+X,+Z,-Y', origin='10,20,30')
   root=json.loads(c.make_package(args))
   geometry=json.loads(root['geometry']['data'])
   self.assertEqual(geometry['positions'], [0,0,0, .1,0,0, 0,0,-.1])
   self.assertEqual(geometry['normals'], [0,1,0] * 3)
   self.assertEqual(geometry['indices'], [0,1,2])
   self.assertEqual(root['anchors']['highShoulder'], [0,0,0])
 def test_reject_reflection_and_bad_units_and_nonfinite(self):
  with tempfile.TemporaryDirectory() as td:
   d=pathlib.Path(td); self.obj(d)
   for changes in ({'axes':'-X,+Y,+Z'},{'units':'yards'}):
    with self.assertRaises(ValueError): c.make_package(self.args(d,**changes))
   self.obj(d,[(0,0,0),(float('nan'),0,0),(0,1,0)])
   with self.assertRaises(ValueError): c.make_package(self.args(d))
 def test_invalid_degenerate_triangle_and_texture_errors(self):
  with tempfile.TemporaryDirectory() as td:
   d=pathlib.Path(td); self.obj(d,[(0,0,0),(1,0,0),(2,0,0)])
   with self.assertRaises(ValueError): c.make_package(self.args(d))
   self.obj(d,uv=True)
   with self.assertRaises((ValueError,OSError)): c.make_package(self.args(d,texture='missing.png'))
   (d/'bad.png').write_bytes(b'not PNG')
   with self.assertRaises(ValueError): c.make_package(self.args(d,texture=str(d/'bad.png')))
 def test_uv_seam_is_split_without_changing_positions_or_winding(self):
  with tempfile.TemporaryDirectory() as td:
   d=pathlib.Path(td)
   (d/'in.obj').write_text('\n'.join([
    'mtllib nonexistent.mtl', 'v 0 0 0', 'v 1 0 0', 'v 1 1 0', 'v 0 1 0',
    'vt 0 0', 'vt 1 0', 'vt 1 1', 'vt 0 1', 'vt 0.25 0.5',
    'vn 0 0 1', 'f 1/1/1 2/2/1 3/3/1', 'f 1/5/1 3/3/1 4/4/1',
   ]))
   png=HERE/'fixtures/author-owned-test-tee.png'
   root=json.loads(c.make_package(self.args(d, texture=str(png))))
   geometry=json.loads(root['geometry']['data'])
   self.assertEqual(geometry['indices'], [0,1,2,3,2,4])
   self.assertEqual(geometry['positions'][0:3], geometry['positions'][9:12])
   self.assertEqual(geometry['texcoords'][6:8], [.25,.5])
   self.assertEqual(root['visualMaterial']['texture']['sha256'], c.digest(png.read_bytes()))
 def test_hashes_and_failed_output_preserved(self):
  with tempfile.TemporaryDirectory() as td:
   d=pathlib.Path(td)
   self.obj(d)
   args=self.args(d)
   flags=[arg for key,value in vars(args).items() if value is not None for arg in ('--'+key.replace('_','-'), value)]
   with contextlib.redirect_stdout(io.StringIO()):
    self.assertEqual(c.main(flags), 0)
   output=pathlib.Path(args.output)
   admitted=output.read_bytes()
   geometry=json.loads(admitted)['geometry']
   self.assertEqual(geometry['sha256'], c.digest(geometry['data'].encode()))
   self.obj(d, [(0,0,0), (1,0,0), (2,0,0)])
   with contextlib.redirect_stderr(io.StringIO()) as error:
    self.assertEqual(c.main(flags), 2)
   self.assertIn('Triangle collapses', error.getvalue())
   self.assertEqual(output.read_bytes(), admitted)
 def test_fixture_reproduction(self):
  fixture=HERE.parent.parent/'Shared/Contracts/Fixtures/prepared-tee-v2.onyougarment'
  before=fixture.read_bytes()
  with tempfile.TemporaryDirectory() as td:
   reproduced=pathlib.Path(td)/'reproduced.onyougarment'
   subprocess.run([sys.executable,'-B',str(HERE/'build_fixture.py'),'--output',str(reproduced)],check=True,capture_output=True)
   self.assertEqual(before,reproduced.read_bytes())
  package=json.loads(before); golden=json.loads((HERE.parent.parent/'Shared/Contracts/Fixtures/published-garment-v1.onyougarment').read_bytes())
  mesh=json.loads(package['geometry']['data']); original=json.loads(golden['geometry']['data'])
  self.assertEqual((mesh['positions'],mesh['normals'],mesh['indices']),(original['positions'],original['normals'],original['indices']))
  self.assertEqual(package['geometry']['surfaceSha256'],golden['geometry']['surfaceSha256'])
  self.assertEqual(package['source']['kind'],'licensed-pattern-fixture')
if __name__=='__main__': unittest.main()

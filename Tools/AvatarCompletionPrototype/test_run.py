"""Strict deterministic tests for the isolated synthetic fitting boundary."""
import importlib.util
import math
from pathlib import Path
import random
import tempfile
import unittest

MODULE=Path(__file__).with_name("run.py")
spec=importlib.util.spec_from_file_location("avatar_completion_run",MODULE)
prototype=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prototype)

def observation(points, **changes):
    value={"schemaVersion":1,"id":"123e4567-e89b-42d3-a456-426614174000","units":"m","frameId":prototype.FRAME,"source":"synthetic","sourceSha256":"a"*64,"registration":{"status":"registered","method":"synthetic-known-vertex-correspondence","poseValid":True,"calibrationValid":True},"scale":{"status":"known","unit":"m","valueM":1.0},"observations":[{"pointId":str(i),"positionM":list(p),"support":"observed","residualM":None} for i,p in enumerate(points)],"missingRegions":[]}
    value.update(changes)
    return value

class AvatarEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.prior=[(0.01*i+0.1,1.0,0.2+0.001*i) for i in range(120)]
        self.hash="a"*64
        self.obs=observation([tuple(v*1.01 for v in p) for p in self.prior])

    def test_fit_uses_admitted_observations_rejects_contradiction_and_abstains_on_unknown_scale(self):
        fitted,status,_,visible=prototype.fit(self.prior,self.obs,self.hash)
        self.assertEqual(status,"fitted")
        self.assertEqual(len(visible),len(self.prior))
        invalid={**self.obs,"registration":{**self.obs["registration"],"calibrationValid":False}}
        with self.assertRaises(ValueError): prototype.fit(self.prior,invalid,self.hash)
        unknown={**self.obs,"scale":{"status":"unknown","unit":"m","valueM":None}}
        self.assertEqual(prototype.fit(self.prior,unknown,self.hash)[1],"abstained")

    def test_rejects_wrong_frame_hash_scale_registration_and_point_records(self):
        cases=[
            {**self.obs,"frameId":"other-frame"},
            {**self.obs,"sourceSha256":"b"*64},
            {**self.obs,"scale":{"status":"known","unit":"m","valueM":2.0}},
            {**self.obs,"registration":{**self.obs["registration"],"poseValid":False}},
            {**self.obs,"observations":[*self.obs["observations"],self.obs["observations"][0]]},
            {**self.obs,"observations":[{**self.obs["observations"][0],"pointId":"120"}]},
            {**self.obs,"observations":[{**self.obs["observations"][0],"support":"prior"}]},
            {**self.obs,"observations":[{**self.obs["observations"][0],"positionM":[math.nan,0.,0.]}]},
            {**self.obs,"observations":[{**self.obs["observations"][0],"positionM":[1.,2.]}]},
        ]
        for item in cases:
            with self.subTest(item=item):
                with self.assertRaises(ValueError): prototype.fit(self.prior,item,self.hash)

    def test_rejects_observation_and_prior_resource_mismatch(self):
        with self.assertRaises(ValueError):
            prototype.fit(self.prior[:50],self.obs,self.hash)
        malformed=[(math.nan,0.,0.),*self.prior[1:]]
        with self.assertRaises(ValueError):
            prototype.fit(malformed,self.obs,self.hash)

    def test_observation_identity_binds_content_and_metric_error_is_euclidean(self):
        original=prototype.record_identity("observation-set",self.obs)
        edited={**self.obs,"observations":[{**p,"positionM":[v+0.001 for v in p["positionM"]]} for p in self.obs["observations"]]}
        self.assertNotEqual(original,prototype.record_identity("observation-set",edited))
        self.assertNotEqual(prototype.record_hash(self.obs),prototype.record_hash(edited))
        self.assertEqual(prototype.rmse([(0.,0.,0.)],[(3.,4.,0.)],{0}),5.0)
        huge={**self.obs,"observations":[{**self.obs["observations"][0],"positionM":[1e300,0.,0.]}]}
        with self.assertRaises(ValueError): prototype.fit(self.prior,huge,self.hash)

    def test_out_of_family_truth_has_nonidentity_local_deformation(self):
        prior=[(0.1,1.0,0.1),(0.2,1.1,0.1),(0.0,1.0,-0.1)]
        target=prototype.truth_mesh(prior,"heldout_local_shape")
        self.assertNotEqual(target,prior)
        self.assertNotAlmostEqual(target[0][2]/prior[0][2],target[1][2]/prior[1][2])

    def test_capture_scenarios_are_repeatable_and_missing_samples_are_absent(self):
        points=[(0.0001*i,0.2 if i%3==0 else 1.0,-0.1 if i%2==0 else 0.1) for i in range(3400)]
        for scenario in ("missing_rear","missing_lower","sparse","noisy","occlusion","sparse_noisy_occlusion"):
            first=prototype.capture(points,scenario,random.Random(100))
            second=prototype.capture(points,scenario,random.Random(100))
            self.assertEqual(first,second)
            if scenario!="noisy": self.assertLess(len(first),len(points))

    def test_ply_validator_rejects_topology_and_nonfinite_output(self):
        vertices=[(0.,0.,0.),(1.,0.,0.),(0.,1.,0.)]
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/"mesh.ply"
            prototype.write_ply(path,vertices,[0,1,2],{0})
            self.assertEqual(len(prototype.validate_ply(path,vertices,[0,1,2])),64)
            with self.assertRaises(ValueError): prototype.validate_ply(path,vertices,[0,2,1])
            with self.assertRaises(ValueError): prototype.write_ply(path,[(math.inf,0.,0.),*vertices[1:]],[0,1,2],set())

if __name__=="__main__": unittest.main()

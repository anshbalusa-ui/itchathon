# Offline garment mechanics research

Two separate executables share the **Studio simulation-input JSON** and reuse its authored rest meshes, seam graph and exact saved revision/size/material/reference identities. The input contains private design data. Neither runner calls a service or loads a body scan. Do not share these inputs as consumer packages.

| Runner | What it actually solves | Contact and sewing |
| --- | --- | --- |
| `run.py`, IPC Toolkit 1.3.1 | Rigid movement prefix for the actual front panel in a prescribed sweep | Continuous collision detection against Fit Model A/B; no stretch, bending, gravity or sewing |
| `cloth.py`, MuJoCo 3.3.7 | Rectangular coupon with membrane stretch and bending, or actual front/back panels with membrane stretch | Dynamic gravity/plane contact; two-panel case joins the authored right side only; no mutual/self/body contact |

## Run locally

From the repository root, using Python 3.11:

```sh
python3.11 -m venv /tmp/onyou-research
/tmp/onyou-research/bin/python -m pip install -r Tools/GarmentSimulationFeasibility/requirements.txt -r Tools/GarmentSimulationFeasibility/requirements-cloth.txt
```

For a design, size and reference saved in Studio, open **Offline experiments** and **Export simulation input**. Use **60 mm**, the authored default Base size and Fit Model A to reproduce the stitched result. Not every valid Studio pattern or mesh resolution is within the solver bounds. For CLI-created coupon or IPC input, install Studio dependencies and run `(cd Studio && node --import tsx scripts/simulation_input.ts /tmp/onyou-bench)` in a fresh directory path; pass its `simulation-input.json` below. For the stitched receipt use the Studio export with its explicit resolution.

```sh
PY=/tmp/onyou-research/bin/python
DIR=Tools/GarmentSimulationFeasibility
IN=/path/to/exported.simulation-input.json
"$PY" "$DIR/cloth.py" --kind deformable-coupon --input "$IN" --output /tmp/onyou-coupon.json
"$PY" "$DIR/cloth.py" --kind stitched-panels --input "$IN" --output /tmp/onyou-stitched.json
"$PY" "$DIR/cloth.py" --kind shirt-preflight --input "$IN" --output /tmp/onyou-preflight.json
"$PY" "$DIR/run.py" --input "$IN" --output /tmp/onyou-contact.json
```

The preflight intentionally returns 2. Completed cloth runs exit 0 and write one bounded artifact. Unsupported inputs and numerical failures return 2 and contain no viewable geometry. An invalid source document does not overwrite earlier outputs. Choose a separate output path. Import the exact original input and **one** cloth artifact together; for IPC import input, `onyou-contact.run.json` and `onyou-contact.json`. Keep them in private authoring storage. The viewer's experiment choice does not edit or republish the garment.

`--divisions 12` compares coupon spatial resolution against the default 8 subdivisions per axis. `--timestep 0.00005` compares coupon timestep against the default 0.0001 s. The stitched default is 0.00005 s; compare with 0.0001 s only as a bounded experiment, separately from changing the Studio panel resolution. Artifact ID, dates and duration vary per run; compare `geometrySha256` and `diagnostics`, not the outer `recordSha256`.

## Backend selection and rights

- **Selected: [MuJoCo tag 3.3.7](https://github.com/google-deepmind/mujoco/tree/3.3.7), [Apache-2.0](https://github.com/google-deepmind/mujoco/blob/3.3.7/LICENSE).** Commercial local evaluation/use allowed. Source or binary redistribution of the project is allowed under the Apache terms, including required notices and modified-file identification. Preserve exact wheel and dependency notices (including Eigen MPL-2.0, separate NumPy binaries and [the wheel's third-party inventory](https://pypi.org/project/mujoco/3.3.7/#third-party-licenses)) and review the actual redistribution payload first. No binary is bundled. PyPI publishes CPU wheels for macOS, Linux and Windows; this runner and numerical evidence are CPython 3.11 on macOS x86_64 (MuJoCo wheel SHA-256 `d9445023a1f00a960b9fa8a6a7ebd4e050a5d1ec586434df0abc21ab8d9a73a5`). No GPU solver, browser/native deployment or cross-platform repeat was tested. The [native API](https://mujoco.readthedocs.io/en/3.3.7/XMLreference.html) provides 2D triangular flex, elasticity, gravity, flex contact/self-contact and soft point equality. The adapter verifies the compiled topology and constraint count; it does not rely on solver defaults for boundary identities, mass, material or integration.
- **Retained contact baseline: [IPC Toolkit 1.3.1](https://ipctk.xyz/v1.3.1/python-api/ccd.html), MIT core.** Commercial evaluation allowed, redistribution needs the dependency and notice review in [LICENSE_REVIEW.txt](LICENSE_REVIEW.txt). Native CPU wheel already runnable here. Requires a triangle collision mesh; it provides collision primitives and constraints for integration, not a constitutive material, gravity integrator, stitches or drape. It is not the cloth backend.
- **Deferred apparel option: [CLO 2025.1.188 / plug-in SDK 9.0.0](https://support.clo3d.com/hc/en-us/articles/360017616633-CLO-API-SDK-Guide) (named reviewed release, Windows/macOS).** Apparel pattern/sewing, material and collision workflows are relevant, but public API documentation is for an installed licensed application, not a documented standalone/headless binary grant. Exact API support for material mappings, folds, self/body contact export and CPU/GPU requirements, as well as stability on these meshes, is unverified. Obtain written commercial evaluation, automation/deployment, data/output and redistribution terms before installation or integration. Browzwear's server API is another vendor route, not an available licensed runtime. No contacts, agreements or downloads for either.

## Material and numerical model

[Profile v1](../../Shared/Contracts/cloth-fixture-profile-v1.json) is hash-bound to a single accepted synthetic material, not a permissive range of inputs. Values cannot be supplied by an imported study. `MaterialRevision` on the snapshot is retained for lineage only; render roughness and values intended for IPC are not mapped to mechanics.

| Quantity | Mapping and admitted value |
| --- | --- |
| Areal density | 0.18 kg/m². Node mass is the sum of one third of each adjacent rest-triangle area times areal density. |
| Thickness | 1 mm, native `flex/elasticity thickness`; not the collision radius. |
| Tensile and shear | `young=30000` Pa, `poisson=0.3`. MuJoCo derives coupled isotropic constitutive coefficients; identical directions. No independent warp/weft curve, shear control, cutoff or textile ease calibration. |
| Bending | Native shell bending enabled for the rectangular coupon; uses the same E, ν and thickness, not an independent measured flexural modulus. Disabled on the stitched irregular mesh after the unloaded native bending setup failed the rest-force check. |
| Damping | Stiffness-proportional Rayleigh coefficient `0.0005` s, mapped to native `elasticity damping`; not visual roughness, air drag or measured loss factor. |
| Friction/contact | Dimensionless slide coefficient 0.25 with 3D normal/sliding contact; no torsional/rolling friction. 1.5 mm flex radius, no added contact margin. Only a horizontal plane, no self, mutual or body contact. |
| Source | Authored synthetic, uncalibrated. No claim for cotton, jersey, rib or other textile. |

The [textile evidence schema](../../Shared/Contracts/textile-measurements.schema.json) names material revision, lot, specimen, conditioning, directional tensile/shear/bending/areal/thickness/friction measurements, instrument calibration, source SHA-256 and uncertainty. Loading conditions (strain, deflection, rate, pressure, frequency, counterface as relevant) accompany each value. A future adapter requires measured curves and a calibrated fit to the specific backend; this runner does not import or extrapolate from that schema.

The coupon is 320 × 360 mm, initially stress-free at Y=1.16 m with one clamped edge and a plane at Y=0.98 m. The actual front/back panels are embedded isometrically on opposite sides of the right seam so equal-arclength nodes start coincident; the front's other side is clamped. Corresponding nodes remain distinct. Their stretch-only deformation and stitch separation are solved under gravity, not posed into a shirt. Both use Y-up, gravity −9.81 m/s², `implicitfast`, sparse CG, up to 40 constraint iterations and 1e−8 solver tolerance, fixed 0.3 s horizon. Numerical caps are 2,000 nodes/4,000 triangles; only 8/12 coupon divisions and 100/50 µs timesteps are admitted. The configured tolerances verify bounded behavior, not physical accuracy.

Recompute finite deformed coordinates, exact faces, extremal edge/triangle changes, displacement, fixed-edge error, seam gap and plane penetration from the final coordinates. Per-step caps reject warnings, nonfinite state, speed above 10 m/s, penetration beyond the 1.5 mm contact radius and gaps above 1 mm. Report sampled contact steps, peak speed/penetration/seam gap, pose/setup, geometry and artifact digests, and measured duration. Peak diagnostics are runner measurements, not independently re-solved by Studio. The result remains inspection-only. No pressure/comfort/size score.

## Assembly boundary and verification

The 60 mm authored attempt preflights all five pieces, fifteen seams and the maintained reference pose. Four sleeve-cap ease joins (ratio 0.970874) and four neckband stretch joins (ratio 0.9) fail the exact-pair gate, and the backend adapter has no supported fold assembly or garment/body, self or inter-panel collision setup. No complete T-shirt was integrated or emitted. Irregular-mesh bending was rejected at rest (nonzero native elastic force); soft seam and coarse-step exploratory runs that exceeded the unchanged residual/speed/penetration criteria were rejected. The admitted runs do not widen validation. Do not stretch or weld unequal seams at admission just to produce a mesh.

See the [advanced candidate record](../../Docs/ONYOU_ADVANCED_FITTING_AND_MANUFACTURING.md) for actual run and repeat receipts, sensitivity and next physical-validation gates.

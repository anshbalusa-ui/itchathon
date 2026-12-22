import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createProject, currentRevision } from '../src/domain/projects';
import type { ParametricGarmentRevision } from '../src/domain/types';
import { fixtureLibrary } from '../scripts/published_fixture';
import { admitSimulationResult, createSimulationInput, experimentalMaterial, panelObj, validateSimulationInput, validateSimulationRun } from '../src/simulation';
import type { SimulationRun } from '../src/simulation';

const libraryPromise = fixtureLibrary();
async function fixture() {
  const library = await libraryPromise;
  const project = createProject(library, 'Simulation boundary tests', 'Authored simulation tee', 'parametric');
  const revision = currentRevision(project) as ParametricGarmentRevision;
  return { library, revision, sizeId: revision.development.sizeSet.baseSizeId, modelId: project.project.selectedFitModelRevisionId, material: experimentalMaterial() };
}

test('simulation input retains every actual panel, seam, identity and artifact', async () => {
  const { library, revision, sizeId, modelId, material } = await fixture();
  const input = await createSimulationInput(library, revision, sizeId, modelId, material, 0.04);
  assert.equal(input.panels.length, 5);
  assert.equal(input.seams.length, 15);
  assert.ok(input.panels.every(panel => panel.vertices.length >= 3 && panel.triangles.length > 0 && panel.source.patternId === input.source.patternId));
  assert.ok(input.seams.some(seam => seam.relationship === 'sleeve-cap-ease' && seam.lengthA !== seam.lengthB));
  for (const seam of input.seams) {
    const source = input.pattern.seams.find(item => item.id === seam.id)!;
    for (const [side, declaredLength] of [[source.a, seam.lengthA], [source.b, seam.lengthB]] as const) {
      const panel = input.panels.find(item => item.pieceId === side.pieceId)!;
      const actualLength = panel.boundaryEdges.filter(edge => side.edgeIds.includes(edge.edgeId)).reduce((sum, edge) => {
        const a = panel.vertices[edge.from]!, b = panel.vertices[edge.to]!;
        return sum + Math.hypot(a[0] - b[0], a[1] - b[1]);
      }, 0);
      assert.ok(Math.abs(declaredLength - actualLength) < 1e-10);
    }
    assert.ok(Math.abs(seam.lengthB - seam.lengthA * seam.ratio) <= seam.toleranceM + seam.discretizationToleranceM);
  }
  assert.ok(input.seams.some(seam => seam.id === 'neckband-end-join'));
  for (const seam of input.seams) for (const sample of seam.samples) for (const endpoint of [sample.a, sample.b]) {
    const panel = input.panels.find(item => item.pieceId === endpoint.pieceId)!;
    const boundary = endpoint.boundary;
    const edge = panel.boundaryEdges.find(item => panel.vertexIds[item.from] === boundary.fromVertexId && panel.vertexIds[item.to] === boundary.toVertexId && item.edgeId === boundary.edgeId)!;
    const a = panel.vertices[edge.from]!, b = panel.vertices[edge.to]!;
    for (let axis = 0; axis < 3; axis++) assert.ok(Math.abs(endpoint.point[axis]! - (a[axis]! + (b[axis]! - a[axis]!) * boundary.weight)) < 1e-10);
  }
  assert.match(panelObj(input.panels[0]!), /^# On You Studio rest panel/mu);
  assert.equal((await validateSimulationInput(input)).source.hashes.input, input.source.hashes.input);
});

test('simulation admission rejects input mutations', async () => {
  const { library, revision, sizeId, modelId, material } = await fixture();
  const input = await createSimulationInput(library, revision, sizeId, modelId, material);
  const changed = structuredClone(input); changed.panels[0]!.vertices[0]![0] += 0.01;
  await assert.rejects(validateSimulationInput(changed));
  const reversed = structuredClone(input);
  reversed.seams[0]!.orientation = reversed.seams[0]!.orientation === 'opposed' ? 'aligned' : 'opposed';
  await assert.rejects(validateSimulationInput(reversed));
  const unrelated = structuredClone(input);
  unrelated.seams[0]!.samples[0]!.a.boundary.fromVertexId = 'unrelated-boundary-vertex';
  await assert.rejects(validateSimulationInput(unrelated));
  const degenerate = structuredClone(input);
  degenerate.panels[0]!.triangles[0]![1] = degenerate.panels[0]!.triangles[0]![0];
  await assert.rejects(validateSimulationInput(degenerate));
});

test('material admission rejects nonfinite, unknown-but-populated and unsupported mechanical values', async () => {
  const { library, revision, sizeId, modelId, material } = await fixture();
  for (const mechanics of [
    { ...material.mechanics, arealDensityKgM2: Number.NaN },
    { ...material.mechanics, thicknessM: -0.001 },
    { ...material.mechanics, provenance: 'unknown' as const }
  ]) await assert.rejects(createSimulationInput(library, revision, sizeId, modelId, { ...material, mechanics }));
});

test('failed runs retain source identity but cannot be admitted as completed geometry', async () => {
  const { library, revision, sizeId, modelId, material } = await fixture();
  const input = await createSimulationInput(library, revision, sizeId, modelId, material);
  const { hashes, solver, solverCapabilities: _capabilities, ...sourceIdentity } = input.source;
  const failed: SimulationRun = {
    schemaVersion: 1, id: crypto.randomUUID(), inputId: input.id, inputHash: hashes.input,
    sourceIdentity, sourceHashes: hashes, solver, solverVersion: '1.3.1',
    settings: null, status: 'failed', startedAt: '2026-11-28T00:00:00.000Z',
    finishedAt: '2026-11-28T00:00:00.001Z', durationMs: 1, exitCode: 2,
    log: 'Synthetic failure fixture; no simulation claimed.', outputHash: null
  };
  assert.equal((await validateSimulationRun(failed, input)).status, 'failed');
  await assert.rejects(admitSimulationResult({ geometry: null }, input, failed));
  await assert.rejects(validateSimulationRun({ ...failed, status: 'completed', exitCode: 0 }, input));
  await assert.rejects(validateSimulationRun({ ...failed, sourceIdentity: { ...sourceIdentity, revisionId: crypto.randomUUID() } }, input));
  await assert.rejects(validateSimulationRun({ ...failed, sourceHashes: { ...hashes, material: '0'.repeat(64) } }, input));
});

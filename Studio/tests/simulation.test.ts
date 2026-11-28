import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createDevelopment } from '../src/domain/development';
import type { Library, ParametricGarmentRevision } from '../src/domain/types';
import { createSimulationInput, experimentalMaterial, panelObj, validateSimulationInput } from '../src/simulation';

function fixture() {
  const garmentId = globalThis.crypto.randomUUID();
  const development = createDevelopment(garmentId);
  const size = development.sizeSet.sizes[0]!;
  const modelId = globalThis.crypto.randomUUID();
  const revision = { id: garmentId, garmentId, development } as ParametricGarmentRevision;
  const assetId = globalThis.crypto.randomUUID();
  const producer = { name: 'test fixture', version: '1.0.0' };
  const bodyDescriptor = { schemaVersion: 1, id: assetId, createdAt: '2026-01-01T00:00:00.000Z', producer, format: 'onyou-mesh-v1', sha256: 'a'.repeat(64), byteLength: 128, vertexCount: 3, indexCount: 3, topologyVersion: 1, topologySha256: 'b'.repeat(64), units: 'm', coordinates: { handedness: 'right', up: '+Y', front: '+Z', winding: 'counter-clockwise', matrixOrder: 'column-major' }, bounds: { minimum: [-0.3, 0, 0], maximum: [0.3, 1.8, 0] }, source: { label: 'test body asset', uri: 'https://example.test/body', sha256: 'a'.repeat(64), license: 'CC0-1.0', notice: 'test fixture' }, sourceToCanonical: { sourceFrameId: 'fixture', canonicalFrameId: 'onyou-y-up-m', matrix: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1] }, validationStatus: 'illustrative' };
  const model = { schemaVersion: 1, id: modelId, modelId, parentRevisionId: null, name: 'Test standard model', createdAt: '2026-01-01T00:00:00.000Z', producer, geometryKind: 'standardFitModel', bodyMeshAssetId: assetId, baseGarmentMeshAssetId: globalThis.crypto.randomUUID(), poseId: 'authored-standing-v1', heightM: 1.8, measurementBasis: 'authored-mesh-bounds', source: { label: 'test body asset', uri: 'https://example.test/body', sha256: 'a'.repeat(64), license: 'CC0-1.0', notice: 'test fixture' }, validationStatus: 'illustrative' } as const;
  const body = { descriptor: bodyDescriptor, mesh: { format: 'onyou-mesh-v1', positions: [-0.3, 0, 0, 0.3, 0, 0, 0, 1.8, 0], normals: [0, 0, 1, 0, 0, 1, 0, 0, 1], indices: [0, 1, 2] } };
  const library = { catalog: { fitModels: [model] }, assets: [], meshes: new Map([[assetId, body]]) } as unknown as Library;
  return { library, revision, sizeId: size.id, modelId, material: experimentalMaterial() };
}

test('simulation input retains every actual panel, seam, identity and artifact', async () => {
  const { library, revision, sizeId, modelId, material } = fixture();
  const input = await createSimulationInput(library, revision, sizeId, modelId, material, 0.04);
  assert.equal(input.panels.length, 5);
  assert.equal(input.seams.length, 15);
  assert.ok(input.panels.every(panel => panel.vertices.length >= 3 && panel.triangles.length > 0 && panel.source.patternId === input.source.patternId));
  assert.ok(input.seams.some(seam => seam.relationship === 'sleeve-cap-ease' && seam.lengthA !== seam.lengthB));
  assert.ok(input.seams.some(seam => seam.id === 'neckband-end-join'));
  assert.match(panelObj(input.panels[0]!), /^# On You Studio rest panel/mu);
  assert.equal((await validateSimulationInput(input)).source.hashes.input, input.source.hashes.input);
});

test('simulation admission rejects input mutations', async () => {
  const { library, revision, sizeId, modelId, material } = fixture();
  const input = await createSimulationInput(library, revision, sizeId, modelId, material);
  const changed = structuredClone(input); changed.panels[0]!.vertices[0]![0] += 0.01;
  await assert.rejects(validateSimulationInput(changed), /hash mismatch/u);
});

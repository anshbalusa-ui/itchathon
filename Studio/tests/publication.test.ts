import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { authoredPublication, authoredTransferProject, fixtureLibrary } from '../scripts/published_fixture';
import { currentRevision } from '../src/domain/projects';
import type { MeshData, ParametricGarmentRevision } from '../src/domain/types';
import { admitExchangeMesh, sha256Text, surfaceBytes, surfaceSha256, utf8Length } from '../src/domain/exchange-mesh';
import { createPublishedGarment, readPublishedGarment, validatePublishedGarment } from '../src/publication/packages';

const libraryPromise = fixtureLibrary();
const fixtureRoot = new URL('../../Shared/Contracts/Fixtures/', import.meta.url);

test('the real authored publication fixture round-trips without private authoring records', async () => {
  const library = await libraryPromise;
  const expected = await authoredPublication(library);
  const actual = await readPublishedGarment(new Blob([await readFile(new URL('published-garment-v1.onyougarment', fixtureRoot))]), library);
  assert.deepEqual(actual, expected);
  assert.equal(actual.size.label, 'Roomy');
  const mesh = JSON.parse(actual.geometry.data) as MeshData;
  const ys = mesh.positions.filter((_, index) => index % 3 === 1);
  assert.ok(Math.abs(Math.min(...ys) + 0.74) < 1e-6, 'the actual edited body length reaches the garment hem');
  assert.equal(actual.geometry.vertexCount, mesh.positions.length / 3);
  for (const forbidden of ['development', 'patterns', 'gradeRules', 'tolerancesM', 'revisions', 'project', 'measurements']) assert.equal(JSON.stringify(actual).includes(`\"${forbidden}\":`), false);
  assert.equal(actual.approval.rights, 'publisher-declared-local-preview');
  assert.match(actual.templateSource.notice, /not.*publisher/);
});

test('publication requires approval and never scales the selected garment for another reference', async () => {
  const library = await libraryPromise;
  const document = authoredTransferProject(library);
  const revision = currentRevision(document) as ParametricGarmentRevision;
  const a = await authoredPublication(library);
  const approval = { publicationId: a.id, assetId: a.geometry.id, approvedAt: a.createdAt, approved: true, brandId: a.brand.id, brandName: a.brand.name, productName: a.product.name, rightsNotice: a.approval.notice };
  await assert.rejects(createPublishedGarment(library, revision, a.size.id, library.catalog.fitModels[0].id, { ...approval, approved: false }), /approval/);
  const b = await createPublishedGarment(library, revision, a.size.id, library.catalog.fitModels[1].id, approval);
  assert.equal(a.geometry.data, b.geometry.data);
  assert.equal(a.geometry.surfaceSha256, b.geometry.surfaceSha256);
  assert.notEqual(a.reference.bodySurfaceSha256, b.reference.bodySurfaceSha256);
  assert.deepEqual(a.garmentToReference.slice(0, 12), b.garmentToReference.slice(0, 12));
  assert.notEqual(a.garmentToReference[13], b.garmentToReference[13]);
});

test('tampering, unsafe fields, unbounded data, incompatible poses and reference substitution reject', async () => {
  const library = await libraryPromise;
  const valid = await authoredPublication(library);
  const cases: unknown[] = [
    { ...valid, schemaVersion: 99 }, { ...valid, externalUrl: 'https://invalid.example/mesh' },
    { ...valid, coordinates: { ...valid.coordinates, units: 'cm' } },
    { ...valid, approval: { ...valid.approval, approved: false } },
    { ...valid, reference: { ...valid.reference, poseId: 'personal-scan' } },
    { ...valid, reference: { ...valid.reference, bodySurfaceSha256: '0'.repeat(64) } },
    { ...valid, geometry: { ...valid.geometry, data: valid.geometry.data + ' ' } },
    { ...valid, garmentToReference: valid.garmentToReference.map((value, index) => index === 0 ? 1.1 : value) },
    { ...valid, preview: { ...valid.preview, limitations: [] } },
  ];
  for (const candidate of cases) await assert.rejects(validatePublishedGarment(candidate, library));
  await assert.rejects(readPublishedGarment(new Blob(['{malformed']), library), /not a supported JSON/);
  await assert.rejects(readPublishedGarment(new Blob([' '.repeat(8 * 1024 * 1024 + 1)]), library), /8 MiB/);
  const mesh = JSON.parse(valid.geometry.data) as MeshData;
  mesh.indices[0] = mesh.positions.length;
  const data = JSON.stringify(mesh);
  await assert.rejects(validatePublishedGarment({ ...valid, geometry: { ...valid.geometry, data, byteLength: utf8Length(data), sha256: await sha256Text(data) } }, library), /geometry is invalid/);
});

test('canonical cross-language surface hashing fixes byte order, indices, float rounding and signed zero', async () => {
  const fixture = JSON.parse(await readFile(new URL('surface-hash-v1.json', fixtureRoot), 'utf8'));
  const mesh = fixture.mesh as MeshData;
  assert.equal(Buffer.from(surfaceBytes(mesh)).toString('hex'), fixture.bytesHex);
  assert.equal(await surfaceSha256(mesh), fixture.surfaceSha256);
  const zero = structuredClone(mesh); zero.positions[0] = -0; zero.positions[1] = -1e-50;
  assert.equal(await surfaceSha256(zero), fixture.surfaceSha256);
  const changed = structuredClone(mesh); changed.indices.reverse();
  assert.notEqual(await surfaceSha256(changed), fixture.surfaceSha256);
  const unused = structuredClone(mesh); unused.positions.push(0, 0, 1); unused.normals.push(0, 0, 1);
  assert.throws(() => admitExchangeMesh(unused), /unreferenced/);
  const badNormal = structuredClone(mesh); badNormal.normals[0] = 3;
  assert.throws(() => admitExchangeMesh(badNormal), /normal/);
  const roundedCollapse: MeshData = { format: 'onyou-mesh-v1', positions: [1,0,0, 1 + 1e-8,0,0, 1,1,0], normals: [0,0,1, 0,0,1, 0,0,1], indices: [0,1,2] };
  assert.throws(() => admitExchangeMesh(roundedCollapse), /degenerate/);
});

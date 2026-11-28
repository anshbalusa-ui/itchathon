import type { Library, MeshData, ParametricGarmentRevision } from './types';
import { admitExchangeMesh } from './exchange-mesh';
import { validateParametricRevision } from './validation';
import { admitSimulationResult, createSimulationInput, experimentalMaterial, validateSimulationInput, validateSimulationRun } from '../simulation';
import type { SimulationInput, SimulationResult, SimulationRun } from '../simulation';

export interface ExperimentalInspection {
  sourceKey: string;
  input: SimulationInput;
  run: SimulationRun;
  result: SimulationResult;
  mesh: MeshData;
  pieceId: string;
}
export function experimentSourceKey(revision: ParametricGarmentRevision, sizeId: string, modelId: string): string {
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  const pattern = revision.development.patterns.find(item => item.sizeId === sizeId);
  return JSON.stringify([revision.garmentId, revision.id, revision.name, revision.visualMaterial.color, revision.development.sizeSet.revisionId, sizeId, size?.label, size?.specification.revisionId, pattern?.revisionId, modelId]);
}
function object(value: unknown): value is Record<string, unknown> { return !!value && typeof value === 'object' && !Array.isArray(value); }
function resultMesh(result: SimulationResult): { mesh: MeshData; pieceId: string } {
  if (!result.geometry || result.geometry.length !== 1) throw new TypeError('This inspector supports one experimental contact panel, not a complete sewn garment.');
  const panel = result.geometry[0];
  const positions = panel.vertices.flat();
  const normals = new Array<number>(positions.length).fill(0);
  const indices = panel.triangles.flat();
  for (let offset = 0; offset < indices.length; offset += 3) {
    const a = indices[offset] * 3, b = indices[offset + 1] * 3, c = indices[offset + 2] * 3;
    const ux = positions[b] - positions[a], uy = positions[b + 1] - positions[a + 1], uz = positions[b + 2] - positions[a + 2];
    const vx = positions[c] - positions[a], vy = positions[c + 1] - positions[a + 1], vz = positions[c + 2] - positions[a + 2];
    const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    for (let vertex = 0; vertex < 3; vertex++) { const index = indices[offset + vertex] * 3; normals[index] += nx; normals[index + 1] += ny; normals[index + 2] += nz; }
  }
  for (let offset = 0; offset < normals.length; offset += 3) {
    const length = Math.hypot(normals[offset], normals[offset + 1], normals[offset + 2]);
    if (!Number.isFinite(length) || length <= 1e-15) throw new TypeError('Experimental geometry has an invalid surface normal.');
    normals[offset] /= length; normals[offset + 1] /= length; normals[offset + 2] /= length;
  }
  return { mesh: admitExchangeMesh({ format: 'onyou-mesh-v1', positions, normals, indices }), pieceId: panel.pieceId };
}

/** Current saved authoring source, not imported hashes alone, authorizes inspection. */
export async function admitExperimentFiles(records: unknown[], library: Library, revision: ParametricGarmentRevision, sizeId: string, modelId: string): Promise<ExperimentalInspection> {
  validateParametricRevision(revision);
  if (records.length !== 3 || !records.every(object)) throw new TypeError('Select exactly the simulation input, run and result JSON files.');
  const inputs = records.filter(value => value.status === 'ready' && Array.isArray(value.panels));
  const runs = records.filter(value => typeof value.solverVersion === 'string' && 'outputHash' in value);
  const results = records.filter(value => value.scope === 'panel-contact-experiment' && 'geometry' in value);
  if (inputs.length !== 1 || runs.length !== 1 || results.length !== 1) throw new TypeError('The selection must contain one input, one run and one result record.');
  const input = await validateSimulationInput(inputs[0]);
  const expected = await createSimulationInput(library, revision, sizeId, modelId, experimentalMaterial(), input.resolutionM);
  for (const [key, value] of Object.entries(expected.source)) {
    if (key === 'hashes') continue;
    if (JSON.stringify((input.source as unknown as Record<string, unknown>)[key]) !== JSON.stringify(value)) throw new TypeError('This experiment is stale or belongs to another saved garment, size, material or reference.');
  }
  for (const [key, hash] of Object.entries(expected.source.hashes)) {
    if (key !== 'input' && input.source.hashes[key as keyof typeof input.source.hashes] !== hash) throw new TypeError(`Experiment ${key} source does not match the current saved design.`);
  }
  const run = await validateSimulationRun(runs[0], input);
  const result = await admitSimulationResult(results[0], input, run);
  return { sourceKey: experimentSourceKey(revision, sizeId, modelId), input, run, result, ...resultMesh(result) };
}

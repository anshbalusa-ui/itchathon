import type { Library, MeshData, ParametricGarmentRevision } from './types';
import { admitExchangeMesh } from './exchange-mesh';
import { validateParametricRevision } from './validation';
import { admitSimulationResult, createSimulationInput, experimentalMaterial, validateSimulationInput, validateSimulationRun } from '../simulation';
import type { SimulationInput } from '../simulation';
import { admitClothResult, type ExperimentSurface } from '../simulation/cloth';
import { experimentSourceKey, type ExperimentalInspection } from './experiment-inspection';
function object(value: unknown): value is Record<string, unknown> { return !!value && typeof value === 'object' && !Array.isArray(value); }
function resultMesh(panels: ExperimentSurface[]): MeshData {
  const positions: number[] = [], indices: number[] = [];
  for (const panel of panels) {
    const offset = positions.length / 3;
    for (const vertex of panel.vertices) positions.push(...vertex);
    for (const [a, b, c] of panel.triangles) indices.push(a + offset, b + offset, c + offset);
  }
  const normals = new Array<number>(positions.length).fill(0);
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
  return admitExchangeMesh({ format: 'onyou-mesh-v1', positions, normals, indices });
}

/** Current saved authoring source, not imported hashes alone, authorizes inspection. */
export async function admitExperimentFiles(records: unknown[], library: Library, revision: ParametricGarmentRevision, sizeId: string, modelId: string): Promise<ExperimentalInspection> {
  validateParametricRevision(revision);
  if ((records.length !== 2 && records.length !== 3) || !records.every(object)) {
    throw new TypeError('Choose the authoring input and a cloth artifact, or the input, IPC run and IPC result.');
  }
  const inputs = records.filter(value => value.status === 'ready' && Array.isArray(value.panels));
  if (inputs.length !== 1) throw new TypeError('Choose one exact Studio simulation input.');
  const input = await validateSimulationInput(inputs[0]);
  const expected = await createSimulationInput(library, revision, sizeId, modelId, experimentalMaterial(), input.resolutionM);
  for (const [key, value] of Object.entries(expected.source)) {
    if (key === 'hashes') continue;
    if (JSON.stringify((input.source as unknown as Record<string, unknown>)[key]) !== JSON.stringify(value)) throw new TypeError('This experiment is stale or belongs to another saved garment, size, material or reference.');
  }
  for (const [key, hash] of Object.entries(expected.source.hashes)) {
    if (key !== 'input' && input.source.hashes[key as keyof typeof input.source.hashes] !== hash) throw new TypeError(`Experiment ${key} source does not match the current saved design.`);
  }
  const sourceKey = experimentSourceKey(revision, sizeId, modelId);
  if (records.length === 2) {
    const run = await admitClothResult(records.find(value => value.format === 'onyou-cloth-experiment'), input);
    return { kind: run.kind, sourceKey, input, run, mesh: resultMesh(run.geometry) };
  }
  const runs = records.filter(value => typeof value.solverVersion === 'string' && 'outputHash' in value);
  const results = records.filter(value => value.scope === 'panel-contact-experiment' && 'geometry' in value);
  if (runs.length !== 1 || results.length !== 1) throw new TypeError('The selection must contain one IPC run and one IPC result.');
  const run = await validateSimulationRun(runs[0], input);
  const result = await admitSimulationResult(results[0], input, run);
  if (!result.geometry || result.geometry.length !== 1) throw new TypeError('Contact inspection requires one experimental panel.');
  return { kind: 'contact-component', sourceKey, input, run, result, mesh: resultMesh(result.geometry), pieceId: result.geometry[0].pieceId };
}

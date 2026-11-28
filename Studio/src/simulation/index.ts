import Ajv from 'ajv';
import addFormats from 'ajv-formats';
import materialRevisionSchema from '../../../Shared/Contracts/material-revision.schema.json';
import simulationInputSchema from '../../../Shared/Contracts/simulation-input.schema.json';
import simulationResultSchema from '../../../Shared/Contracts/simulation-result.schema.json';
import garmentSpecificationSchema from '../../../Shared/Contracts/garment-specification.schema.json';
import simulationRunSchema from '../../../Shared/Contracts/simulation-run.schema.json';
import patternDefinitionSchema from '../../../Shared/Contracts/pattern-definition.schema.json';
import fitModelRevisionSchema from '../../../Shared/Contracts/fit-model-revision.schema.json';
import meshAssetDescriptorSchema from '../../../Shared/Contracts/mesh-asset-descriptor.schema.json';
import garmentRevisionSchema from '../../../Shared/Contracts/garment-revision.schema.json';
import { meshPanel as meshPiece } from './mesh-panels';
import type { GarmentSpecification, PatternDefinition, PatternPiece, SeamCorrespondence, SizeSet, Vec2 } from '../domain/development-types';
import type { FitModelRevision, Library, MeshAssetDescriptor, ParametricGarmentRevision, UUID } from '../domain/types';
import { validateDevelopment } from '../domain/development';
import { validateModelInput, validateParametricRevision } from '../domain/validation';
import { pointOnEdge, validatePattern } from '../patterns/generator';

export type MaterialRevision = {
  schemaVersion: 1; id: UUID; revision: number; name: string; visual: { color: `#${string}` };
  mechanics: { arealDensityKgM2: number | null; thicknessM: number | null; tensileWarpNM: number | null; tensileWeftNM: number | null; shearNM: number | null; bendingRigidityNm: number | null; dampingPerS: number | null; frictionCoefficient: number | null; provenance: 'authored-experimental' | 'unknown'; calibration: string | null; solverMapping: 'ipc-contact-only' | 'unsupported' };
  units: 'SI'; source: { kind: 'authored-synthetic-placeholder'; note: string };
};
export type PanelMesh = { pieceId: string; vertices: [number, number, number][]; triangles: [number, number, number][]; vertexIds: string[]; boundaryEdges: { id: string; edgeId: string; from: number; to: number; role: string }[]; grainline: { from: Vec2; to: Vec2 }; cutQuantity: number; materialGroup: string; notches: PatternPiece['notches']; fold: PatternPiece['fold']; source: { patternId: UUID; pieceId: string; topologyVersion: string }; units: 'm' };
export type BoundaryLocation = { edgeId: string; fromVertexId: string; toVertexId: string; weight: number };
export type SeamConstraint = { id: string; relationship: SeamCorrespondence['relationship']; orientation: SeamCorrespondence['orientation']; ratio: number; lengthA: number; lengthB: number; restLengthA: number; restLengthB: number; toleranceM: number; discretizationToleranceM: number; samples: { a: { pieceId: string; point: [number, number, number]; boundary: BoundaryLocation }; b: { pieceId: string; point: [number, number, number]; boundary: BoundaryLocation }; normalizedArclength: number }[] };
export type SimulationInput = {
  schemaVersion: 1; id: UUID; status: 'ready'; scope: 'panel-contact-experiment';
  source: { garmentId: UUID; revisionId: UUID; specificationId: UUID; specificationRevisionId: UUID; patternId: UUID; patternRevisionId: UUID; meshGeneratorVersion: 'studio-panel-mesh-v1'; sizeId: UUID; modelId: UUID; modelRevisionId: UUID; materialId: UUID; materialRevision: number; solver: 'ipc-toolkit-1.3.1'; solverCapabilities: ['triangle-mesh-contact']; hashes: { specification: string; pattern: string; size: string; material: string; model: string; mesh: string; input: string } };
  units: 'm'; resolutionM: number; specification: GarmentSpecification; size: SizeSet['sizes'][number]; pattern: PatternDefinition; material: MaterialRevision; panels: PanelMesh[]; seams: SeamConstraint[];
  reference: { modelId: UUID; modelRevision: FitModelRevision; bodyAssetDescriptor: MeshAssetDescriptor; body: { vertices: [number, number, number][]; triangles: number[] }; sourceSha256: string; poseId: string };
  limitations: string[];
};
export type SimulationSettings = {
  experiment: 'single-panel-linear-sweep-ccd-v1'; panelPieceId: 'front';
  initialClearanceM: number; targetClearanceM: number; minimumSeparationM: number;
  initialTranslation: [number, number, number]; targetTranslation: [number, number, number];
  dynamicVertexCount: number; referenceVertexCount: number;
  collisionFilter: 'panel-reference-only-native-candidates'; broadPhase: 'HASH_GRID'; narrowPhase: 'TIGHT_INCLUSION';
  tolerance: number; maxIterations: number; threadCount: number; conservativeRescaling: number; collisionFreeStep: number;
  resultConfiguration: 'conservative-collision-free-prefix';
};
export type SimulationRun = {
  schemaVersion: 1; id: UUID; inputId: UUID; inputHash: string;
  sourceIdentity: Omit<SimulationInput['source'], 'solver' | 'solverCapabilities' | 'hashes'>;
  sourceHashes: SimulationInput['source']['hashes'];
  solver: 'ipc-toolkit-1.3.1'; solverVersion: string; settings: SimulationSettings | null;
  status: 'completed' | 'failed' | 'unsupported' | 'canceled';
  startedAt: string; finishedAt: string; durationMs: number; exitCode: number | null; log: string; outputHash: string | null;
};
export type SimulationResult = { schemaVersion: 1; id: UUID; runId: UUID; inputId: UUID; inputHash: string; scope: 'panel-contact-experiment'; status: 'completed' | 'failed' | 'unsupported' | 'canceled'; validation: 'experimental-only' | 'not-validated'; geometry: { pieceId: string; vertices: [number, number, number][]; triangles: [number, number, number][] }[] | null; diagnostics: { message: string; evidence: string[] }; hashes: SimulationInput['source']['hashes'] };

const encoder = new TextEncoder();
async function sha(data: string): Promise<string> { const digest = await crypto.subtle.digest('SHA-256', encoder.encode(data)); return [...new Uint8Array(digest)].map(x => x.toString(16).padStart(2, '0')).join(''); }
function canonical(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(item => canonical(item)).join(',')}]`;
  if (value !== null && typeof value === 'object') {
    return `{${Object.keys(value).sort().map(key => `${JSON.stringify(key)}:${canonical((value as Record<string, unknown>)[key])}`).join(',')}}`;
  }
  const encoded = JSON.stringify(value);
  if (encoded === undefined) throw new TypeError('Simulation canonical data contains a non-JSON value.');
  return encoded;
}

const ajv = new Ajv({ allErrors: true, strict: true });
addFormats(ajv);
ajv.addSchema(garmentRevisionSchema);
ajv.addSchema(materialRevisionSchema);
ajv.addSchema(garmentSpecificationSchema);
ajv.addSchema(patternDefinitionSchema);
ajv.addSchema(fitModelRevisionSchema);
ajv.addSchema(meshAssetDescriptorSchema);
const validateInputContract = ajv.compile(simulationInputSchema);
const validateResultContract = ajv.compile(simulationResultSchema);
const validateRunContract = ajv.compile(simulationRunSchema);
const validateMaterialContract = ajv.compile(materialRevisionSchema);
function distance(a: Vec2, b: Vec2): number { return Math.hypot(a[0] - b[0], a[1] - b[1]); }
function edgePolyline(piece: PatternPiece, edgeIds: string[]): Vec2[] {
  const points: Vec2[] = [];
  let previousEnd: Vec2 | undefined;
  for (let index = 0; index < edgeIds.length; index++) {
    const id = edgeIds[index]!;
    const edge = piece.edges.find(item => item.id === id);
    if (!edge) throw new Error(`Unknown seam edge ${id}.`);
    const start = piece.points.find(point => point.id === edge.from);
    const end = piece.points.find(point => point.id === edge.to);
    if (!start || !end) throw new Error(`Unresolved seam endpoints ${id}.`);
    const first: Vec2 = [start.x, start.y], last: Vec2 = [end.x, end.y];
    if (previousEnd && distance(previousEnd, first) > 1e-9) throw new Error(`Disconnected directed seam boundary at ${id}.`);
    const steps = Math.max(1, Math.ceil(distance(first, last) / 0.001), edge.kind === 'cubic' ? 64 : 1);
    for (let step = 0; step < steps; step++) points.push(pointOnEdge(piece, id, step / steps));
    previousEnd = last;
    if (index === edgeIds.length - 1) points.push(last);
  }
  if (points.length < 2) throw new Error('Seam correspondence has fewer than two boundary points.');
  return points;
}
function length(path:Vec2[]):number {let sum=0;for(let i=1;i<path.length;i++)sum+=distance(path[i-1],path[i]);return sum;}
type BoundaryPath = { segments: { edgeId: string; from: number; to: number; length: number }[]; length: number };
function boundaryPath(panel: PanelMesh, edgeIds: string[]): BoundaryPath {
  const segments: BoundaryPath['segments'] = [];
  for (const edgeId of edgeIds) {
    const edgeSegments = panel.boundaryEdges.filter(edge => edge.edgeId === edgeId);
    if (edgeSegments.length === 0) throw new Error(`Panel ${panel.pieceId} does not retain seam edge ${edgeId}.`);
    for (let index = 0; index < edgeSegments.length; index++) {
      const segment = edgeSegments[index]!;
      if (index > 0 && edgeSegments[index - 1]!.to !== segment.from) throw new Error(`Boundary chain is disconnected on ${edgeId}.`);
      const from = panel.vertices[segment.from]!, to = panel.vertices[segment.to]!;
      segments.push({ edgeId, from: segment.from, to: segment.to, length: Math.hypot(to[0] - from[0], to[1] - from[1]) });
    }
  }
  for (let index = 1; index < segments.length; index++) if (segments[index - 1]!.to !== segments[index]!.from) throw new Error(`Directed seam boundary is disconnected on ${panel.pieceId}.`);
  const totalLength = segments.reduce((sum, segment) => sum + segment.length, 0);
  if (!Number.isFinite(totalLength) || totalLength <= 0) throw new Error(`Invalid discrete seam path on ${panel.pieceId}.`);
  return { segments, length: totalLength };
}
function boundaryLocationAt(panel: PanelMesh, path: BoundaryPath, normalizedArclength: number): { point: [number, number, number]; boundary: BoundaryLocation } {
  let target = path.length * normalizedArclength;
  for (const segment of path.segments) {
    if (target <= segment.length || segment === path.segments[path.segments.length - 1]) {
      const weight = segment.length === 0 ? 0 : Math.max(0, Math.min(1, target / segment.length));
      const start = panel.vertices[segment.from]!, end = panel.vertices[segment.to]!;
      return { point: [start[0] + (end[0] - start[0]) * weight, start[1] + (end[1] - start[1]) * weight, 0],
        boundary: { edgeId: segment.edgeId, fromVertexId: panel.vertexIds[segment.from]!, toVertexId: panel.vertexIds[segment.to]!, weight } };
    }
    target -= segment.length;
  }
  throw new Error('Boundary arclength sampling fell outside its path.');
}
function seamConstraints(pattern: PatternDefinition, panels: PanelMesh[]): SeamConstraint[] {
  return pattern.seams.map(seam => {
    const pieceA = pattern.pieces.find(piece => piece.id === seam.a.pieceId), pieceB = pattern.pieces.find(piece => piece.id === seam.b.pieceId);
    const panelA = panels.find(panel => panel.pieceId === seam.a.pieceId), panelB = panels.find(panel => panel.pieceId === seam.b.pieceId);
    if (!pieceA || !pieceB || !panelA || !panelB) throw new Error(`Missing seam panel or pattern piece ${seam.id}.`);
    const pathA = boundaryPath(panelA, seam.a.edgeIds), pathB = boundaryPath(panelB, seam.b.edgeIds);
    const restLengthA = length(edgePolyline(pieceA, seam.a.edgeIds)), restLengthB = length(edgePolyline(pieceB, seam.b.edgeIds));
    if (!Number.isFinite(restLengthA + restLengthB + seam.ratio + seam.toleranceM) || restLengthA <= 0 || restLengthB <= 0 || seam.ratio <= 0 || seam.toleranceM < 0) throw new Error(`Invalid seam rest length ${seam.id}.`);
    const ratioErrorM = Math.abs(restLengthB - restLengthA * seam.ratio);
    if (ratioErrorM > seam.toleranceM + 1e-6) throw new Error(`Seam ${seam.id} violates its authored rest-length ratio by ${ratioErrorM.toFixed(6)} m.`);
    const discretizationToleranceM = 0.0005;
    if (Math.abs(pathB.length - pathA.length * seam.ratio) > seam.toleranceM + discretizationToleranceM) throw new Error(`Seam ${seam.id} exceeds its discrete boundary-length tolerance.`);
    const count = Math.max(2, Math.ceil(Math.max(restLengthA, restLengthB) / 0.005) + 1);
    if (count > 12000) throw new Error(`Seam correspondence ${seam.id} exceeds safe sampling bounds.`);
    const samples: SeamConstraint['samples'] = [];
    for (let index = 0; index < count; index++) {
      const normalizedArclength = index / (count - 1);
      const parameterB = seam.orientation === 'opposed' ? 1 - normalizedArclength : normalizedArclength;
      samples.push({ a: { pieceId: pieceA.id, ...boundaryLocationAt(panelA, pathA, normalizedArclength) },
        b: { pieceId: pieceB.id, ...boundaryLocationAt(panelB, pathB, parameterB) }, normalizedArclength });
    }
    return { id: seam.id, relationship: seam.relationship, orientation: seam.orientation, ratio: seam.ratio, lengthA: pathA.length, lengthB: pathB.length, restLengthA, restLengthB, toleranceM: seam.toleranceM, discretizationToleranceM, samples };
  });
}
export function experimentalMaterial(): MaterialRevision {
  return { schemaVersion: 1, id: '8ea14eae-d2da-48ae-9ea9-414e8babba22', revision: 1, name: 'Synthetic uncalibrated test fabric', visual: { color: '#6f8796' }, mechanics: {
    arealDensityKgM2: 0.18, thicknessM: 0.0008, tensileWarpNM: 1200, tensileWeftNM: 1200, shearNM: 200, bendingRigidityNm: 0.0001,
    dampingPerS: 0.05, frictionCoefficient: 0.3, provenance: 'authored-experimental',
    calibration: 'Synthetic placeholder values for pipeline wiring only; not measured or fitted to any real fabric.',
    solverMapping: 'unsupported'
  }, units: 'SI', source: { kind: 'authored-synthetic-placeholder', note: 'Authored deterministic material test record; no fabric measurement, calibration, or material suitability is claimed.' } };
}
export async function createSimulationInput(library: Library, revision: ParametricGarmentRevision, sizeId: string, modelId: string, material: MaterialRevision, resolutionM = 0.025): Promise<SimulationInput> {
  validateParametricRevision(revision);
  if (!Number.isFinite(resolutionM) || resolutionM < 0.005 || resolutionM > 0.1) throw new RangeError('Panel resolution must be between 5 and 100 mm.');
  if (!validateMaterialContract(material)) throw new TypeError(`Invalid material revision: ${ajv.errorsText(validateMaterialContract.errors, { separator: '; ' })}`);
  if (Object.values(material.mechanics).some(value => typeof value === 'number' && !Number.isFinite(value))) throw new Error('Material values must be finite.');
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  const pattern = revision.development.patterns.find(item => item.sizeId === sizeId);
  if (!size || !pattern) throw new Error('Selected immutable size has no generated pattern.');
  const model = library.catalog.fitModels.find(item => item.modelId === modelId || item.id === modelId);
  if (!model) throw new Error('Selected standard model is not in the admitted library.');
  const { body: admittedBody } = validateModelInput(model, library.meshes);
  const body = {
    vertices: Array.from({ length: admittedBody.mesh.positions.length / 3 }, (_, index) =>
      [admittedBody.mesh.positions[index * 3]!, admittedBody.mesh.positions[index * 3 + 1]!, admittedBody.mesh.positions[index * 3 + 2]!] as [number, number, number]),
    triangles: [...admittedBody.mesh.indices]
  };
  const panels = pattern.pieces.map(piece => meshPiece(pattern, piece, resolutionM));
  const seams = seamConstraints(pattern, panels);
  const specHash = await sha(canonical(size.specification)), patternHash = await sha(canonical(pattern));
  const sizeHash = await sha(canonical(size)), materialHash = await sha(canonical(material));
  const modelHash = await sha(canonical({ modelRevision: model, bodyAssetDescriptor: admittedBody.descriptor, body }));
  const meshHash = await sha(canonical({ panels, seams }));
  const id = crypto.randomUUID();
  const source = {
    garmentId: revision.garmentId, revisionId: revision.id, specificationId: size.specification.id,
    specificationRevisionId: size.specification.revisionId, patternId: pattern.id, patternRevisionId: pattern.revisionId,
    meshGeneratorVersion: 'studio-panel-mesh-v1' as const, sizeId, modelId: model.modelId, modelRevisionId: model.id,
    materialId: material.id, materialRevision: material.revision, solver: 'ipc-toolkit-1.3.1' as const,
    solverCapabilities: ['triangle-mesh-contact'] as ['triangle-mesh-contact'],
    hashes: { specification: specHash, pattern: patternHash, size: sizeHash, material: materialHash, model: modelHash, mesh: meshHash, input: '' }
  };
  const input: SimulationInput = {
    schemaVersion: 1, id, status: 'ready', scope: 'panel-contact-experiment', source, units: 'm', resolutionM,
    specification: size.specification, size, pattern, material, panels, seams,
    reference: { modelId: model.modelId, modelRevision: model, bodyAssetDescriptor: admittedBody.descriptor, body,
      sourceSha256: model.source.sha256, poseId: model.poseId },
    limitations: ['Single front panel only, swept rigidly through an authored standard reference using IPC continuous collision detection; no cloth dynamics or drape.',
      'No sewing/assembly solve: full garment simulation is unsupported.',
      'Synthetic placeholder material values are not measured fabric and are not consumed by IPC contact CCD.',
      'The authored standard body is a nonpersonal reference; result is experimental contact evidence, not fit, comfort, or physical validation.']
  };
  source.hashes.input = await sha(canonical({ ...input, source: { ...source, hashes: { ...source.hashes, input: '' } } }));
  return input;
}
export async function validateSimulationInput(value: unknown): Promise<SimulationInput> {
  if (!validateInputContract(value)) throw new TypeError(`Invalid simulation input: ${ajv.errorsText(validateInputContract.errors, { separator: '; ' })}`);
  const candidate = value as SimulationInput, { source, pattern, size, specification, material, reference, panels, seams } = candidate;
  validatePattern(pattern, specification);
  for (const [name, hash] of Object.entries(source.hashes)) if (!/^[0-9a-f]{64}$/.test(hash)) throw new Error(`Invalid ${name} source hash.`);
  if (source.specificationId !== specification.id || source.specificationRevisionId !== specification.revisionId
    || source.revisionId !== specification.garmentRevisionId || source.patternId !== pattern.id || source.patternRevisionId !== pattern.revisionId
    || source.sizeId !== size.id || size.specification.id !== specification.id || canonical(size.specification) !== canonical(specification)
    || pattern.sizeId !== size.id || pattern.specificationRevisionId !== specification.revisionId
    || source.materialId !== material.id || source.materialRevision !== material.revision
    || reference.modelId !== source.modelId || reference.modelRevision.id !== source.modelRevisionId
    || reference.modelRevision.modelId !== source.modelId || reference.modelRevision.bodyMeshAssetId !== reference.bodyAssetDescriptor.id
    || reference.sourceSha256 !== reference.modelRevision.source.sha256 || source.meshGeneratorVersion !== 'studio-panel-mesh-v1'
    || panels.length !== pattern.pieces.length || panels.some(panel => panel.source.patternId !== pattern.id
      || panel.source.pieceId !== panel.pieceId || !pattern.pieces.some(piece => piece.id === panel.pieceId))
    || seams.length !== pattern.seams.length || seams.some(seam => !pattern.seams.some(original => original.id === seam.id))) {
    throw new Error('Simulation source lineage is internally inconsistent.');
  }
  const boundarySegments = new Map(panels.map(panel => [panel.pieceId, new Map(panel.boundaryEdges.map(edge => [`${panel.vertexIds[edge.from]}|${panel.vertexIds[edge.to]}`, edge]))]));
  if (new Set(seams.map(seam => seam.id)).size !== seams.length) throw new Error('Duplicate seam constraints.');
  for (const seam of seams) {
    const original = pattern.seams.find(item => item.id === seam.id)!;
    const panelA = panels.find(panel => panel.pieceId === original.a.pieceId), panelB = panels.find(panel => panel.pieceId === original.b.pieceId);
    if (seam.samples.length < 2 || seam.relationship !== original.relationship || seam.orientation !== original.orientation
      || seam.ratio !== original.ratio || seam.toleranceM !== original.toleranceM || !panelA || !panelB) throw new Error(`Seam ${seam.id} does not preserve its authored relationship.`);
    for (const [side, panel, edgeIds] of [['a', panelA, original.a.edgeIds], ['b', panelB, original.b.edgeIds]] as const) {
      for (const sample of seam.samples) {
        const endpoint = sample[side], link = endpoint.boundary;
        if (endpoint.pieceId !== panel.pieceId || !edgeIds.includes(link.edgeId) || !Number.isFinite(link.weight) || link.weight < 0 || link.weight > 1) throw new Error(`Seam ${seam.id} has an unsupported boundary association.`);
        const segment = boundarySegments.get(panel.pieceId)?.get(`${link.fromVertexId}|${link.toVertexId}`);
        if (!segment || segment.edgeId !== link.edgeId) throw new Error(`Seam ${seam.id} references a missing discrete boundary segment.`);
        const from = panel.vertices[segment.from]!, to = panel.vertices[segment.to]!;
        const reconstructed = [from[0] + (to[0] - from[0]) * link.weight, from[1] + (to[1] - from[1]) * link.weight, from[2] + (to[2] - from[2]) * link.weight];
        if (reconstructed.some((coordinate, axis) => Math.abs(coordinate - endpoint.point[axis]!) > 1e-10)) throw new Error(`Seam ${seam.id} point disagrees with its boundary correspondence.`);
      }
    }
  }
  const validateMesh = (vertices: number[][], triangles: number[][], name: string, panel = false): void => {
    if (vertices.some(vertex => vertex.some(coordinate => !Number.isFinite(coordinate)))) throw new Error(`${name} has non-finite vertices.`);
    const uses = new Map<string, { count: number; direction: number }>();
    for (const triangle of triangles) {
      if (triangle.some(index => !Number.isInteger(index) || index < 0 || index >= vertices.length) || new Set(triangle).size !== 3) throw new Error(`${name} has invalid triangle indices.`);
      const [a, b, c] = triangle.map(index => vertices[index]!) as [number[], number[], number[]];
      const cross = [(b[1]!-a[1]!)*(c[2]!-a[2]!)-(b[2]!-a[2]!)*(c[1]!-a[1]!), (b[2]!-a[2]!)*(c[0]!-a[0]!)-(b[0]!-a[0]!)*(c[2]!-a[2]!), (b[0]!-a[0]!)*(c[1]!-a[1]!)-(b[1]!-a[1]!)*(c[0]!-a[0]!)];
      if (panel ? cross[2]! <= 1e-12 : Math.hypot(...cross) <= 1e-12) throw new Error(`${name} has degenerate or incorrectly wound triangles.`);
      for (const [from, to] of [[triangle[0]!, triangle[1]!], [triangle[1]!, triangle[2]!], [triangle[2]!, triangle[0]!]]) {
        const key = from < to ? `${from}:${to}` : `${to}:${from}`, prior = uses.get(key) ?? { count: 0, direction: 0 };
        prior.count++; prior.direction += from < to ? 1 : -1; uses.set(key, prior);
      }
    }
    if (!triangles.length || [...uses.values()].some(edge => edge.count > 2 || (edge.count === 2 && edge.direction !== 0))) throw new Error(`${name} is non-manifold or inconsistently wound.`);
  };
  validateMesh(reference.body.vertices, Array.from({ length: reference.body.triangles.length / 3 }, (_, index) => reference.body.triangles.slice(index * 3, index * 3 + 3)), 'Reference body');
  for (const panel of panels) {
    validateMesh(panel.vertices, panel.triangles, `Panel ${panel.pieceId}`, true);
    if (panel.boundaryEdges.some(edge => edge.from < 0 || edge.to < 0 || edge.from >= panel.vertices.length || edge.to >= panel.vertices.length)
      || new Set(panel.boundaryEdges.map(edge => `${Math.min(edge.from, edge.to)}:${Math.max(edge.from, edge.to)}`)).size !== panel.boundaryEdges.length) throw new Error(`Panel ${panel.pieceId} boundary links are invalid.`);
  }
  const regeneratedPanels = pattern.pieces.map(piece => meshPiece(pattern, piece, candidate.resolutionM));
  if (canonical(regeneratedPanels) !== canonical(panels)) throw new Error('Panel mesh does not match its versioned pattern/resolution generator.');
  const regeneratedSeams = seamConstraints(pattern, regeneratedPanels);
  if (canonical(regeneratedSeams) !== canonical(seams)) throw new Error('Seam rest constraints do not match their directed pattern correspondences.');
  const expectedHashes = {
    specification: await sha(canonical(specification)), pattern: await sha(canonical(pattern)), size: await sha(canonical(size)),
    material: await sha(canonical(material)), model: await sha(canonical({ modelRevision: reference.modelRevision, bodyAssetDescriptor: reference.bodyAssetDescriptor, body: reference.body })),
    mesh: await sha(canonical({ panels, seams }))
  };
  if (Object.entries(expectedHashes).some(([name, hash]) => source.hashes[name as keyof typeof expectedHashes] !== hash)) throw new Error('A simulation source or mesh hash is stale.');
  if (await sha(canonical({ ...candidate, source: { ...source, hashes: { ...source.hashes, input: '' } } })) !== source.hashes.input) throw new Error('Simulation input hash mismatch.');
  return candidate;
}
export async function validateSimulationRun(value: unknown, expectedInput: SimulationInput): Promise<SimulationRun> {
  const input = await validateSimulationInput(expectedInput);
  if (!validateRunContract(value)) throw new TypeError(`Invalid simulation run: ${ajv.errorsText(validateRunContract.errors, { separator: '; ' })}`);
  const run = value as SimulationRun;
  const { hashes, solver, solverCapabilities: _capabilities, ...identity } = input.source;
  if (run.inputId !== input.id || run.inputHash !== hashes.input || run.solver !== solver || run.solverVersion !== '1.3.1'
    || canonical(run.sourceIdentity) !== canonical(identity) || canonical(run.sourceHashes) !== canonical(hashes)) throw new Error('Simulation run is stale or belongs to another solver/input geometry.');
  if (run.settings) {
    const panel = input.panels.find(item => item.pieceId === run.settings!.panelPieceId);
    if (!panel || run.settings.dynamicVertexCount !== panel.vertices.length || run.settings.referenceVertexCount !== input.reference.body.vertices.length) throw new Error('Run settings do not identify the admitted component geometry.');
  }
  if (run.status === 'completed' && (run.exitCode !== 0 || !run.outputHash || !run.settings)) throw new Error('Completed run is missing successful exit, settings or output hash evidence.');
  if (run.status !== 'completed' && run.outputHash !== null) throw new Error('Non-completed run cannot claim output geometry.');
  return run;
}
export async function admitSimulationResult(value: unknown, expectedInput: SimulationInput, expectedRun: SimulationRun): Promise<SimulationResult> {
  const input = await validateSimulationInput(expectedInput);
  const run = await validateSimulationRun(expectedRun, input);
  if (run.status !== 'completed' || run.exitCode !== 0 || !run.settings) throw new Error(`Cannot admit a ${run.status} solver run.`);
  if (!validateResultContract(value)) throw new TypeError(`Invalid simulation result: ${ajv.errorsText(validateResultContract.errors, { separator: '; ' })}`);
  const result = value as SimulationResult;
  if (result.runId !== run.id || result.inputId !== input.id || result.inputHash !== input.source.hashes.input || result.scope !== 'panel-contact-experiment') throw new Error('Result is stale or has an unsupported simulation identity.');
  if (result.status !== 'completed' || result.geometry === null) throw new Error('Failed, unsupported, canceled, or geometry-free results cannot be admitted.');
  if (result.validation !== 'experimental-only') throw new Error('Result validation state is unsupported.');
  const settings = run.settings;
  const panel = input.panels.find(item => item.pieceId === settings.panelPieceId)!;
  const translation = settings.initialTranslation.map((coordinate, axis) => coordinate + (settings.targetTranslation[axis]! - coordinate) * settings.collisionFreeStep);
  if (result.geometry.length !== 1 || result.geometry[0]!.pieceId !== settings.panelPieceId
    || canonical(result.geometry[0]!.triangles) !== canonical(panel.triangles)
    || result.geometry[0]!.vertices.length !== panel.vertices.length
    || result.geometry[0]!.vertices.some((vertex, index) => vertex.some((coordinate, axis) => !Number.isFinite(coordinate)
      || Math.abs(coordinate - (panel.vertices[index]![axis]! + translation[axis]!)) > 1e-10))) throw new Error('Result geometry does not preserve the declared rigid component configuration and topology.');
  if (canonical(result.hashes) !== canonical(input.source.hashes)) throw new Error('Result source hashes are stale.');
  if (await sha(canonical(result)) !== run.outputHash) throw new Error('Simulation output hash does not match its admitted run.');
  return result;
}
export function simulationInputJson(input: SimulationInput): string { return `${JSON.stringify(input, null, 2)}\n`; }
export function panelObj(panel: PanelMesh): string {
  const lines = [`# On You Studio rest panel ${panel.pieceId}`, '# Units: meters; flat simulation rest surface'];
  for (const vertex of panel.vertices) lines.push(`v ${vertex[0]} ${vertex[1]} ${vertex[2]}`);
  for (const triangle of panel.triangles) lines.push(`f ${triangle[0] + 1} ${triangle[1] + 1} ${triangle[2] + 1}`);
  return `${lines.join('\n')}\n`;
}
export function restPanelArtifacts(input: SimulationInput): { json: string; obj: Record<string, string> } {
  return { json: simulationInputJson(input), obj: Object.fromEntries(input.panels.map(panel => [`${panel.pieceId}.obj`, panelObj(panel)])) };
}

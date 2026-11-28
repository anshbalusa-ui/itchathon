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
import { ShapeUtils, Vector2 } from 'three';
import type { GarmentSpecification, PatternDefinition, PatternPiece, SeamCorrespondence, SizeSet, Vec2 } from '../domain/development-types';
import type { FitModelRevision, Library, MeshAssetDescriptor, ParametricGarmentRevision, UUID } from '../domain/types';
import { validateDevelopment } from '../domain/development';
import { pointOnEdge } from '../patterns/generator';

export type MaterialRevision = {
  schemaVersion: 1; id: UUID; revision: number; name: string; visual: { color: `#${string}` };
  mechanics: { arealDensityKgM2: number | null; thicknessM: number | null; tensileWarpNM: number | null; tensileWeftNM: number | null; shearNM: number | null; bendingRigidityNm: number | null; dampingPerS: number | null; frictionCoefficient: number | null; provenance: 'authored-experimental' | 'unknown'; calibration: string | null; solverMapping: 'ipc-contact-only' | 'unsupported' };
  units: 'SI'; source: { kind: 'authored-synthetic-placeholder'; note: string };
};
export type PanelMesh = { pieceId: string; vertices: [number, number, number][]; triangles: [number, number, number][]; vertexIds: string[]; boundaryEdges: { id: string; edgeId: string; from: number; to: number; role: string }[]; grainline: { from: Vec2; to: Vec2 }; cutQuantity: number; materialGroup: string; notches: PatternPiece['notches']; fold: PatternPiece['fold']; source: { patternId: UUID; pieceId: string; topologyVersion: string }; units: 'm' };
export type BoundaryLocation = { edgeId: string; fromVertexId: string; toVertexId: string; weight: number };
export type SeamConstraint = { id: string; relationship: SeamCorrespondence['relationship']; orientation: SeamCorrespondence['orientation']; ratio: number; lengthA: number; lengthB: number; restLengthA: number; restLengthB: number; toleranceM: number; samples: { a: { pieceId: string; point: [number, number, number]; boundary: BoundaryLocation }; b: { pieceId: string; point: [number, number, number]; boundary: BoundaryLocation }; normalizedArclength: number }[] };
export type SimulationInput = {
  schemaVersion: 1; id: UUID; status: 'ready'; scope: 'panel-contact-experiment';
  source: { garmentId: UUID; revisionId: UUID; specificationId: UUID; specificationRevisionId: UUID; patternId: UUID; patternRevisionId: UUID; meshGeneratorVersion: 'studio-panel-mesh-v1'; sizeId: UUID; modelId: UUID; modelRevisionId: UUID; materialId: UUID; materialRevision: number; solver: 'ipc-toolkit-1.3.1'; solverCapabilities: ['triangle-mesh-contact']; hashes: { specification: string; pattern: string; size: string; material: string; model: string; mesh: string; input: string } };
  units: 'm'; resolutionM: number; specification: GarmentSpecification; size: SizeSet['sizes'][number]; pattern: PatternDefinition; material: MaterialRevision; panels: PanelMesh[]; seams: SeamConstraint[];
  reference: { modelId: UUID; modelRevision: FitModelRevision; bodyAssetDescriptor: MeshAssetDescriptor; body: { vertices: [number, number, number][]; triangles: number[] }; sourceSha256: string; poseId: string };
  limitations: string[];
};
export type SimulationSettings = { experiment: 'single-panel-linear-sweep-ccd-v1'; panelPieceId: string; initialClearanceM: number; penetrationTargetM: number; minimumSeparationM: number; initialTranslation: [number, number, number]; targetTranslation: [number, number, number]; dynamicVertexCount: number; referenceVertexCount: number; collisionFilter: 'panel-reference-only'; broadPhase: 'HASH_GRID'; narrowPhase: 'TIGHT_INCLUSION'; resultConfiguration: 'maximal-collision-free-prefix' };
export type SimulationRun = { schemaVersion: 1; id: UUID; inputId: UUID; inputHash: string; solver: 'ipc-toolkit-1.3.1'; solverVersion: string; settings: SimulationSettings; status: 'completed' | 'failed' | 'unsupported' | 'canceled'; startedAt: string; finishedAt: string; exitCode: number | null; log: string; outputHash: string | null };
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
ajv.addSchema(materialRevisionSchema);
ajv.addSchema(garmentSpecificationSchema);
ajv.addSchema(patternDefinitionSchema);
ajv.addSchema(fitModelRevisionSchema);
ajv.addSchema(meshAssetDescriptorSchema);
const validateInputContract = ajv.compile(simulationInputSchema);
const validateResultContract = ajv.compile(simulationResultSchema);
const validateRunContract = ajv.compile(simulationRunSchema);
const validateMaterialContract = ajv.compile(materialRevisionSchema);
function polygonArea(points: Vec2[]): number { return points.reduce((a, p, i) => a + p[0] * points[(i + 1) % points.length][1] - points[(i + 1) % points.length][0] * p[1], 0) / 2; }
function distance(a: Vec2, b: Vec2): number { return Math.hypot(a[0] - b[0], a[1] - b[1]); }
function triangulate(points: Vec2[]): [number, number, number][] {
  const triangles = ShapeUtils.triangulateShape(points.map(([x, y]) => new Vector2(x, y)), []) as [number, number, number][];
  if (triangles.length === 0) throw new Error('Maintained triangulation rejected the panel boundary.');
  return triangles.map(([a, b, c]) => polygonArea([points[a], points[b], points[c]]) < 0 ? [a, c, b] : [a, b, c]);
}
function sampleBoundary(piece: PatternPiece, resolution: number): { points: Vec2[]; boundaryEdges: PanelMesh['boundaryEdges']; ids: string[] } {
  const points: Vec2[] = [], boundaryEdges: PanelMesh['boundaryEdges'] = [], ids: string[] = [];
  const parts: { edge: PatternPiece['edges'][number]; start: number; steps: number }[] = [];
  for (const edge of piece.edges) {
    const a = piece.points.find(point => point.id === edge.from), b = piece.points.find(point => point.id === edge.to);
    if (!a || !b) throw new Error(`Unresolved edge ${edge.id}.`);
    const start: Vec2 = [a.x, a.y], end: Vec2 = [b.x, b.y];
    let edgeLength = distance(start, end), previous = start;
    if (edge.kind === 'cubic') for (let index = 1; index <= 32; index++) {
      const next = pointOnEdge(piece, edge.id, index / 32);
      edgeLength += index === 1 ? distance(start, next) - distance(start, end) : distance(previous, next);
      previous = next;
    }
    const steps = Math.max(1, Math.ceil(edgeLength / resolution));
    if (edge.kind === 'cubic' && steps < 2) throw new Error(`Curved edge ${edge.id} is undersampled.`);
    const edgeStart = points.length;
    for (let index = 0; index < steps; index++) {
      const point = pointOnEdge(piece, edge.id, index / steps);
      if (!Number.isFinite(point[0]) || !Number.isFinite(point[1])) throw new Error(`Non-finite panel boundary at ${edge.id}.`);
      points.push(point); ids.push(`${piece.id}:${edge.id}:${index}/${steps}`);
    }
    parts.push({ edge, start: edgeStart, steps });
  }
  for (let partIndex = 0; partIndex < parts.length; partIndex++) {
    const part = parts[partIndex]!, nextStart = parts[partIndex + 1]?.start ?? 0;
    for (let index = 0; index < part.steps; index++) boundaryEdges.push({
      id: `${piece.id}:${part.edge.id}:${index}/${part.steps}`, edgeId: part.edge.id,
      from: part.start + index, to: index + 1 < part.steps ? part.start + index + 1 : nextStart, role: part.edge.role
    });
  }
  if (points.length < 3 || points.length > 12000) throw new Error(`Panel boundary resolution is unsupported (${points.length} points).`);
  for (let index = 0; index < points.length; index++) if (distance(points[index]!, points[(index + 1) % points.length]!) < 1e-9) throw new Error('Panel contains a degenerate boundary segment.');
  if (Math.abs(polygonArea(points)) < 1e-8) throw new Error('Panel has degenerate area.');
  return { points, boundaryEdges, ids };
}
function meshPiece(pattern: PatternDefinition,piece: PatternPiece,resolution:number):PanelMesh {
  const boundary=sampleBoundary(piece,resolution), points=boundary.points, tris=triangulate(points); let rounds=0;
  while(true) {
    const edgeMid = new Map<string,number>(), marked = new Set<string>(), refined: [number,number,number][] = [];
    const edgeKey = (a:number,b:number) => a < b ? `${a}:${b}` : `${b}:${a}`;
    const mid = (a:number,b:number) => {
      const key=edgeKey(a,b); let index=edgeMid.get(key);
      if(index===undefined){index=points.length;points.push([(points[a][0]+points[b][0])/2,(points[a][1]+points[b][1])/2]);boundary.ids.push(`${piece.id}:refine:${rounds}:${key}`);edgeMid.set(key,index);}
      return index;
    };
    for(const [a,b,c] of tris) {
      const ab=distance(points[a]!,points[b]!),bc=distance(points[b]!,points[c]!),ca=distance(points[c]!,points[a]!);
      const area=Math.abs((points[b]![0]-points[a]![0])*(points[c]![1]-points[a]![1])-(points[b]![1]-points[a]![1])*(points[c]![0]-points[a]![0]))/2;
      const longest=Math.max(ab,bc,ca), quality=area>0?longest*longest/(4*Math.sqrt(3)*area):Infinity;
      if(longest>resolution*1.5||quality>8) marked.add(edgeKey(...ab>=bc&&ab>=ca?[a,b]:bc>=ca?[b,c]:[c,a]));
    }
    if(marked.size===0)break;
    const has=(a:number,b:number)=>marked.has(edgeKey(a,b));
    for(const [a,b,c] of tris) {
      const splitAB=has(a,b),splitBC=has(b,c),splitCA=has(c,a),count=Number(splitAB)+Number(splitBC)+Number(splitCA);
      if(count===0){refined.push([a,b,c]);continue;}
      const ab=splitAB?mid(a,b):-1,bc=splitBC?mid(b,c):-1,ca=splitCA?mid(c,a):-1;
      if(count===1) {
        if(splitAB)refined.push([a,ab,c],[ab,b,c]);
        else if(splitBC)refined.push([b,bc,a],[bc,c,a]);
        else refined.push([c,ca,b],[ca,a,b]);
      } else if(count===2) {
        if(splitAB&&splitBC)refined.push([b,bc,ab],[a,ab,c],[ab,bc,c]);
        else if(splitBC&&splitCA)refined.push([c,ca,bc],[b,bc,a],[bc,ca,a]);
        else refined.push([a,ab,ca],[c,ca,b],[ca,ab,b]);
      } else refined.push([a,ab,ca],[ab,b,bc],[ca,bc,c],[ab,bc,ca]);
    }
    const refinedBoundary: PanelMesh['boundaryEdges'] = [];
    for(const edge of boundary.boundaryEdges) {
      const middle=edgeMid.get(edgeKey(edge.from,edge.to));
      if(middle===undefined)refinedBoundary.push(edge);
      else refinedBoundary.push({...edge,id:`${edge.id}:0`,to:middle},{...edge,id:`${edge.id}:1`,from:middle});
    }
    boundary.boundaryEdges.splice(0,boundary.boundaryEdges.length,...refinedBoundary);
    tris.splice(0,tris.length,...refined);
    if(++rounds>10||points.length>50000)throw new Error('Requested panel resolution or triangle quality exceeds safe mesh limits.');
  }
  const vertices=points.map(([x,y])=>[x,y,0] as [number,number,number]);
  if(tris.some(([a,b,c])=>!Number.isFinite(distance(points[a],points[b]))||(points[b][0]-points[a][0])*(points[c][1]-points[a][1])-(points[b][1]-points[a][1])*(points[c][0]-points[a][0])<=1e-12))throw new Error('Panel mesh contains degenerate or incorrectly wound triangles.');
  const edgeUse = new Map<string, number>();
  for (const [a, b, c] of tris) for (const [from, to] of [[a, b], [b, c], [c, a]]) {
    const key = from < to ? `${from}:${to}` : `${to}:${from}`;
    edgeUse.set(key, (edgeUse.get(key) ?? 0) + 1);
  }
  const boundaryKeys = new Set(boundary.boundaryEdges.map(edge => edge.from < edge.to ? `${edge.from}:${edge.to}` : `${edge.to}:${edge.from}`));
  if (edgeUse.size === 0 || [...edgeUse].some(([key, count]) => count > 2 || count !== (boundaryKeys.has(key) ? 1 : 2))
    || boundaryKeys.size !== boundary.boundaryEdges.length) throw new Error('Panel triangulation is non-manifold or does not preserve its complete boundary.');
  return {pieceId:piece.id,vertices,triangles:tris,vertexIds:boundary.ids,boundaryEdges:boundary.boundaryEdges,grainline:piece.grainline,cutQuantity:piece.cutQuantity,materialGroup:piece.materialGroup,notches:piece.notches,fold:piece.fold,source:{patternId:pattern.id,pieceId:piece.id,topologyVersion:pattern.topologyVersion},units:'m'};
}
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
    if (ratioErrorM > Math.max(seam.toleranceM * 2, 0.001)) throw new Error(`Seam ${seam.id} violates its authored rest-length ratio by ${ratioErrorM.toFixed(6)} m.`);
    const count = Math.max(2, Math.ceil(Math.max(restLengthA, restLengthB) / 0.005) + 1);
    if (count > 12000) throw new Error(`Seam correspondence ${seam.id} exceeds safe sampling bounds.`);
    const samples: SeamConstraint['samples'] = [];
    for (let index = 0; index < count; index++) {
      const normalizedArclength = index / (count - 1);
      const parameterB = seam.orientation === 'opposed' ? 1 - normalizedArclength : normalizedArclength;
      samples.push({ a: { pieceId: pieceA.id, ...boundaryLocationAt(panelA, pathA, normalizedArclength) },
        b: { pieceId: pieceB.id, ...boundaryLocationAt(panelB, pathB, parameterB) }, normalizedArclength });
    }
    return { id: seam.id, relationship: seam.relationship, orientation: seam.orientation, ratio: seam.ratio, lengthA: restLengthA, lengthB: restLengthB, restLengthA, restLengthB, toleranceM: seam.toleranceM, samples };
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
  validateDevelopment(revision.development, revision.id);
  if (!Number.isFinite(resolutionM) || resolutionM < 0.005 || resolutionM > 0.1) throw new RangeError('Panel resolution must be between 5 and 100 mm.');
  if (!validateMaterialContract(material)) throw new TypeError(`Invalid material revision: ${ajv.errorsText(validateMaterialContract.errors, { separator: '; ' })}`);
  if (Object.values(material.mechanics).some(value => typeof value === 'number' && !Number.isFinite(value))
    || (material.mechanics.provenance === 'unknown' && material.mechanics.solverMapping !== 'unsupported')) throw new Error('Material values, provenance, or solver mapping are inconsistent.');
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  const pattern = revision.development.patterns.find(item => item.sizeId === sizeId);
  if (!size || !pattern) throw new Error('Selected immutable size has no generated pattern.');
  const model = library.catalog.fitModels.find(item => item.modelId === modelId || item.id === modelId);
  if (!model) throw new Error('Selected standard model is not in the admitted library.');
  const admittedBody = library.meshes.get(model.bodyMeshAssetId);
  if (!admittedBody) throw new Error('Selected model body mesh is unavailable.');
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
  for (const [name, hash] of Object.entries(source.hashes)) if (!/^[0-9a-f]{64}$/.test(hash)) throw new Error(`Invalid ${name} source hash.`);
  if (source.specificationId !== specification.id || source.specificationRevisionId !== specification.revisionId
    || source.revisionId !== specification.garmentRevisionId || source.patternId !== pattern.id || source.patternRevisionId !== pattern.revisionId
    || source.sizeId !== size.id || size.specification.id !== specification.id || canonical(size.specification) !== canonical(specification)
    || pattern.sizeId !== size.id || pattern.specificationId !== specification.id || pattern.specificationRevisionId !== specification.revisionId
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
  if (run.inputId !== input.id || run.inputHash !== input.source.hashes.input || run.solver !== input.source.solver) throw new Error('Simulation run is stale or belongs to another solver.');
  if (run.status === 'completed' && (run.exitCode !== 0 || !run.outputHash)) throw new Error('Completed run is missing successful exit or output hash evidence.');
  if (run.status !== 'completed' && run.outputHash !== null) throw new Error('Non-completed run cannot claim output geometry.');
  return run;
}
export async function admitSimulationResult(value: unknown, expectedInput: SimulationInput, expectedRun: SimulationRun): Promise<SimulationResult> {
  const input = await validateSimulationInput(expectedInput);
  const run = await validateSimulationRun(expectedRun, input);
  if (run.status !== 'completed' || run.exitCode !== 0) throw new Error(`Cannot admit a ${run.status} solver run.`);
  if (!validateResultContract(value)) throw new TypeError(`Invalid simulation result: ${ajv.errorsText(validateResultContract.errors, { separator: '; ' })}`);
  const result = value as SimulationResult;
  if (result.runId !== run.id || result.inputId !== input.id || result.inputHash !== input.source.hashes.input || result.scope !== 'panel-contact-experiment') throw new Error('Result is stale or has an unsupported simulation identity.');
  if (result.status !== 'completed' || result.geometry === null) throw new Error('Failed, unsupported, canceled, or geometry-free results cannot be admitted.');
  if (result.validation !== 'experimental-only') throw new Error('Result validation state is unsupported.');
  if (result.geometry.some(mesh => !input.panels.some(panel => panel.pieceId === mesh.pieceId)
    || mesh.vertices.some(vertex => vertex.some(coordinate => !Number.isFinite(coordinate)))
    || mesh.triangles.some(triangle => triangle.some(index => index >= mesh.vertices.length)))) throw new Error('Result geometry is invalid.');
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

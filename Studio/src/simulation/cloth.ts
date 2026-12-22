import profile from '../../../Shared/Contracts/cloth-fixture-profile-v1.json';
import { hashSimulationRecord, validateClothArtifactShape } from './index';
import type { PanelMesh, SimulationInput } from './index';

export const clothProfile = profile;
export type ClothKind = 'deformable-coupon' | 'stitched-panels';
type XYZ = [number, number, number];
export type ExperimentSurface = { pieceId: string; vertices: XYZ[]; triangles: XYZ[] };

type FinalMetrics = {
  maxDisplacementM: number; minEdgeRatio: number; maxEdgeRatio: number; minTriangleAreaRatio: number;
  maxPinErrorM: number; finalPlanePenetrationM: number; maxSeamGapM: number | null;
};

type ClothRecord = {
  format: 'onyou-cloth-experiment'; schemaVersion: 1; id: string; kind: ClothKind | 'shirt-preflight';
  status: 'completed' | 'failed' | 'unsupported'; termination: string; snapshotId: string;
  snapshotSource: SimulationInput['source']; solver: { name: 'mujoco'; version: '3.3.7' }; profileSha256: string;
  settings: { timeStepS: number; steps: number; couponDivisions: number | null; seamId: string | null };
  startedAt: string; finishedAt: string; durationMs: number;
  diagnostics: (FinalMetrics & { peakPlanePenetrationM: number; peakSeamGapM: number | null; contactSteps: number; peakSpeedMPerS: number }) | null;
  geometry: ExperimentSurface[] | null; geometrySha256: string | null; recordSha256: string;
};
export type ClothResult = ClothRecord & {
  kind: ClothKind; status: 'completed'; geometry: ExperimentSurface[];
  diagnostics: NonNullable<ClothRecord['diagnostics']>; geometrySha256: string;
};

type FixturePanel = ExperimentSurface & { pins: number[] };
const E = 1e-8;
const f = profile.fixture;
const distance = (a: XYZ, b: XYZ) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
function area2(a: XYZ, b: XYZ, c: XYZ): number {
  const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
  const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
  return Math.hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx);
}

function coupon(n: number): FixturePanel {
  const vertices: XYZ[] = [], triangles: XYZ[] = [];
  const stride = n + 1;
  for (let j = 0; j < stride; j++) for (let i = 0; i < stride; i++) {
    vertices.push([(i / n - 0.5) * f.couponWidthM, f.initialYM, (j / n - 0.5) * f.couponLengthM]);
    if (i === n || j === n) continue;
    const a = j * stride + i, c = a + stride;
    triangles.push([a, c, c + 1], [a, c + 1, a + 1]);
  }
  return { pieceId: 'coupon', vertices, triangles, pins: Array.from({ length: stride }, (_, i) => i) };
}

function edgeChain(panel: PanelMesh, edgeId: string): number[] {
  const chain: number[] = [];
  for (const segment of panel.boundaryEdges) {
    if (segment.edgeId !== edgeId) continue;
    if (chain.length === 0) chain.push(segment.from);
    if (chain.at(-1) !== segment.from) throw new Error('Discontinuous cloth fixture boundary.');
    chain.push(segment.to);
  }
  if (chain.length < 2 || new Set(chain).size !== chain.length) throw new Error('Missing or invalid cloth fixture boundary.');
  return chain;
}

function flatSide(panel: PanelMesh, chain: number[], direction: -1 | 1, pins: number[]): FixturePanel {
  const a = panel.vertices[chain[0]], b = panel.vertices[chain.at(-1)!];
  const length = distance(a, b);
  if (length <= E) throw new Error('Invalid straight seam length.');
  const dx = (b[0] - a[0]) / length, dy = (b[1] - a[1]) / length;
  let neg = false, pos = false;
  const vertices = panel.vertices.map(([x, y]): XYZ => {
    const u = x - a[0], v = y - a[1], across = -u * dy + v * dx;
    neg ||= across < -E; pos ||= across > E;
    return [across, f.initialYM, u * dx + v * dy - length / 2];
  });
  if (neg === pos || chain.some((index, i) => Math.abs(vertices[index][0]) > E || (i > 0 && vertices[index][2] <= vertices[chain[i - 1]][2] + E))) {
    throw new Error('The panel must be on one side of a straight ordered seam.');
  }
  if (direction !== (neg ? -1 : 1)) for (const point of vertices) point[0] = -point[0];
  return { ...panel, vertices, pins };
}

function stitched(input: SimulationInput): { panels: FixturePanel[]; pairs: [number, number][] } {
  const seam = input.seams.find(item => item.id === f.seamId);
  const original = input.pattern.seams.find(item => item.id === f.seamId);
  const front = input.panels.find(item => item.pieceId === 'front'), back = input.panels.find(item => item.pieceId === 'back');
  if (!seam || !original || !front || !back || seam.relationship !== 'equal-length' || seam.ratio !== 1
    || Math.abs(seam.lengthA - seam.lengthB) > E || original.a.pieceId !== 'front' || original.b.pieceId !== 'back'
    || original.a.edgeIds.length !== 1 || original.b.edgeIds.length !== 1 || front.materialGroup !== 'main' || back.materialGroup !== 'main') {
    throw new Error('Only the supported one-to-one front/back side seam can be inspected.');
  }
  const a = edgeChain(front, original.a.edgeIds[0]), b = edgeChain(back, original.b.edgeIds[0]);
  if (seam.orientation === 'opposed') b.reverse();
  const pins = edgeChain(front, f.clampEdgeId);
  if (a.length !== b.length || pins.some(index => a.includes(index))) throw new Error('Incompatible seam nodes or fixture clamp.');
  const first = flatSide(front, a, -1, pins), second = flatSide(back, b, 1, []);
  if (a.some((index, i) => distance(first.vertices[index], second.vertices[b[i]]) > E)) throw new Error('Seam nodes cannot coincide at unchanged dimensions.');
  return { panels: [first, second], pairs: a.map((index, i) => [index, b[i]]) };
}

function measureGeometry(result: ClothResult, input: SimulationInput): FinalMetrics {
  const { panels, pairs } = result.kind === 'deformable-coupon'
    ? { panels: [coupon(result.settings.couponDivisions!)], pairs: [] } : stitched(input);
  if (result.geometry.length !== panels.length
    || panels.reduce((sum, p) => sum + p.vertices.length, 0) > profile.integration.maxVertices
    || panels.reduce((sum, p) => sum + p.triangles.length, 0) > profile.integration.maxTriangles) throw new Error('Unsupported cloth topology or resource count.');
  let maxDisplacementM = 0, minEdgeRatio = Infinity, maxEdgeRatio = 0, minTriangleAreaRatio = Infinity, maxPinErrorM = 0;
  let minimumY = Infinity;
  for (const [i, panel] of panels.entries()) {
    const deformed = result.geometry[i];
    if (panel.pieceId !== deformed.pieceId || panel.vertices.length !== deformed.vertices.length || panel.triangles.length !== deformed.triangles.length
      || panel.triangles.some(([a, b, c], j) => deformed.triangles[j][0] !== a || deformed.triangles[j][1] !== b || deformed.triangles[j][2] !== c)) {
      throw new Error('Deformable output changed the supported source topology.');
    }
    const rest = panel.vertices, xyz = deformed.vertices;
    for (let k = 0; k < xyz.length; k++) {
      if (!xyz[k].every(Number.isFinite)) throw new Error('Nonfinite deformed vertex.');
      minimumY = Math.min(minimumY, xyz[k][1]);
      maxDisplacementM = Math.max(maxDisplacementM, distance(rest[k], xyz[k]));
    }
    for (const k of panel.pins) maxPinErrorM = Math.max(maxPinErrorM, distance(rest[k], xyz[k]));
    for (const face of panel.triangles) {
      const [a, b, c] = face;
      minTriangleAreaRatio = Math.min(minTriangleAreaRatio, area2(xyz[a], xyz[b], xyz[c]) / area2(rest[a], rest[b], rest[c]));
      for (let j = 0; j < 3; j++) {
        const u = face[j], v = face[(j + 1) % 3];
        const ratio = distance(xyz[u], xyz[v]) / distance(rest[u], rest[v]);
        minEdgeRatio = Math.min(minEdgeRatio, ratio); maxEdgeRatio = Math.max(maxEdgeRatio, ratio);
      }
    }
  }
  const maxSeamGapM = pairs.length ? pairs.reduce((peak, [a, b]) => Math.max(peak, distance(result.geometry[0].vertices[a], result.geometry[1].vertices[b])), 0) : null;
  return { maxDisplacementM, minEdgeRatio, maxEdgeRatio, minTriangleAreaRatio, maxPinErrorM, maxSeamGapM,
    finalPlanePenetrationM: Math.max(0, f.planeYM + f.contactRadiusM - minimumY) };
}

/** Validates one scoped solver artifact against an already admitted authoring snapshot. */
export async function admitClothResult(value: unknown, input: SimulationInput): Promise<ClothResult> {
  validateClothArtifactShape(value);
  const record = value as ClothRecord;
  const [profileHash, actualSource, expectedSource, recordHash] = await Promise.all([
    hashSimulationRecord(profile), hashSimulationRecord(record.snapshotSource), hashSimulationRecord(input.source),
    hashSimulationRecord({ ...record, recordSha256: null }),
  ]);
  if (record.snapshotId !== input.id || actualSource !== expectedSource || record.profileSha256 !== profileHash) {
    throw new Error('Cloth experiment is stale or belongs to a different snapshot, material or solver profile.');
  }
  if (record.recordSha256 !== recordHash || !Number.isFinite(record.durationMs) || Date.parse(record.finishedAt) < Date.parse(record.startedAt)) {
    throw new Error('Cloth experiment has invalid record integrity or timing.');
  }
  if (record.status !== 'completed') throw new Error(`Cannot admit a ${record.status} cloth experiment: ${record.termination}`);
  const result = record as ClothResult;
  const s = result.settings;
  if (Math.abs(s.steps * s.timeStepS - profile.integration.horizonS) > E
    || (result.kind === 'deformable-coupon' ? s.couponDivisions === null || !f.couponDivisions.includes(s.couponDivisions) || s.seamId !== null
      : s.seamId !== f.seamId || s.couponDivisions !== null)
    || await hashSimulationRecord(result.geometry) !== result.geometrySha256) throw new Error('Cloth setup or output hash does not match.');
  const m = measureGeometry(result, input), d = result.diagnostics, limits = profile.limits;
  for (const key of Object.keys(m) as (keyof FinalMetrics)[]) {
    const observed = m[key], reported = d[key];
    if (observed === null ? reported !== null : reported === null || !Number.isFinite(observed) || Math.abs(observed - reported) > E) {
      throw new Error(`Cloth diagnostic ${key} does not match the deformed surface.`);
    }
  }
  if (m.maxDisplacementM < limits.minDisplacementM || Math.max(1 - m.minEdgeRatio, m.maxEdgeRatio - 1) < limits.minEdgeChange
    || m.minEdgeRatio < limits.minEdgeRatio || m.maxEdgeRatio > limits.maxEdgeRatio || m.minTriangleAreaRatio < limits.minTriangleAreaRatio
    || m.maxPinErrorM > limits.maxPinErrorM
    || (m.maxSeamGapM === null ? d.peakSeamGapM !== null : d.peakSeamGapM === null || d.peakSeamGapM + E < m.maxSeamGapM || d.peakSeamGapM > limits.maxSeamGapM)
    || d.peakPlanePenetrationM + E < m.finalPlanePenetrationM || d.peakPlanePenetrationM > limits.maxPlanePenetrationM
    || d.contactSteps > s.steps || d.peakSpeedMPerS > limits.maxSpeedMPerS) throw new Error('Cloth result fails the bounded deformation, seam or contact gates.');
  return result;
}

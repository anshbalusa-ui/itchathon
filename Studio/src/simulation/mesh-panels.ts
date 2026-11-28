import { SweepContext } from 'poly2tri';
import type { PatternDefinition, PatternPiece, Vec2 } from '../domain/development-types';
import { pointOnEdge } from '../patterns/generator';
import type { PanelMesh } from './index';

type XY = { x: number; y: number };
type BoundarySample = { points: Vec2[]; edges: PanelMesh['boundaryEdges']; ids: string[] };

const MAX_BOUNDARY_VERTICES = 12_000;
const MAX_MESH_VERTICES = 50_000;
const MAX_TRIANGLES = 100_000;
// Numerical limits: reject boundary segments shorter than 1e-9 m, triangle doubled-area <=1e-12 m²,
// and triangles with normalized longest-edge quality >12. Target max edge is 1.5*resolution; only
// a 1e-9 relative allowance is used for floating-point comparison, never to waive an edge materially over target.
const MIN_BOUNDARY_SEGMENT_M = 1e-9;
const MIN_DOUBLE_AREA_M2 = 1e-12;
const MAX_QUALITY = 12;

function distance(a: Vec2, b: Vec2): number { return Math.hypot(a[0] - b[0], a[1] - b[1]); }
function cross(a: Vec2, b: Vec2, c: Vec2): number { return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]); }
function signedArea(points: Vec2[]): number {
  let sum = 0;
  for (let i = 0; i < points.length; i++) sum += points[i]![0] * points[(i + 1) % points.length]![1] - points[(i + 1) % points.length]![0] * points[i]![1];
  return sum / 2;
}

function sampleBoundary(piece: PatternPiece, resolution: number): BoundarySample {
  const points: Vec2[] = [], ids: string[] = [], edges: PanelMesh['boundaryEdges'] = [];
  const segments: { edge: PatternPiece['edges'][number]; start: number; steps: number }[] = [];
  for (const edge of piece.edges) {
    const a = piece.points.find(point => point.id === edge.from), b = piece.points.find(point => point.id === edge.to);
    if (!a || !b) throw new Error(`Unresolved edge ${edge.id}.`);
    const start = points.length;
    const append = (point: Vec2, parameter: string): void => {
      if (points.length >= MAX_BOUNDARY_VERTICES) throw new Error('Requested boundary resolution exceeds safe sampling limits.');
      if (!point.every(Number.isFinite)) throw new Error(`Non-finite panel boundary at ${edge.id}.`);
      points.push(point); ids.push(`${piece.id}:${edge.id}:${parameter}`);
    };
    if (edge.kind === 'line') {
      const steps = Math.max(1, Math.ceil(distance([a.x, a.y], [b.x, b.y]) / resolution));
      if (!Number.isSafeInteger(steps) || steps > MAX_BOUNDARY_VERTICES - points.length) throw new Error('Requested boundary resolution exceeds safe sampling limits.');
      for (let i = 0; i < steps; i++) append(pointOnEdge(piece, edge.id, i / steps), `${i}/${steps}`);
    } else {
      // Subdivide the actual cubic control polygon. Arc-length/step estimates
      // alone do not bound chords when a cubic has nonuniform parameter speed.
      const midpoint = (p: Vec2, q: Vec2): Vec2 => [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2];
      const sampleCurve = (p: Vec2, q: Vec2, r: Vec2, s: Vec2, from: number, to: number, depth: number): void => {
        const chord = distance(p, s);
        const deviation = (v: Vec2): number => chord > 1e-12
          ? Math.abs((s[0] - p[0]) * (p[1] - v[1]) - (p[0] - v[0]) * (s[1] - p[1])) / chord
          : distance(v, p);
        if (chord <= resolution && Math.max(deviation(q), deviation(r)) <= 0.00025) {
          append(p, `t:${from}`); return;
        }
        if (depth >= 16) throw new Error(`Curve ${edge.id} cannot meet the supported boundary tolerance.`);
        const pq = midpoint(p, q), qr = midpoint(q, r), rs = midpoint(r, s);
        const pqr = midpoint(pq, qr), qrs = midpoint(qr, rs), center = midpoint(pqr, qrs), middle = (from + to) / 2;
        sampleCurve(p, pq, pqr, center, from, middle, depth + 1);
        sampleCurve(center, qrs, rs, s, middle, to, depth + 1);
      };
      sampleCurve([a.x, a.y], edge.control1, edge.control2, [b.x, b.y], 0, 1, 0);
    }
    segments.push({ edge, start, steps: points.length - start });
  }
  if (points.length < 3 || points.length > MAX_BOUNDARY_VERTICES) throw new Error(`Panel boundary resolution is unsupported (${points.length} points).`);
  for (let i = 0; i < points.length; i++) if (distance(points[i]!, points[(i + 1) % points.length]!) < MIN_BOUNDARY_SEGMENT_M) throw new Error('Panel contains a degenerate boundary segment.');
  if (Math.abs(signedArea(points)) < 1e-8) throw new Error('Panel has degenerate area.');
  for (let i = 0; i < segments.length; i++) {
    const part = segments[i]!, nextStart = segments[i + 1]?.start ?? 0;
    for (let j = 0; j < part.steps; j++) edges.push({
      id: `${piece.id}:${part.edge.id}:${j}/${part.steps}`, edgeId: part.edge.id,
      from: part.start + j, to: j + 1 < part.steps ? part.start + j + 1 : nextStart, role: part.edge.role
    });
  }
  return { points, ids, edges };
}

function insidePolygon(point: Vec2, polygon: Vec2[]): boolean {
  let inside = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const a = polygon[i]!, b = polygon[j]!;
    if ((a[1] > point[1]) !== (b[1] > point[1]) && point[0] < (b[0] - a[0]) * (point[1] - a[1]) / (b[1] - a[1]) + a[0]) inside = !inside;
  }
  return inside;
}

function makeInteriorPoints(boundary: Vec2[], resolution: number): { points: Vec2[]; ids: string[] } {
  const xs = boundary.map(point => point[0]), ys = boundary.map(point => point[1]);
  const minX = Math.min(...xs), maxX = Math.max(...xs), minY = Math.min(...ys), maxY = Math.max(...ys);
  // An offset triangular lattice is deterministic and avoids the poor aspect ratios of a single center fan.
  const spacing = resolution * 0.62, rowStep = spacing * Math.sqrt(3) / 2;
  const columns = Math.ceil((maxX - minX) / spacing) + 1, rows = Math.ceil((maxY - minY) / rowStep) + 1;
  if (!Number.isSafeInteger(columns * rows) || columns * rows > MAX_MESH_VERTICES * 3) throw new Error('Requested panel resolution exceeds safe interior sampling limits.');
  const points: Vec2[] = [], ids: string[] = [];
  // Near-boundary Steiner points create slivers despite constrained Delaunay triangulation.
  const boundaryClearance = resolution * 0.2;
  for (let row = 0; row < rows; row++) {
    const y = minY + (row + 0.5) * rowStep, offset = row % 2 ? spacing / 2 : 0;
    for (let column = 0; column < columns; column++) {
      const x = minX + (column + 0.5) * spacing + offset;
      const candidate: Vec2 = [x, y];
      if (!insidePolygon(candidate, boundary)) continue;
      let nearBoundary = false;
      for (let i = 0; i < boundary.length; i++) {
        const a = boundary[i]!, b = boundary[(i + 1) % boundary.length]!;
        const dx = b[0] - a[0], dy = b[1] - a[1], length2 = dx * dx + dy * dy;
        const t = Math.max(0, Math.min(1, ((x - a[0]) * dx + (y - a[1]) * dy) / length2));
        if (Math.hypot(x - (a[0] + t * dx), y - (a[1] + t * dy)) < boundaryClearance) { nearBoundary = true; break; }
      }
      if (!nearBoundary) {
        points.push(candidate);
        ids.push(`${candidate[0].toPrecision(12)},${candidate[1].toPrecision(12)}`);
        if (points.length + boundary.length > MAX_MESH_VERTICES) throw new Error('Requested panel resolution exceeds safe mesh vertex limits.');
      }
    }
  }
  return { points, ids };
}

/** Triangulate a finished pattern piece in metres, retaining its directed source-edge boundary. */
export function meshPanel(pattern: PatternDefinition, piece: PatternPiece, resolution: number): PanelMesh {
  if (!Number.isFinite(resolution) || resolution < 0.005 || resolution > 0.1) throw new Error('Panel resolution is unsupported; use 5–100 mm.');
  const boundary = sampleBoundary(piece, resolution), interior = makeInteriorPoints(boundary.points, resolution);
  const allPoints = [...boundary.points, ...interior.points];
  if (allPoints.length > MAX_MESH_VERTICES) throw new Error('Requested panel resolution exceeds safe mesh vertex limits.');
  // poly2tri mutates point records during its sweep, so these private records are never reused by callers.
  const contour: (XY & { index: number })[] = boundary.points.map(([x, y], index) => ({ x, y, index }));
  const steiner: (XY & { index: number })[] = interior.points.map(([x, y], index) => ({ x, y, index: boundary.points.length + index }));
  const sweep = new SweepContext(contour);
  if (steiner.length) sweep.addPoints(steiner);
  sweep.triangulate();
  const triangles: [number, number, number][] = sweep.getTriangles().map(triangle => {
    const [a, b, c] = triangle.getPoints().map(point => (point as XY & { index: number }).index) as [number, number, number];
    return cross(allPoints[a]!, allPoints[b]!, allPoints[c]!) < 0 ? [a, c, b] : [a, b, c];
  });
  if (triangles.length === 0 || triangles.length > MAX_TRIANGLES) throw new Error('Panel triangulation exceeds safe triangle limits.');
  const used = new Uint8Array(allPoints.length);
  const edgeUse = new Map<string, number>();
  for (const [a, b, c] of triangles) {
    const area2 = cross(allPoints[a]!, allPoints[b]!, allPoints[c]!);
    const ab = distance(allPoints[a]!, allPoints[b]!), bc = distance(allPoints[b]!, allPoints[c]!), ca = distance(allPoints[c]!, allPoints[a]!);
    const longest = Math.max(ab, bc, ca), quality = area2 > 0 ? longest * longest / (2 * Math.sqrt(3) * area2) : Infinity;
    if (![a, b, c].every(Number.isInteger) || area2 <= MIN_DOUBLE_AREA_M2 || !Number.isFinite(quality) || quality > MAX_QUALITY) throw new Error(`Panel ${piece.id} has unsupported triangle quality ${quality.toPrecision(5)} (doubled area ${area2}).`);
    if (longest > resolution * 1.5 * (1 + 1e-9)) throw new Error('Panel mesh edge exceeds the requested resolution quality limit.');
    used[a] = used[b] = used[c] = 1;
    for (const [from, to] of [[a, b], [b, c], [c, a]]) {
      const key = from < to ? `${from}:${to}` : `${to}:${from}`;
      edgeUse.set(key, (edgeUse.get(key) ?? 0) + 1);
    }
  }
  if (used.some(value => value === 0)) throw new Error('Panel triangulation contains an unused vertex.');
  const boundaryKeys = new Set(boundary.edges.map(edge => edge.from < edge.to ? `${edge.from}:${edge.to}` : `${edge.to}:${edge.from}`));
  if ([...edgeUse].some(([key, count]) => count > 2 || count !== (boundaryKeys.has(key) ? 1 : 2)) || boundaryKeys.size !== boundary.edges.length) throw new Error('Panel triangulation is non-manifold or does not preserve its complete boundary.');
  const vertices = allPoints.map(([x, y]) => [x, y, 0] as [number, number, number]);
  return {
    pieceId: piece.id, vertices, triangles,
    vertexIds: [...boundary.ids, ...interior.ids], boundaryEdges: boundary.edges,
    grainline: piece.grainline, cutQuantity: piece.cutQuantity, materialGroup: piece.materialGroup,
    notches: piece.notches, fold: piece.fold,
    source: { patternId: pattern.id, pieceId: piece.id, topologyVersion: pattern.topologyVersion }, units: 'm'
  };
}

import type { PatternPiece, PieceId, Vec2 } from '../domain/development-types';
import type { ParametricGarmentRevision } from '../domain/types';
import { validateParametricRevision } from '../domain/validation';

const EPSILON_M = 1e-9;
const MAX_PIECES = 120;
const MAX_ORDER_LINES = 12;

export interface MarkerRequest {
  schemaVersion: 1;
  garmentRevisionId: string;
  materialGroup: PatternPiece['materialGroup'];
  usableWidthM: number;
  spacingM: number;
  order: { sizeId: string; quantity: number }[];
}
interface CutIdentity {
  id: string;
  sizeId: string;
  sizeLabel: string;
  garmentUnit: number;
  patternId: string;
  patternRevisionId: string;
  pieceId: PieceId;
  pieceName: string;
  materialGroup: PatternPiece['materialGroup'];
  sourceMirrored: boolean;
  copy: number;
  cutQuantity: number;
  rotationDegrees: 0 | 90;
}
interface CutShape {
  boundary: Vec2[];
  grainline: { from: Vec2; to: Vec2 };
  assemblyFold: { from: Vec2; to: Vec2 } | null;
  widthM: number;
  lengthM: number;
}
type RequiredPiece = CutIdentity & CutShape;
export interface MarkerPlacement extends CutIdentity, CutShape { xM: number; yM: number }
interface UnplacedPiece extends CutIdentity { requiredWidthM: number; reason: 'wider-than-usable-fabric' }
interface PackedPieces { placements: MarkerPlacement[]; unplaced: UnplacedPiece[] }
interface Bounds { minX: number; minY: number; maxX: number; maxY: number }
interface Metrics {
  placedPieces: number;
  usedLengthM: number;
  placedAreaM2: number;
  availableAreaM2: number;
  geometricUtilizationPercent: number | null;
}
export interface MarkerLayout {
  format: 'onyou-experimental-marker';
  schemaVersion: 1;
  status: 'complete' | 'incomplete';
  diagnosticOnly: boolean;
  units: 'm';
  coordinates: { x: 'across-fabric'; y: 'along-grain' };
  method: 'first-fit-decreasing-length-shelves-v1' | 'first-fit-decreasing-width-shelves-v1';
  packingAlternatives: {
    original: { method: 'first-fit-decreasing-length-shelves-v1'; usedLengthM: number; placedPieces: number; unplacedPieces: number };
    widthFirst: { method: 'first-fit-decreasing-width-shelves-v1'; usedLengthM: number; placedPieces: number; unplacedPieces: number };
  };
  garmentId: string;
  garmentName: string;
  generatorVersion: string;
  topologyVersion: string;
  request: MarkerRequest;
  requiredPieces: number;
  placements: MarkerPlacement[];
  unplaced: UnplacedPiece[];
  metrics: Metrics;
  baseline: Metrics & { method: 'single-lane-source-order-v1'; status: MarkerLayout['status'] };
  limitations: string[];
}

function record(value: unknown, keys: string[]): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value)
    && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
}

export function readMarkerRequest(value: unknown): MarkerRequest {
  if (!record(value, ['schemaVersion', 'garmentRevisionId', 'materialGroup', 'usableWidthM', 'spacingM', 'order'])
    || value.schemaVersion !== 1 || typeof value.garmentRevisionId !== 'string' || !value.garmentRevisionId
    || (value.materialGroup !== 'main' && value.materialGroup !== 'rib')
    || typeof value.usableWidthM !== 'number' || !Number.isFinite(value.usableWidthM) || value.usableWidthM < 0.1 || value.usableWidthM > 4
    || typeof value.spacingM !== 'number' || !Number.isFinite(value.spacingM) || value.spacingM < 0 || value.spacingM > 0.1
    || !Array.isArray(value.order) || value.order.length < 1 || value.order.length > MAX_ORDER_LINES) {
    throw new TypeError('Use a version-1 order with an exact revision, main or rib fabric, 0.1–4 m usable width, 0–0.1 m spacing and 1–12 size lines.');
  }
  const seen = new Set<string>();
  const order = value.order.map(line => {
    if (!record(line, ['sizeId', 'quantity']) || typeof line.sizeId !== 'string' || !line.sizeId || seen.has(line.sizeId)
      || typeof line.quantity !== 'number' || !Number.isSafeInteger(line.quantity) || line.quantity < 1 || line.quantity > MAX_PIECES) {
      throw new TypeError('Each size ID must be unique and request 1–120 whole garment units.');
    }
    seen.add(line.sizeId);
    return { sizeId: line.sizeId, quantity: line.quantity };
  });
  return { schemaVersion: 1, garmentRevisionId: value.garmentRevisionId, materialGroup: value.materialGroup,
    usableWidthM: value.usableWidthM, spacingM: value.spacingM, order };
}

function bounds(points: readonly Vec2[]) {
  let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
  for (const [x, y] of points) {
    if (!Number.isFinite(x) || !Number.isFinite(y)) throw new TypeError('Marker boundary has nonfinite coordinates.');
    minX = Math.min(minX, x); minY = Math.min(minY, y); maxX = Math.max(maxX, x); maxY = Math.max(maxY, y);
  }
  return { minX, minY, maxX, maxY };
}

function polygonArea(points: readonly Vec2[]): number {
  let twiceArea = 0;
  for (let i = 0; i < points.length; i++) {
    const a = points[i], b = points[(i + 1) % points.length];
    twiceArea += a[0] * b[1] - a[1] * b[0];
  }
  return Math.abs(twiceArea) / 2;
}

function sourceShape(piece: PatternPiece): CutShape & { rotationDegrees: 0 | 90 } {
  if (piece.fold?.edgeIds.length) throw new TypeError(`${piece.name}: cut-on-fold placement is unsupported.`);
  if (piece.fold && !piece.fold.line) throw new TypeError(`${piece.name}: unsupported fold without an internal assembly line.`);
  if (piece.cuttingBoundary.length < 3 || piece.cuttingBoundary.length > 1024 || polygonArea(piece.cuttingBoundary) < 1e-8) {
    throw new TypeError(`${piece.name}: unsupported cutting boundary.`);
  }
  const dx = piece.grainline.to[0] - piece.grainline.from[0], dy = piece.grainline.to[1] - piece.grainline.from[1];
  // Preserve a directed grain, including on one-way fabric. X-grain rib
  // receives a proper rotation (not a reflection); no other turn is searched.
  let rotationDegrees: 0 | 90;
  if (dy > EPSILON_M && Math.abs(dx) <= EPSILON_M) rotationDegrees = 0;
  else if (dx > EPSILON_M && Math.abs(dy) <= EPSILON_M) rotationDegrees = 90;
  else throw new TypeError(`${piece.name}: unsupported grain orientation.`);
  const rotate = ([x, y]: Vec2): Vec2 => rotationDegrees === 0 ? [x, y] : [-y, x];
  const rotated = piece.cuttingBoundary.map(rotate);
  const b = bounds(rotated);
  const normalize = ([x, y]: Vec2): Vec2 => [x - b.minX, y - b.minY];
  const toLocal = (point: Vec2): Vec2 => normalize(rotate(point));
  return {
    rotationDegrees, boundary: rotated.map(normalize), widthM: b.maxX - b.minX, lengthM: b.maxY - b.minY,
    grainline: { from: toLocal(piece.grainline.from), to: toLocal(piece.grainline.to) },
    assemblyFold: piece.fold?.line ? { from: toLocal(piece.fold.line.from), to: toLocal(piece.fold.line.to) } : null,
  };
}

function requiredPieces(revision: ParametricGarmentRevision, request: MarkerRequest): RequiredPiece[] {
  const pieces: RequiredPiece[] = [];
  for (const line of request.order) {
    const size = revision.development.sizeSet.sizes.find(item => item.id === line.sizeId);
    const pattern = revision.development.patterns.find(item => item.sizeId === line.sizeId);
    if (!size || !pattern) throw new TypeError(`Order size ${line.sizeId} is not part of this exact garment revision.`);
    for (const piece of pattern.pieces) {
      if (piece.materialGroup !== request.materialGroup) continue;
      if (!Number.isSafeInteger(piece.cutQuantity) || piece.cutQuantity < 1 || line.quantity * piece.cutQuantity > MAX_PIECES - pieces.length) {
        throw new RangeError(`Marker exceeds ${MAX_PIECES} pieces for ${request.materialGroup} fabric.`);
      }
      const shape = sourceShape(piece);
      for (let garmentUnit = 1; garmentUnit <= line.quantity; garmentUnit++) for (let copy = 1; copy <= piece.cutQuantity; copy++) {
        pieces.push({
          id: `${size.id}/${garmentUnit}/${piece.id}/${copy}`, sizeId: size.id, sizeLabel: size.label,
          garmentUnit, patternId: pattern.id, patternRevisionId: pattern.revisionId, pieceId: piece.id,
          pieceName: piece.name, materialGroup: piece.materialGroup, sourceMirrored: piece.mirrored,
          copy, cutQuantity: piece.cutQuantity, ...shape,
        });
      }
    }
  }
  if (!pieces.length) throw new TypeError('This revision has no pieces for the requested material.');
  return pieces;
}

function place(piece: RequiredPiece, xM: number, yM: number): MarkerPlacement {
  const move = ([x, y]: Vec2): Vec2 => [x + xM, y + yM];
  const line = (value: { from: Vec2; to: Vec2 }) => ({ from: move(value.from), to: move(value.to) });
  return { ...piece, xM, yM, boundary: piece.boundary.map(move), grainline: line(piece.grainline),
    assemblyFold: piece.assemblyFold ? line(piece.assemblyFold) : null };
}

function pack(pieces: RequiredPiece[], request: MarkerRequest, strategy: 'baseline' | 'length' | 'width'): PackedPieces {
  const placements: MarkerPlacement[] = [];
  const unplaced: UnplacedPiece[] = [];
  const shelves: { y: number; length: number; nextX: number }[] = [];
  let nextY = 0;
  // Length-decreasing is the original packing. Width-decreasing is a bounded
  // alternate ordering; createMarker compares both and never returns a worse
  // length than the original heuristic.
  const ordered = strategy === 'baseline' ? pieces : [...pieces].sort((a, b) =>
    strategy === 'length' ? b.lengthM - a.lengthM || b.widthM - a.widthM
      : b.widthM - a.widthM || b.lengthM - a.lengthM);
  for (const piece of ordered) {
    if (piece.widthM > request.usableWidthM + EPSILON_M) {
      const { boundary: _boundary, grainline: _grain, assemblyFold: _fold, widthM, lengthM: _length, ...identity } = piece;
      unplaced.push({ ...identity, requiredWidthM: widthM, reason: 'wider-than-usable-fabric' });
      continue;
    }
    let shelf = strategy === 'baseline' ? undefined : shelves.find(item => piece.lengthM <= item.length + EPSILON_M
      && item.nextX + piece.widthM <= request.usableWidthM + EPSILON_M);
    if (!shelf) {
      shelf = { y: nextY, length: piece.lengthM, nextX: 0 };
      shelves.push(shelf);
      nextY += piece.lengthM + request.spacingM;
    }
    placements.push(place(piece, shelf.nextX, shelf.y));
    shelf.nextX += piece.widthM + request.spacingM;
  }
  return { placements, unplaced };
}

/** Validate the actual translated polygons, not the shelf bookkeeping. Bounding
 * box separation is a sufficient, deliberately conservative polygon-spacing
 * proof. This prototype does not exploit concavities or claim optimal nesting. */
function measure(pieces: RequiredPiece[], request: MarkerRequest, output: PackedPieces): Metrics {
  const remaining = new Map(pieces.map(piece => [piece.id, piece]));
  const boxes: Bounds[] = [];
  const sameLine = (actual: CutShape['grainline'] | null, source: CutShape['grainline'] | null, x: number, y: number) => {
    if (!actual || !source) return actual === source;
    return Math.abs(actual.from[0] - source.from[0] - x) <= EPSILON_M
      && Math.abs(actual.from[1] - source.from[1] - y) <= EPSILON_M
      && Math.abs(actual.to[0] - source.to[0] - x) <= EPSILON_M
      && Math.abs(actual.to[1] - source.to[1] - y) <= EPSILON_M;
  };
  let usedLengthM = 0, placedAreaM2 = 0;
  for (const item of output.placements) {
    const source = remaining.get(item.id);
    if (!source || source.sizeId !== item.sizeId || source.sizeLabel !== item.sizeLabel
      || source.garmentUnit !== item.garmentUnit || source.patternId !== item.patternId
      || source.patternRevisionId !== item.patternRevisionId || source.pieceId !== item.pieceId
      || source.pieceName !== item.pieceName || source.materialGroup !== item.materialGroup
      || source.materialGroup !== request.materialGroup || source.sourceMirrored !== item.sourceMirrored
      || source.copy !== item.copy || source.cutQuantity !== item.cutQuantity
      || source.rotationDegrees !== item.rotationDegrees || !Number.isFinite(item.xM) || !Number.isFinite(item.yM)
      || Math.abs(source.widthM - item.widthM) > EPSILON_M || Math.abs(source.lengthM - item.lengthM) > EPSILON_M
      || item.boundary.length !== source.boundary.length || item.boundary.some(([x, y], i) =>
        !Number.isFinite(x) || !Number.isFinite(y)
        || Math.abs(x - source.boundary[i][0] - item.xM) > EPSILON_M || Math.abs(y - source.boundary[i][1] - item.yM) > EPSILON_M)
      || !sameLine(item.grainline, source.grainline, item.xM, item.yM)
      || !sameLine(item.assemblyFold, source.assemblyFold, item.xM, item.yM)
      || Math.abs(item.grainline.to[0] - item.grainline.from[0]) > EPSILON_M || item.grainline.to[1] <= item.grainline.from[1]) {
      throw new TypeError(`Invalid source identity, transform or grain for ${item.id}.`);
    }
    remaining.delete(item.id);
    const b = bounds(item.boundary);
    if (b.minX < -EPSILON_M || b.minY < -EPSILON_M || b.maxX > request.usableWidthM + EPSILON_M) throw new TypeError('Cutting polygon exceeds fabric bounds.');
    const gap = request.spacingM - EPSILON_M;
    if (boxes.some(other => !(b.minX >= other.maxX + gap || other.minX >= b.maxX + gap
      || b.minY >= other.maxY + gap || other.minY >= b.maxY + gap))) throw new TypeError('Marker cutting polygons overlap or violate spacing.');
    boxes.push(b);
    usedLengthM = Math.max(usedLengthM, b.maxY);
    placedAreaM2 += polygonArea(item.boundary);
  }
  for (const item of output.unplaced) {
    const source = remaining.get(item.id);
    if (!source || item.sizeId !== source.sizeId || item.patternId !== source.patternId
      || item.patternRevisionId !== source.patternRevisionId || item.pieceId !== source.pieceId
      || item.garmentUnit !== source.garmentUnit || item.copy !== source.copy
      || item.requiredWidthM !== source.widthM || source.widthM <= request.usableWidthM + EPSILON_M) {
      throw new TypeError('Invalid unplaced piece reason.');
    }
    remaining.delete(item.id);
  }
  if (remaining.size) throw new TypeError('Marker lost required size or cut quantities.');
  const availableAreaM2 = request.usableWidthM * usedLengthM;
  return { placedPieces: boxes.length, usedLengthM, placedAreaM2, availableAreaM2,
    geometricUtilizationPercent: availableAreaM2 > 0 ? 100 * placedAreaM2 / availableAreaM2 : null };
}

export function createMarker(revision: ParametricGarmentRevision, input: unknown): MarkerLayout {
  const request = readMarkerRequest(input);
  if (request.garmentRevisionId !== revision.id) throw new TypeError('Marker order does not name this exact garment revision.');
  validateParametricRevision(revision);
  const pieces = requiredPieces(revision, request);
  const original = pack(pieces, request, 'length'), alternative = pack(pieces, request, 'width');
  const baseline = pack(pieces, request, 'baseline');
  const originalMetrics = measure(pieces, request, original), alternativeMetrics = measure(pieces, request, alternative);
  const useAlternative = alternative.unplaced.length < original.unplaced.length
    || alternative.unplaced.length === original.unplaced.length && alternativeMetrics.usedLengthM < originalMetrics.usedLengthM - EPSILON_M;
  const packed = useAlternative ? alternative : original;
  const metrics = useAlternative ? alternativeMetrics : originalMetrics;
  const baselineMetrics = measure(pieces, request, baseline);
  return {
    format: 'onyou-experimental-marker', schemaVersion: 1,
    status: packed.unplaced.length ? 'incomplete' : 'complete', diagnosticOnly: packed.unplaced.length > 0,
    units: 'm', coordinates: { x: 'across-fabric', y: 'along-grain' },
    garmentId: revision.garmentId, garmentName: revision.name, generatorVersion: revision.development.generatorVersion,
    method: useAlternative ? 'first-fit-decreasing-width-shelves-v1' : 'first-fit-decreasing-length-shelves-v1',
    packingAlternatives: {
      original: { method: 'first-fit-decreasing-length-shelves-v1', usedLengthM: originalMetrics.usedLengthM, placedPieces: originalMetrics.placedPieces, unplacedPieces: original.unplaced.length },
      widthFirst: { method: 'first-fit-decreasing-width-shelves-v1', usedLengthM: alternativeMetrics.usedLengthM, placedPieces: alternativeMetrics.placedPieces, unplacedPieces: alternative.unplaced.length },
    },
    topologyVersion: revision.development.topologyVersion, request, requiredPieces: pieces.length, ...packed,
    metrics,
    baseline: { ...baselineMetrics, method: 'single-lane-source-order-v1', status: baseline.unplaced.length ? 'incomplete' : 'complete' },
    limitations: [
      'Experimental geometric placement of provisional authored cutting boundaries, not production cutting approval.',
      'Full pieces only. Already mirrored pieces are retained; no new reflections, cut-on-fold or diagonal grain are supported.',
      'Width is usable width after excluded selvage. Spacing is between piece bounds; no outer-edge margin is added.',
      'Axis-aligned shelf heuristic; not optimal nesting, fabric behavior, shrinkage, defects, allowances beyond the source, or production yield.',
      'The original length-decreasing shelf order remains a candidate; a bounded width-decreasing order is independently validated and selected only when it places more pieces or uses less length.',
    ],
  };
}

export function markerSvg(layout: MarkerLayout, project?: { id: string; name: string }): string {
  const { usedLengthM } = layout.metrics;
  if (layout.status !== 'complete') throw new TypeError('Incomplete marker output is diagnostic only; a cutting SVG requires a complete placement.');
  if (usedLengthM <= 0) throw new TypeError('There are no placed polygons to render.');
  const escape = (text: string) => text.replace(/[&<>"']/g, character => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;' })[character]!);
  const mm = (value: number) => Number((value * 1000).toFixed(6));
  const xy = ([x, y]: Vec2) => [mm(x), mm(usedLengthM - y)];
  const line = (value: { from: Vec2; to: Vec2 }, dashed: boolean) => {
    const [x1, y1] = xy(value.from), [x2, y2] = xy(value.to);
    return `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${dashed ? '#966525' : '#285e78'}"${dashed ? ' stroke-dasharray="3 2"' : ''}/>`;
  };
  const width = mm(layout.request.usableWidthM), length = mm(usedLengthM);
  const pieces = layout.placements.map(item => `<g data-piece="${item.pieceId}" data-size="${escape(item.sizeId)}" data-pattern-revision="${escape(item.patternRevisionId)}"><title>${escape(`${item.pieceName} · ${item.sizeLabel} · garment unit ${item.garmentUnit}`)}</title><polygon points="${item.boundary.map(point => xy(point).join(',')).join(' ')}" fill="${item.materialGroup === 'rib' ? '#efe5cc' : '#e3ece6'}" stroke="#21372a" stroke-width="0.6"/>${line(item.grainline, false)}${item.assemblyFold ? line(item.assemblyFold, true) : ''}</g>`);
  const title = `${project ? `${project.name} · ` : ''}${layout.garmentName} · ${layout.request.materialGroup} · ${layout.status} experimental marker`;
  const patterns = [...new Map(layout.placements.map(item => [item.patternRevisionId, {
    patternId: item.patternId, patternRevisionId: item.patternRevisionId, sizeId: item.sizeId, sizeLabel: item.sizeLabel,
  }])).values()];
  const metadata = { format: layout.format, schemaVersion: layout.schemaVersion, project,
    garmentId: layout.garmentId, garmentName: layout.garmentName, patterns, request: layout.request,
    generatorVersion: layout.generatorVersion, topologyVersion: layout.topologyVersion, method: layout.method,
    status: layout.status, svgUnits: 'mm', layoutUnits: layout.units, metrics: layout.metrics, baseline: layout.baseline, limitations: layout.limitations };
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${width}mm" height="${length}mm" viewBox="0 0 ${width} ${length}">\n<title>${escape(title)}</title>\n<desc>Revision ${escape(layout.request.garmentRevisionId)}. 1 viewBox unit is 1 mm. ${layout.unplaced.length} pieces unplaced. Blue: directed grain line; dashed brown: internal assembly fold, not cut-on-fold. Provisional geometry; not cutting approval.</desc>\n<metadata>${escape(JSON.stringify(metadata))}</metadata>\n<rect width="${width}" height="${length}" fill="none" stroke="#777" stroke-width="0.6"/>\n${pieces.join('\n')}\n</svg>\n`;
}

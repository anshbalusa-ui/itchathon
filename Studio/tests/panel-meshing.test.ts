import assert from 'node:assert/strict';
import { test } from 'node:test';
import type { GarmentSpecification, PatternDefinition, PatternPiece } from '../src/domain/development-types';
import type { PanelMesh } from '../src/simulation';
import { DEFAULT_VALUES, generatePattern, pointOnEdge, POMS } from '../src/patterns/generator';
import { meshPanel } from '../src/simulation/mesh-panels';

function specification(values = { ...DEFAULT_VALUES }): GarmentSpecification {
  return {
    schemaVersion: 1, id: 'spec', revisionId: 'rev', garmentRevisionId: 'garment', sizeId: 'size',
    definitionVersion: 'tshirt-pom-v1', units: 'm', values, tolerancesM: {},
    sources: Object.fromEntries(POMS.map(pom => [pom.id, 'authored-default'])) as GarmentSpecification['sources'],
    validationStatus: 'provisional-authored'
  };
}

function validateMesh(mesh: PanelMesh, piece: PatternPiece, resolution: number): void {
  assert.equal(mesh.pieceId, piece.id);
  assert.equal(mesh.vertexIds.length, mesh.vertices.length);
  assert.ok(mesh.vertices.length > mesh.boundaryEdges.length);
  assert.ok(mesh.vertices.every(vertex => vertex.every(Number.isFinite)));
  assert.ok(mesh.triangles.length > 0);
  const edges = new Map<string, number>();
  const used = new Set<number>();
  for (const [a, b, c] of mesh.triangles) {
    assert.ok(a >= 0 && b >= 0 && c >= 0 && a < mesh.vertices.length && b < mesh.vertices.length && c < mesh.vertices.length);
    const pa = mesh.vertices[a]!, pb = mesh.vertices[b]!, pc = mesh.vertices[c]!;
    const area2 = (pb[0] - pa[0]) * (pc[1] - pa[1]) - (pb[1] - pa[1]) * (pc[0] - pa[0]);
    assert.ok(Number.isFinite(area2) && area2 > 1e-12);
    const lengths = [Math.hypot(pb[0] - pa[0], pb[1] - pa[1]), Math.hypot(pc[0] - pb[0], pc[1] - pb[1]), Math.hypot(pa[0] - pc[0], pa[1] - pc[1])];
    assert.ok(Math.max(...lengths) <= resolution * 1.5 * (1 + 1e-9));
    for (const index of [a, b, c]) used.add(index);
    for (const [from, to] of [[a, b], [b, c], [c, a]]) {
      const key = from < to ? `${from}:${to}` : `${to}:${from}`;
      edges.set(key, (edges.get(key) ?? 0) + 1);
    }
  }
  assert.equal(used.size, mesh.vertices.length);
  const boundary = new Set(mesh.boundaryEdges.map(edge => edge.from < edge.to ? `${edge.from}:${edge.to}` : `${edge.to}:${edge.from}`));
  assert.equal(boundary.size, mesh.boundaryEdges.length);
  for (const [key, count] of edges) assert.equal(count, boundary.has(key) ? 1 : 2, key);
  for (const key of boundary) assert.equal(edges.get(key), 1, key);
  for (let index = 0; index < mesh.boundaryEdges.length; index++) {
    const edge = mesh.boundaryEdges[index]!, next = mesh.boundaryEdges[(index + 1) % mesh.boundaryEdges.length]!;
    assert.equal(edge.edgeId, piece.edges.find(source => source.id === edge.edgeId)?.id);
    assert.ok(edge.from >= 0 && edge.to >= 0 && edge.from < mesh.vertices.length && edge.to < mesh.vertices.length);
    assert.equal(edge.to, next.from, 'directed boundary links remain contiguous');
    assert.ok(mesh.vertexIds[edge.from]!.startsWith(`${piece.id}:${edge.edgeId}:`));
  }
  for (const edge of piece.edges.filter(item => item.kind === 'cubic')) {
    const boundary = mesh.boundaryEdges.filter(item => item.edgeId === edge.id);
    for (let sample = 0; sample <= 128; sample++) {
      const q = pointOnEdge(piece, edge.id, sample / 128);
      const error = Math.min(...boundary.map(segment => {
        const a = mesh.vertices[segment.from]!, b = mesh.vertices[segment.to]!;
        const dx = b[0] - a[0], dy = b[1] - a[1];
        const t = Math.max(0, Math.min(1, ((q[0] - a[0]) * dx + (q[1] - a[1]) * dy) / (dx * dx + dy * dy)));
        return Math.hypot(q[0] - a[0] - t * dx, q[1] - a[1] - t * dy);
      }));
      assert.ok(error <= 0.0005, `${piece.id}/${edge.id} boundary error ${error} m`);
    }
  }
}

const sample = (pattern: PatternDefinition, resolution: number) => pattern.pieces.map(piece => {
  const mesh = meshPanel(pattern, piece, resolution);
  validateMesh(mesh, piece, resolution);
  return mesh;
});

test('constrained meshes cover every finished default panel at coarse and fine resolutions', () => {
  const pattern = generatePattern(specification(), { id: 'pattern', revisionId: 'pattern-revision' });
  for (const resolution of [0.02, 0.025, 0.04, 0.06]) sample(pattern, resolution);
});

test('edited maintained proportions produce finite, conforming panel meshes', () => {
  const values = { ...DEFAULT_VALUES, bodyLength: DEFAULT_VALUES.bodyLength * 1.04, chestWidth: DEFAULT_VALUES.chestWidth * 1.03, sleeveLength: DEFAULT_VALUES.sleeveLength * 1.05 };
  const pattern = generatePattern(specification(values), { id: 'edited-pattern', revisionId: 'edited-revision' });
  assert.equal(sample(pattern, 0.025).length, pattern.pieces.length);
});

test('mesher rejects invalid resolution and impractical boundary sampling', () => {
  const pattern = generatePattern(specification(), { id: 'pattern', revisionId: 'pattern-revision' });
  const piece = pattern.pieces[0]!;
  for (const resolution of [0, -0.01, Number.NaN, Number.POSITIVE_INFINITY]) assert.throws(() => meshPanel(pattern, piece, resolution), /resolution/i);
  assert.throws(() => meshPanel(pattern, piece, 1e-8), /unsupported|safe/i);
});

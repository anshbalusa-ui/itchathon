import assert from 'node:assert/strict';
import test from 'node:test';
import { authoredTransferProject, fixtureLibrary } from '../scripts/published_fixture';
import { currentRevision, applyDraft, draftOf } from '../src/domain/projects';
import { setMeasurement } from '../src/domain/development';
import { createMarker, markerSvg } from '../src/patterns/marker';
import type { MarkerLayout, MarkerRequest } from '../src/patterns/marker';
import type { ParametricGarmentRevision } from '../src/domain/types';

const revision = fixtureLibrary().then(library => currentRevision(authoredTransferProject(library)) as ParametricGarmentRevision);
function orderFor(source: ParametricGarmentRevision, materialGroup: MarkerRequest['materialGroup']): MarkerRequest {
  return { schemaVersion: 1, garmentRevisionId: source.id, materialGroup, usableWidthM: materialGroup === 'main' ? 1.45 : 0.45,
    spacingM: 0.012, order: source.development.sizeSet.sizes.map((size, index) => ({ sizeId: size.id, quantity: index + 1 })) };
}
function verifyPolygons(source: ParametricGarmentRevision, layout: MarkerLayout) {
  const EPS = 1e-8;
  const boxes: [number, number, number, number][] = [];
  let area = 0, end = 0;
  for (const placement of layout.placements) {
    const pattern = source.development.patterns.find(item => item.sizeId === placement.sizeId)!;
    assert.equal(placement.patternId, pattern.id);
    assert.equal(placement.patternRevisionId, pattern.revisionId);
    const original = pattern.pieces.find(piece => piece.id === placement.pieceId)!;
    assert.equal(original.materialGroup, layout.request.materialGroup);
    assert.equal(placement.sourceMirrored, original.mirrored);
    assert.equal(placement.boundary.length, original.cuttingBoundary.length);
    assert.equal(placement.rotationDegrees, original.materialGroup === 'rib' ? 90 : 0);
    // Compare all edge displacement vectors independently. This detects
    // reflections/scaling even if a translated polygon has the same area.
    for (let i = 0; i < placement.boundary.length; i++) {
      const next = (i + 1) % placement.boundary.length;
      const p = placement.boundary[i], q = placement.boundary[next];
      const a = original.cuttingBoundary[i], b = original.cuttingBoundary[next];
      const [dx, dy] = placement.rotationDegrees === 90 ? [a[1] - b[1], b[0] - a[0]] : [b[0] - a[0], b[1] - a[1]];
      assert.ok(Math.abs(q[0] - p[0] - dx) < EPS && Math.abs(q[1] - p[1] - dy) < EPS);
    }
    assert.ok(Math.abs(placement.grainline.from[0] - placement.grainline.to[0]) < EPS);
    assert.ok(placement.grainline.to[1] > placement.grainline.from[1]);
    assert.equal(!!placement.assemblyFold, original.id === 'neckband');
    const x = placement.boundary.map(point => point[0]), y = placement.boundary.map(point => point[1]);
    const [left, right, bottom, top] = [Math.min(...x), Math.max(...x), Math.min(...y), Math.max(...y)];
    assert.ok(left >= -EPS && right <= layout.request.usableWidthM + EPS && bottom >= -EPS);
    for (const [a, b, c, d] of boxes) assert.ok(Math.max(left - b, a - right, bottom - d, c - top) >= layout.request.spacingM - EPS);
    boxes.push([left, right, bottom, top]);
    end = Math.max(end, top);
    const sum = x.reduce((acc, value, i) => acc + value * y[(i + 1) % x.length] - x[(i + 1) % x.length] * y[i], 0);
    area += Math.abs(sum) / 2;
  }
  assert.ok(Math.abs(area - layout.metrics.placedAreaM2) < EPS);
  assert.ok(Math.abs(end - layout.metrics.usedLengthM) < EPS);
  assert.ok(Math.abs(end * layout.request.usableWidthM - layout.metrics.availableAreaM2) < EPS);
  if (end > 0) assert.ok(Math.abs(100 * area / (end * layout.request.usableWidthM) - layout.metrics.geometricUtilizationPercent!) < EPS);
}

test('mixed-size full-piece orders preserve quantity, shape, orientation, spacing, material and measured baseline', async () => {
  const source = await revision;
  for (const material of ['main', 'rib'] as const) {
    const request = orderFor(source, material);
    const layout = createMarker(source, request);
    assert.equal(layout.status, 'complete');
    assert.equal(layout.diagnosticOnly, false);
    assert.equal(layout.placements.length, material === 'main' ? 12 : 3);
    assert.equal(new Set(layout.placements.map(item => item.id)).size, layout.placements.length);
    for (const line of request.order) {
      const pieces = source.development.patterns.find(pattern => pattern.sizeId === line.sizeId)!.pieces.filter(piece => piece.materialGroup === material);
      for (const piece of pieces) assert.equal(layout.placements.filter(item => item.sizeId === line.sizeId && item.pieceId === piece.id).length,
        line.quantity * piece.cutQuantity);
    }
    verifyPolygons(source, layout);
    assert.equal(layout.baseline.status, 'complete');
    const baselineLength = layout.placements.reduce((sum, piece) => sum + piece.lengthM, (layout.placements.length - 1) * request.spacingM);
    assert.ok(Math.abs(layout.baseline.usedLengthM - baselineLength) < 1e-8);
    assert.ok(Math.abs(layout.baseline.placedAreaM2 - layout.metrics.placedAreaM2) < 1e-8);
    assert.ok(layout.metrics.usedLengthM < baselineLength);
    assert.deepEqual(createMarker(source, request), layout);
    const svg = markerSvg(layout);
    assert.match(svg, new RegExp(`width="${request.usableWidthM * 1000}mm" height="[0-9.]+mm"`));
    assert.equal((svg.match(/<polygon /g) ?? []).length, layout.placements.length);
  }
});

test('too-narrow fabrics explicitly report every unplaced piece rather than a successful marker', async () => {
  const source = await revision;
  const request = { ...orderFor(source, 'main'), usableWidthM: 0.1 };
  const layout = createMarker(source, request);
  assert.equal(layout.status, 'incomplete');
  assert.equal(layout.baseline.status, 'incomplete');
  assert.equal(layout.placements.length + layout.unplaced.length, layout.requiredPieces);
  assert.ok(layout.unplaced.length > 0);
  assert.ok(layout.unplaced.every(piece => piece.requiredWidthM > request.usableWidthM));
  assert.equal(layout.diagnosticOnly, true);
  if (!layout.placements.length) assert.equal(layout.metrics.geometricUtilizationPercent, null);
  else verifyPolygons(source, layout);
  assert.throws(() => markerSvg(layout), /diagnostic only/);
});

test('bounded width-first packing retains the original as a measured worst-case fallback across materials and widths', async () => {
  const source = await revision;
  for (const materialGroup of ['main', 'rib'] as const) {
    for (const usableWidthM of [0.35, 0.55, 0.9, 1.45]) {
      const template = orderFor(source, materialGroup);
      const request = { ...template, usableWidthM, order: template.order.slice(0, 2).map((line, index) => ({ ...line, quantity: index + 1 })) };
      const layout = createMarker(source, request);
      const original = layout.packingAlternatives.original, widthFirst = layout.packingAlternatives.widthFirst;
      assert.equal(original.method, 'first-fit-decreasing-length-shelves-v1');
      assert.equal(widthFirst.method, 'first-fit-decreasing-width-shelves-v1');
      const selected = layout.method === original.method ? original : widthFirst;
      assert.equal(layout.metrics.placedPieces, selected.placedPieces);
      assert.equal(layout.metrics.usedLengthM, selected.usedLengthM);
      assert.ok(selected.unplacedPieces <= original.unplacedPieces);
      if (selected.unplacedPieces === original.unplacedPieces) assert.ok(selected.usedLengthM <= original.usedLengthM);
      assert.equal(layout.placements.length + layout.unplaced.length, layout.requiredPieces);
      for (const line of request.order) {
        const sourcePieces = source.development.patterns.find(pattern => pattern.sizeId === line.sizeId)!.pieces
          .filter(piece => piece.materialGroup === materialGroup);
        for (const piece of sourcePieces) assert.equal(
          layout.placements.filter(item => item.sizeId === line.sizeId && item.pieceId === piece.id).length
            + layout.unplaced.filter(item => item.sizeId === line.sizeId && item.pieceId === piece.id).length,
          line.quantity * piece.cutQuantity,
        );
      }
      assert.equal(layout.status, layout.unplaced.length ? 'incomplete' : 'complete');
      verifyPolygons(source, layout);
    }
  }
});

test('an authored mixed-size geometry uses less marker length with width-first ordering', async () => {
  const project = authoredTransferProject(await fixtureLibrary());
  const base = currentRevision(project) as ParametricGarmentRevision;
  const roomy = base.development.sizeSet.sizes[1].id;
  let development = setMeasurement(base.development, roomy, 'bodyLength', 0.58);
  development = setMeasurement(development, roomy, 'chestWidth', 0.73);
  development = setMeasurement(development, roomy, 'sleeveLength', 0.18);
  const source = currentRevision(applyDraft(project, { ...draftOf(project), development })) as ParametricGarmentRevision;
  const template = orderFor(source, 'main');
  const layout = createMarker(source, { ...template, usableWidthM: 2, order: template.order.map(line => ({ ...line, quantity: line.quantity + 1 })) });
  assert.equal(layout.status, 'complete');
  assert.equal(layout.metrics.placedPieces, 20);
  assert.ok(layout.metrics.usedLengthM < layout.packingAlternatives.original.usedLengthM - 0.16);
  verifyPolygons(source, layout);
});

test('marker rejects mismatched revisions, unknown sizes, unsupported cutting requests and unbounded quantities', async () => {
  const source = await revision;
  const request = orderFor(source, 'main');
  assert.throws(() => createMarker(source, { ...request, garmentRevisionId: 'wrong' }), /exact garment revision/);
  assert.throws(() => createMarker(source, { ...request, order: [{ sizeId: 'wrong', quantity: 1 }] }), /exact garment revision/);
  assert.throws(() => createMarker(source, { ...request, allowCutOnFold: true }), /version-1 order/);
  assert.throws(() => createMarker(source, { ...request, order: [{ sizeId: request.order[0].sizeId, quantity: 100 }] }), /exceeds 120 pieces/);
  assert.throws(() => createMarker(source, { ...request, spacingM: Number.NaN }), /version-1 order/);
});

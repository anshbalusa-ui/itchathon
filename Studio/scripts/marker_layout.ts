import { mkdir, open, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { MAX_PACKAGE_BYTES, readPackage } from '../src/domain/packages';
import { currentRevision } from '../src/domain/projects';
import { createMarker, markerSvg, readMarkerRequest } from '../src/patterns/marker';
import type { MarkerLayout } from '../src/patterns/marker';
import { authoredTransferProject, fixtureLibrary } from './published_fixture';

async function readBounded(path: string, limit: number): Promise<Uint8Array<ArrayBuffer>> {
  const file = await open(path, 'r');
  try {
    const stat = await file.stat();
    if (!stat.isFile() || stat.size < 1 || stat.size > limit) throw new RangeError(`Unsupported file size: ${path}`);
    const bytes = new Uint8Array(stat.size + 1);
    let offset = 0;
    while (offset < bytes.length) {
      const { bytesRead } = await file.read(bytes, offset, bytes.length - offset, offset);
      if (!bytesRead) break;
      offset += bytesRead;
    }
    if (offset !== stat.size) throw new TypeError(`Input changed while reading ${path}.`);
    return bytes.subarray(0, offset);
  } finally {
    await file.close();
  }
}

async function main(): Promise<void> {
  const args = process.argv.slice(2);
  const example = args.length === 2 && args[0] === '--authored-example';
  if (!example && args.length !== 3) throw new TypeError('Usage: npm run marker -- project.onyou.json order.json NEW_OUTPUT_DIR | --authored-example NEW_OUTPUT_DIR');
  const library = await fixtureLibrary();
  let layouts: MarkerLayout[];
  const output = args.at(-1)!;
  if (example) {
    const revision = currentRevision(authoredTransferProject(library));
    if (revision.schemaVersion !== 2) throw new TypeError('The example requires its maintained parametric revision.');
    const order = revision.development.sizeSet.sizes.map(size => ({ sizeId: size.id, quantity: 2 }));
    const request = { schemaVersion: 1, garmentRevisionId: revision.id, spacingM: 0.012, order };
    layouts = [createMarker(revision, { ...request, materialGroup: 'main', usableWidthM: 1.45 }),
      createMarker(revision, { ...request, materialGroup: 'rib', usableWidthM: 0.45 })];
  } else {
    const [projectPath, requestPath] = args;
    const request = readMarkerRequest(JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(await readBounded(requestPath, 4096))));
    const project = await readPackage(new File([await readBounded(projectPath, MAX_PACKAGE_BYTES)], 'project.onyou.json'), library.catalog);
    const revision = project.revisions.find(item => item.id === request.garmentRevisionId);
    if (revision?.schemaVersion !== 2) throw new TypeError('The order must select an exact saved parametric garment revision in the project file.');
    layouts = [createMarker(revision, request)];
  }
  // New output directory prevents an incomplete order from leaving a prior
  // successful SVG with a misleading name.
  await mkdir(output);
  for (const layout of layouts) {
    const stem = join(output, `${layout.request.materialGroup}-${layout.status}`);
    await writeFile(`${stem}.json`, JSON.stringify(layout, null, 2) + '\n', { flag: 'wx' });
    if (layout.status === 'complete') await writeFile(`${stem}.svg`, markerSvg(layout), { flag: 'wx' });
    console.log(JSON.stringify({ material: layout.request.materialGroup, status: layout.status, revision: layout.request.garmentRevisionId,
      units: layout.units, requiredPieces: layout.requiredPieces, unplaced: layout.unplaced.length,
      usableWidthM: layout.request.usableWidthM, metrics: layout.metrics, baseline: layout.baseline, output: stem }, null, 2));
  }
  if (layouts.some(layout => layout.status !== 'complete')) process.exitCode = 2;
}

try { await main(); }
catch (error) { console.error(error instanceof Error ? error.message : String(error)); process.exitCode = 1; }

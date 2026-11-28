import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import type { Catalog, Library, ParametricGarmentRevision } from '../src/domain/types';
import { validateCatalog, validatePackage } from '../src/domain/validation';
import { applyDraft, createProject, currentRevision, draftOf } from '../src/domain/projects';
import { addSize, setGradeDelta, setMeasurement } from '../src/domain/development';
import { PARAMETRIC_TEMPLATE_ID } from '../src/patterns/generator';
import { createPublishedGarment } from '../src/publication/packages';
import { surfaceBytes, surfaceSha256 } from '../src/domain/exchange-mesh';

export async function fixtureLibrary(): Promise<Library> {
  const root = new URL('../public/assets/', import.meta.url);
  const catalog = JSON.parse(await readFile(new URL('catalog.json', root), 'utf8')) as Catalog;
  const assets = await Promise.all(catalog.meshAssets.map(async item => ({ id: item.id, data: await readFile(new URL(`${item.id}.json`, root), 'utf8') })));
  return validateCatalog(catalog, assets);
}
export function authoredTransferProject(library: Library) {
  const original = createProject(library, 'Authored bridge reference', 'Authored transfer tee', 'parametric');
  const revision = currentRevision(original) as ParametricGarmentRevision;
  let development = setMeasurement(revision.development, revision.development.sizeSet.baseSizeId, 'bodyLength', 0.74);
  development = addSize(development, 'Roomy');
  const target = development.sizeSet.sizes[1];
  development = setGradeDelta(development, target.id, 'chestWidth', 0.04);
  const document = applyDraft(original, { ...draftOf(original), development, color: '#677361', selectedSizeId: target.id });
  // Stabilize authoring identities only. Maintained catalog/source records stay untouched.
  const maintained = new Set([PARAMETRIC_TEMPLATE_ID, library.catalog.template.id, ...library.catalog.fitModels.map(item => item.id), ...library.catalog.meshAssets.map(item => item.id)]);
  const ids = new Map<string, string>();
  const walk = (value: unknown, key = ''): unknown => {
    if (typeof value === 'string') {
      if (['createdAt', 'updatedAt'].includes(key)) return '2026-11-28T12:00:00.000Z';
      if (/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value) && !maintained.has(value)) {
        if (!ids.has(value)) ids.set(value, `30000000-0000-4000-8000-${String(ids.size + 1).padStart(12, '0')}`);
        return ids.get(value)!;
      }
      return value;
    }
    if (Array.isArray(value)) return value.map(item => walk(item));
    if (value && typeof value === 'object') return Object.fromEntries(Object.entries(value).map(([name, item]) => [name, walk(item, name)]));
    return value;
  };
  document.project = walk(document.project) as typeof document.project;
  document.revisions = walk(document.revisions) as typeof document.revisions;
  document.packagedAt = '2026-11-28T12:00:00.000Z';
  return document;
}
export async function authoredPublication(library: Library) {
  const document = authoredTransferProject(library);
  await validatePackage(document, library.catalog);
  const revision = currentRevision(document) as ParametricGarmentRevision;
  return createPublishedGarment(library, revision, document.project.selectedSizeId!, document.project.selectedFitModelRevisionId, {
    publicationId: '40000000-0000-4000-8000-000000000001', assetId: '40000000-0000-4000-8000-000000000002',
    approved: true, approvedAt: '2026-11-28T12:00:00.000Z', brandId: '40000000-0000-4000-8000-000000000003',
    brandName: 'On You authored example', productName: revision.name,
    rightsNotice: 'Authored nonpersonal example: permission is declared for local illustrative preview. This is not an independently verified third-party brand design.',
  });
}
async function main() {
  const library = await fixtureLibrary();
  const published = await authoredPublication(library);
  const output = process.argv[2] ? pathToFileURL(`${process.argv[2].replace(/\/$/, '')}/`) : new URL('../../Shared/Contracts/Fixtures/', import.meta.url);
  await mkdir(output, { recursive: true });
  await writeFile(new URL('published-garment-v1.onyougarment', output), JSON.stringify(published) + '\n');
  const mesh = { format: 'onyou-mesh-v1' as const, positions: [-0, -1e-50, 0, 0.125, 0, 0, 0, 0.25, 0, 0, 0, 0.375], normals: [0,0,1, 0,0,1, 0,0,1, 0,0,1], indices: [0,2,1, 0,1,3, 1,2,3, 2,0,3] };
  await writeFile(new URL('surface-hash-v1.json', output), JSON.stringify({ algorithm: 'onyou-surface-v1', mesh, surfaceSha256: await surfaceSha256(mesh), bytesHex: Buffer.from(surfaceBytes(mesh)).toString('hex') }, null, 2) + '\n');
  console.log(JSON.stringify({ publicationId: published.id, garmentRevisionId: published.product.garmentRevisionId, sizeId: published.size.id, size: published.size.label, geometrySha256: published.geometry.sha256, surfaceSha256: published.geometry.surfaceSha256, bodySurfaceSha256: published.reference.bodySurfaceSha256, baseGarmentSurfaceSha256: published.reference.baseGarmentSurfaceSha256, vertexCount: published.geometry.vertexCount, indexCount: published.geometry.indexCount, output: output.pathname }, null, 2));
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();

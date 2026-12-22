import { expect, test } from '@playwright/test';
import type { Page } from '@playwright/test';
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import Ajv from 'ajv';
import addFormats from 'ajv-formats';
import { surfaceSha256 } from '../src/domain/exchange-mesh';
import type { PublishedGarmentPackage } from '../src/publication/types';
import type { ParametricGarmentRevision, ProjectPackage } from '../src/domain/types';
import { generateGarmentMesh } from '../src/patterns/preview';

async function readPublication(bytes: Buffer): Promise<PublishedGarmentPackage> {
  // Playwright's Node host does not apply tsx's JSON-module loader. Load the
  // exact shared contract explicitly rather than importing Vite-only modules.
  const schema = JSON.parse(await readFile(new URL('../../Shared/Contracts/published-garment-package.schema.json', import.meta.url), 'utf8'));
  const ajv = new Ajv({ strict: true }); addFormats(ajv);
  const validate = ajv.compile<PublishedGarmentPackage>(schema);
  const record: unknown = JSON.parse(bytes.toString('utf8'));
  if (!validate(record)) throw new Error(ajv.errorsText(validate.errors));
  expect(Buffer.byteLength(record.geometry.data, 'utf8')).toBe(record.geometry.byteLength);
  expect(createHash('sha256').update(record.geometry.data).digest('hex')).toBe(record.geometry.sha256);
  const mesh = JSON.parse(record.geometry.data);
  expect(await surfaceSha256(mesh)).toBe(record.geometry.surfaceSha256);
  expect(mesh.positions.length / 3).toBe(record.geometry.vertexCount);
  expect(mesh.indices.length).toBe(record.geometry.indexCount);
  return record;
}

async function createDesign(page: Page, name: string) {
  await page.goto('/');
  await page.getByLabel('Project name', { exact: true }).fill(name);
  await page.getByLabel('Garment name', { exact: true }).fill('Authored transfer tee');
  await page.getByRole('combobox', { name: 'Template', exact: true }).selectOption('parametric');
  await page.getByRole('button', { name: 'Create project', exact: true }).click();
  await expect(page.getByRole('heading', { level: 1, name })).toBeVisible();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
}
async function downloadBytes(page: Page, action: string) {
  const pending = page.waitForEvent('download');
  await page.getByRole('button', { name: action, exact: true }).click();
  const download = await pending;
  return { download, bytes: await readFile((await download.path())!) };
}
async function approve(page: Page) {
  await page.getByLabel('Publication brand name', { exact: true }).fill('On You authored example');
  await page.getByRole('checkbox', { name: 'Approve this consumer preview publication', exact: true }).check();
}

test('edited named size is explicitly approved, downloaded and remains the same size across models', async ({ page }, info) => {
  test.setTimeout(60_000);
  const errors: string[] = []; page.on('pageerror', error => errors.push(error.message));
  await createDesign(page, 'Authored cross-product proof');
  await page.getByRole('spinbutton', { name: 'Body length (cm)', exact: true }).fill('74');
  await page.getByRole('button', { name: 'Moss', exact: true }).click();
  await page.getByRole('tab', { name: 'Size chart & grading', exact: true }).click();
  await page.getByLabel('New size label', { exact: true }).fill('Roomy');
  await page.getByRole('button', { name: 'Add size', exact: true }).click();
  await page.getByRole('spinbutton', { name: 'Grade Chest width (cm)', exact: true }).fill('4');
  await page.getByRole('tab', { name: 'Consumer preview', exact: true }).click();
  await expect(page.getByRole('checkbox', { name: 'Approve this consumer preview publication', exact: true })).toBeDisabled();
  await page.getByRole('button', { name: 'Save project', exact: true }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  const authoring = JSON.parse((await downloadBytes(page, 'Export package')).bytes.toString()) as ProjectPackage;
  const revision = authoring.revisions.find(item => item.id === authoring.project.currentGarmentRevisionId)! as ParametricGarmentRevision;
  const size = revision.development.sizeSet.sizes.find(item => item.id === authoring.project.selectedSizeId)!;
  expect(size.label).toBe('Roomy'); expect(size.specification.values.bodyLength).toBe(0.74);
  expect(size.specification.values.chestWidth).toBeCloseTo(0.60, 12);
  await page.getByRole('tab', { name: 'Compare & history', exact: true }).click();
  await page.getByRole('combobox', { name: 'Compare revision', exact: true }).selectOption(authoring.revisions[0].id);
  await expect(page.getByRole('table', { name: /Current minus compared/ })).toBeVisible();
  await expect(page.locator('canvas')).toBeVisible();
  await page.getByRole('combobox', { name: '2D representation', exact: true }).selectOption('pieces');
  await expect(page.getByRole('combobox', { name: '2D representation', exact: true })).toHaveValue('pieces');
  await page.getByRole('button', { name: 'Save project' }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Manufacturing', exact: true }).click();
  await page.getByLabel('Roomy quantity', { exact: true }).fill('2');
  await page.getByLabel('Main fabric usable width (cm)', { exact: true }).fill('130');
  await page.getByRole('button', { name: 'Generate marker', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Complete placement', exact: true })).toBeVisible();
  await expect(page.locator('.marker-canvas polygon')).toHaveCount(12);
  const marker = await downloadBytes(page, 'Download revision-bound JSON');
  const markerReport = JSON.parse(marker.bytes.toString('utf8'));
  expect(markerReport.revision.id).toBe(revision.id);
  expect(markerReport.layout.metrics.placedPieces).toBe(12);
  const reportPath = info.outputPath('same-revision-marker.json');
  await marker.download.saveAs(reportPath);
  await info.attach('same-revision-marker', { path: reportPath, contentType: 'application/json' });
  const canvasPath = info.outputPath('actual-marker-canvas.png');
  await page.locator('.marker-canvas').screenshot({ path: canvasPath });
  await info.attach('actual-marker-canvas', { path: canvasPath, contentType: 'image/png' });
  await page.getByRole('button', { name: 'Design', exact: true }).click();
  await page.getByRole('tab', { name: 'Consumer preview', exact: true }).click();
  await approve(page);
  const received = await downloadBytes(page, 'Export consumer preview');
  const path = info.outputPath('studio-export.onyougarment');
  await received.download.saveAs(path);
  await info.attach('actual-studio-export', { path, contentType: 'application/json' });
  const a = await readPublication(received.bytes);
  expect(a.product.garmentRevisionId).toBe(revision.id); expect(a.size.id).toBe(size.id);
  expect(a.size.specificationRevisionId).toBe(size.specification.revisionId);
  const pattern = revision.development.patterns.find(item => item.sizeId === size.id)!;
  // The consumer surface is Float32. V8 and JavaScriptCore may differ in
  // sub-ULP trigonometry before that declared conversion.
  expect(await surfaceSha256(generateGarmentMesh(size.specification, pattern).mesh)).toBe(a.geometry.surfaceSha256);
  expect(received.download.suggestedFilename()).toMatch(/\.onyougarment$/);
  await expect(page.getByText(/Consumer preview download started:/)).toBeVisible();
  await page.getByRole('combobox', { name: 'Fitting model', exact: true }).selectOption({ label: 'Fit Model B' });
  await expect(page.getByRole('checkbox', { name: 'Approve this consumer preview publication', exact: true })).not.toBeChecked();
  await page.getByRole('button', { name: 'Save project', exact: true }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  await approve(page);
  const second = await downloadBytes(page, 'Export consumer preview');
  const secondPath = info.outputPath('studio-export-model-b.onyougarment');
  await second.download.saveAs(secondPath);
  await info.attach('actual-studio-export-model-b', { path: secondPath, contentType: 'application/json' });
  const b = JSON.parse(second.bytes.toString()) as PublishedGarmentPackage;
  expect(b.geometry.data).toBe(a.geometry.data); expect(b.geometry.surfaceSha256).toBe(a.geometry.surfaceSha256);
  expect(b.reference.bodySurfaceSha256).not.toBe(a.reference.bodySurfaceSha256);
  expect(b.product.garmentRevisionId).toBe(a.product.garmentRevisionId);
  const after = JSON.parse((await downloadBytes(page, 'Export package')).bytes.toString()) as ProjectPackage;
  expect(after.revisions).toEqual(authoring.revisions);
  await page.getByRole('button', { name: 'Projects', exact: true }).click();
  await page.getByRole('button', { name: 'Discard marker settings', exact: true }).click();
  await page.getByRole('button', { name: /Authored cross-product proof/ }).click();
  await page.getByRole('tab', { name: 'Consumer preview', exact: true }).click();
  await expect(page.getByLabel('Publication brand name', { exact: true })).toHaveValue('On You authored example');
  await expect(page.getByRole('checkbox', { name: 'Approve this consumer preview publication', exact: true })).not.toBeChecked();

  await page.getByRole('tab', { name: 'Measurements', exact: true }).click();
  await page.getByRole('spinbutton', { name: 'Body length (cm)', exact: true }).fill('76');
  await page.getByRole('combobox', { name: 'Fitting model', exact: true }).selectOption({ label: 'Fit Model A' });
  await page.getByRole('button', { name: 'Save project' }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  await page.getByRole('tab', { name: 'Consumer preview', exact: true }).click();
  await approve(page);
  const revised = await downloadBytes(page, 'Export consumer preview');
  const revisedPath = info.outputPath('studio-export-revised.onyougarment');
  await revised.download.saveAs(revisedPath);
  await info.attach('actual-studio-export-revised', { path: revisedPath, contentType: 'application/json' });
  const next = await readPublication(revised.bytes);
  expect(next.product.id).toBe(a.product.id);
  expect(next.size.id).toBe(a.size.id);
  expect(next.product.garmentRevisionId).not.toBe(a.product.garmentRevisionId);
  expect(next.geometry.surfaceSha256).not.toBe(a.geometry.surfaceSha256);
  expect(next.reference).toEqual(a.reference);
  expect(errors).toEqual([]);
});

test('failed publication storage and invalid identity preserve the acknowledged project', async ({ page }) => {
  await page.addInitScript(() => {
    const original = Storage.prototype.setItem;
    Storage.prototype.setItem = function(key, value) {
      if (key === 'onyou-local-publisher-v1') throw new DOMException('Controlled publisher storage fault', 'QuotaExceededError');
      return original.call(this, key, value);
    };
  });
  await createDesign(page, 'Publication failure recovery');
  const before = JSON.parse((await downloadBytes(page, 'Export package')).bytes.toString()) as ProjectPackage;
  await page.getByRole('tab', { name: 'Consumer preview', exact: true }).click();
  await approve(page);
  await page.getByLabel('Publication brand ID', { exact: true }).fill('invalid-brand-id');
  await page.getByRole('checkbox', { name: 'Approve this consumer preview publication', exact: true }).check();
  await page.getByRole('button', { name: 'Export consumer preview', exact: true }).click();
  await expect(page.getByRole('alert')).toContainText('Unsupported consumer publication');
  await page.getByLabel('Publication brand ID', { exact: true }).fill('50000000-0000-4000-8000-000000000001');
  await page.getByRole('checkbox', { name: 'Approve this consumer preview publication', exact: true }).check();
  await page.getByRole('button', { name: 'Export consumer preview', exact: true }).click();
  await expect(page.getByRole('alert')).toContainText('Brand identity could not be saved');
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  const after = JSON.parse((await downloadBytes(page, 'Export package')).bytes.toString()) as ProjectPackage;
  expect(after.project).toEqual(before.project); expect(after.revisions).toEqual(before.revisions);
  await page.reload();
  await page.getByRole('button', { name: /Publication failure recovery/ }).click();
  await expect(page.getByRole('heading', { name: 'Publication failure recovery', exact: true })).toBeVisible();
});

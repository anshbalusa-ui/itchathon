import { test, expect } from '@playwright/test';
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import Ajv from 'ajv';
import addFormats from 'ajv-formats';
import type { Page } from '@playwright/test';
import type { DiscoveryPublication } from '../src/publication/discovery';
import type { PublishedGarmentPackage } from '../src/publication/types';

async function downloadListing(page: Page, buttonName: string, path: string): Promise<DiscoveryPublication> {
  const event = page.waitForEvent('download');
  await page.getByRole('button', { name: buttonName, exact: true }).click();
  await (await event).saveAs(path);
  const schema = JSON.parse(await readFile(new URL('../../Shared/Contracts/discovery-publication.schema.json', import.meta.url), 'utf8'));
  const ajv = new Ajv({ strict: true }); addFormats(ajv);
  const validate = ajv.compile<DiscoveryPublication>(schema);
  const value: unknown = JSON.parse(await readFile(path, 'utf8'));
  if (!validate(value)) throw new Error(ajv.errorsText(validate.errors));
  return value;
}
async function startProject(page: Page, name: string) {
  await page.getByLabel('Project name', { exact: true }).fill(name);
  await page.getByLabel('Garment name', { exact: true }).fill(`${name} tee`);
  await page.getByRole('button', { name: 'Create project', exact: true }).click();
  await expect(page.getByRole('heading', { level: 1, name })).toBeVisible();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
}
async function openDiscovery(page: Page) {
  await page.getByRole('tab', { name: 'Discover listings', exact: true }).click();
  await expect(page.getByRole('region', { name: 'Local discovery collection' })).toBeVisible();
}
async function openProject(page: Page, name: string) {
  await page.getByRole('button', { name: new RegExp(`${name}.*Open`) }).click();
  await expect(page.getByRole('heading', { level: 1, name, exact: true })).toBeVisible();
  await openDiscovery(page);
}
function publicGarment(publication: DiscoveryPublication): PublishedGarmentPackage {
  const asset = publication.asset!;
  expect(asset).not.toBeNull();
  expect(asset.byteLength).toBe(Buffer.byteLength(asset.data));
  expect(asset.sha256).toBe(createHash('sha256').update(asset.data).digest('hex'));
  const record = JSON.parse(asset.data) as PublishedGarmentPackage;
  expect(Object.keys(record).sort()).toEqual(['approval', 'brand', 'coordinates', 'createdAt', 'format', 'garmentToReference',
    'geometry', 'id', 'preview', 'producer', 'product', 'reference', 'schemaVersion', 'size', 'templateSource', 'visualMaterial']);
  expect(Object.keys(JSON.parse(record.geometry.data)).sort()).toEqual(['format', 'indices', 'normals', 'positions']);
  expect(record.templateSource.license).toBe('CC0-1.0');
  expect(record.geometry.sha256).toBe(createHash('sha256').update(record.geometry.data).digest('hex'));
  expect(record.product.name).toBe(publication.listing.productName);
  expect(record.size.label).toBe(publication.listing.sizeLabel);
  return record;
}

test('listing review exposes only the consumer preview and returns to the design tools', async ({ page }) => {
  await page.goto('/');
  await startProject(page, 'Preview review');
  const designCanvas = page.locator('.preview-grid canvas');
  const layout = page.getByRole('group', { name: 'Preview layout', exact: true });
  await expect(designCanvas).toBeVisible();
  await openDiscovery(page);
  const consumer = page.getByRole('region', { name: 'Exact consumer listing preview' });
  await expect(consumer.locator('canvas')).toBeVisible();
  await expect(designCanvas).toBeHidden();
  await expect(layout).toBeHidden();
  await page.getByRole('tab', { name: 'Measurements', exact: true }).click();
  await expect(designCanvas).toBeVisible();
  await expect(layout).toBeVisible();
});

test('Studio approves two public garment meshes, re-exports, updates and withdraws for native Files', async ({ page }, testInfo) => {
  test.setTimeout(90_000);
  const errors: string[] = [];
  page.on('pageerror', error => errors.push(error.message));
  const out = testInfo.outputDir;
  await mkdir(out, { recursive: true });
  await page.goto('/');
  await startProject(page, 'Discovery First');
  await openDiscovery(page);
  const approve = page.getByRole('checkbox', { name: 'Approve exact discovery listing' });
  const exportNew = page.getByRole('button', { name: 'Approve listing & export', exact: true });
  const preview = page.getByRole('region', { name: 'Exact consumer listing preview' });
  await expect(exportNew).toBeDisabled();
  await page.getByLabel('Discovery brand name').fill('North Thread Studio');
  await page.getByLabel('Discovery brand description').fill('Independent local studio.');
  await page.getByLabel('Discovery product name').fill('Field Tee');
  await page.getByLabel('Discovery product description').fill('A clean-lined, everyday tee.');
  await page.getByLabel('Discovery product link').fill('http://example.test/field');
  await approve.check();
  await exportNew.click();
  await expect(page.getByRole('alert')).toContainText('HTTPS');
  await page.getByLabel('Discovery product link').fill('https://example.test/field');
  await expect(exportNew).toBeDisabled();
  await expect(preview).toContainText('Field Tee');
  await expect(preview.getByRole('button', { name: 'Back', exact: true })).toBeEnabled();
  await preview.getByRole('button', { name: 'Back', exact: true }).click();
  await expect(preview.getByRole('button', { name: 'Back', exact: true })).toHaveAttribute('aria-pressed', 'true');
  await preview.getByRole('button', { name: 'Reset', exact: true }).click();
  await approve.check();
  const first = await downloadListing(page, 'Approve listing & export', `${out}/Discovery-First.onyoudiscovery`);
  expect(first.status).toBe('approved'); expect(first.revision).toBe(1);
  expect(first.listing.productURL).toBe('https://example.test/field');
  const firstGarment = publicGarment(first);
  await expect(page.getByText(/Approved and exported · revision 1/)).toBeVisible();
  await preview.screenshot({ path: `${out}/Studio-Approved-Preview.png` });

  await page.getByLabel('Discovery product description').fill('Unapproved draft metadata');
  await page.reload();
  await openProject(page, 'Discovery First');
  await expect(page.getByLabel('Collection listing')).toHaveValue(first.id);
  await expect(page.getByLabel('Discovery product description')).toHaveValue('Unapproved draft metadata');
  await expect(approve).not.toBeChecked();
  await downloadListing(page, 'Export saved listing', `${out}/Discovery-Reexport.onyoudiscovery`);
  expect(await readFile(`${out}/Discovery-Reexport.onyoudiscovery`)).toEqual(await readFile(`${out}/Discovery-First.onyoudiscovery`));

  await page.getByRole('button', { name: 'Projects', exact: true }).click();
  await startProject(page, 'Discovery Second');
  await page.getByRole('spinbutton', { name: 'Body length (cm)', exact: true }).fill('74');
  await page.getByRole('button', { name: 'Moss', exact: true }).click();
  await openDiscovery(page);
  await expect(approve).toBeDisabled();
  await page.getByRole('button', { name: 'Save project', exact: true }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  await expect(page.getByLabel('Discovery brand name')).toHaveValue('North Thread Studio');
  const revisions = page.getByRole('combobox', { name: 'Saved garment revision', exact: true });
  await revisions.selectOption({ index: 1 });
  const chosenRevision = await revisions.inputValue();
  await page.getByLabel('Discovery product name').fill('Harbor Tee');
  await page.getByLabel('Discovery product description').fill('A longer hem in a moss colorway.');
  await approve.check();
  const second = await downloadListing(page, 'Approve listing & export', `${out}/Discovery-Second.onyoudiscovery`);
  expect(second.status).toBe('approved'); expect(second.revision).toBe(1); expect(second.id).not.toBe(first.id);
  const secondGarment = publicGarment(second);
  expect(secondGarment.product.garmentRevisionId).toBe(chosenRevision);
  expect(secondGarment.geometry.surfaceSha256).not.toBe(firstGarment.geometry.surfaceSha256);
  expect(secondGarment.reference.bodySurfaceSha256).toBe(firstGarment.reference.bodySurfaceSha256);

  await page.getByRole('button', { name: 'Projects', exact: true }).click();
  await openProject(page, 'Discovery First');
  await expect(page.getByLabel('Collection listing')).toHaveValue(first.id);
  await page.getByLabel('Discovery product name').fill('Field Tee — revised');
  await page.getByLabel('Discovery product description').fill('Updated public description, same listing.');
  await approve.check();
  const updated = await downloadListing(page, 'Approve update & export', `${out}/Discovery-Update.onyoudiscovery`);
  expect(updated.id).toBe(first.id); expect(updated.revision).toBe(2);
  expect(updated.listing.productName).toBe('Field Tee — revised');
  expect(publicGarment(updated).geometry.surfaceSha256).toBe(firstGarment.geometry.surfaceSha256);
  const withdrawn = await downloadListing(page, 'Withdraw listing', `${out}/Discovery-Withdraw.onyoudiscovery`);
  expect(withdrawn.id).toBe(first.id); expect(withdrawn.revision).toBe(3); expect(withdrawn.status).toBe('withdrawn');
  expect(withdrawn.asset).toBeNull();
  await expect(page.getByRole('button', { name: 'Export saved withdrawal' })).toBeVisible();
  expect(errors).toEqual([]);
  const receipt = {
    first: { id: first.id, revision: first.revision, name: first.listing.productName, surfaceSHA256: firstGarment.geometry.surfaceSha256 },
    second: { id: second.id, revision: second.revision, name: second.listing.productName, surfaceSHA256: secondGarment.geometry.surfaceSha256 },
    update: { id: updated.id, revision: updated.revision, name: updated.listing.productName },
    withdrawal: { id: withdrawn.id, revision: withdrawn.revision, status: withdrawn.status },
  };
  await writeFile(`${out}/Discovery-Receipt.json`, JSON.stringify(receipt, null, 2));
});

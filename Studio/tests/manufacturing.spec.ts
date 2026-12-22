import type { Page } from '@playwright/test';
import { expect, test } from '@playwright/test';
import { readFile } from 'node:fs/promises';
import type { ProjectPackage } from '../src/domain/types';

async function download(page: Page, label: string): Promise<Buffer> {
  const received = page.waitForEvent('download');
  await page.getByRole('button', { name: label, exact: true }).click();
  return readFile((await (await received).path())!);
}

async function exportProject(page: Page): Promise<ProjectPackage> {
  return JSON.parse((await download(page, 'Export package')).toString('utf8')) as ProjectPackage;
}

test('saved graded revisions drive mixed-order manufacturing, exports, and in-project draft preservation', async ({ page }) => {
  test.setTimeout(60_000);
  const runtimeErrors: string[] = [];
  page.on('pageerror', error => runtimeErrors.push(error.message));
  await page.goto('/');
  await page.getByLabel('Project name', { exact: true }).fill('Marker journey project');
  await page.getByLabel('Garment name', { exact: true }).fill('Manufacturing tee');
  await page.getByRole('button', { name: 'Create project', exact: true }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  const initial = await exportProject(page);
  const initialRevision = initial.project.currentGarmentRevisionId;

  await page.getByRole('tab', { name: 'Size chart & grading', exact: true }).click();
  await page.getByLabel('New size label', { exact: true }).fill('Roomy');
  await page.getByRole('button', { name: 'Add size', exact: true }).click();
  await page.getByRole('spinbutton', { name: 'Grade Chest width (cm)', exact: true }).fill('3');
  await page.getByRole('button', { name: 'Save project', exact: true }).click();
  await expect(page.getByText('Saved locally', { exact: true })).toBeVisible();
  const graded = await exportProject(page);
  const gradedRevision = graded.project.currentGarmentRevisionId;
  expect(gradedRevision).not.toBe(initialRevision);
  expect(graded.revisions.some(item => item.id === initialRevision && item.schemaVersion === 2)).toBe(true);
  await page.reload();
  await page.getByRole('button', { name: /Marker journey project/ }).click();

  await page.getByRole('button', { name: 'Manufacturing', exact: true }).click();
  const revisionSelect = page.getByRole('combobox', { name: 'Saved revision', exact: true });
  await expect(revisionSelect.locator('option')).toHaveCount(graded.revisions.filter(item => item.schemaVersion === 2).length);
  await revisionSelect.selectOption(initialRevision);
  await page.getByRole('button', { name: 'Generate marker', exact: true }).click();
  const historicalMarker = JSON.parse((await download(page, 'Download revision-bound JSON')).toString('utf8')) as { revision: { id: string } };
  expect(historicalMarker.revision.id).toBe(initialRevision);
  await revisionSelect.selectOption(gradedRevision);
  const quantities = page.locator('.quantity-list input');
  expect(await quantities.count()).toBeGreaterThan(1);
  const units = page.getByRole('combobox', { name: 'Marker units', exact: true });
  await units.selectOption('in');
  expect(Number(await page.getByLabel('Main fabric usable width (in)').inputValue())).toBeCloseTo(1.45 / 0.0254, 5);
  await units.selectOption('cm');
  await quantities.nth(0).fill('1');
  await quantities.nth(1).fill('2');
  await page.getByLabel('Main fabric usable width (cm)', { exact: true }).fill('130');
  await page.getByLabel('Piece spacing (cm)', { exact: true }).fill('1.5');
  await page.getByRole('button', { name: 'Generate marker', exact: true }).click();
  await expect(page.getByText(/3 garments requested · 12 main pieces · 3 rib pieces/)).toBeVisible();
  await expect(page.getByText(/Baseline length/)).toBeVisible();
  const svg = page.locator('.marker-canvas svg');
  await expect(svg).toBeVisible();
  expect(await svg.locator('polygon').count()).toBeGreaterThan(0);
  await expect(svg.locator('.marker-piece-label').first()).toContainText(/front|back|sleeve/i);
  await svg.getByRole('button').first().press('Enter');
  await expect(svg.getByRole('button').first()).toHaveAttribute('aria-pressed', 'true');
  const fitted = await svg.getAttribute('viewBox');
  await page.getByRole('button', { name: 'Zoom in' }).click();
  const zoomed = await svg.getAttribute('viewBox');
  expect(zoomed).not.toBe(fitted);
  await svg.press('ArrowDown');
  expect(await svg.getAttribute('viewBox')).not.toBe(zoomed);
  await page.getByRole('button', { name: 'Fit layout' }).click();
  await expect(svg).toHaveAttribute('viewBox', fitted!);
  const json = JSON.parse((await download(page, 'Download revision-bound JSON')).toString('utf8')) as {
    project: { id: string }; revision: { id: string }; layout: { status: string; request: { order: { quantity: number }[] } }; diagnosticOnly: boolean;
  };
  expect(json.project.id).toBe(graded.project.id);
  expect(json.revision.id).toBe(gradedRevision);
  expect(json.layout.request.order.map(line => line.quantity)).toEqual([1, 2]);
  expect(json.diagnosticOnly).toBe(false);
  const cuttingSvg = (await download(page, 'Download 1:1 mm SVG')).toString('utf8');
  expect(cuttingSvg).toContain(`width="${(130 * 10).toFixed(0)}mm"`);
  expect(cuttingSvg).toContain(graded.project.id);
  expect(cuttingSvg).toContain(gradedRevision);
  expect(cuttingSvg).toContain('patternRevisionId');
  expect(cuttingSvg).toContain('<metadata>');
  const vector = await page.evaluate(source => {
    const xml = new DOMParser().parseFromString(source, 'image/svg+xml');
    return { polygons: xml.querySelectorAll('polygon').length, valid: xml.querySelector('parsererror') === null };
  }, cuttingSvg);
  expect(vector).toEqual({ polygons: 12, valid: true });

  await page.getByLabel('Main fabric usable width (cm)', { exact: true }).fill('10');
  await page.getByRole('button', { name: 'Generate marker', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Incomplete placement', exact: true })).toBeVisible();
  const diagnostic = JSON.parse((await download(page, 'Download revision-bound JSON')).toString('utf8')) as { diagnosticOnly: boolean; status: string; layout: { status: string } };
  expect(diagnostic.diagnosticOnly).toBe(true);
  expect(diagnostic.status).toBe('incomplete');
  expect(diagnostic.layout.status).toBe('incomplete');
  await expect(page.getByRole('button', { name: 'Download 1:1 mm SVG', exact: true })).toBeDisabled();
  await page.getByLabel('Main fabric usable width (cm)', { exact: true }).fill('130');
  await page.getByRole('combobox', { name: 'Material to lay out', exact: true }).selectOption('rib');
  await page.getByLabel('Rib fabric usable width (cm)').fill('45');
  await quantities.nth(0).fill('0');
  await page.getByRole('button', { name: 'Generate marker', exact: true }).click();
  await expect(svg.locator('polygon')).toHaveCount(2);
  expect(await svg.locator('.fold-line').count()).toBe(2);
  await page.getByRole('combobox', { name: 'Material to lay out', exact: true }).selectOption('main');
  await quantities.nth(0).fill('60');
  await page.getByRole('button', { name: 'Generate marker', exact: true }).click();
  await expect(page.getByRole('alert')).toContainText('experimental limit is 120 per material');
  await page.getByRole('button', { name: 'Design', exact: true }).click();
  await page.getByRole('tab', { name: 'Measurements', exact: true }).click();
  const bodyLength = page.getByRole('spinbutton', { name: 'Body length (cm)', exact: true });
  await bodyLength.fill('-1');
  await expect(bodyLength).toHaveAttribute('aria-invalid', 'true');
  await page.getByRole('button', { name: 'Manufacturing', exact: true }).click();
  await expect(page.getByLabel('Main fabric usable width (cm)', { exact: true })).toHaveValue('130');
  await page.getByRole('button', { name: 'Design', exact: true }).click();
  await expect(bodyLength).toHaveValue('-1');
  await expect(bodyLength).toHaveAttribute('aria-invalid', 'true');
  await expect(page.getByRole('button', { name: 'Save project', exact: true })).toBeDisabled();
  expect(runtimeErrors).toEqual([]);
});

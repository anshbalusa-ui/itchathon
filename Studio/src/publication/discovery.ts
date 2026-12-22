import Ajv from 'ajv';
import addFormats from 'ajv-formats';
import schema from '../../../Shared/Contracts/discovery-publication.schema.json';
import type { Library, ParametricGarmentRevision, UUID } from '../domain/types';
import { sha256Text, utf8Length } from '../domain/exchange-mesh';
import { createPublishedGarment, validatePublishedGarment } from './packages';

export interface DiscoveryListingFields {
  brandID: UUID; brandName: string; brandDescription: string; productID: UUID; productName: string;
  description: string; productURL: string | null; sizeID: UUID; sizeLabel: string;
}
export interface DiscoveryPublication {
  format: 'onyou-discovery-publication'; schemaVersion: 1; id: UUID; revision: number; status: 'approved' | 'withdrawn';
  updatedAt: string; listing: DiscoveryListingFields;
  asset: null | { fileName: string; byteLength: number; sha256: string; data: string };
}
export const DISCOVERY_FIT_MODEL_ID = '2c2b9358-8c8c-5146-829e-6d9415e86969';
const MAX_ENVELOPE_BYTES = 12 * 1024 * 1024;
const ajv = new Ajv({ strict: true });
addFormats(ajv);
const matchesSchema = ajv.compile<DiscoveryPublication>(schema);

export function validateDiscoveryFields(fields: DiscoveryListingFields): DiscoveryListingFields {
  for (const [label, value, limit, required] of [
    ['Brand name', fields.brandName, 100, true], ['Product name', fields.productName, 100, true], ['Size', fields.sizeLabel, 100, true],
    ['Brand description', fields.brandDescription, 2000, false], ['Product description', fields.description, 2000, false],
  ] as const) {
    if (value !== value.trim() || (required && !value) || value.length > limit || /[\u0000-\u001f\u007f]/u.test(value)) {
      throw new TypeError(`${label} must be trimmed${required ? ' and nonempty' : ''}, up to ${limit} characters, with no control characters.`);
    }
  }
  if (fields.productURL !== null) {
    let url: URL;
    try { url = new URL(fields.productURL); } catch { throw new TypeError('Product link must be a valid HTTPS URL.'); }
    if (!/^https:\/\/[^/?#\\]/u.test(fields.productURL) || /[\u0000-\u0020\u007f\\]/u.test(fields.productURL)
      || url.protocol !== 'https:' || !url.hostname || url.username || url.password || fields.productURL.length > 2048) {
      throw new TypeError('Product link must use HTTPS, include a host and contain no credentials.');
    }
  }
  return fields;
}

export function readDiscoveryRecord(value: unknown): DiscoveryPublication {
  if (!matchesSchema(value)) throw new TypeError(`Unsupported discovery publication: ${ajv.errorsText(matchesSchema.errors)}.`);
  validateDiscoveryFields(value.listing);
  return value;
}

export function discoveryBlob(value: DiscoveryPublication): Blob {
  readDiscoveryRecord(value);
  const bytes = new Blob([JSON.stringify(value)], { type: 'application/json' });
  if (bytes.size > MAX_ENVELOPE_BYTES) throw new TypeError('Discovery publication exceeds the 12 MiB limit.');
  return bytes;
}

/** Recheck the exact saved publication before downloading it again. */
export async function verifyStoredDiscovery(value: DiscoveryPublication, library: Library): Promise<void> {
  const { asset, listing } = readDiscoveryRecord(value);
  if (!asset) return;
  if (utf8Length(asset.data) !== asset.byteLength || await sha256Text(asset.data) !== asset.sha256) {
    throw new TypeError('Saved garment bytes failed their integrity checks.');
  }
  const garment = await validatePublishedGarment(JSON.parse(asset.data), library);
  if (garment.brand.id !== listing.brandID || garment.brand.name !== listing.brandName
      || garment.product.id !== listing.productID || garment.product.name !== listing.productName
      || garment.size.id !== listing.sizeID || garment.size.label !== listing.sizeLabel) {
    throw new TypeError('Public listing metadata does not match its approved garment.');
  }
}

export async function createDiscoveryPublication(library: Library, revision: ParametricGarmentRevision, sizeId: string,
  fieldsInput: DiscoveryListingFields, id: UUID, nextRevision: number, approved: boolean): Promise<DiscoveryPublication> {
  if (!approved) throw new TypeError('Explicit approval of the exact saved revision and size is required.');
  const fields = validateDiscoveryFields(fieldsInput);
  if (!Number.isInteger(nextRevision) || nextRevision < 1 || nextRevision > 1_000_000) throw new TypeError('Discovery revision is out of range.');
  if (fields.productID !== revision.garmentId) throw new TypeError('Public product identity does not match this garment.');
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  if (!size || fields.sizeID !== size.id || fields.sizeLabel !== size.label) throw new TypeError('Public size identity must match the saved garment revision.');
  const now = new Date().toISOString();
  const garment = await createPublishedGarment(library, revision, sizeId, DISCOVERY_FIT_MODEL_ID, {
    publicationId: crypto.randomUUID(), assetId: crypto.randomUUID(), approvedAt: now, approved: true,
    brandId: fields.brandID, brandName: fields.brandName, productName: fields.productName,
    rightsNotice: 'Publisher-approved local illustrative preview. Ownership has not been independently verified.',
  });
  const stem = fields.productName.replace(/[^a-z0-9]+/gi, '-').replace(/^-+|-+$/g, '').slice(0, 60) || 'garment';
  const data = JSON.stringify(garment);
  return {
    format: 'onyou-discovery-publication', schemaVersion: 1, id, revision: nextRevision, status: 'approved', updatedAt: now,
    listing: fields,
    asset: { fileName: `${stem}-preview.onyougarment`, byteLength: utf8Length(data), sha256: await sha256Text(data), data },
  };
}

export function withdrawDiscoveryPublication(previous: DiscoveryPublication): DiscoveryPublication {
  if (previous.status !== 'approved') throw new TypeError('Only an approved listing can be withdrawn.');
  if (previous.revision >= 1_000_000) throw new TypeError('Discovery revision limit reached.');
  return { ...previous, revision: previous.revision + 1, status: 'withdrawn', updatedAt: new Date().toISOString(), asset: null };
}

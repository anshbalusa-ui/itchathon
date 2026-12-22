import test from 'node:test';
import assert from 'node:assert/strict';
import { validateDiscoveryFields, withdrawDiscoveryPublication } from '../src/publication/discovery';
import type { DiscoveryListingFields, DiscoveryPublication } from '../src/publication/discovery';

const fields: DiscoveryListingFields = {
  brandID: '11111111-1111-4111-8111-111111111111', brandName: 'North Thread', brandDescription: 'Small local label.',
  productID: '22222222-2222-4222-8222-222222222222', productName: 'Field Tee', description: 'Authored cotton tee.',
  productURL: 'https://example.test/products/field-tee', sizeID: '33333333-3333-4333-8333-333333333333', sizeLabel: 'M',
};
test('discovery public metadata accepts only trimmed public fields and safe HTTPS links', () => {
  assert.equal(validateDiscoveryFields(fields), fields);
  for (const productURL of ['http://example.test/item', 'https://user:secret@example.test/item', 'https:///missing-host', ' https://example.test/item']) {
    assert.throws(() => validateDiscoveryFields({ ...fields, productURL }), /HTTPS|host|credentials/);
  }
  assert.throws(() => validateDiscoveryFields({ ...fields, productName: ' Field Tee' }), /trimmed/);
  assert.throws(() => validateDiscoveryFields({ ...fields, description: 'public\nprivate' }), /control characters/);
});
test('withdrawal retains stable public identity and increments to a null-asset tombstone', () => {
  const prior: DiscoveryPublication = { format: 'onyou-discovery-publication', schemaVersion: 1,
    id: '44444444-4444-4444-8444-444444444444', revision: 4, status: 'approved', updatedAt: '2026-01-01T00:00:00.000Z',
    listing: fields, asset: { fileName: 'field-tee-m.onyougarment', byteLength: 1, sha256: 'a'.repeat(64), data: '{}' } };
  const withdrawn = withdrawDiscoveryPublication(prior);
  assert.equal(withdrawn.id, prior.id); assert.equal(withdrawn.revision, 5); assert.equal(withdrawn.status, 'withdrawn');
  assert.deepEqual(withdrawn.listing, prior.listing); assert.equal(withdrawn.asset, null);
  assert.throws(() => withdrawDiscoveryPublication({ ...prior, revision: 1_000_000 }), /limit/);
});

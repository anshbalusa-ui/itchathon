import Ajv from 'ajv';
import addFormats from 'ajv-formats';
import schema from '../../../Shared/Contracts/published-garment-package.schema.json';
import type { Library, MeshData, ParametricGarmentRevision } from '../domain/types';
import { PRODUCER } from '../domain/types';
import { validateModelInput, validateParametricRevision } from '../domain/validation';
import { admitExchangeMesh, sha256Text, surfaceSha256, utf8Length } from '../domain/exchange-mesh';
import { generateGarmentMesh } from '../patterns/preview';
import { PARAMETRIC_TEMPLATE_ID, PARAMETRIC_TEMPLATE_SOURCE } from '../patterns/generator';
import { admitDerivedGarmentMesh } from '../rendering/preview';
import { MAX_PUBLICATION_BYTES, MAX_PUBLICATION_MESH_BYTES, PUBLICATION_LIMITATIONS } from './types';
import type { PublicationApproval, PublishedGarmentPackage } from './types';

const ajv = new Ajv({ allErrors: false, strict: true });
addFormats(ajv);
const validateSchema = ajv.compile(schema);
function safeName(value: string, label: string): string {
  if (value !== value.trim() || !value.length || value.length > 100 || /[\u0000-\u001f\u007f]/u.test(value)) throw new TypeError(`${label} must be a trimmed, nonempty name without control characters.`);
  return value;
}
export function referencePlacement(heightM: number): number[] {
  return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, heightM * 1.5 / 1.8, 0.055, 1];
}

export async function validatePublishedGarment(input: unknown, library: Library): Promise<PublishedGarmentPackage> {
  if (utf8Length(JSON.stringify(input)) > MAX_PUBLICATION_BYTES) throw new TypeError('Consumer publication exceeds the 8 MiB limit.');
  if (!validateSchema(input)) throw new TypeError(`Unsupported consumer publication: ${ajv.errorsText(validateSchema.errors, { separator: '; ' })}`);
  const record = input as PublishedGarmentPackage;
  safeName(record.brand.name, 'Brand'); safeName(record.product.name, 'Product'); safeName(record.size.label, 'Size');
  if (record.approval.notice !== record.approval.notice.trim() || /[\u0000-\u001f\u007f]/u.test(record.approval.notice)) throw new TypeError('The rights declaration contains unsupported text.');
  if (Date.parse(record.approval.approvedAt) > Date.parse(record.createdAt)) throw new TypeError('Approval cannot occur after the publication timestamp.');
  const model = library.catalog.fitModels.find(item => item.id === record.reference.modelRevisionId);
  if (!model || record.reference.name !== model.name || record.reference.poseId !== model.poseId || record.reference.heightM !== model.heightM
    || record.reference.sourceSha256 !== model.source.sha256) throw new TypeError('The publication requires an unsupported reference model or pose.');
  const { body, shorts } = validateModelInput(model, library.meshes);
  const [bodyHash, shortsHash] = await Promise.all([surfaceSha256(body.mesh), surfaceSha256(shorts.mesh)]);
  if (bodyHash !== record.reference.bodySurfaceSha256 || shortsHash !== record.reference.baseGarmentSurfaceSha256) throw new TypeError('Reference geometry does not match the maintained model.');
  const placement = referencePlacement(model.heightM);
  if (record.garmentToReference.some((value, index) => Math.abs(value - placement[index]) > 1e-9)) throw new TypeError('Only the declared rigid reference placement is supported; garment scaling is not permitted.');
  const data = record.geometry.data;
  if (utf8Length(data) !== record.geometry.byteLength || record.geometry.byteLength > MAX_PUBLICATION_MESH_BYTES
    || await sha256Text(data) !== record.geometry.sha256) throw new TypeError('Published geometry content hash or byte length does not match.');
  let mesh: MeshData;
  try { mesh = admitExchangeMesh(JSON.parse(data)); }
  catch (cause) { throw new TypeError(`Published garment geometry is invalid: ${cause instanceof Error ? cause.message : 'unsupported mesh'}`); }
  if (record.geometry.vertexCount !== mesh.positions.length / 3 || record.geometry.indexCount !== mesh.indices.length
    || await surfaceSha256(mesh) !== record.geometry.surfaceSha256) throw new TypeError('Published geometry surface identity or counts do not match.');
  if (record.preview.limitations.length !== PUBLICATION_LIMITATIONS.length || PUBLICATION_LIMITATIONS.some(text => !record.preview.limitations.includes(text))) throw new TypeError('Required preview limitations are missing.');
  return record;
}

/** Produces only approved visible geometry and minimal public identities, never authoring state. */
export async function createPublishedGarment(library: Library, revision: ParametricGarmentRevision, sizeId: string, modelId: string, approval: PublicationApproval): Promise<PublishedGarmentPackage> {
  if (!approval.approved) throw new TypeError('Explicit approval is required for this exact revision and size.');
  validateParametricRevision(revision);
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  const pattern = revision.development.patterns.find(item => item.sizeId === sizeId);
  const model = library.catalog.fitModels.find(item => item.id === modelId);
  if (!size || !pattern || !model) throw new TypeError('The selected saved revision, size or reference model is unavailable.');
  const { body, shorts } = validateModelInput(model, library.meshes);
  const derived = generateGarmentMesh(size.specification, pattern);
  admitDerivedGarmentMesh(derived, size.specification, pattern);
  const data = JSON.stringify(derived.mesh);
  // Hash the serialized numerical representation used by both consumers.
  const mesh = JSON.parse(data) as MeshData;
  const [assetHash, surfaceHash, bodyHash, shortsHash] = await Promise.all([
    sha256Text(data), surfaceSha256(mesh), surfaceSha256(body.mesh), surfaceSha256(shorts.mesh),
  ]);
  const record: PublishedGarmentPackage = {
    format: 'onyou-published-garment', schemaVersion: 1, id: approval.publicationId,
    createdAt: approval.approvedAt, producer: PRODUCER,
    brand: { id: approval.brandId, name: approval.brandName },
    product: { id: revision.garmentId, name: approval.productName, garmentRevisionId: revision.id },
    size: { id: size.id, label: size.label, specificationRevisionId: size.specification.revisionId },
    approval: { approved: true, approvedAt: approval.approvedAt, rights: 'publisher-declared-local-preview', notice: approval.rightsNotice },
    coordinates: { units: 'm', handedness: 'right', up: '+Y', front: '+Z', winding: 'counter-clockwise', matrixOrder: 'column-major', frameId: 'onyou-y-up-m', garmentOrigin: 'high-shoulder' },
    geometry: { id: approval.assetId, format: 'onyou-mesh-v1', byteLength: utf8Length(data), sha256: assetHash, surfaceSha256: surfaceHash, vertexCount: mesh.positions.length / 3, indexCount: mesh.indices.length, data },
    reference: { modelRevisionId: model.id, name: model.name, poseId: model.poseId, heightM: model.heightM, sourceSha256: model.source.sha256, bodySurfaceSha256: bodyHash, baseGarmentSurfaceSha256: shortsHash },
    garmentToReference: referencePlacement(model.heightM), visualMaterial: { color: revision.visualMaterial.color },
    preview: { kind: 'illustrative', adapter: 'parametric-preview-v1', limitations: [...PUBLICATION_LIMITATIONS] },
    templateSource: { id: PARAMETRIC_TEMPLATE_ID, version: '2.0.0', sha256: PARAMETRIC_TEMPLATE_SOURCE.sha256, license: 'CC0-1.0', notice: 'CC0 applies to the original On You authored template source only, not to the publisher\'s garment design or rights declaration. ' + PARAMETRIC_TEMPLATE_SOURCE.notice },
  };
  return validatePublishedGarment(record, library);
}

export async function publishedGarmentBlob(record: PublishedGarmentPackage, library: Library): Promise<Blob> {
  await validatePublishedGarment(record, library);
  return new Blob([JSON.stringify(record)], { type: 'application/json' });
}
export async function readPublishedGarment(file: Blob, library: Library): Promise<PublishedGarmentPackage> {
  if (file.size > MAX_PUBLICATION_BYTES) throw new TypeError('Consumer publication exceeds the 8 MiB limit.');
  let input: unknown;
  try { input = JSON.parse(await file.text()); } catch { throw new TypeError('This file is not a supported JSON consumer publication.'); }
  return validatePublishedGarment(input, library);
}

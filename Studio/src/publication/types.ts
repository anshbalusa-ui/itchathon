import type { UUID } from '../domain/types';

export interface PublishedGarmentPackage {
  format: 'onyou-published-garment';
  schemaVersion: 1;
  id: UUID;
  createdAt: string;
  producer: { name: 'On You Studio'; version: '0.1.0' };
  brand: { id: UUID; name: string };
  product: { id: UUID; name: string; garmentRevisionId: UUID };
  size: { id: UUID; label: string; specificationRevisionId: UUID };
  approval: { approved: true; approvedAt: string; rights: 'publisher-declared-local-preview'; notice: string };
  coordinates: { units: 'm'; handedness: 'right'; up: '+Y'; front: '+Z'; winding: 'counter-clockwise'; matrixOrder: 'column-major'; frameId: 'onyou-y-up-m'; garmentOrigin: 'high-shoulder' };
  geometry: { id: UUID; format: 'onyou-mesh-v1'; byteLength: number; sha256: string; surfaceSha256: string; vertexCount: number; indexCount: number; data: string };
  reference: { modelRevisionId: UUID; name: string; poseId: 'authored-standing-v1'; heightM: number; sourceSha256: string; bodySurfaceSha256: string; baseGarmentSurfaceSha256: string };
  garmentToReference: number[];
  visualMaterial: { color: string };
  preview: { kind: 'illustrative'; adapter: 'parametric-preview-v1'; limitations: string[] };
  templateSource: { id: '8f014f10-1f76-4af7-a327-b2316f9c2f1a'; version: '2.0.0'; sha256: string; license: 'CC0-1.0'; notice: string };
}

export interface PublicationApproval {
  publicationId: UUID;
  assetId: UUID;
  approvedAt: string;
  approved: boolean;
  brandId: UUID;
  brandName: string;
  productName: string;
  rightsNotice: string;
}

export const PUBLICATION_LIMITATIONS = [
  'Illustrative geometry; not cloth simulation or a fit prediction.',
  'Only the bundled authored reference pose is supported; personal-scan placement is unavailable.',
  'Body intersections may occur. No sizing recommendation or production validation.',
  'Rights are declared by the publisher, not independently verified.',
] as const;
export const MAX_PUBLICATION_BYTES = 8 * 1024 * 1024;
export const MAX_PUBLICATION_MESH_BYTES = 3 * 1024 * 1024;

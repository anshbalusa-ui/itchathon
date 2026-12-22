import type { MeshData, ParametricGarmentRevision } from './types';
import type { SimulationInput, SimulationResult, SimulationRun } from '../simulation';
import type { ClothKind, ClothResult } from '../simulation/cloth';

type Inspection = { sourceKey: string; input: SimulationInput; mesh: MeshData };
export type ExperimentalInspection = Inspection & (
  | { kind: 'contact-component'; run: SimulationRun; result: SimulationResult; pieceId: string }
  | { kind: ClothKind; run: ClothResult }
);

export function experimentSourceKey(revision: ParametricGarmentRevision, sizeId: string, modelId: string): string {
  // Draft edits can share the same revision ID; bind actual authoring content.
  return JSON.stringify([revision.garmentId, revision.id, revision.name, revision.visualMaterial.color, revision.development, sizeId, modelId]);
}

export function inspectionTitle(kind: ExperimentalInspection['kind']): string {
  switch (kind) {
    case 'contact-component': return 'Experimental contact component';
    case 'deformable-coupon': return 'Deformable material coupon';
    case 'stitched-panels': return 'Stitched-panel experiment';
  }
}

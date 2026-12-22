import type { MeshData } from './types';

const encoder = new TextEncoder();
const prefix = encoder.encode('onyou-surface-v1\0');
export const MAX_EXCHANGE_VERTICES = 50_000;
export const MAX_EXCHANGE_INDICES = 300_000;

export function admitExchangeMesh(input: unknown): MeshData {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw new TypeError('A supported indexed mesh is required.');
  const mesh = input as Partial<MeshData>;
  if (Object.keys(mesh).sort().join(',') !== 'format,indices,normals,positions' || mesh.format !== 'onyou-mesh-v1'
    || !Array.isArray(mesh.positions) || !Array.isArray(mesh.normals) || !Array.isArray(mesh.indices)) throw new TypeError('Unsupported mesh fields or format.');
  const { positions, normals, indices } = mesh;
  const count = positions.length / 3;
  if (!Number.isInteger(count) || count < 3 || count > MAX_EXCHANGE_VERTICES || normals.length !== positions.length
    || indices.length < 3 || indices.length > MAX_EXCHANGE_INDICES || indices.length % 3 !== 0) throw new TypeError('Mesh resource counts are unsupported.');
  const minimum = [Infinity, Infinity, Infinity], maximum = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < positions.length; i += 3) {
    for (let axis = 0; axis < 3; axis++) {
      const coordinate = positions[i + axis], normal = normals[i + axis];
      if (!Number.isFinite(coordinate) || Math.abs(coordinate) > 10 || !Number.isFinite(normal)) throw new TypeError('Mesh coordinates or normals are not finite canonical meters.');
      minimum[axis] = Math.min(minimum[axis], coordinate); maximum[axis] = Math.max(maximum[axis], coordinate);
    }
    if (Math.abs(Math.hypot(normals[i], normals[i + 1], normals[i + 2]) - 1) > 0.02) throw new TypeError('Mesh normals must be unit vectors.');
  }
  if (Math.max(maximum[0] - minimum[0], maximum[1] - minimum[1], maximum[2] - minimum[2]) > 3) throw new TypeError('Mesh bounds exceed the supported garment/reference extent.');
  const used = new Uint8Array(count), edges = new Map<number, number>();
  for (let offset = 0; offset < indices.length; offset += 3) {
    const a = indices[offset], b = indices[offset + 1], c = indices[offset + 2];
    if (!Number.isInteger(a) || a < 0 || a >= count || !Number.isInteger(b) || b < 0 || b >= count || !Number.isInteger(c) || c < 0 || c >= count || a === b || b === c || c === a) throw new TypeError('Mesh indices are invalid.');
    used[a] = used[b] = used[c] = 1;
    // SceneKit and WebGL consume Float32 positions. Reject triangles that collapse
    // there, even if the original JSON doubles form a nondegenerate face.
    const ax = Math.fround(positions[a * 3]), ay = Math.fround(positions[a * 3 + 1]), az = Math.fround(positions[a * 3 + 2]);
    const ux = Math.fround(positions[b * 3]) - ax, uy = Math.fround(positions[b * 3 + 1]) - ay, uz = Math.fround(positions[b * 3 + 2]) - az;
    const vx = Math.fround(positions[c * 3]) - ax, vy = Math.fround(positions[c * 3 + 1]) - ay, vz = Math.fround(positions[c * 3 + 2]) - az;
    if (Math.hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx) < 1e-12) throw new TypeError('Mesh contains a degenerate triangle.');
    for (let side = 0; side < 3; side++) {
      const first = indices[offset + side], second = indices[offset + (side + 1) % 3];
      const key = Math.min(first, second) * count + Math.max(first, second), direction = first < second ? 1 : 2, previous = edges.get(key) ?? 0;
      if (previous === 3 || (previous & direction) !== 0) throw new TypeError('Mesh winding or edge topology is inconsistent.');
      edges.set(key, previous | direction);
    }
  }
  if (used.some(value => value === 0)) throw new TypeError('Mesh contains unreferenced vertices.');
  return mesh as MeshData;
}

async function digest(bytes: Uint8Array<ArrayBuffer>): Promise<string> {
  const result = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  let hex = '';
  for (const byte of result) hex += byte.toString(16).padStart(2, '0');
  return hex;
}

export function utf8Length(text: string): number { return encoder.encode(text).byteLength; }
export function sha256Text(text: string): Promise<string> { return digest(encoder.encode(text)); }

/** Canonical surface, not material/shading identity. Signed Float32 zero is +0. */
export function surfaceBytes(mesh: MeshData): Uint8Array<ArrayBuffer> {
  const bytes = new Uint8Array(prefix.length + 8 + (mesh.positions.length + mesh.indices.length) * 4);
  bytes.set(prefix);
  const view = new DataView(bytes.buffer);
  let offset = prefix.length;
  view.setUint32(offset, mesh.positions.length / 3, true); offset += 4;
  view.setUint32(offset, mesh.indices.length, true); offset += 4;
  for (const coordinate of mesh.positions) {
    const rounded = Math.fround(coordinate);
    view.setFloat32(offset, rounded === 0 ? 0 : rounded, true); offset += 4;
  }
  for (const index of mesh.indices) { view.setUint32(offset, index, true); offset += 4; }
  return bytes;
}
export function surfaceSha256(mesh: MeshData): Promise<string> { return digest(surfaceBytes(mesh)); }

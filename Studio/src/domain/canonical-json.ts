// RFC 8785 ordering and ECMAScript number serialization for validated JSON records.
export function canonicalJSON(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonicalJSON).join(',')}]`;
  if (value !== null && typeof value === 'object') {
    const object = value as Record<string, unknown>;
    return `{${Object.keys(object).sort().map(key => `${JSON.stringify(key)}:${canonicalJSON(object[key])}`).join(',')}}`;
  }
  if (typeof value === 'number' && !Number.isFinite(value)) throw new TypeError('Canonical JSON numbers must be finite.');
  const encoded = JSON.stringify(value);
  if (encoded === undefined) throw new TypeError('Canonical JSON contains a non-JSON value.');
  return encoded;
}

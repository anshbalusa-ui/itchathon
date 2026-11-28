import { useEffect, useRef, useState } from 'react';
import type { Library, ParametricGarmentRevision } from '../domain/types';
import { createPublishedGarment, publishedGarmentBlob } from '../publication/packages';

const PROFILE_KEY = 'onyou-local-publisher-v1';
interface Profile { id: string; name: string }
function initialProfile(): Profile {
  try {
    const raw = localStorage.getItem(PROFILE_KEY);
    if (raw) { const value = JSON.parse(raw) as Partial<Profile>; if (typeof value.id === 'string' && typeof value.name === 'string') return { id: value.id, name: value.name }; }
  } catch { /* A real write is required before export; failure is reported there. */ }
  return { id: crypto.randomUUID(), name: '' };
}
const DEFAULT_NOTICE = 'Publisher-declared permission for local illustrative preview only. Ownership has not been independently verified.';

export function PublicationPanel({ library, revision, sizeId, modelId, unsaved, disabled, onDownload }: {
  library: Library; revision: ParametricGarmentRevision; sizeId: string; modelId: string; unsaved: boolean; disabled: boolean;
  onDownload: (blob: Blob, filename: string) => void;
}) {
  const [profile, setProfile] = useState(initialProfile);
  const [productName, setProductName] = useState(revision.name);
  const [notice, setNotice] = useState(DEFAULT_NOTICE);
  const [approved, setApproved] = useState(false);
  const [exporting, setExporting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [receipt, setReceipt] = useState<string | null>(null);
  const mounted = useRef(true);
  const key = `${revision.id}:${sizeId}:${modelId}:${unsaved}`;
  const current = useRef(key); current.current = key;
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  const model = library.catalog.fitModels.find(item => item.id === modelId);
  useEffect(() => { mounted.current = true; return () => { mounted.current = false; }; }, []);
  useEffect(() => { setApproved(false); setReceipt(null); }, [key]);
  useEffect(() => { setProductName(revision.name); }, [revision.id]);
  function changeProfile(update: Partial<Profile>) { setProfile(previous => ({ ...previous, ...update })); setApproved(false); setReceipt(null); }
  async function exportPreview() {
    if (disabled || unsaved || exporting || !approved || !size || !model) return;
    const source = key;
    setExporting(true); setError(null); setReceipt(null);
    try {
      const record = await createPublishedGarment(library, revision, sizeId, modelId, {
        publicationId: crypto.randomUUID(), assetId: crypto.randomUUID(), approvedAt: new Date().toISOString(), approved,
        brandId: profile.id.trim(), brandName: profile.name.trim(), productName: productName.trim(), rightsNotice: notice.trim(),
      });
      const blob = await publishedGarmentBlob(record, library);
      if (!mounted.current || source !== current.current) throw new Error('The design or preview selection changed. Review and approve the saved snapshot again.');
      try { localStorage.setItem(PROFILE_KEY, JSON.stringify({ id: record.brand.id, name: record.brand.name })); }
      catch { throw new Error('Brand identity could not be saved in this browser. Free local storage or allow browser storage, then retry. No package was exported.'); }
      const name = record.product.name.replace(/[^a-z0-9_-]+/gi, '-').slice(0, 50) || 'garment';
      const label = record.size.label.replace(/[^a-z0-9_-]+/gi, '-').slice(0, 25) || 'size';
      onDownload(blob, `${name}-${label}-${record.product.garmentRevisionId.slice(0, 8)}.onyougarment`);
      setReceipt(`Consumer preview download started: ${record.product.name} · ${record.size.label} · ${record.product.garmentRevisionId.slice(0, 8)}. No upload occurred.`);
      setApproved(false);
    } catch (cause) { if (mounted.current) setError(cause instanceof Error ? cause.message : 'Publication failed. Your private project is unchanged.'); }
    finally { if (mounted.current) setExporting(false); }
  }
  const blocked = disabled || exporting;
  return <section className="publication-panel" aria-label="Consumer preview publication">
    <div className="section-heading"><div><h3>Export a consumer preview</h3><p>One saved garment revision and size, for the native On You app. This is a local file export, not marketplace publishing.</p></div><span className="revision-badge">Illustrative only</span></div>
    <dl className="publication-snapshot"><div><dt>Garment</dt><dd>{revision.name}</dd></div><div><dt>Revision</dt><dd><code>{revision.id}</code></dd></div><div><dt>Size</dt><dd>{size?.label ?? 'Unavailable'}</dd></div><div><dt>Reference</dt><dd>{model?.name ?? 'Unavailable'} · authored standing pose</dd></div></dl>
    {unsaved && <p className="inline-warning" role="status">Save project before approving publication. Unsaved specifications or preview selections are not exported.</p>}
    <div className="publication-fields">
      <label>Brand name<input aria-label="Publication brand name" maxLength={100} value={profile.name} onChange={event => changeProfile({ name: event.target.value })} disabled={blocked} /></label>
      <label>Brand ID<input aria-label="Publication brand ID" value={profile.id} onChange={event => changeProfile({ id: event.target.value })} disabled={blocked} spellCheck={false} /></label>
      <label>Public product name<input aria-label="Publication product name" maxLength={100} value={productName} onChange={event => { setProductName(event.target.value); setApproved(false); setReceipt(null); }} disabled={blocked} /></label>
    </div>
    <p className="field-note">Brand identity is stored only in this browser and included in your export. Keep the same Brand ID across your projects; it is not a verified account.</p>
    <label>Rights declaration<textarea aria-label="Publication rights declaration" maxLength={2000} value={notice} onChange={event => { setNotice(event.target.value); setApproved(false); setReceipt(null); }} disabled={blocked} rows={2} /></label>
    <div className="scope-note"><strong>Included / excluded</strong><p>Includes the selected garment mesh, public product/size/revision IDs, visual color, rights declaration and compatible nonpersonal reference identity. Private pattern pieces, measurements, tolerances, grading, other sizes and design history are excluded. Original template CC0 rights do not make your design CC0.</p><p>Body intersections are possible. No cloth simulation, fit recommendation or personal-scan placement is supported.</p></div>
    <label className="approval-check"><input type="checkbox" aria-label="Approve this consumer preview publication" checked={approved} disabled={blocked || unsaved} onChange={event => setApproved(event.target.checked)} />I approve this exact saved revision and size and declare permission to distribute its preview geometry for local viewing.</label>
    {error && <p className="inline-error" role="alert">{error}</p>}
    {receipt && <p className="inline-success" role="status">{receipt}</p>}
    <button className="primary" type="button" disabled={blocked || unsaved || !approved || !size || !model} onClick={() => void exportPreview()}>{exporting ? 'Preparing approved package…' : 'Export consumer preview'}</button>
  </section>;
}

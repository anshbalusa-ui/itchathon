import { useEffect, useRef, useState } from 'react';
import type { GarmentRevision, Library, ParametricGarmentRevision } from '../domain/types';
import { GarmentViewer } from './GarmentViewer';
import {
  DISCOVERY_FIT_MODEL_ID, createDiscoveryPublication, discoveryBlob, readDiscoveryRecord,
  verifyStoredDiscovery, withdrawDiscoveryPublication,
} from '../publication/discovery';
import type { DiscoveryPublication } from '../publication/discovery';

const collectionKey = 'onyou-local-discovery-v1';
const draftKey = (id: string) => `onyou-local-discovery-draft-v1:${id}`;
interface Collection { brandID: string; brandName: string; brandDescription: string; listings: DiscoveryPublication[] }
interface Draft {
  selectedID: string; revisionID: string; sizeID: string; brandName: string; brandDescription: string;
  productName: string; description: string; productURL: string;
}

function loadCollection(): { collection: Collection; raw: string | null; error: string | null } {
  const empty: Collection = { brandID: crypto.randomUUID(), brandName: '', brandDescription: '', listings: [] };
  try {
    const raw = localStorage.getItem(collectionKey);
    if (!raw) return { collection: empty, raw, error: null };
    const value = JSON.parse(raw) as Partial<Collection> | null;
    if (!value || typeof value.brandID !== 'string' || typeof value.brandName !== 'string'
        || typeof value.brandDescription !== 'string' || !Array.isArray(value.listings)) throw new Error('Invalid collection');
    const listings = value.listings.map(readDiscoveryRecord);
    if (new Set(listings.map(item => item.id)).size !== listings.length
        || listings.some(item => item.listing.brandID !== value.brandID)) throw new Error('Invalid listing identities');
    return { collection: { brandID: value.brandID, brandName: value.brandName, brandDescription: value.brandDescription, listings }, raw, error: null };
  } catch {
    return { collection: empty, raw: null, error: 'The saved discovery collection could not be opened. Nothing has been replaced.' };
  }
}
function loadDraft(garmentID: string, defaults: Draft): Draft {
  try {
    const saved = JSON.parse(localStorage.getItem(draftKey(garmentID)) ?? 'null') as Partial<Draft> | null;
    if (saved && Object.keys(defaults).every(key => typeof saved[key as keyof Draft] === 'string')) return saved as Draft;
  } catch { /* Draft storage is independent of the approved collection. */ }
  return defaults;
}

export function DiscoveryPanel({ library, current, history, initialSizeID, unsaved, disabled, onDownload }: {
  library: Library; current: ParametricGarmentRevision; history: GarmentRevision[]; initialSizeID: string;
  unsaved: boolean; disabled: boolean; onDownload: (blob: Blob, filename: string) => void;
}) {
  const [saved, setSaved] = useState(loadCollection);
  const { collection } = saved;
  const defaultDraft = (): Draft => ({
    selectedID: '', revisionID: current.id, sizeID: initialSizeID, brandName: collection.brandName,
    brandDescription: collection.brandDescription, productName: current.name, description: '', productURL: '',
  });
  const [draft, setDraft] = useState(() => loadDraft(current.garmentId, defaultDraft()));
  const [approvedKey, setApprovedKey] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [receipt, setReceipt] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const revisions = history.filter((item): item is ParametricGarmentRevision => item.schemaVersion === 2 && item.garmentId === current.garmentId);
  const revision = revisions.find(item => item.id === draft.revisionID) ?? current;
  const records = collection.listings.filter(item => item.listing.productID === current.garmentId);
  const selected = records.find(item => item.id === draft.selectedID);
  const sizes = revision.development.sizeSet.sizes;
  const size = selected ? sizes.find(item => item.id === selected.listing.sizeID)
    : sizes.find(item => item.id === draft.sizeID) ?? sizes.find(item => item.id === revision.development.sizeSet.baseSizeId);
  const reference = library.catalog.fitModels.find(item => item.id === DISCOVERY_FIT_MODEL_ID);
  const sourceKey = JSON.stringify([draft, revision.id, size?.id, selected?.revision, unsaved]);
  const liveKey = useRef<string | null>(sourceKey);
  liveKey.current = sourceKey;
  useEffect(() => { liveKey.current = sourceKey; return () => { liveKey.current = null; }; }, [sourceKey]);
  useEffect(() => {
    try { localStorage.setItem(draftKey(current.garmentId), JSON.stringify(draft)); }
    catch { setError('This draft could not be saved in this browser. Approved listings are unchanged.'); }
  }, [current.garmentId, draft]);

  const blocked = busy || disabled || !!saved.error;
  const canApprove = !blocked && !unsaved && !!size && !!reference;
  const approved = approvedKey === sourceKey;

  function update(patch: Partial<Draft>) {
    setDraft(value => ({ ...value, ...patch }));
    setApprovedKey(null); setError(null); setReceipt(null);
  }
  function select(id: string) {
    const publication = records.find(item => item.id === id);
    if (!publication) { update(defaultDraft()); return; }
    const fields = publication.listing;
    update({ selectedID: id, sizeID: fields.sizeID, brandName: fields.brandName, brandDescription: fields.brandDescription,
      productName: fields.productName, description: fields.description, productURL: fields.productURL ?? '' });
  }
  function persist(publication: DiscoveryPublication) {
    const next = { brandID: collection.brandID, brandName: publication.listing.brandName, brandDescription: publication.listing.brandDescription,
      listings: [...collection.listings.filter(item => item.id !== publication.id), publication] };
    if (localStorage.getItem(collectionKey) !== saved.raw) throw new TypeError('The collection changed in another tab. Reopen Discover listings before saving.');
    const raw = JSON.stringify(next);
    localStorage.setItem(collectionKey, raw);
    setSaved({ collection: next, raw, error: null });
  }
  function download(publication: DiscoveryPublication, blob: Blob) {
    onDownload(blob, `${publication.id.slice(0, 8)}-r${publication.revision}${publication.status === 'withdrawn' ? '-withdrawn' : ''}.onyoudiscovery`);
  }
  async function approveAndExport() {
    if (!canApprove || !approved || !size) return;
    setBusy(true); setError(null); setReceipt(null);
    try {
      const publication = await createDiscoveryPublication(library, revision, size.id, {
        brandID: collection.brandID, brandName: draft.brandName, brandDescription: draft.brandDescription,
        productID: revision.garmentId, productName: draft.productName, description: draft.description,
        productURL: draft.productURL || null, sizeID: size.id, sizeLabel: size.label,
      }, selected?.id ?? crypto.randomUUID(), (selected?.revision ?? 0) + 1, approved);
      if (liveKey.current === null) return;
      if (liveKey.current !== sourceKey) throw new Error('The saved revision or draft changed. Review and approve it again.');
      const blob = discoveryBlob(publication);
      persist(publication);
      setDraft(value => ({ ...value, selectedID: publication.id }));
      setApprovedKey(null);
      download(publication, blob);
      setReceipt(`Approved and exported · revision ${publication.revision} · ${publication.listing.productName}.`);
    } catch (cause) {
      if (liveKey.current !== null) setError(cause instanceof Error ? cause.message : 'The listing could not be saved.');
    } finally { if (liveKey.current !== null) setBusy(false); }
  }
  async function exportSaved() {
    if (!selected || blocked) return;
    setBusy(true); setError(null); setReceipt(null);
    try {
      await verifyStoredDiscovery(selected, library);
      if (liveKey.current === null) return;
      download(selected, discoveryBlob(selected));
      setReceipt(`Exported saved ${selected.status} revision ${selected.revision}. Draft edits were not included.`);
    } catch (cause) {
      if (liveKey.current !== null) setError(cause instanceof Error ? cause.message : 'The saved listing could not be exported.');
    } finally { if (liveKey.current !== null) setBusy(false); }
  }
  function withdraw() {
    if (!selected || blocked) return;
    setError(null); setReceipt(null);
    try {
      const publication = withdrawDiscoveryPublication(selected);
      const blob = discoveryBlob(publication);
      persist(publication);
      setApprovedKey(null);
      download(publication, blob);
      setReceipt(`Withdrawal exported · revision ${publication.revision}. Import it on each device to remove the piece from Explore.`);
    } catch (cause) { setError(cause instanceof Error ? cause.message : 'The withdrawal could not be saved.'); }
  }

  return <section className="discovery-panel" aria-label="Local discovery collection">
    <div className="section-heading"><div><p className="eyebrow">Distribution</p><h3>Local Discovery collection</h3><p>Choose a saved design, review the consumer preview, and send an approved file. Nothing is uploaded.</p></div><span className="revision-badge">On this browser</span></div>
    <div className="discovery-actions">
      <label>Collection listing<select value={selected?.id ?? ''} disabled={blocked} onChange={event => select(event.target.value)}>
        <option value="">New listing</option>{records.map(item => <option key={item.id} value={item.id}>{item.listing.productName} · r{item.revision} · {item.status}</option>)}
      </select></label>
      <button type="button" onClick={() => select('')} disabled={blocked || !selected}>New listing</button>
    </div>
    {selected && <p className="field-note">Listing <code>{selected.id}</code> · saved revision {selected.revision} · {selected.status}</p>}
    <div className="discovery-fields">
      <label>Saved garment revision<select value={revision.id} disabled={blocked} onChange={event => update({ revisionID: event.target.value })}>
        {revisions.map((item, index) => <option key={item.id} value={item.id}>Revision {index + 1} · {item.name} · {item.id.slice(0, 8)}</option>)}
      </select></label>
      <label>Published size<select value={size?.id ?? ''} disabled={blocked || !!selected} onChange={event => update({ sizeID: event.target.value })}>
        {!size && <option value="">Not available in this revision</option>}{sizes.map(item => <option key={item.id} value={item.id}>{item.label}</option>)}
      </select></label>
      <label>Public brand name<input aria-label="Discovery brand name" maxLength={100} value={draft.brandName} onChange={event => update({ brandName: event.target.value })} disabled={blocked} /></label>
      <label>Public brand description<textarea aria-label="Discovery brand description" maxLength={2000} rows={2} value={draft.brandDescription} onChange={event => update({ brandDescription: event.target.value })} disabled={blocked} /></label>
      <label>Product name<input aria-label="Discovery product name" maxLength={100} value={draft.productName} onChange={event => update({ productName: event.target.value })} disabled={blocked} /></label>
      <label>Product description<textarea aria-label="Discovery product description" maxLength={2000} rows={2} value={draft.description} onChange={event => update({ description: event.target.value })} disabled={blocked} /></label>
      <label>Product link (optional HTTPS)<input aria-label="Discovery product link" type="url" maxLength={2048} placeholder="https://example.com/product" value={draft.productURL} onChange={event => update({ productURL: event.target.value })} disabled={blocked} /></label>
    </div>
    {unsaved && <p className="inline-warning" role="status">Save the project before approving a distribution revision. The preview uses saved geometry only.</p>}
    {!size && <p className="inline-warning">The listing's size is not available in this revision. Select another saved revision, or start a new listing for another size.</p>}
    <section className="discovery-preview" aria-label="Exact consumer listing preview">
      <div className="discovery-preview-heading"><p className="eyebrow">{draft.brandName || 'Brand name'}</p><h4>{draft.productName || 'Product name'}</h4><p>{size ? `Size ${size.label} · Published preview` : 'Size unavailable'}</p></div>
      {reference && size && <GarmentViewer revision={revision} model={reference} meshes={library.meshes} selectedSizeId={size.id} consumerFraming />}
      <dl><div><dt>Description</dt><dd>{draft.description || 'No description'}</dd></div><div><dt>About the brand</dt><dd>{draft.brandDescription || 'No brand description'}</dd></div><div><dt>Product link</dt><dd>{draft.productURL || 'No link'}</dd></div><div><dt>Preview reference</dt><dd>Fit Model A · Nonpersonal · Visual preview, not verified fit</dd></div></dl>
    </section>
    <p className="field-note">The file contains only approved public metadata and the exact preview mesh. Patterns, measurements, manufacturing files and design history stay private.</p>
    <label className="approval-check"><input type="checkbox" aria-label="Approve exact discovery listing" checked={approved} disabled={!canApprove} onChange={event => setApprovedKey(event.target.checked ? sourceKey : null)} />I approve this exact saved revision, size and public listing, and have the rights to distribute it.</label>
    {(saved.error || error) && <p className="inline-error" role="alert">{saved.error ?? error}</p>}{receipt && <p className="inline-success" role="status">{receipt}</p>}
    <div className="discovery-actions">
      <button className="primary" type="button" disabled={!canApprove || !approved} onClick={() => void approveAndExport()}>{selected ? 'Approve update & export' : 'Approve listing & export'}</button>
      {selected && <button type="button" disabled={blocked} onClick={() => void exportSaved()}>Export saved {selected.status === 'withdrawn' ? 'withdrawal' : 'listing'}</button>}
      {selected?.status === 'approved' && <button type="button" disabled={blocked} onClick={withdraw}>Withdraw listing</button>}
    </div>
  </section>;
}

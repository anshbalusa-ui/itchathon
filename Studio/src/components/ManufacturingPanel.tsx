import { useMemo, useState } from 'react';
import type { ParametricGarmentRevision } from '../domain/types';
import type { DisplayUnit } from '../domain/development-types';
import { createMarker, markerSvg, type MarkerLayout } from '../patterns/marker';
import { fromDisplay, toDisplay } from '../patterns/units';
import { MarkerCanvas } from './MarkerCanvas';
import './manufacturing.css';

type Dimension = { raw: string; meters: number | null };
const MATERIALS = { main: 'Main fabric', rib: 'Rib fabric' } as const;
const INITIAL: Record<keyof typeof MATERIALS | 'spacing', Dimension> = {
  main: { raw: '145', meters: 1.45 }, rib: { raw: '45', meters: 0.45 }, spacing: { raw: '1.2', meters: 0.012 },
};

export function ManufacturingPanel({ projectId, projectName, revisionId, revisions, onDirtyChange, onDownload }: {
  projectId: string; projectName: string; revisionId: string; revisions: ParametricGarmentRevision[];
  onDirtyChange: (dirty: boolean) => void; onDownload: (blob: Blob, name: string) => void;
}) {
  const [selectedRevisionId, setSelectedRevisionId] = useState(revisionId);
  const revision = revisions.find(item => item.id === selectedRevisionId) ?? revisions.at(-1);
  const [unit, setUnit] = useState<DisplayUnit>('cm');
  const [material, setMaterial] = useState<keyof typeof MATERIALS>('main');
  const [dimensions, setDimensions] = useState(INITIAL);
  const [quantities, setQuantities] = useState<Record<string, string>>({});
  const [layout, setLayout] = useState<MarkerLayout | null>(null);
  const [error, setError] = useState<string | null>(null);
  const sizeSet = revision?.development.sizeSet;
  const countsBySize = useMemo(() => new Map(revision?.development.patterns.map(pattern => {
    const parts = { main: 0, rib: 0 };
    for (const piece of pattern.pieces) parts[piece.materialGroup] += piece.cutQuantity;
    return [pattern.sizeId, parts] as const;
  })), [revision]);
  const lines = sizeSet?.sizes.map(size => {
    const value = quantities[size.id] ?? (size.id === sizeSet.baseSizeId ? '1' : '0');
    return { size, value, quantity: value.trim() === '' ? NaN : Number(value) };
  }) ?? [];
  const totals = lines.length > 0 && lines.every(line => Number.isSafeInteger(line.quantity) && line.quantity >= 0 && line.quantity <= 120)
    ? lines.reduce((sum, { size, quantity }) => {
      const parts = countsBySize.get(size.id)!;
      sum.garments += quantity; sum.main += quantity * parts.main; sum.rib += quantity * parts.rib;
      return sum;
    }, { garments: 0, main: 0, rib: 0 }) : null;

  function invalidateOrder() {
    setLayout(null); setError(null); onDirtyChange(true);
  }
  function displayIn(next: DisplayUnit) {
    const reformatted = { ...dimensions };
    for (const key of ['main', 'rib', 'spacing'] as const) {
      const field = dimensions[key];
      if (field.meters !== null) reformatted[key] = { ...field, raw: String(Number(toDisplay(field.meters, next).toFixed(6))) };
    }
    setDimensions(reformatted); setUnit(next);
  }
  function editDimension(key: keyof typeof INITIAL, raw: string) {
    const value = Number(raw);
    setDimensions({ ...dimensions, [key]: { raw, meters: raw.trim() !== '' && Number.isFinite(value) ? fromDisplay(value, unit) : null } });
    invalidateOrder();
  }
  function generate() {
    setError(null);
    try {
      if (!revision) throw new Error('No saved parametric revision is available.');
      if (!totals?.garments) throw new Error('Enter whole garment quantities from 0 to 120 and request at least one size.');
      if (totals[material] > 120) throw new Error(`${MATERIALS[material]} needs ${totals[material]} pieces; the experimental limit is 120 per material.`);
      const usableWidthM = dimensions[material].meters, spacingM = dimensions.spacing.meters;
      if (usableWidthM === null || spacingM === null) throw new Error('Enter the usable width for the selected fabric and the spacing.');
      setLayout(createMarker(revision, { schemaVersion: 1, garmentRevisionId: revision.id, materialGroup: material, usableWidthM, spacingM,
        order: lines.filter(line => line.quantity > 0).map(line => ({ sizeId: line.size.id, quantity: line.quantity })) }));
      onDirtyChange(true);
    } catch (cause) { setError(cause instanceof Error ? cause.message : 'Could not generate this marker.'); }
  }
  function exportLayout(format: 'json' | 'svg') {
    if (!layout || !revision || layout.request.garmentRevisionId !== revision.id || (format === 'svg' && layout.status !== 'complete')) return;
    const project = { id: projectId, name: projectName };
    const contents = format === 'svg' ? markerSvg(layout, project) : JSON.stringify({
      format: 'onyou-experimental-marker-export', schemaVersion: 1, diagnosticOnly: layout.diagnosticOnly,
      project, revision: { id: revision.id, name: revision.name }, status: layout.status, layout,
    }, null, 2);
    onDownload(new Blob([contents], { type: format === 'svg' ? 'image/svg+xml' : 'application/json' }),
      `marker-${revision.id.slice(0, 8)}-${material}-${layout.status}.${format}`);
  }
  if (!revision) return null;
  const ready = layout?.request.garmentRevisionId === revision.id ? layout : null;
  return <section className="manufacturing-panel" aria-labelledby="manufacturing-title">
    <header className="manufacturing-heading">
      <div><p className="eyebrow">Experimental manufacturing</p><h2 id="manufacturing-title">Marker layout</h2><p>Uses an acknowledged saved garment revision. Unsaved design changes are not included.</p></div>
      <label>Saved revision<select value={revision.id} onChange={event => { setSelectedRevisionId(event.target.value); invalidateOrder(); }}>
        {revisions.map((item, index) => <option key={item.id} value={item.id}>Saved design {index + 1} · {item.name} · {item.id.slice(0, 8)}</option>)}
      </select></label>
    </header>
    <form className="manufacturing-controls" onSubmit={event => { event.preventDefault(); generate(); }} noValidate>
      <fieldset><legend>Fabric and spacing</legend>
        <label>Material to lay out<select value={material} onChange={event => { setMaterial(event.target.value as keyof typeof MATERIALS); invalidateOrder(); }}>
          <option value="main">Main fabric</option><option value="rib">Rib fabric</option>
        </select></label>
        <label>Marker units<select value={unit} onChange={event => displayIn(event.target.value as DisplayUnit)}><option value="cm">Centimeters</option><option value="in">Inches</option></select></label>
        {(['main', 'rib', 'spacing'] as const).map(key => <label key={key}>
          {key === 'spacing' ? 'Piece spacing' : `${MATERIALS[key]} usable width`} ({unit})
          <input type="number" inputMode="decimal" step="any" value={dimensions[key].raw} onChange={event => editDimension(key, event.target.value)} />
        </label>)}
        <p className="field-note">Enter usable width after excluding selvage. Width 10–400 cm; added spacing 0–10 cm.</p>
      </fieldset>
      <fieldset><legend>Garments by size</legend>
        <p className="field-note">Enter 0 to omit a size. This order applies separately to each material.</p>
        <div className="quantity-list">{lines.map(({ size, value }) => <label key={size.id}>{size.label}
          <input aria-label={`${size.label} quantity`} type="number" min="0" max="120" step="1" value={value} onChange={event => {
            setQuantities(current => ({ ...current, [size.id]: event.target.value })); invalidateOrder();
          }} />
        </label>)}</div>
        {totals && <p className="field-note" aria-live="polite">{totals.garments} garments requested · {totals.main} main pieces · {totals.rib} rib pieces.</p>}
        <p className="field-note">Prototype limit: 120 required pieces per material.</p>
      </fieldset>
      <button type="submit" className="primary">Generate marker</button>
    </form>
    {error && <p role="alert" className="inline-error">{error}</p>}
    {ready && <>
      <section className="marker-summary" aria-live="polite">
        <h3>{ready.status === 'complete' ? 'Complete placement' : 'Incomplete placement'}</h3>
        <p>{MATERIALS[material]} · <strong>{ready.requiredPieces}</strong> required · <strong>{ready.metrics.placedPieces}</strong> placed · <strong>{ready.unplaced.length}</strong> unplaced</p>
        <MarkerMetrics layout={ready} unit={unit} />
        {ready.status === 'incomplete' && <p className="inline-warning">Some pieces exceed usable width. This is diagnostic only; SVG export is unavailable.</p>}
      </section>
      <div className="marker-actions">
        <button onClick={() => exportLayout('json')}>Download revision-bound JSON</button>
        <button disabled={ready.status !== 'complete'} onClick={() => exportLayout('svg')}>Download 1:1 mm SVG</button>
      </div>
      <MarkerCanvas layout={ready} unit={unit} />
      <ul className="marker-limitations">{ready.limitations.map(limit => <li key={limit}>{limit}</li>)}</ul>
    </>}
  </section>;
}

function MarkerMetrics({ layout, unit }: { layout: MarkerLayout; unit: DisplayUnit }) {
  const { metrics, baseline } = layout;
  const utilization = metrics.geometricUtilizationPercent, baselineUtilization = baseline.geometricUtilizationPercent;
  const length = (meters: number) => `${toDisplay(meters, unit).toFixed(2)} ${unit}`;
  const values = [
    ['Usable width', length(layout.request.usableWidthM)], ['Used length', length(metrics.usedLengthM)],
    ['Placed polygon area', `${metrics.placedAreaM2.toFixed(3)} m²`], ['Available area', `${metrics.availableAreaM2.toFixed(3)} m²`],
    ['Geometric utilization', utilization === null ? '—' : `${utilization.toFixed(2)}%`],
    ['Baseline length', length(baseline.usedLengthM)], ['Baseline utilization', baselineUtilization === null ? '—' : `${baselineUtilization.toFixed(2)}%`],
    ['Length vs baseline', length(metrics.usedLengthM - baseline.usedLengthM)],
    ['Utilization vs baseline', utilization === null || baselineUtilization === null ? '—' : `${(utilization - baselineUtilization).toFixed(2)} percentage points`],
    ['Packing strategy', layout.method === 'first-fit-decreasing-width-shelves-v1' ? 'Width-first shelves' : 'Length-first shelves'],
  ];
  return <dl>{values.map(([label, value]) => <div key={label}><dt>{label}</dt><dd>{value}</dd></div>)}</dl>;
}

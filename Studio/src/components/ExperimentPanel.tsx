import { useEffect, useRef, useState } from 'react';
import type { ChangeEvent } from 'react';
import type { Library, ParametricGarmentRevision } from '../domain/types';
import { admitExperimentFiles, experimentSourceKey } from '../domain/experiments';
import type { ExperimentalInspection } from '../domain/experiments';
import { createSimulationInput, experimentalMaterial, simulationInputJson } from '../simulation';
import type { SimulationInput } from '../simulation';

const MAX_FILE_BYTES = 16 * 1024 * 1024;
export function ExperimentPanel({ library, revision, sizeId, modelId, unsaved, disabled, onDownload, onInspect }: {
  library: Library; revision: ParametricGarmentRevision; sizeId: string; modelId: string; unsaved: boolean; disabled: boolean;
  onDownload: (blob: Blob, filename: string) => void; onInspect: (value: ExperimentalInspection | null) => void;
}) {
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [input, setInput] = useState<SimulationInput | null>(null);
  const [inspection, setInspection] = useState<ExperimentalInspection | null>(null);
  const [inspecting, setInspecting] = useState(false);
  const [resolution, setResolution] = useState('0.04');
  const files = useRef<HTMLInputElement>(null);
  const mounted = useRef(true);
  const key = experimentSourceKey(revision, sizeId, modelId);
  const current = useRef(key); current.current = key;
  useEffect(() => { mounted.current = true; return () => { mounted.current = false; }; }, []);
  useEffect(() => { setInput(null); setInspection(null); setInspecting(false); setError(null); onInspect(null); }, [key, onInspect]);
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  async function exportInput() {
    if (disabled || unsaved || busy) return;
    const source = key;
    setBusy('Generating panel meshes'); setError(null);
    try {
      const next = await createSimulationInput(library, revision, sizeId, modelId, experimentalMaterial(), Number(resolution));
      if (!mounted.current || source !== current.current) throw new Error('The source changed. Save and prepare this snapshot again.');
      onDownload(new Blob([simulationInputJson(next)], { type: 'application/json' }), `simulation-input-${revision.id.slice(0, 8)}.json`);
      setInput(next);
    } catch (cause) { if (mounted.current) setError(cause instanceof Error ? cause.message : 'Panel preparation failed. The project is unchanged.'); }
    finally { if (mounted.current) setBusy(null); }
  }
  async function importResult(event: ChangeEvent<HTMLInputElement>) {
    const selected = Array.from(event.target.files ?? []); event.target.value = '';
    if (!selected.length || disabled || unsaved || busy) return;
    const source = key;
    setBusy('Validating offline result'); setError(null);
    try {
      if (selected.length !== 3 || selected.some(file => file.size > MAX_FILE_BYTES) || selected.reduce((sum, file) => sum + file.size, 0) > 32 * 1024 * 1024) throw new TypeError('Choose exactly three JSON files, at most 16 MiB each and 32 MiB total.');
      const records = await Promise.all(selected.map(async file => {
        try { return JSON.parse(await file.text()) as unknown; } catch { throw new TypeError(`${file.name} is not a supported JSON record.`); }
      }));
      const admitted = await admitExperimentFiles(records, library, revision, sizeId, modelId);
      if (!mounted.current || source !== current.current) throw new Error('The source changed during import. Review the current saved snapshot and retry.');
      setInput(admitted.input); setInspection(admitted); setInspecting(true); onInspect(admitted);
    } catch (cause) { if (mounted.current) setError(cause instanceof Error ? cause.message : 'This experimental result could not be admitted. The last valid project is unchanged.'); }
    finally { if (mounted.current) setBusy(null); }
  }
  function toggleInspection() {
    if (!inspection) return;
    const next = !inspecting; setInspecting(next); onInspect(next ? inspection : null);
  }
  return <section className="experiment-panel" aria-label="Offline garment simulation research">
    <div className="section-heading"><div><h3>Pattern meshes → contact experiment</h3><p>Offline research on a single unsewn panel and an authored reference. No complete T-shirt cloth solver or validated drape is available.</p></div><span className="revision-badge">Experimental</span></div>
    <p className="field-note">Saved garment {revision.id.slice(0, 8)} · size {size?.label ?? 'Unavailable'}. Inputs contain selected-size specifications, panel geometry, seam relationships and the licensed nonpersonal reference. Keep these authoring files private.</p>
    {unsaved && <p className="inline-warning" role="status">Save project before preparing or importing research files.</p>}
    <div className="experiment-actions"><label>Target panel resolution<select aria-label="Simulation panel resolution" value={resolution} onChange={event => setResolution(event.target.value)} disabled={disabled || !!busy}><option value="0.02">20 mm · finer</option><option value="0.04">40 mm</option><option value="0.06">60 mm · coarser</option></select></label><button disabled={disabled || unsaved || !!busy} onClick={() => void exportInput()}>Export simulation input</button><button disabled={disabled || unsaved || !!busy} onClick={() => files.current?.click()}>Import offline experiment files</button></div>
    <input ref={files} type="file" accept=".json,application/json" multiple className="file-input" aria-label="Import simulation input run and result" onChange={event => void importResult(event)} tabIndex={-1} />
    <p className="field-note">Run <code>Tools/GarmentSimulationFeasibility/run.py</code> offline with <code>--input &lt;input.json&gt; --output result.json</code>. Import that input plus <code>result.run.json</code> and <code>result.json</code>. A failed or unsupported run is not a simulation result.</p>
    {busy && <p role="status">{busy}…</p>}
    {error && <p className="inline-error" role="alert">{error}</p>}
    {input && <p className="field-note">Prepared {input.panels.length} panels · {input.seams.length} seam correspondences · {input.panels.reduce((sum, panel) => sum + panel.vertices.length, 0).toLocaleString()} rest vertices · input <code>{input.id}</code>. Simulation uses seam lines, not added seam allowances.</p>}
    {inspection && <div className="experimental-result" aria-label="Admitted experimental result">
      <h4>Admitted contact component · {inspection.pieceId}</h4>
      <p>{inspection.result.diagnostics.message}</p>
      <p className="field-note">Run {inspection.run.id} · {inspection.run.solver} {inspection.run.solverVersion} · material {inspection.input.material.name}. Source and geometry hashes verified. This is not an assembled garment or a material-response experiment.</p>
      <ul>{inspection.result.diagnostics.evidence.map((text, index) => <li key={index}>{text}</li>)}</ul>
      <button disabled={disabled || !!busy} onClick={toggleInspection}>{inspecting ? 'Show illustrative garment' : 'Inspect contact component'}</button>
      <p className="field-note">The 3D view uses the same reference and camera, replacing the illustrative shirt with this single panel. Choose a 3D layout to inspect it. Results stay in this session only; retain all three files to reimport after reopening.</p>
    </div>}
  </section>;
}

import { useEffect, useRef, useState } from 'react';
import type { ChangeEvent } from 'react';
import type { Library, ParametricGarmentRevision } from '../domain/types';
import { admitExperimentFiles } from '../domain/experiments';
import { experimentSourceKey, inspectionTitle, type ExperimentalInspection } from '../domain/experiment-inspection';
import { createSimulationInput, experimentalMaterial, simulationInputJson } from '../simulation';
import type { SimulationInput } from '../simulation';
import { clothProfile } from '../simulation/cloth';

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
  const blocked = useRef(false); blocked.current = unsaved || disabled;
  useEffect(() => { mounted.current = true; return () => { mounted.current = false; }; }, []);
  useEffect(() => { setInput(null); setInspection(null); setInspecting(false); setError(null); onInspect(null); }, [key, onInspect]);
  const size = revision.development.sizeSet.sizes.find(item => item.id === sizeId);
  async function exportInput() {
    if (disabled || unsaved || busy) return;
    const source = key;
    setBusy('Generating panel meshes'); setError(null);
    try {
      const next = await createSimulationInput(library, revision, sizeId, modelId, experimentalMaterial(), Number(resolution));
      if (!mounted.current || blocked.current || source !== current.current) throw new Error('The source changed. Save and prepare this snapshot again.');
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
      if ((selected.length !== 2 && selected.length !== 3) || selected.some(file => file.size > MAX_FILE_BYTES) || selected.reduce((sum, file) => sum + file.size, 0) > 32 * 1024 * 1024) throw new TypeError('Choose two JSON files for cloth, or three for IPC; at most 16 MiB each and 32 MiB total.');
      const records = await Promise.all(selected.map(async file => {
        try { return JSON.parse(await file.text()) as unknown; } catch { throw new TypeError(`${file.name} is not a supported JSON record.`); }
      }));
      const admitted = await admitExperimentFiles(records, library, revision, sizeId, modelId);
      if (!mounted.current || blocked.current || source !== current.current) throw new Error('The source changed during import. Review the current saved snapshot and retry.');
      setInput(admitted.input); setInspection(admitted); setInspecting(true); onInspect(admitted);
    } catch (cause) { if (mounted.current) setError(cause instanceof Error ? cause.message : 'This experimental result could not be admitted. The last valid project is unchanged.'); }
    finally { if (mounted.current) setBusy(null); }
  }
  function toggleInspection() {
    if (!inspection) return;
    const next = !inspecting; setInspecting(next); onInspect(next ? inspection : null);
  }
  return <section className="experiment-panel" aria-label="Offline garment simulation research">
    <div className="section-heading"><div><h3>Offline garment research</h3><p>Inspect rigid contact, a deformable coupon or a stitched side seam. No complete sewn garment or validated fit result is available.</p></div><span className="revision-badge">Experimental</span></div>
    <p className="field-note">Saved garment {revision.id.slice(0, 8)} · size {size?.label ?? 'Unavailable'} · {library.catalog.fitModels.find(model => model.id === modelId)?.name}. Inputs contain private specifications, pattern meshes and the authored reference. Keep them separate from consumer packages.</p>
    {unsaved && <p className="inline-warning" role="status">Save project before preparing or importing research files.</p>}
    <div className="experiment-actions"><label>Target panel resolution<select aria-label="Simulation panel resolution" value={resolution} onChange={event => setResolution(event.target.value)} disabled={disabled || !!busy}><option value="0.02">20 mm · finer</option><option value="0.04">40 mm</option><option value="0.06">60 mm</option><option value="0.08">80 mm · coarser</option></select></label><button disabled={disabled || unsaved || !!busy} onClick={() => void exportInput()}>Export simulation input</button><button disabled={disabled || unsaved || !!busy} onClick={() => files.current?.click()}>Import offline experiment files</button></div>
    <input ref={files} type="file" accept=".json,application/json" multiple className="file-input" aria-label="Import research records" onChange={event => void importResult(event)} tabIndex={-1} />
    <details>
      <summary>Offline runner instructions</summary>
      <p className="field-note"><strong>Rigid contact:</strong> run <code>Tools/GarmentSimulationFeasibility/run.py --input input.json --output result.json</code>. Import the input, <code>result.run.json</code> and <code>result.json</code>.</p>
      <p className="field-note"><strong>Deformable:</strong> install <code>requirements-cloth.txt</code> from the research tool folder, then run <code>Tools/GarmentSimulationFeasibility/cloth.py --kind deformable-coupon --input input.json --output cloth.json</code> with Python. For <code>stitched-panels</code>, choose the 60 mm export for the initial authored size. Import the exact input and <code>cloth.json</code>. Failed and unsupported runs have no preview.</p>
    </details>
    {busy && <p role="status">{busy}…</p>}
    {error && <p className="inline-error" role="alert">{error}</p>}
    {input && <p className="field-note">Prepared {input.panels.length} panels · {input.seams.length} seam correspondences · {input.panels.reduce((sum, panel) => sum + panel.vertices.length, 0).toLocaleString()} rest vertices · input <code>{input.id}</code>. Simulation uses seam lines, not added seam allowances.</p>}
    {inspection && <div className="experimental-result" aria-label="Admitted experimental result">
      <h4>Admitted {inspectionTitle(inspection.kind).toLowerCase()}</h4>
      {inspection.kind === 'contact-component' ? <>
        <p>{inspection.result.diagnostics.message}</p>
        <p className="field-note">Run {inspection.run.id} · {inspection.run.solver} {inspection.run.solverVersion} · material {inspection.input.material.name} (not consumed). Source and geometry hashes verified.</p>
        <ul>{inspection.result.diagnostics.evidence.map((text, index) => <li key={index}>{text}</li>)}</ul>
      </> : <>
        <p>{inspection.kind === 'deformable-coupon' ? 'Authored rectangular coupon, with bending and stretch enabled; not a cut garment piece.' : 'Two actual rest panels joined at the right side only, with membrane stretch and no bending. The solver does not model self-contact or other sewn seams.'} The fitting model identifies the source snapshot; contact is with the bench plane, not that body.</p>
        <p className="field-note">Run {inspection.run.id} · MuJoCo {inspection.run.solver.version} · {clothProfile.material.name} (not measured) · {inspection.run.settings.steps} steps × {inspection.run.settings.timeStepS} s · {inspection.run.termination}. Source, solver profile and geometry hashes verified.</p>
        <p className="field-note">Edge length ratio {inspection.run.diagnostics.minEdgeRatio.toFixed(4)}–{inspection.run.diagnostics.maxEdgeRatio.toFixed(4)} · maximum displacement {(1000 * inspection.run.diagnostics.maxDisplacementM).toFixed(1)} mm · peak plane penetration including radius {(1000 * inspection.run.diagnostics.peakPlanePenetrationM).toFixed(3)} mm{inspection.run.diagnostics.peakSeamGapM !== null ? ` · peak stitch separation ${(1000 * inspection.run.diagnostics.peakSeamGapM).toFixed(3)} mm` : ''}.</p>
      </>}
      <button disabled={disabled || !!busy} onClick={toggleInspection}>{inspecting ? 'Show illustrative garment' : inspection.kind === 'contact-component' ? 'Inspect contact component' : `Inspect ${inspectionTitle(inspection.kind).toLowerCase()}`}</button>
      <p className="field-note">Select a 3D layout to inspect the result without changing the camera or original design. Inspection is local to this session; keep the files to reopen it.</p>
    </div>}
  </section>;
}

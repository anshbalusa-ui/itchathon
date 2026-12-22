import { useId, useMemo, useRef, useState } from 'react';
import type { MarkerLayout } from '../patterns/marker';
import type { DisplayUnit } from '../domain/development-types';
import { toDisplay } from '../patterns/units';

export function MarkerCanvas({ layout, unit }: { layout: MarkerLayout; unit: DisplayUnit }) {
  const width = layout.request.usableWidthM, length = layout.metrics.usedLengthM;
  const [selected, setSelected] = useState<string | null>(null);
  const [zoom, setZoom] = useState(1);
  const [center, setCenter] = useState<[number, number]>([width / 2, length / 2]);
  const drag = useRef<{ pointer: number; x: number; y: number; center: [number, number]; unitsPerPx: number } | null>(null);
  const arrow = useId();
  const labels = useMemo(() => {
    const swatches = new Map(layout.request.order.map((line, index) => [line.sizeId, index % 4]));
    return layout.placements.map(piece => {
      const label = piece.sizeLabel.slice(0, 12);
      const fontSize = Math.min(0.052, piece.widthM / (Math.max(piece.pieceName.length, label.length) * 0.64), piece.lengthM / 3.5);
      return { piece, label, fontSize, swatch: swatches.get(piece.sizeId), points: piece.boundary.map(([x, y]) => `${x},${y}`).join(' ') };
    });
  }, [layout]);
  const piece = layout.placements.find(candidate => candidate.id === selected);
  const w = width / zoom, h = length / zoom;
  const x = Math.max(0, Math.min(width - w, center[0] - w / 2));
  const y = Math.max(0, Math.min(length - h, center[1] - h / 2));
  return <>
    {length > 0 && <div className="marker-actions" role="group" aria-label="Marker canvas controls">
      <button onClick={() => setZoom(z => Math.max(1, z / 1.35))} disabled={zoom === 1}>Zoom out</button>
      <button onClick={() => setZoom(z => Math.min(48, z * 1.35))} disabled={zoom === 48}>Zoom in</button>
      <button onClick={() => { setZoom(1); setCenter([width / 2, length / 2]); }}>Fit layout</button>
      <span className="field-note">Drag fabric or focus canvas and use arrows to pan.</span>
    </div>}
    <div className="marker-workspace">
      {length > 0 ? <div className="marker-canvas">
        <svg role="group" tabIndex={0} aria-label={`${layout.request.materialGroup} fabric marker`} viewBox={`${x} ${y} ${w} ${h}`}
          onKeyDown={event => {
            if (event.target !== event.currentTarget || !['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].includes(event.key)) return;
            event.preventDefault();
            setCenter([x + w / 2 + (event.key === 'ArrowLeft' ? -w / 5 : event.key === 'ArrowRight' ? w / 5 : 0),
              y + h / 2 + (event.key === 'ArrowUp' ? -h / 5 : event.key === 'ArrowDown' ? h / 5 : 0)]);
          }}
          onPointerDown={event => {
            if (zoom === 1 || event.button !== 0 || (event.target as Element).closest('.marker-piece')) return;
            const scale = event.currentTarget.getScreenCTM()?.a;
            if (!scale) return;
            event.currentTarget.setPointerCapture(event.pointerId);
            drag.current = { pointer: event.pointerId, x: event.clientX, y: event.clientY, center: [x + w / 2, y + h / 2], unitsPerPx: 1 / scale };
          }}
          onPointerMove={event => {
            const start = drag.current;
            if (start?.pointer === event.pointerId) setCenter([start.center[0] - (event.clientX - start.x) * start.unitsPerPx,
              start.center[1] - (event.clientY - start.y) * start.unitsPerPx]);
          }} onLostPointerCapture={() => { drag.current = null; }}>
          <defs><marker id={arrow} viewBox="0 0 8 8" refX="7" refY="4" markerWidth="4" markerHeight="4" orient="auto"><path d="M0 0L8 4 0 8z" fill="#285e78" /></marker></defs>
          <rect width={width} height={length} className="fabric-boundary" />
          {labels.map(({ piece: p, points, swatch, label, fontSize }) => <g key={p.id} className={`marker-piece${selected === p.id ? ' selected' : ''}`} data-swatch={swatch}
            onClick={() => setSelected(p.id)} onKeyDown={event => {
              if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); setSelected(p.id); }
            }} role="button" tabIndex={0} aria-pressed={selected === p.id} aria-label={`${p.pieceName}, size ${p.sizeLabel}, unit ${p.garmentUnit}`}>
            <title>{p.pieceName} · {p.sizeLabel} · unit {p.garmentUnit}</title>
            <polygon points={points} />
            <line className="grain-line" x1={p.grainline.from[0]} y1={p.grainline.from[1]} x2={p.grainline.to[0]} y2={p.grainline.to[1]} markerEnd={`url(#${arrow})`} />
            {p.assemblyFold && <line className="fold-line" x1={p.assemblyFold.from[0]} y1={p.assemblyFold.from[1]} x2={p.assemblyFold.to[0]} y2={p.assemblyFold.to[1]} />}
            <text className="marker-piece-label" x={p.xM + p.widthM / 2} y={p.yM + p.lengthM / 2} fontSize={fontSize} textAnchor="middle">
              <tspan x={p.xM + p.widthM / 2}>{p.pieceName}</tspan>
              <tspan x={p.xM + p.widthM / 2} dy={fontSize * 1.15}>{label}</tspan>
            </text>
          </g>)}
        </svg>
      </div> : <p className="no-marker-pieces">No pieces fit within this fabric width.</p>}
      <aside className="piece-details" aria-live="polite">
        <h3>Piece details</h3>
        {piece ? <><p>{piece.pieceName} · {piece.sizeLabel}</p><dl>
          <div><dt>Garment unit</dt><dd>{piece.garmentUnit}</dd></div><div><dt>Cut copy</dt><dd>{piece.copy} of {piece.cutQuantity}</dd></div>
          <div><dt>Piece bounds</dt><dd>{toDisplay(piece.widthM, unit).toFixed(2)} × {toDisplay(piece.lengthM, unit).toFixed(2)} {unit}</dd></div>
          <div><dt>Orientation</dt><dd>{piece.rotationDegrees}°{piece.sourceMirrored ? ' · source mirrored' : ''}</dd></div>
          <div><dt>Pattern revision</dt><dd>{piece.patternRevisionId}</dd></div>
          <div><dt>Internal fold</dt><dd>{piece.assemblyFold ? 'Shown (not cut-on-fold)' : 'None'}</dd></div>
        </dl></> : <p>Select a piece to inspect its size, orientation and source.</p>}
      </aside>
    </div>
    {layout.unplaced.length > 0 && <details className="marker-unplaced"><summary>Unplaced pieces ({layout.unplaced.length})</summary>
      <ul>{layout.unplaced.map(p => <li key={p.id}>{p.pieceName} · {p.sizeLabel} · garment {p.garmentUnit}, copy {p.copy} · needs {toDisplay(p.requiredWidthM, unit).toFixed(2)} {unit} width</li>)}</ul>
    </details>}
    <p className="marker-line-legend"><span className="grain-swatch" aria-hidden="true" />Blue: directed grain · <span className="fold-swatch" aria-hidden="true" />Dashed brown: internal assembly fold, not cut-on-fold.</p>
  </>;
}

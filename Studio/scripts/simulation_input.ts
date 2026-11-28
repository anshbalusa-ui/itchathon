import { mkdir, writeFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import type { ParametricGarmentRevision } from '../src/domain/types';
import { createProject, currentRevision } from '../src/domain/projects';
import { fixtureLibrary } from './published_fixture';
import { createSimulationInput, experimentalMaterial, restPanelArtifacts, validateSimulationInput } from '../src/simulation';

export async function exportSimulationInput(directory: string, sizeId?: string, modelId?: string) {
  const library = await fixtureLibrary();
  const project = createProject(library, 'Offline simulation feasibility input', 'Authored provisional T-shirt', 'parametric');
  const revision = currentRevision(project) as ParametricGarmentRevision;
  const selectedSizeId = sizeId ?? revision.development.sizeSet.baseSizeId;
  const selectedModelId = modelId ?? project.selectedFitModelRevisionId;
  if (!selectedModelId) throw new Error('The authored project has no selected standard fit model.');
  const input = await createSimulationInput(library, revision, selectedSizeId, selectedModelId, experimentalMaterial());
  const validatedInput = await validateSimulationInput(input);
  const artifacts = restPanelArtifacts(validatedInput);
  await mkdir(directory, { recursive: true });
  await writeFile(`${directory}/simulation-input.json`, artifacts.json, 'utf8');
  for (const [name, data] of Object.entries(artifacts.obj)) await writeFile(`${directory}/${name}`, data, 'utf8');
  return { inputId: input.id, sourceHashes: input.source.hashes, scope: input.scope, panelCount: input.panels.length, seamCount: input.seams.length, directory };
}

async function main() {
  const outputDirectory = process.argv[2] ?? '/tmp/onyou-simulation-input';
  const result = await exportSimulationInput(outputDirectory, process.argv[3], process.argv[4]);
  console.log(JSON.stringify(result, null, 2));
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();

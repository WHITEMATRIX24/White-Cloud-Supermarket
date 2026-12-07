import { readFileSync, writeFileSync } from 'node:fs';
import { actions, readings } from '../src/features/operations/api/workspaces';
import type { Schema } from '../src/features/operations/api/contract';

interface SourceOperation {
  summary: string;
  parameters?: unknown[];
  requestBody?: {content: Record<string, {schema: Schema}>};
}

const input = new URL('../../../contracts/openapi/v1.json', import.meta.url);
const output = new URL('../src/features/operations/api/contract-data.json', import.meta.url);
const snapshot = JSON.parse(readFileSync(input, 'utf8')) as {
  paths: Record<string, Record<string, SourceOperation>>;
  components: {schemas: Record<string, Schema>};
};
const routes: Record<string, Record<string, Readonly<SourceOperation>>> = {};
const schemas: Record<string, Schema> = {};

function collect(value: unknown) {
  if (!value || typeof value !== 'object') return;
  for (const [key, entry] of Object.entries(value)) {
    if (key === '$ref' && typeof entry === 'string' && entry.startsWith('#/components/schemas/')) {
      const name = entry.split('/').at(-1)!;
      if (schemas[name]) continue;
      const schema = snapshot.components.schemas[name];
      if (!schema) throw new Error('Missing OpenAPI schema ' + name);
      schemas[name] = schema;
      collect(schema);
    } else collect(entry);
  }
}

for (const path of [...new Set([...readings, ...actions])].sort()) {
  const methods = snapshot.paths[path];
  if (!methods) throw new Error('Unrecognized Admin route ' + path);
  for (const [method, operation] of Object.entries(methods)) {
    if (!(method === 'get' ? readings : actions).has(path)) continue;
    const restricted = { summary: operation.summary, parameters: operation.parameters, requestBody: operation.requestBody };
    (routes[path] ??= {})[method] = restricted;
    collect(restricted);
  }
}
const serialized = JSON.stringify({paths: routes, components: {schemas}}, null, 2) + '\n';
if (process.argv.includes('--check')) {
  const current: unknown = JSON.parse(readFileSync(output, 'utf8'));
  if (JSON.stringify(current, null, 2) + '\n' !== serialized) {
    throw new Error('Admin contract projection is out of date');
  }
} else writeFileSync(output, serialized);

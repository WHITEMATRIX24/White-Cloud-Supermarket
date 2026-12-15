import { z } from 'zod';
import snapshot from './contract-data.json';
import { actions, readings } from './workspaces';

export interface Schema {
  $ref?: string;
  type?: string;
  format?: string;
  enum?: (string | boolean)[];
  anyOf?: Schema[];
  properties?: Record<string, Schema>;
  required?: string[];
  items?: Schema;
  title?: string;
  default?: unknown;
  maxItems?: number;
}
export interface Parameter {
  name: string;
  in: 'path' | 'query' | 'header';
  required: boolean;
  schema: Schema;
}
interface Operation {
  summary: string;
  parameters?: Parameter[];
  requestBody?: { content?: Record<string, { schema: Schema }> };
}
type Method = 'GET' | 'POST' | 'PUT' | 'PATCH';
const paths = snapshot.paths as unknown as Record<
  string,
  Partial<Record<Lowercase<Method>, Operation>>
>;
const components = snapshot.components.schemas as unknown as Record<string, Schema>;
export interface ActionField {
  key: string;
  label: string;
  required: boolean;
  type: string;
  choices?: (string | boolean)[];
  nullable: boolean;
  initial?: string;
  location: 'path' | 'body';
  children?: ActionField[];
  item?: ActionField;
  maxItems?: number;
}
export interface ActionForm {
  title: string;
  method: Exclude<Method, 'GET'>;
  path: string;
  fields: ActionField[];
  queryStore: boolean;
  multipart: boolean;
  fixedAction?: string;
}

function resolve(schema: Schema): Schema {
  if (schema.$ref) return components[schema.$ref.split('/').at(-1) ?? ''] ?? {};
  return schema;
}

function field(
  key: string,
  raw: Schema,
  required: boolean,
  location: 'path' | 'body',
  depth = 0
): ActionField {
  const schema = resolve(raw);
  const selected = resolve(schema.anyOf?.find((entry) => entry.type !== 'null') ?? schema);
  return {
    key,
    label: key.replaceAll('_', ' '),
    required,
    type: selected.format ?? selected.type ?? 'object',
    choices: selected.enum,
    nullable: schema.anyOf?.some((entry) => entry.type === 'null') ?? false,
    initial:
      selected.default == null
        ? undefined
        : typeof selected.default === 'object'
          ? JSON.stringify(selected.default)
          : String(selected.default),
    location,
    children:
      depth < 6 && selected.properties
        ? Object.entries(selected.properties).map(([name, shape]) =>
            field(name, shape, selected.required?.includes(name) ?? false, 'body', depth + 1)
          )
        : undefined,
    item:
      depth < 6 && selected.items
        ? field(key === 'intervals' ? 'interval' : 'entry', selected.items, true, 'body', depth + 1)
        : undefined,
    maxItems: selected.maxItems
  };
}

export function actionForms(templates: string[], superAdmin: boolean): ActionForm[] {
  return templates.flatMap((path) => {
    if (path.startsWith('/v1/admin/') && !superAdmin) return [];
    const method = (['POST', 'PUT', 'PATCH'] as const).find(
      (value) => paths[path]?.[value.toLowerCase() as Lowercase<typeof value>]
    );
    if (!method) return [];
    const operation = paths[path][method.toLowerCase() as Lowercase<typeof method>]!;
    const multipart = operation.requestBody?.content?.['multipart/form-data']?.schema;
    const raw = operation.requestBody?.content?.['application/json']?.schema ?? multipart;
    const schema = raw ? resolve(raw) : {};
    const params = operation.parameters ?? [];
    return [
      {
        title: operation.summary,
        method,
        path,
        fields: [
          ...params
            .filter((entry) => entry.in === 'path' && entry.name !== 'store_id')
            .map((entry) => {
              const parameter = field(entry.name, entry.schema, true, 'path');
              if (entry.name === 'action' && path.includes('/ingestion/'))
                return { ...parameter, choices: ['request-correction'] };
              return parameter;
            }),
          ...Object.entries(schema.properties ?? {})
            .filter(([key]) => key !== 'store_id' || path.startsWith('/v1/admin/'))
            .map(([key, value]) =>
              field(key, value, schema.required?.includes(key) ?? false, 'body')
            )
        ],
        queryStore: params.some((entry) => entry.in === 'query' && entry.name === 'store_id'),
        multipart: !!multipart
      }
    ];
  });
}

export function hasRead(path: string): boolean {
  return readings.has(path) && !!paths[path]?.get;
}

const uuid = z.uuid();
export function targetFor(method: Method, template: string, input: URLSearchParams) {
  if (!(method === 'GET' ? readings : actions).has(template)) return null;
  const operation = paths[template]?.[method.toLowerCase() as Lowercase<Method>];
  if (!operation) return null;
  let path = template;
  const query = new URLSearchParams();
  const parameters = operation.parameters?.filter((entry) => entry.in !== 'header') ?? [];
  for (const [key] of input) {
    if (key === 'operation' || key === 'workspace') continue;
    if (input.getAll(key).length !== 1 || !parameters.some((entry) => entry.name === key))
      return null;
  }
  for (const parameter of parameters) {
    let value = input.get(parameter.name);
    if (parameter.name === 'store_id') value = input.get('workspace');
    if (value == null || value === '') {
      if (parameter.required) return null;
      continue;
    }
    if (value.length > 256) return null;
    const schema = resolve(parameter.schema);
    const choice = resolve(schema.anyOf?.find((item) => item.type !== 'null') ?? schema);
    if (choice.enum && !choice.enum.includes(value)) return null;
    if (
      (parameter.name.endsWith('_id') || choice.format === 'uuid') &&
      !uuid.safeParse(value).success
    )
      return null;
    if (
      parameter.name === 'action' &&
      template.includes('/ingestion/') &&
      value !== 'request-correction'
    )
      return null;
    if (parameter.in === 'path') {
      if (!/^[a-zA-Z0-9_-]+$/.test(value)) return null;
      path = path.replace('{' + parameter.name + '}', encodeURIComponent(value));
    } else {
      query.set(parameter.name, value);
    }
  }
  if (path.includes('{')) return null;
  const rawBody = operation.requestBody?.content?.['application/json']?.schema;
  const bodyRequiresStore = !!(
    rawBody &&
    resolve(rawBody).properties?.store_id &&
    !template.startsWith('/v1/admin/')
  );
  const suffix = query.toString();
  return {
    path: suffix ? path + '?' + suffix : path,
    bodyRequiresStore,
    ...(operation.requestBody?.content?.['multipart/form-data'] ? { multipart: true } : {})
  };
}

export function hasQueryParameter(template: string, name: string) {
  return (
    paths[template]?.get?.parameters?.some(
      (parameter) => parameter.in === 'query' && parameter.name === name
    ) ?? false
  );
}

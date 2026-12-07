export type RecordRow = Record<string, unknown>;

export class GatewayError extends Error {
  constructor(
    public status: number,
    public code?: string,
    public reasons: string[] = []
  ) {
    super(
      code?.replaceAll('_', ' ').toLowerCase() ??
        (status === 401
          ? 'Your session has expired.'
          : status === 403
            ? 'This action is outside your authorized scope.'
            : status === 404
              ? 'The requested record is unavailable.'
              : status === 422
                ? 'Check the submitted fields.'
                : 'The service could not complete the request.')
    );
  }
}

export function operationUrl(
  operation: string,
  store?: string,
  values: Record<string, string> = {}
) {
  const params = new URLSearchParams({ operation, ...values });
  if (store) params.set('workspace', store);
  return '/api/admin/operations?' + params;
}

export async function operationsRequest(url: string, init?: RequestInit): Promise<unknown> {
  const response = await fetch(url, { ...init, cache: 'no-store' });
  if (response.status === 401) {
    window.location.replace('/login');
    throw new GatewayError(401);
  }
  if (!response.ok) {
    const json = (await response.json().catch(() => null)) as {
      detail?: { code?: string; reasons?: string[] };
    } | null;
    throw new GatewayError(response.status, json?.detail?.code, json?.detail?.reasons);
  }
  return response.status === 204 ? null : await response.json();
}

export function rows(value: unknown): RecordRow[] {
  if (Array.isArray(value))
    return value.filter(
      (entry): entry is RecordRow => !!entry && typeof entry === 'object' && !Array.isArray(entry)
    );
  if (!value || typeof value !== 'object') return [];
  const object = value as RecordRow;
  return Array.isArray(object.items) ? rows(object.items) : [object];
}

export function label(value: string) {
  return value.replaceAll('_', ' ').replace(/^./, (initial) => initial.toUpperCase());
}

export function formatValue(key: string, value: unknown): string {
  if (value == null) return '—';
  if (typeof value === 'boolean') return value ? 'Yes' : 'No';
  if (typeof value === 'number' && key.endsWith('_paise')) {
    return new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR' }).format(
      value / 100
    );
  }
  if (typeof value === 'string') {
    if (/^\d{4}-\d{2}-\d{2}T/.test(value))
      return (
        value.slice(0, 16).replace('T', ' ') +
        (value.endsWith('Z')
          ? ' UTC'
          : value.slice(-6).startsWith('+')
            ? ' ' + value.slice(-6)
            : '')
      );
    if (/^[A-Z][A-Z_]+$/.test(value)) return label(value.toLowerCase());
    return value;
  }
  if (Array.isArray(value)) return value.map((entry) => formatValue(key, entry)).join(', ') || '—';
  if (typeof value === 'object') {
    const row = value as RecordRow;
    return typeof row.outcome === 'string' ? formatValue('status', row.outcome) : 'View details';
  }
  return String(value);
}

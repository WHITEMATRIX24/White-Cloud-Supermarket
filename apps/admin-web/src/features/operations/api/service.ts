export type RecordRow = Record<string, unknown>;

const offerErrors: Record<string, string> = {
  COMBO_TAX_CONFIGURATION_REQUIRED: 'Check the selected products. Each needs a current, reviewed tax-inclusive price profile.',
  COMBO_COMPONENT_UNAVAILABLE: 'A product is unavailable in this store. Check its stock and selling price.',
  COMBO_PRICE_INVALID: 'Choose a price within the regular total that splits evenly across the units.'
};

export class GatewayError extends Error {
  constructor(
    public status: number,
    public code?: string,
    public reasons: string[] = []
  ) {
    super(
      offerErrors[code ?? ''] ?? code?.replaceAll('_', ' ').toLowerCase() ??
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

const friendlyLabels: Record<string, string> = {
  product_name: 'Product',
  sku_code: 'SKU code',
  reserved: 'Reserved',
  original_bin_code: 'Shelf / bin',
  available: 'Available to sell',
  public_ref: 'Order reference',
  safety_blocked: 'Safety hold',
  approval: 'Product approval',
  authenticity: 'Authenticity check',
  ineligibility: 'Sale restrictions',
  normalized_barcode: 'Barcode',
  expected_revision: 'Record revision',
  expected_decision_id: 'Previous decision',
  product_version_id: 'Product version ID',
  evidence_ids: 'Supporting evidence',
  price_paise: 'Selling price (₹)',
  mrp_paise: 'Printed MRP (₹)',
  pack_mrp_paise: 'Batch MRP (₹)',
  blocked_on_hand: 'On hold',
  sellable_on_hand: 'Sellable stock',
  physical_on_hand: 'Physical stock',
  picked_for_orders: 'Picked for orders',
  batch_no: 'Batch number',
  expires_on: 'Expiry date',
  is_packaged_food: 'Packaged food',
  request_id: 'Request reference',
  starts_at: 'Starts on',
  ends_at: 'Ends on',
  risk_reasons: 'Outstanding concerns',
  reason: 'Reason for decision',
  submitted_version_id: 'Submitted product version'
};
export function label(value: string) {
  return (
    friendlyLabels[value] ??
    value
      .replaceAll('_', ' ')
      .replaceAll('-', ' ')
      .replace(/^./, (initial) => initial.toUpperCase())
  );
}

export function formatValue(key: string, value: unknown): string {
  if (value == null) return ['approval', 'authenticity'].includes(key) ? 'Awaiting review' : '—';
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
    if (
      typeof row.state === 'string' &&
      ['CAPTURED', 'NOT_DECLARED', 'NOT_APPLICABLE', 'UNCAPTURED'].includes(row.state)
    ) {
      if (row.state === 'CAPTURED') return formatValue(key, row.value);
      return label(row.state.toLowerCase());
    }
    return typeof row.outcome === 'string' ? formatValue('status', row.outcome) : 'View details';
  }
  return String(value);
}

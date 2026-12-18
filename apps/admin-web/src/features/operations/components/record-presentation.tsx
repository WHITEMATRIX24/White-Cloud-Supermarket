import { Icons } from '@/components/icons';
import { StatusBadge } from './status-badge';
import { rows } from '@/features/operations/api/service';
import type { ReactNode } from 'react';
import {
  formatValue,
  label,
  operationUrl,
  type RecordRow
} from '@/features/operations/api/service';
import { cn } from '@/lib/utils';
import type { ActionForm } from '@/features/operations/api/contract';

export function asRecord(value: unknown): RecordRow | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
    ? (value as RecordRow)
    : undefined;
}
const present = (v: unknown) => v !== undefined && v !== null && v !== '';
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const plain = (v: unknown) =>
  present(v) &&
  (typeof v === 'number' || typeof v === 'boolean' || (typeof v === 'string' && !uuid.test(v)));
const stateOf = (r: RecordRow) => String(r.status ?? r.state ?? r.review_status ?? r.outcome ?? '');
export function recordTitle(row: RecordRow, fallback: string) {
  const value = [
    row.product_name,
    row.name,
    row.display_name,
    row.public_ref,
    row.number,
    row.invoice_number,
    row.order_reference,
    row.rider_name,
    row.sku_code,
    row.label,
    row.description,
    row.batch_no,
    row.category,
    row.to_status,
    row.action
  ].find((v) => typeof v === 'string' && v.trim() && !uuid.test(v));
  return value ? formatValue('name', value) : fallback;
}
export function cardRecordTitle(row: RecordRow, fallback: string) {
  const named = recordTitle(row, '');
  if (named) return named;
  const type =
    row.kind ??
    row.cause ??
    row.code ??
    row.event_type ??
    row.review_status ??
    row.state ??
    fallback;
  const reference = [row.id, row.product_version_id, row.sku_id, row.order_id].find(
    (v) => typeof v === 'string' && uuid.test(v)
  );
  return (
    formatValue('name', type) +
    (typeof reference === 'string' ? ' / ' + reference.slice(0, 8).toUpperCase() : '')
  );
}
export function readableValue(key: string, value: unknown) {
  if (key === 'rate_basis_points' && typeof value === 'number')
    return (value / 100).toLocaleString('en-IN', { maximumFractionDigits: 2 }) + '%';
  if (key === 'tax_inclusive' && typeof value === 'boolean')
    return value ? 'Included in price' : 'Added to price';
  if (
    key.endsWith('_at') ||
    [
      'window_start',
      'window_end',
      'starts_at',
      'ends_at',
      'effective_from',
      'effective_to',
      'reservation_deadline'
    ].includes(key)
  ) {
    if (typeof value === 'string' && /^\d{4}-\d\d-\d\dT/.test(value)) {
      const time = new Date(value);
      if (!Number.isNaN(time.getTime()))
        return (
          new Intl.DateTimeFormat('en-IN', {
            dateStyle: 'medium',
            timeStyle: 'short',
            timeZone: 'Asia/Kolkata'
          }).format(time) + ' IST'
        );
    }
  }
  return formatValue(key, value);
}
const names: Record<string, string> = {
  items: 'Products',
  lines: 'Line items',
  bins: 'Shelf locations',
  history: 'Activity timeline',
  reservations: 'Stock reservations',
  capacity_allocations: 'Delivery capacity records',
  current_capacity_window: 'Current delivery slot',
  address: 'Delivery address',
  delivery: 'Delivery progress',
  attempts: 'Payment / delivery attempts',
  captures: 'Payment captures',
  refunds: 'Refunds',
  door_payment: 'Pay-at-door payment',
  processing: 'Processing history',
  roles: 'Assigned roles',
  approval: 'Product approval',
  authenticity: 'Authenticity check',
  label: 'Packaging and label details',
  ineligibility: 'Publication blockers',
  barcodes: 'Barcodes',
  versions: 'Product versions',
  messages: 'Conversation',
  tax: 'Tax details',
  tax_snapshot: 'Tax breakdown',
  intervals: 'Operating hours',
  holds: 'Blocked stock reasons',
  attempt: 'Current delivery attempt',
  last_attempt: 'Last delivery attempt',
  assignments: 'Assignment history',
  bags_returned: 'Returned bags',
  outstanding_bags: 'Bags awaiting return',
  exceptions: 'Delivery issues',
  observations: 'Provider observations',
  findings: 'Reconciliation findings',
  evidence_ids: 'Supporting evidence',
  evidence_id: 'Supporting evidence'
};
export const detailLabel = (key: string) => names[key] ?? label(key);
export function StatePill({ state }: { state: string }) {
  return state ? <StatusBadge value={state} /> : null;
}
function Fields({ data, keys }: { data: RecordRow; keys: string[] }) {
  const available = keys.filter((k) => plain(data[k]));
  if (!available.length) return null;
  return (
    <dl className='grid gap-3 sm:grid-cols-2 lg:grid-cols-3'>
      {available.map((k) => (
        <div key={k} className='min-w-0 rounded-lg bg-muted/40 px-3 py-2'>
          <dt className='text-xs text-muted-foreground'>{detailLabel(k)}</dt>
          <dd className='mt-1 break-words text-sm font-medium'>{readableValue(k, data[k])}</dd>
        </div>
      ))}
    </dl>
  );
}
const stageKeys = ['CONFIRMED', 'PICKING', 'PACKED', 'OUT_FOR_DELIVERY', 'DELIVERED'];
const stageLabels = ['Confirmed', 'Picking', 'Packed', 'Out for delivery', 'Delivered'];
function OrderJourney({ row }: { row: RecordRow }) {
  const state = String(row.status ?? '');
  const index = stageKeys.indexOf(state);
  if (index < 0)
    return (
      <div className='rounded-xl border bg-muted/20 p-3 flex items-start gap-2'>
        <Icons.info className='size-5 shrink-0' />
        <div>
          <p className='font-medium'>{readableValue('status', state)}</p>
          <p className='text-sm text-muted-foreground'>
            This order is outside the normal delivery journey. Review its current status and
            history.
          </p>
        </div>
      </div>
    );
  return (
    <div className='rounded-xl border p-4'>
      <p className='font-semibold text-sm mb-3'>Order progress</p>
      <div className='grid grid-cols-5 gap-1'>
        {stageLabels.map((s, i) => (
          <div key={s} className='text-center min-w-0'>
            <div className={cn('h-1.5 rounded-full', i <= index ? 'bg-primary' : 'bg-muted')} />
            <div
              className={cn(
                'mx-auto mt-2 grid size-7 place-items-center rounded-full',
                i <= index ? 'bg-primary text-primary-foreground' : 'bg-muted text-muted-foreground'
              )}
            >
              {i < index ? <Icons.check className='size-4' /> : i + 1}
            </div>
            <p className='mt-1 text-xs break-words'>{s}</p>
            {i === index && <span className='text-xs text-primary font-medium'>Current</span>}
          </div>
        ))}
      </div>
    </div>
  );
}
function StockNumbers({ row }: { row: RecordRow }) {
  const keys = [
    'physical_on_hand',
    'available',
    'sellable_on_hand',
    'reserved',
    'picked_for_orders',
    'blocked_on_hand'
  ].filter((k) => typeof row[k] === 'number');
  if (!keys.length) return null;
  return (
    <div className='grid grid-cols-2 gap-2 sm:grid-cols-3'>
      {keys.map((k) => (
        <div
          key={k}
          className={cn(
            'rounded-xl border p-3',
            k === 'blocked_on_hand' && Number(row[k]) > 0
              ? 'border-destructive/40 bg-destructive/5'
              : 'bg-card'
          )}
        >
          <p className='text-xs text-muted-foreground'>{detailLabel(k)}</p>
          <p className='mt-1 text-2xl font-semibold tabular-nums'>{String(row[k])}</p>
        </div>
      ))}
    </div>
  );
}
function ProductChecks({ row }: { row: RecordRow }) {
  const keys = ['approval', 'authenticity'].filter((k) => k in row);
  if (!keys.length) return null;
  return (
    <div className='grid gap-2 sm:grid-cols-2'>
      {keys.map((k) => {
        const r = asRecord(row[k]);
        return (
          <div key={k} className='rounded-xl border p-3'>
            <p className='text-sm font-medium'>{detailLabel(k)}</p>
            <div className='mt-2'>
              <StatePill state={String(r?.outcome ?? 'AWAITING_REVIEW')} />
            </div>
            {plain(r?.reason) && (
              <p className='text-sm text-muted-foreground mt-2 break-words'>{String(r?.reason)}</p>
            )}
          </div>
        );
      })}
    </div>
  );
}
export function recordGuidance(row: RecordRow, view: string) {
  const status = stateOf(row);
  if (row.safety_blocked === true || row.safety_hold === true)
    return 'A safety hold is active. Review the reason and resolve the stock or fulfilment issue before proceeding.';
  if (status === 'CANCEL_REQUESTED')
    return 'Wait for all picked products to be returned, then review cancellation in Picking & packing.';
  if (status === 'DELIVERY_FAILED')
    return 'Check the Rider’s failed delivery and confirm all returned bags before reviewing the return.';
  if (status === 'RETURN_RECEIVED')
    return 'Review returned products and payment reconciliation before closing the return.';
  if (view === 'Product reviews')
    return 'Review the product and supporting evidence. Complete approval and authenticity checks before publishing an eligible product.';
  if (view === 'Counts')
    return 'Compare expected and counted quantities. Review discrepancies before accepting or requesting a recount.';
  if (view === 'Stock batches & bins')
    return 'Check available stock, expiry, shelf location and any blocked units. Review the lot decision if stock needs attention.';
  if (view === 'Staff accounts')
    return 'Check the employee’s account status and assigned stores. Access changes and credential resets require confirmation.';
  if (view === 'Refund requests')
    return 'Check the current refund state and processing history. A requested refund is not proof of settlement.';
  if (view === 'Delivery tasks')
    return 'Review delivery progress and bag handoff. Return and reassignment actions depend on the current delivery state.';
  if (view === 'Order board')
    return 'Review the order products, delivery slot and payment. Use Picking & packing for fulfilment changes.';
  if (view === 'Support cases')
    return 'Read the conversation and order reference before responding or resolving the case.';
  if (view === 'Cash settlements')
    return 'Compare expected cash, received cash and any variance before recording a decision.';
  if (view === 'Audit events')
    return 'Review the recorded action, time and scope. Audit events are read-only; use Full record for trace references.';
  if (view === 'Delivery tax profiles')
    return 'Check the effective tax rate and price treatment. Create or revise tax rules from the list-level controls; verify the applicable classification first.';
  if (view === 'Legal entities')
    return 'Review the registered entity and its status. Store activation requires an active legal entity.';
  if (view === 'Service areas' || view === 'Postcode coverage')
    return 'Check the area and postcode assignment for the selected store before changing delivery coverage.';
  if (view === 'Templates')
    return 'Review the event type and channel before configuring a notification template.';
  if (view === 'Operating schedules' || view === 'Capacity policies' || view === 'Capacity windows')
    return 'Check the effective period and capacity before changing store operating rules.';
  if (view === 'Stores')
    return 'Review the store status and settings before changing its availability.';
  return 'Review the summary and related information. Use Actions when a change is needed; the server verifies every decision.';
}
export function actionTitle(form: ActionForm) {
  const p = form.path;
  if (p.includes('/products/') && p.includes('/approval/')) return 'Review & approve product';
  if (p.includes('/products/') && p.includes('/authenticity/')) return 'Check product authenticity';
  if (p.includes('/ingestion/')) return 'Request corrections';
  if (p.includes('/listings/')) return 'Manage product visibility';
  if (p.includes('/prices/')) return 'Set selling price';
  if (p.endsWith('/revisions')) return 'Revise product information';
  if (p.endsWith('/lifecycle')) return 'Activate or deactivate store';
  if (p.endsWith('/{user_id}/status')) return 'Change employee account status';
  if (p.endsWith('/assignment')) return 'Assign employee';
  if (p.endsWith('/reattempt')) return 'Plan another delivery attempt';
  if (p.endsWith('/disposition')) return 'Review returned product';
  if (p.endsWith('/returns/close')) return 'Close failed delivery return';
  if (p.endsWith('/invoice')) return 'Issue invoice';
  if (p.endsWith('/support-cases')) return 'Open customer support case';
  if (p.endsWith('/variance-review')) return 'Review cash difference';
  if (p.endsWith('/review')) return 'Review submitted record';
  if (p.endsWith('/decision')) return 'Approve or reject request';
  if (p.endsWith('/credential-reset')) return 'Reset employee credentials';
  if (p.endsWith('/roles')) return 'Assign role and store';
  if (p.endsWith('/roles/{assignment_id}/revoke')) return 'Remove assigned role';
  if (p.endsWith('/revoke-sessions')) return 'Sign employee out of all sessions';
  return form.title;
}
export function actionHelp(form: ActionForm) {
  const p = form.path;
  if (p.includes('/approval/') || p.includes('/authenticity/'))
    return 'Review evidence and confirm an independent decision.';
  if (p.includes('/listings/'))
    return 'Change whether this product is offered to customers, subject to eligibility.';
  if (p.includes('/prices/')) return 'Enter a selling price and its effective time.';
  if (p.endsWith('/disposition'))
    return 'Decide how the received units should be handled after inspection.';
  if (p.endsWith('/returns/close'))
    return 'Confirm all returns, support issues and payments are reconciled.';
  if (p.endsWith('/credential-reset') || p.endsWith('/revoke-sessions'))
    return 'Security-sensitive change. Confirm the employee and intended effect.';
  if (p.endsWith('/lifecycle'))
    return 'Review the activation checklist and outstanding work before changing store availability.';
  if (p.endsWith('/{user_id}/status'))
    return 'Changing access may prevent this employee from signing in. Verify the intended status.';
  if (p.endsWith('/assignment')) return 'Choose an eligible employee from the available options.';
  return 'Review the proposed change and confirm only when the details are correct.';
}
export function relatedTitle(path: string) {
  if (path.endsWith('/payment')) return 'Payment';
  if (path.endsWith('/history')) return 'History';
  if (path.endsWith('/returns')) return 'Returned bags';
  if (path.endsWith('/media')) return 'Product media';
  if (path.endsWith('/comparison')) return 'Submitted information';
  if (path.endsWith('/lifecycle')) return 'Store status';
  if (path.endsWith('/credit-notes')) return 'Credit notes';
  if (path.endsWith('/invoice')) return 'Invoice';
  if (path.endsWith('/{lot_id}'))
    return path.includes('/manager/lots') ? 'Lot approval' : 'Shelf & stock';
  if (path.endsWith('/{order_id}')) return 'Order information';
  if (path.endsWith('/{task_id}')) return 'Delivery information';
  if (path.endsWith('/{version_id}')) return 'Product information';
  if (path.endsWith('/{session_id}')) return 'Counted products';
  return (
    'Detailed ' +
    label(
      path
        .split('/')
        .filter((p) => !p.startsWith('{'))
        .at(-1) ?? 'record'
    ).toLowerCase()
  );
}
const preferred = [
  'name',
  'product_name',
  'display_name',
  'public_ref',
  'number',
  'label',
  'brand',
  'variant',
  'pack_size',
  'sku_code',
  'batch_no',
  'original_bin_code',
  'bin_code',
  'quantity',
  'expected',
  'observed',
  'received',
  'discrepancy',
  'cancelled_quantity',
  'fulfilled_quantity',
  'unit_price_paise',
  'price_paise',
  'mrp_paise',
  'payable_paise',
  'current_payable_paise',
  'amount_paise',
  'total_paise',
  'expected_paise',
  'received_paise',
  'variance_paise',
  'merchandise_paise',
  'delivery_fee_paise',
  'tax_paise',
  'tax_added_paise',
  'expires_on',
  'window_start',
  'window_end',
  'starts_at',
  'ends_at',
  'created_at',
  'submitted_at',
  'received_at',
  'issued_at',
  'occurred_at',
  'channel',
  'reason',
  'review_reason',
  'category',
  'code',
  'blocked_cause',
  'safety_hold',
  'safety_blocked',
  'is_active',
  'mfa_enrolled',
  'login_name',
  'employee_code',
  'rate_basis_points',
  'tax_inclusive',
  'timezone',
  'priority',
  'event_type',
  'target_type',
  'role_code',
  'recipient_name',
  'building',
  'street',
  'locality',
  'city',
  'postal_code',
  'contact_phone',
  'delivery_instructions',
  'remarks',
  'status',
  'state',
  'outcome',
  'review_status',
  'from_status',
  'to_status',
  'action',
  'message',
  'text',
  'body',
  'label_code',
  'collection_state',
  'collection_due_paise',
  'order_status',
  'offline_refunded_paise',
  'reattempt_available',
  'decision',
  'provider',
  'reconciliation',
  'checked_at'
];
const grouped = new Set([
  'items',
  'lines',
  'bins',
  'history',
  'reservations',
  'capacity_allocations',
  'current_capacity_window',
  'address',
  'delivery',
  'attempts',
  'captures',
  'refunds',
  'door_payment',
  'processing',
  'roles',
  'approval',
  'authenticity',
  'label',
  'ineligibility',
  'barcodes',
  'versions',
  'messages',
  'tax',
  'tax_snapshot',
  'intervals',
  'holds',
  'findings',
  'evidence_ids',
  'evidence_id',
  'attempt',
  'last_attempt',
  'assignments',
  'bags_returned',
  'outstanding_bags',
  'exceptions',
  'observations'
]);
function FieldGroup({
  field,
  value,
  store,
  depth
}: {
  field: string;
  value: unknown;
  store?: string;
  depth: number;
}) {
  const values = Array.isArray(value) ? value : [value];
  const entries = values.filter(present);
  if (!entries.length) return null;
  const evidence = ['evidence_id', 'evidence_ids'].includes(field);
  const defaultOpen =
    depth === 0 &&
    [
      'items',
      'lines',
      'bins',
      'ineligibility',
      'current_capacity_window',
      'address',
      'roles',
      'outstanding_bags',
      'bags_returned',
      'attempt'
    ].includes(field);
  return (
    <details open={defaultOpen} className='rounded-xl border bg-card p-3'>
      <summary className='cursor-pointer font-semibold text-sm'>
        {detailLabel(field)} {Array.isArray(value) ? '(' + entries.length + ')' : ''}
      </summary>
      <div className='mt-3 grid gap-2'>
        {entries.map((entry, i) => {
          const row = asRecord(entry);
          if (evidence && store && typeof entry === 'string')
            return (
              <a
                key={i}
                className='rounded-lg border p-3 text-primary text-sm font-medium hover:underline'
                href={operationUrl('/v1/staff/ingestion/evidence/{evidence_id}', store, {
                  evidence_id: entry
                })}
                target='_blank'
                rel='noopener noreferrer'
              >
                Open supporting evidence {i + 1}
              </a>
            );
          if (row)
            return (
              <div key={i} className='rounded-xl border p-3'>
                <div className='flex flex-wrap items-center gap-2 mb-2'>
                  <p className='font-semibold text-sm flex-1'>
                    {recordTitle(row, detailLabel(field) + ' ' + (i + 1))}
                  </p>
                  <StatePill state={stateOf(row)} />
                </div>
                <StockNumbers row={row} />
                <Fields
                  data={row}
                  keys={preferred.filter(
                    (k) => !['status', 'state', 'outcome', 'review_status'].includes(k)
                  )}
                />
                {depth < 2 &&
                  Object.entries(row)
                    .filter(([k, v]) => grouped.has(k) && v && typeof v === 'object')
                    .map(([k, v]) => (
                      <div className='mt-2' key={k}>
                        <FieldGroup field={k} value={v} store={store} depth={depth + 1} />
                      </div>
                    ))}
              </div>
            );
          return plain(entry) ? (
            <p className='rounded-lg bg-muted/40 p-2 text-sm' key={i}>
              {readableValue(field, entry)}
            </p>
          ) : null;
        })}
      </div>
    </details>
  );
}
function DetailSection({
  title,
  children,
  description
}: {
  title: string;
  children: ReactNode;
  description?: string;
}) {
  return (
    <section className='min-w-0 space-y-3 rounded-xl border bg-card p-4'>
      <div>
        <h4 className='text-sm font-semibold'>{title}</h4>
        {description && <p className='mt-1 text-xs text-muted-foreground'>{description}</p>}
      </div>
      {children}
    </section>
  );
}

function DetailMetrics({
  row,
  fields
}: {
  row: RecordRow;
  fields: { key: string; title: string }[];
}) {
  return (
    <div className='grid gap-2 sm:grid-cols-2 lg:grid-cols-3'>
      {fields
        .filter((f) => row[f.key] !== undefined)
        .map((f) => (
          <div key={f.key} className='min-w-0 rounded-lg border bg-card p-3'>
            <p className='text-xs text-muted-foreground'>{f.title}</p>
            <p className='mt-1 break-words text-xl font-semibold tabular-nums'>
              {row[f.key] === null ? 'Not available' : readableValue(f.key, row[f.key])}
            </p>
          </div>
        ))}
    </div>
  );
}
function RelatedGroups({
  row,
  fields,
  store
}: {
  row: RecordRow;
  fields: string[];
  store?: string;
}) {
  return (
    <>
      {fields
        .filter((k) => present(row[k]))
        .map((k) => (
          <FieldGroup key={k} field={k} value={row[k]} store={store} depth={0} />
        ))}
    </>
  );
}
function OrderBusinessDetail({ row, store }: { row: RecordRow; store?: string }) {
  const items = Array.isArray(row.items) ? rows(row.items) : [];
  const history = Array.isArray(row.history) ? rows(row.history) : [];
  const address = asRecord(row.address);
  const slot = asRecord(row.current_capacity_window);
  return (
    <div className='grid gap-3'>
      <DetailSection
        title='Order amounts'
        description='Original order amounts. See Payment for the current payable amount and payment activity.'
      >
        <DetailMetrics
          row={row}
          fields={[
            { key: 'payable_paise', title: 'Original payable' },
            { key: 'merchandise_paise', title: 'Merchandise' },
            { key: 'delivery_fee_paise', title: 'Delivery fee' },
            { key: 'tax_paise', title: 'Total tax' },
            { key: 'tax_added_paise', title: 'Tax added to price' }
          ]}
        />
      </DetailSection>
      <div className='grid gap-3 lg:grid-cols-2'>
        <DetailSection title='Delivery address'>
          {address ? (
            <Fields
              data={address}
              keys={[
                'recipient_name',
                'contact_phone',
                'building',
                'street',
                'locality',
                'city',
                'state',
                'postal_code',
                'landmark',
                'delivery_instructions'
              ]}
            />
          ) : (
            <p className='text-sm text-muted-foreground'>Address unavailable.</p>
          )}
        </DetailSection>
        <DetailSection title='Delivery schedule'>
          <Fields
            data={row}
            keys={['channel', 'created_at', 'window_start', 'window_end', 'safety_blocked']}
          />
          {slot && (
            <div className='space-y-2 border-t pt-2'>
              <p className='text-xs font-medium text-muted-foreground'>Current assigned slot</p>
              <Fields data={slot} keys={['starts_at', 'ends_at']} />
            </div>
          )}
        </DetailSection>
      </div>
      <DetailSection
        title={'Products (' + items.length + ')'}
        description='Original quantities, fulfilled units and cancelled units are shown separately.'
      >
        {items.length ? (
          <div className='overflow-x-auto'>
            <table className='w-full min-w-[560px] text-sm'>
              <thead className='border-b bg-muted/50 text-left text-xs text-muted-foreground'>
                <tr>
                  <th className='p-3'>Product</th>
                  <th className='p-3 text-right'>Ordered</th>
                  <th className='p-3 text-right'>Fulfilled</th>
                  <th className='p-3 text-right'>Cancelled</th>
                  <th className='p-3 text-right'>Unit price</th>
                </tr>
              </thead>
              <tbody>
                {items.map((item, i) => (
                  <tr key={String(item.sku_id ?? i)} className='border-b last:border-0'>
                    <td className='p-3 font-medium'>{String(item.name ?? 'Product')}</td>
                    {[
                      'quantity',
                      'fulfilled_quantity',
                      'cancelled_quantity',
                      'unit_price_paise'
                    ].map((k) => (
                      <td key={k} className='p-3 text-right tabular-nums'>
                        {item[k] == null ? 'Not available' : readableValue(k, item[k])}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : (
          <p className='text-sm text-muted-foreground'>No product lines returned.</p>
        )}
        {items.some((item) => present(item.tax)) && (
          <RelatedGroups row={row} fields={['items']} store={store} />
        )}
      </DetailSection>
      <DetailSection
        title='Recorded activity'
        description='Actual order status changes from the server, not estimated milestones.'
      >
        {history.length ? (
          <ol className='ml-2 space-y-0 border-l pl-5'>
            {history
              .toSorted((a, b) => Number(a.revision ?? 0) - Number(b.revision ?? 0))
              .map((event, i) => (
                <li key={String(event.revision ?? i)} className='relative pb-4 last:pb-0'>
                  <span className='absolute -left-[25px] top-1.5 size-2.5 rounded-full bg-primary ring-4 ring-card' />
                  <div className='flex flex-wrap items-center gap-2'>
                    <StatePill state={String(event.to_status ?? '')} />
                    <span className='text-xs text-muted-foreground'>
                      {readableValue('created_at', event.created_at)}
                    </span>
                  </div>
                  {present(event.reason) && (
                    <p className='mt-1 break-words text-sm'>{String(event.reason)}</p>
                  )}
                </li>
              ))}
          </ol>
        ) : (
          <p className='text-sm text-muted-foreground'>No status changes returned.</p>
        )}
      </DetailSection>
      <RelatedGroups
        row={row}
        fields={['delivery', 'reservations', 'capacity_allocations']}
        store={store}
      />
    </div>
  );
}
function ProductBusinessDetail({ row, store }: { row: RecordRow; store?: string }) {
  const price = asRecord(row.current_price);
  return (
    <div className='grid gap-3'>
      <DetailSection title='Product identity'>
        <Fields
          data={row}
          keys={['name', 'brand', 'variant', 'sku_code', 'product_type', 'pack_size', 'mrp_paise']}
        />
      </DetailSection>
      <DetailSection title='Publication checks'>
        <ProductChecks row={row} />
        <RelatedGroups row={row} fields={['ineligibility']} store={store} />
      </DetailSection>
      <DetailSection title='Current selling price'>
        {price ? (
          <RecordPresentation data={price} store={store} />
        ) : (
          <p className='text-sm text-muted-foreground'>No current price returned.</p>
        )}
      </DetailSection>
      <RelatedGroups row={row} fields={['combo_components', 'label', 'barcodes', 'versions']} store={store} />
    </div>
  );
}
function InventoryBusinessDetail({ row, store }: { row: RecordRow; store?: string }) {
  const physical = row.physical_on_hand,
    sellable = row.sellable_on_hand,
    reserved = row.reserved,
    picked = row.picked_for_orders,
    blocked = row.blocked_on_hand;
  const valid =
    typeof physical === 'number' &&
    physical > 0 &&
    [sellable, reserved, picked, blocked].every((v) => typeof v === 'number' && v >= 0) &&
    Number(reserved) <= Number(sellable) &&
    Number(sellable) + Number(picked) + Number(blocked) === physical;
  const segments = valid
    ? [
        {
          name: 'Unreserved sellable',
          value: Number(sellable) - Number(reserved),
          color: 'bg-success'
        },
        { name: 'Reserved', value: Number(reserved), color: 'bg-info' },
        { name: 'Picked', value: Number(picked), color: 'bg-primary' },
        { name: 'Blocked', value: Number(blocked), color: 'bg-warning' }
      ]
    : [];
  return (
    <div className='grid gap-3'>
      <DetailSection
        title='Stock position'
        description='Reserved units are part of sellable stock, not additional physical units.'
      >
        <StockNumbers row={row} />
        {valid && (
          <>
            <div
              role='img'
              aria-label={segments.map((x) => x.name + ': ' + x.value).join(', ')}
              className='flex h-3 overflow-hidden rounded-full bg-muted'
            >
              {segments
                .filter((x) => x.value > 0)
                .map((x) => (
                  <div
                    key={x.name}
                    className={x.color}
                    style={{ width: (x.value / Number(physical)) * 100 + '%' }}
                  />
                ))}
            </div>
            <div className='flex flex-wrap gap-x-4 gap-y-2'>
              {segments.map((x) => (
                <span
                  key={x.name}
                  className='flex items-center gap-1.5 text-xs text-muted-foreground'
                >
                  <span className={cn('size-2 rounded-sm', x.color)} />
                  {x.name} <strong className='text-foreground'>{x.value}</strong>
                </span>
              ))}
            </div>
          </>
        )}
        {(row.safety_hold === true || row.safety_blocked === true) && (
          <p
            role='status'
            className='rounded-lg border border-warning/30 bg-warning/10 p-3 text-sm text-warning'
          >
            Safety hold active. Stock eligibility must be checked before release.
          </p>
        )}
      </DetailSection>
      <DetailSection title='Product and batch information'>
        <Fields
          data={row}
          keys={[
            'product_name',
            'sku_code',
            'pack_size',
            'batch_no',
            'original_bin_code',
            'bin_code',
            'expires_on',
            'expiry_state',
            'blocked_cause',
            'safety_hold'
          ]}
        />
      </DetailSection>
      <RelatedGroups
        row={row}
        fields={['bins', 'holds', 'evidence_ids', 'evidence_id']}
        store={store}
      />
    </div>
  );
}
export function BusinessRecordPresentation({
  data,
  store,
  view,
  detail = false
}: {
  data: unknown;
  store?: string;
  view: string;
  detail?: boolean;
}) {
  const row = asRecord(data);
  if (!row) return <RecordPresentation data={data} store={store} />;
  if (detail && view === 'Order board' && Array.isArray(row.items))
    return <OrderBusinessDetail row={row} store={store} />;
  if (detail && view === 'Product reviews' && 'approval' in row)
    return <ProductBusinessDetail row={row} store={store} />;
  if (
    ['Stock summaries', 'Stock batches & bins', 'Expiry'].includes(view) &&
    'physical_on_hand' in row
  )
    return <InventoryBusinessDetail row={row} store={store} />;
  if (view === 'Staff accounts')
    return (
      <DetailSection title='Employee profile'>
        <Fields
          data={row}
          keys={[
            'display_name',
            'employee_code',
            'login_name',
            'status',
            'mfa_enrolled',
            'created_at'
          ]}
        />
      </DetailSection>
    );
  if (view === 'Order board' && 'public_ref' in row)
    return (
      <div className='grid gap-3'>
        <OrderJourney row={row} />
        <DetailMetrics row={row} fields={[{ key: 'payable_paise', title: 'Original payable' }]} />
        <Fields
          data={row}
          keys={['channel', 'created_at', 'window_start', 'window_end', 'safety_blocked']}
        />
      </div>
    );
  if (view === 'Payment' && 'current_payable_paise' in row)
    return (
      <div className='grid gap-3'>
        <StatePill state={stateOf(row)} />
        <DetailSection title='Payment amounts'>
          <DetailMetrics
            row={row}
            fields={[
              { key: 'payable_paise', title: 'Original payable' },
              { key: 'current_payable_paise', title: 'Current payable' },
              { key: 'offline_refunded_paise', title: 'Offline refunded' }
            ]}
          />
        </DetailSection>
        <RelatedGroups row={row} fields={['door_payment', 'attempts', 'captures']} store={store} />
      </div>
    );
  if (['Damage observations', 'Adjustment and disposal requests'].includes(view))
    return (
      <div className='grid gap-3'>
        <DetailMetrics row={row} fields={[{ key: 'quantity', title: 'Affected units' }]} />
        <DetailSection title='Product, evidence and decision'>
          <Fields
            data={row}
            keys={[
              'product_name',
              'batch_no',
              'bin_code',
              'cause',
              'kind',
              'reason',
              'created_at',
              'decided_at',
              'decision_reason',
              'deferred'
            ]}
          />
          <RelatedGroups row={row} fields={['evidence_id', 'evidence_ids']} store={store} />
        </DetailSection>
      </div>
    );
  return <RecordPresentation data={data} store={store} overview={!detail} />;
}
export function RecordPresentation({
  data,
  store,
  overview = false
}: {
  data: unknown;
  store?: string;
  overview?: boolean;
}) {
  if (Array.isArray(data))
    return data.length ? (
      <div className='grid gap-3'>
        {data.map((r, i) => (
          <section key={i} className='rounded-xl border p-4'>
            <p className='font-semibold mb-3'>
              {recordTitle(asRecord(r) ?? {}, 'Record ' + (i + 1))}
            </p>
            <RecordPresentation data={r} store={store} />
          </section>
        ))}
      </div>
    ) : (
      <p className='text-sm text-muted-foreground'>No related records.</p>
    );
  const row = asRecord(data);
  if (!row) return <p className='text-sm text-muted-foreground'>No details available.</p>;
  const isOrder = 'public_ref' in row && 'payable_paise' in row && 'status' in row;
  const stockKeys = [
    'physical_on_hand',
    'available',
    'sellable_on_hand',
    'reserved',
    'picked_for_orders',
    'blocked_on_hand'
  ];
  const keys = [
    ...new Set([...preferred, ...Object.keys(row).filter((k) => !grouped.has(k))])
  ].filter(
    (k) =>
      !stockKeys.includes(k) &&
      !['status', 'state', 'review_status', 'outcome'].includes(k) &&
      !k.endsWith('_id') &&
      !k.endsWith('_revision') &&
      k !== 'id' &&
      k !== 'revision' &&
      plain(row[k])
  );
  return (
    <div className='grid gap-3'>
      {stateOf(row) && (
        <div>
          <StatePill state={stateOf(row)} />
        </div>
      )}
      {isOrder && <OrderJourney row={row} />}
      <StockNumbers row={row} />
      <ProductChecks row={row} />
      <Fields data={row} keys={overview ? keys.slice(0, 9) : keys.slice(0, 24)} />
      {!overview &&
        Object.entries(row)
          .filter(
            ([k, v]) => grouped.has(k) && !['approval', 'authenticity'].includes(k) && present(v)
          )
          .map(([k, v]) => <FieldGroup key={k} field={k} value={v} store={store} depth={0} />)}
      {keys.length === 0 &&
        !stockKeys.some((k) => k in row) &&
        !stateOf(row) &&
        !Object.keys(row).some((k) => grouped.has(k)) && (
          <p className='text-sm text-muted-foreground'>
            No plain-language summary is available for this record. Expand full record to inspect
            the source fields.
          </p>
        )}
    </div>
  );
}

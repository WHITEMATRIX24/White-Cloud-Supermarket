import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { label, type RecordRow } from '@/features/operations/api/service';
import type { Store } from '@/features/operations/api/session';
import type { ActionForm } from '@/features/operations/api/contract';
import { asRecord, StatePill, readableValue } from './record-presentation';
import Link from 'next/link';

const gapInfo: Record<string, { title: string; route: string; view: string }> = {
  LEGAL_ENTITY_INACTIVE: {
    title: 'Active legal entity required',
    route: 'platform',
    view: 'Legal entities'
  },
  OPERATING_HOURS_MISSING: {
    title: 'Configure operating hours',
    route: 'planning',
    view: 'Operating schedules'
  },
  POSTCODE_COVERAGE_MISSING: {
    title: 'Add delivery postcode coverage',
    route: 'platform',
    view: 'Postcode coverage'
  },
  DELIVERY_FEE_MISSING: {
    title: 'Configure delivery fees',
    route: 'planning',
    view: 'Delivery fee rules'
  },
  CAPACITY_POLICY_MISSING: {
    title: 'Configure delivery capacity',
    route: 'planning',
    view: 'Capacity policies'
  }
};
const blockerInfo: Record<string, { route: string; view?: string; tab?: string }> = {
  ACTIVE_PICK_TASKS: { route: 'fulfilment', tab: 'Orders' },
  ACTIVE_DELIVERY_TASKS: { route: 'delivery' },
  UNRESOLVED_SETTLEMENTS: { route: 'delivery', view: 'Cash settlements' },
  UNSETTLED_CASH: { route: 'delivery', view: 'Cash settlements' },
  UNCLEARED_INVENTORY_EXCEPTIONS: { route: 'inventory', view: 'Exceptions' },
  ACTIVE_CAPACITY_ALLOCATIONS: { route: 'orders', view: 'Capacity allocations' },
  UNRESOLVED_ONLINE_REFUNDS: { route: 'reconciliation', view: 'Refund requests' }
};
function href(store: string, target: { route: string; view?: string; tab?: string }) {
  const q = new URLSearchParams({ store });
  if (target.view) q.set('view', target.view);
  if (target.tab) q.set('tab', target.tab);
  return '/dashboard/' + target.route + '?' + q;
}
export function StoreReadinessPanel({ data, store }: { data: RecordRow; store: string }) {
  const missing = Array.isArray(data.activation_missing)
    ? data.activation_missing.filter((x): x is string => typeof x === 'string')
    : null;
  const blockers = asRecord(data.deactivation_blockers);
  if (!missing || !blockers || typeof data.active !== 'boolean')
    return <p className='text-sm text-muted-foreground'>Readiness information unavailable.</p>;
  const entries = Object.entries(blockers).filter(([, v]) => typeof v === 'number' && v > 0);
  return (
    <div className='grid gap-4'>
      <div className='flex flex-wrap gap-3 items-center'>
        <StatePill state={data.active ? 'ACTIVE' : 'INACTIVE'} />
        <span className='text-sm text-muted-foreground'>Latest server readiness check</span>
      </div>
      <section className='rounded-xl border p-4'>
        <h4 className='font-semibold'>Store activation checklist</h4>
        <p className='text-sm text-muted-foreground mt-1'>
          Requirements checked by the server before activating this store.
        </p>
        <div className='mt-3 divide-y'>
          {Object.entries(gapInfo).map(([code, g]) => {
            const needs = missing.includes(code);
            return (
              <div key={code} className='flex flex-wrap items-center gap-3 py-3'>
                <span className={needs ? 'text-destructive' : 'text-primary'}>
                  {needs ? (
                    <Icons.warning className='size-5' />
                  ) : (
                    <Icons.circleCheck className='size-5' />
                  )}
                </span>
                <span className='flex-1 text-sm font-medium'>{g.title}</span>
                {needs ? (
                  <Link
                    className='text-primary text-sm font-semibold hover:underline'
                    href={href(store, g)}
                  >
                    Open settings
                  </Link>
                ) : (
                  <span className='text-xs text-muted-foreground'>Requirement met</span>
                )}
              </div>
            );
          })}
          {missing
            .filter((c) => !gapInfo[c])
            .map((c) => (
              <p key={c} className='py-2 text-sm text-destructive'>
                {label(c.toLowerCase())}
              </p>
            ))}
        </div>
      </section>
      <section className='rounded-xl border p-4'>
        <h4 className='font-semibold'>Before closing the store</h4>
        <p className='text-sm text-muted-foreground mt-1'>
          Resolve outstanding work before deactivating a branch.
        </p>
        {entries.length === 0 ? (
          <p className='mt-3 flex gap-2 items-center text-sm'>
            <Icons.circleCheck className='size-5 text-primary' />
            No deactivation blockers reported.
          </p>
        ) : (
          <div className='grid gap-2 mt-3'>
            {entries.map(([key, value]) => (
              <div key={key} className='flex flex-wrap gap-2 items-center rounded-lg border p-3'>
                <Icons.warning className='size-5 text-destructive' />
                <span className='flex-1 text-sm'>{label(key.toLowerCase())}</span>
                <strong className='tabular-nums'>{String(value)}</strong>
                <Link
                  className='text-primary text-sm font-medium hover:underline'
                  href={href(store, blockerInfo[key] ?? { route: 'orders' })}
                >
                  Review
                </Link>
              </div>
            ))}
          </div>
        )}
      </section>
      <p className='text-xs text-muted-foreground'>
        Readiness is informational. The server rechecks these conditions when a change is submitted.
      </p>
    </div>
  );
}
export function EmployeeAccessPanel({
  record,
  stores,
  revoke,
  onAction
}: {
  record: RecordRow;
  stores: Store[];
  revoke?: ActionForm;
  onAction?: (f: ActionForm, c?: RecordRow) => void;
}) {
  const grants = Array.isArray(record.roles)
    ? record.roles.map(asRecord).filter((r): r is RecordRow => !!r)
    : [];
  return (
    <div className='grid gap-3'>
      <div className='grid sm:grid-cols-2 gap-3'>
        <div className='rounded-xl border p-4'>
          <p className='text-xs text-muted-foreground'>Account status</p>
          <div className='mt-2'>
            <StatePill state={String(record.status ?? '')} />
          </div>
        </div>
        <div className='rounded-xl border p-4'>
          <p className='text-xs text-muted-foreground'>Authenticator enrollment</p>
          <p className='mt-2 flex gap-2 items-center font-medium'>
            {record.mfa_enrolled === true ? (
              <Icons.circleCheck className='size-5 text-primary' />
            ) : (
              <Icons.info className='size-5' />
            )}
            {record.mfa_enrolled === true
              ? 'Enrolled'
              : record.mfa_enrolled === false
                ? 'Not enrolled'
                : 'Unknown'}
          </p>
        </div>
      </div>
      <div className='rounded-xl border p-4'>
        <h4 className='font-semibold'>Store and role assignments</h4>
        <p className='text-sm text-muted-foreground mt-1'>
          Each grant defines where the employee can work and what they can access.
        </p>
        {grants.length === 0 ? (
          <p className='mt-3 text-sm text-muted-foreground'>No role assignments returned.</p>
        ) : (
          <div className='grid gap-2 mt-3'>
            {grants.map((g, i) => {
              const name =
                g.store_id === null
                  ? 'Global access'
                  : (stores.find((s) => s.id === g.store_id)?.name ?? 'Store name unavailable');
              return (
                <div className='rounded-lg border p-3' key={String(g.id ?? i)}>
                  <div className='flex flex-wrap items-center gap-2'>
                    <Icons.teams className='size-5 text-primary' />
                    <div className='flex-1'>
                      <p className='font-semibold'>{readableValue('role_code', g.role_code)}</p>
                      <p className='text-sm text-muted-foreground'>{name}</p>
                    </div>
                    {revoke &&
                      onAction &&
                      typeof g.id === 'string' &&
                      typeof record.id === 'string' && (
                        <Button
                          variant='outline'
                          onClick={() =>
                            onAction(revoke, { user_id: record.id, assignment_id: g.id })
                          }
                        >
                          Review removal
                        </Button>
                      )}
                  </div>
                  {Array.isArray(g.permissions) && (
                    <details className='mt-3 border-t pt-2'>
                      <summary className='cursor-pointer text-sm text-muted-foreground'>
                        {g.permissions.length} granted permissions
                      </summary>
                      <div className='mt-2 flex flex-wrap gap-1'>
                        {g.permissions
                          .filter((x): x is string => typeof x === 'string')
                          .map((x) => (
                            <span key={x} className='rounded bg-muted px-2 py-1 text-xs'>
                              {label(x.toLowerCase())}
                            </span>
                          ))}
                      </div>
                    </details>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
export function TaxSummary({ record }: { record: RecordRow }) {
  return (
    <div className='grid gap-3 sm:grid-cols-2'>
      <div className='rounded-xl border p-4'>
        <p className='text-xs text-muted-foreground'>Tax rate</p>
        <p className='mt-2 text-3xl font-semibold'>
          {typeof record.rate_basis_points === 'number'
            ? (record.rate_basis_points / 100).toLocaleString('en-IN', {
                maximumFractionDigits: 2
              }) + '%'
            : 'Unavailable'}
        </p>
      </div>
      <div className='rounded-xl border p-4'>
        <p className='text-xs text-muted-foreground'>Price treatment</p>
        <p className='mt-2 font-semibold'>
          {record.tax_inclusive === true
            ? 'Tax included in price'
            : record.tax_inclusive === false
              ? 'Tax added to price'
              : 'Unknown'}
        </p>
      </div>
      <div className='rounded-xl border p-4'>
        <p className='text-xs text-muted-foreground'>Effective from</p>
        <p className='mt-2 font-medium'>{readableValue('starts_at', record.starts_at)}</p>
      </div>
      <div className='rounded-xl border p-4'>
        <p className='text-xs text-muted-foreground'>Effective until</p>
        <p className='mt-2 font-medium'>
          {record.ends_at === null
            ? 'No end date recorded'
            : readableValue('ends_at', record.ends_at)}
        </p>
      </div>
    </div>
  );
}
export function AuditSummary({ record, stores }: { record: RecordRow; stores: Store[] }) {
  const storeName =
    record.store_id === null
      ? 'Global / no store'
      : (stores.find((s) => s.id === record.store_id)?.name ?? 'Store name unavailable');
  return (
    <div className='rounded-xl border p-4 grid gap-3'>
      <div className='flex items-start gap-3'>
        <Icons.lock className='size-6 text-primary' />
        <div className='flex-1'>
          <p className='font-semibold'>
            {String(record.action ?? 'Recorded action')
              .replaceAll('.', ' · ')
              .replaceAll('_', ' ')}
          </p>
          <p className='text-xs text-muted-foreground'>
            {readableValue('occurred_at', record.occurred_at)}
          </p>
        </div>
        <StatePill state={String(record.outcome ?? '')} />
      </div>
      <div className='grid gap-2 sm:grid-cols-2 text-sm'>
        <p>
          Scope: <strong>{storeName}</strong>
        </p>
        <p>
          Resource: <strong>{readableValue('target_type', record.target_type)}</strong>
        </p>
      </div>
      <p className='text-sm text-muted-foreground'>
        Read-only audit evidence. Actor and request references are available in Full record.
      </p>
    </div>
  );
}

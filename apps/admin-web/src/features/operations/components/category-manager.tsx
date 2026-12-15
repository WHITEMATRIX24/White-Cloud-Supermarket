'use client';
import { useState, useRef } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { RecordPageSize } from './record-page-size';
import {
  operationUrl,
  operationsRequest,
  label,
  GatewayError
} from '@/features/operations/api/service';
export const categoryPath = '/v1/manager/stores/{store_id}/categories';
export const categoryRequestPath = '/v1/manager/stores/{store_id}/category-requests';
type Category = {
  id: string;
  name: string;
  parent_id: string | null;
  is_active: boolean;
  revision: number;
  declarations: Record<string, string[]>;
  expiry_required: boolean;
  min_shelf_life_days: number;
};
type Request = {
  id: string;
  name: string;
  parent_id: string | null;
  reason: string;
  status: string;
  decision_reason: string | null;
};
const optional = [
  'importer',
  'country_of_origin',
  'storage_instructions',
  'consumer_care',
  'ingredients',
  'nutrition',
  'nutrition_basis',
  'allergens',
  'veg_non_veg',
  'fssai',
  'serving_size',
  'may_contain'
];
function title(c: Category, all: Category[]): string {
  const path = [c.name];
  let parent = c.parent_id;
  const seen = new Set([c.id]);
  while (parent && !seen.has(parent)) {
    seen.add(parent);
    const r = all.find((x) => x.id === parent);
    if (!r) break;
    path.unshift(r.name);
    parent = r.parent_id;
  }
  return path.join(' / ');
}
export function CategoryManager({
  store,
  requests = false,
  initialRecord,
  initialCursor,
  initialPageSize
}: {
  store: string;
  requests?: boolean;
  initialRecord?: string;
  initialCursor?: string;
  initialPageSize?: number;
}) {
  const cache = useQueryClient();
  const [editing, setEditing] = useState<Category | null | undefined>(undefined);
  const [selection, setSelection] = useState<Request | null>(null);
  const [name, setName] = useState(''),
    [parent, setParent] = useState(''),
    [food, setFood] = useState(false),
    [expiry, setExpiry] = useState(false),
    [days, setDays] = useState('0'),
    [extra, setExtra] = useState<string[]>([]),
    [reason, setReason] = useState(''),
    [checked, setChecked] = useState(false),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState('');
  const [pages, setPages] = useState<string[]>(initialCursor ? [initialCursor] : []);
  const [pageSize, setPageSize] = useState(
    initialPageSize ?? (initialRecord || initialCursor ? 25 : 24)
  );
  const keys = useRef(new Map<string, string>());
  const cats = useQuery({
    queryKey: ['operations', store, 'categories'],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(categoryPath, store), { signal }) as Promise<Category[]>,
    retry: false
  });
  const queue = useQuery({
    queryKey: ['operations', store, 'category-requests', pages.at(-1), pageSize],
    enabled: requests,
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(categoryRequestPath, store, {
          limit: String(pageSize),
          ...(pages.length ? { after: pages.at(-1)! } : {})
        }),
        { signal }
      ) as Promise<{ items: Request[]; next_after: string | null }>,
    retry: false,
    refetchInterval: 30000
  });
  const all = cats.data ?? [];
  const categories = useRecordView(
    all
      .map((c) => ({ ...c, name_path: title(c, all) }))
      .toSorted((a, b) => a.name_path.localeCompare(b.name_path)),
    ['name_path', 'name', 'is_active', 'expiry_required', 'min_shelf_life_days', 'revision']
  );
  const categoryRequests = useRecordView(queue.data?.items ?? [], [
    'name',
    'status',
    'reason',
    'decision_reason'
  ]);

  function open(c: Category | null) {
    setEditing(c);
    setSelection(null);
    setName(c?.name ?? '');
    setParent(c?.parent_id ?? '');
    setFood(!!c?.declarations.fssai);
    setExpiry(c?.expiry_required ?? false);
    setDays(String(c?.min_shelf_life_days ?? 0));
    setExtra(Object.keys(c?.declarations ?? {}).filter((k) => optional.includes(k)));
    setReason('');
    setChecked(false);
    setNotice('');
  }
  function review(r: Request) {
    open(null);
    setEditing(undefined);
    setSelection(r);
    setName(r.name);
    setParent(r.parent_id ?? '');
  }
  async function save(outcome?: 'APPROVED' | 'REJECTED') {
    if (busy || !checked || reason.trim().length < 3) return;
    setBusy(true);
    setNotice('');
    const params: Record<string, string> = selection
      ? { request_id: selection.id }
      : editing
        ? { category_id: editing.id }
        : {};
    const path = selection
      ? categoryRequestPath + '/{request_id}/decision'
      : editing
        ? categoryPath + '/{category_id}'
        : categoryPath;
    const data = selection
      ? {
          outcome,
          reason: reason.trim(),
          food,
          expiry_required: expiry,
          min_shelf_life_days: Number(days)
        }
      : {
          name: name.trim(),
          parent_id: parent || null,
          food,
          expiry_required: expiry,
          min_shelf_life_days: Number(days),
          additional_fields: extra,
          reason: reason.trim(),
          expected_revision: editing?.revision ?? 0
        };
    const body = JSON.stringify(data),
      fingerprint = path + JSON.stringify(params) + body;
    const key = keys.current.get(fingerprint) ?? crypto.randomUUID();
    keys.current.set(fingerprint, key);
    try {
      await operationsRequest(operationUrl(path, store, params), {
        method: editing && !selection ? 'PUT' : 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
        body
      });
      setNotice('Saved. The shared category catalogue is updated.');
      setEditing(undefined);
      setSelection(null);
      await cache.invalidateQueries({ queryKey: ['operations'] });
    } catch (e) {
      setNotice(
        e instanceof GatewayError
          ? [e.message, ...e.reasons].join(' / ')
          : 'Unable to confirm result. Retry uses the same request key.'
      );
    } finally {
      setBusy(false);
    }
  }
  const form = editing !== undefined || !!selection;
  const ready =
    checked &&
    name.trim().length >= 2 &&
    reason.trim().length >= 3 &&
    /^\d+$/.test(days) &&
    Number(days) <= 3650 &&
    !busy;
  return (
    <section className='grid gap-4 rounded-xl border bg-card p-4'>
      <header className='flex flex-wrap justify-between items-center gap-2'>
        <div>
          <h2 className='font-semibold text-xl'>
            {requests ? 'Category requests' : 'Category management'}
          </h2>
          <p className='text-sm text-muted-foreground'>
            Admin manages a shared catalogue across stores. Existing safety rules cannot be removed
            through this screen.
          </p>
        </div>
        <div className='flex gap-2'>
          <Button
            variant='outline'
            onClick={() => {
              void cats.refetch();
              if (requests) void queue.refetch();
            }}
          >
            Refresh
          </Button>
          {!requests && (
            <Button disabled={busy} onClick={() => open(null)}>
              Add category
            </Button>
          )}
        </div>
      </header>
      {notice && (
        <p role='status' className='rounded-lg border p-3 text-sm'>
          {notice}
        </p>
      )}
      {cats.isError && (
        <p role='alert' className='text-destructive'>
          {cats.error.message}
        </p>
      )}
      {form && (
        <div className='grid gap-3 rounded-xl border p-4'>
          <h3 className='font-semibold'>
            {selection
              ? 'Review ' + selection.name
              : editing
                ? 'Edit ' + editing.name
                : 'Create category'}
          </h3>
          {selection ? (
            <p className='text-sm'>Receiver reason: {selection.reason}</p>
          ) : (
            <label className='grid gap-1 text-sm'>
              Category name
              <input
                className='rounded-lg border bg-background p-2'
                value={name}
                maxLength={120}
                disabled={busy}
                onChange={(e) => {
                  setName(e.target.value);
                  setChecked(false);
                }}
              />
            </label>
          )}
          <label className='grid gap-1 text-sm'>
            Parent category
            <select
              className='rounded-lg border bg-background p-2'
              value={parent}
              disabled={busy || !!selection}
              onChange={(e) => {
                setParent(e.target.value);
                setChecked(false);
              }}
            >
              <option value=''>Top-level category</option>
              {all
                .filter((c) => c.is_active && c.id !== editing?.id)
                .map((c) => (
                  <option key={c.id} value={c.id}>
                    {title(c, all)}
                  </option>
                ))}
            </select>
          </label>
          <label className='flex gap-2 text-sm'>
            <input
              type='checkbox'
              checked={food}
              disabled={busy || !!editing?.declarations.fssai}
              onChange={(e) => {
                setFood(e.target.checked);
                setChecked(false);
              }}
            />
            Packaged food category (food label declarations required)
          </label>
          <label className='flex gap-2 text-sm'>
            <input
              type='checkbox'
              checked={expiry || food}
              disabled={busy || food || !!editing?.expiry_required}
              onChange={(e) => {
                setExpiry(e.target.checked);
                setChecked(false);
              }}
            />
            Expiry date required
          </label>
          <label className='grid gap-1 text-sm'>
            Minimum remaining shelf life (days)
            <input
              className='rounded-lg border bg-background p-2'
              type='number'
              min={editing?.min_shelf_life_days ?? 0}
              max={3650}
              value={days}
              onChange={(e) => {
                setDays(e.target.value);
                setChecked(false);
              }}
              disabled={busy}
            />
          </label>
          {!selection && (
            <details className='rounded-lg border p-3'>
              <summary className='cursor-pointer text-sm font-medium'>
                Additional required label fields
              </summary>
              <div className='grid gap-2 mt-3 sm:grid-cols-2'>
                {optional.map((k) => (
                  <label key={k} className='flex items-center gap-2 text-sm'>
                    <input
                      type='checkbox'
                      checked={extra.includes(k)}
                      disabled={busy || !!editing?.declarations[k]}
                      onChange={(e) => {
                        setExtra((a) => (e.target.checked ? [...a, k] : a.filter((x) => x !== k)));
                        setChecked(false);
                      }}
                    />
                    {label(k)}
                  </label>
                ))}
              </div>
            </details>
          )}
          <p className='text-xs text-muted-foreground'>
            Manufacturer remains mandatory. A child inherits its parent rules when created or
            edited. New category rules apply when products are reviewed and published.
          </p>
          <label className='grid gap-1 text-sm'>
            Decision reason
            <textarea
              className='rounded-lg border bg-background p-2'
              rows={2}
              maxLength={500}
              disabled={busy}
              value={reason}
              onChange={(e) => {
                setReason(e.target.value);
                setChecked(false);
              }}
            />
          </label>
          <label className='flex gap-2 text-sm'>
            <input
              type='checkbox'
              checked={checked}
              disabled={busy}
              onChange={(e) => setChecked(e.target.checked)}
            />
            I reviewed the category name, parent and applicable safety requirements.
          </label>
          <div className='flex flex-wrap gap-2'>
            {selection ? (
              <>
                <Button disabled={!ready} onClick={() => void save('APPROVED')}>
                  Approve request
                </Button>
                <Button
                  variant='destructive'
                  disabled={!ready}
                  onClick={() => void save('REJECTED')}
                >
                  Reject request
                </Button>
              </>
            ) : (
              <Button disabled={!ready} onClick={() => void save()}>
                {busy ? 'Saving...' : 'Save category'}
              </Button>
            )}
            <Button
              variant='outline'
              disabled={busy}
              onClick={() => {
                setEditing(undefined);
                setSelection(null);
              }}
            >
              Cancel
            </Button>
          </div>
        </div>
      )}
      {requests ? (
        <>
          <RecordViewControls controls={categoryRequests} />
          {queue.isError ? (
            <p role='alert'>{queue.error.message}</p>
          ) : queue.isPending ? (
            <p>Loading requests...</p>
          ) : categoryRequests.records.length === 0 ? (
            <p className='text-muted-foreground'>No matching category requests on this page.</p>
          ) : (
            <div
              className={
                categoryRequests.cardMode
                  ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
                  : 'grid gap-2'
              }
            >
              {categoryRequests.records.map((r) => (
                <article
                  key={r.id}
                  className={
                    'rounded-xl border p-3 ' + (r.id === initialRecord ? 'border-primary' : '')
                  }
                >
                  <div className='flex items-center justify-between gap-2'>
                    <div>
                      <p className='font-semibold'>{r.name}</p>
                      <p className='text-xs text-muted-foreground'>
                        {r.parent_id
                          ? (all.find((c) => c.id === r.parent_id)?.name ?? 'Parent category')
                          : 'Top-level category'}{' '}
                        / {r.status}
                      </p>
                    </div>
                    {r.status === 'PENDING' && (
                      <Button variant='outline' disabled={busy} onClick={() => review(r)}>
                        Review
                      </Button>
                    )}
                  </div>
                  <p className='text-sm mt-2'>{r.reason}</p>
                  {r.decision_reason && (
                    <p className='text-sm text-muted-foreground'>Decision: {r.decision_reason}</p>
                  )}
                </article>
              ))}
            </div>
          )}
          <div className='flex flex-wrap items-center justify-end gap-2'>
            <RecordPageSize
              size={pageSize}
              disabled={busy}
              onChange={(n) => {
                setPageSize(n);
                setPages([]);
              }}
            />
            <Button
              variant='outline'
              disabled={!pages.length || busy}
              onClick={() => setPages((a) => a.slice(0, -1))}
            >
              Previous
            </Button>
            <Button
              variant='outline'
              disabled={!queue.data?.next_after || busy}
              onClick={() => setPages((a) => [...a, queue.data!.next_after!])}
            >
              Next
            </Button>
          </div>
        </>
      ) : (
        <>
          <RecordViewControls controls={categories} paginated={false} />
          {cats.isPending ? (
            <p>Loading categories...</p>
          ) : (
            <div
              className={
                categories.cardMode
                  ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
                  : 'grid gap-2'
              }
            >
              {categories.records.map((c) => (
                <article
                  key={c.id}
                  className={
                    categories.cardMode
                      ? 'rounded-xl border p-3 grid gap-2'
                      : 'rounded-xl border p-3 flex flex-wrap items-center justify-between gap-2'
                  }
                >
                  <div>
                    <p className='font-semibold'>{title(c, all)}</p>
                    <p className='text-sm text-muted-foreground'>
                      {c.expiry_required ? 'Expiry required' : 'Expiry if applicable'} ?{' '}
                      {Object.keys(c.declarations).length} category label rules
                    </p>
                  </div>
                  <Button variant='outline' disabled={busy} onClick={() => open(c)}>
                    Edit
                  </Button>
                </article>
              ))}
              {!categories.records.length && (
                <p className='text-sm text-muted-foreground'>No matching categories.</p>
              )}
            </div>
          )}
        </>
      )}
    </section>
  );
}

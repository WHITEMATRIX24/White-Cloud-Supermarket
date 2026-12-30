'use client';
import { parseRupees } from '@/features/operations/api/money';
import { useState, useRef } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import {
  operationUrl,
  operationsRequest,
  formatValue,
  GatewayError
} from '@/features/operations/api/service';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { RecordPageSize } from './record-page-size';
const path = '/v1/manager/stores/{store_id}/cash-settlements';
type Collection = {
  order_id: string;
  public_ref: string;
  rider_id: string;
  rider_name: string | null;
  amount_paise: number;
  collected_at: string;
};
export function CashReceiptPanel({ store, superAdmin }: { store: string; superAdmin: boolean }) {
  const cache = useQueryClient();
  const [pages, setPages] = useState<string[]>([]),
    [chosen, setChosen] = useState<Collection[]>([]),
    [amount, setAmount] = useState(''),
    [confirmed, setConfirmed] = useState(false),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState('');
  const [pageSize, setPageSize] = useState(24);
  const keys = useRef(new Map<string, string>());
  const after = pages.at(-1);
  const q = useQuery({
    queryKey: ['operations', store, 'unsettled-cash', after, pageSize],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(path + '/unsettled', store, {
          limit: String(pageSize),
          ...(after ? { after } : {})
        }),
        { signal }
      ) as Promise<Collection[]>,
    retry: false
  });
  const presentation = useRecordView(q.data ?? [], [
    'public_ref',
    'rider_name',
    'amount_paise',
    'collected_at'
  ]);
  const rider = chosen[0]?.rider_id;
  const expected = chosen.reduce((n, r) => n + r.amount_paise, 0);
  const cents = parseRupees(amount) ?? -1;
  const valid =
    /^\d+(\.\d{1,2})?$/.test(amount) && Number.isSafeInteger(cents) && cents >= 0 && cents <= 1e12;
  async function save() {
    if (busy || !rider || !chosen.length || !valid || !confirmed) return;
    setBusy(true);
    setNotice('');
    const body = JSON.stringify({
      rider_id: rider,
      order_ids: chosen.map((r) => r.order_id).toSorted(),
      received_paise: cents
    });
    const key = keys.current.get(body) ?? crypto.randomUUID();
    keys.current.set(body, key);
    try {
      const result = (await operationsRequest(operationUrl(path, store), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
        body
      })) as { state: string };
      setNotice(
        result.state === 'VARIANCE'
          ? superAdmin
            ? 'Cash received. Open the settlement to review the difference yourself.'
            : 'Cash received. Another manager or Super Admin must review the difference.'
          : 'Cash received and matched.'
      );
      setChosen([]);
      setAmount('');
      setConfirmed(false);
      await cache.invalidateQueries({ queryKey: ['operations'] });
      void cache.invalidateQueries({ queryKey: ['overview'] });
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
  return (
    <section className='rounded-xl border bg-card p-4 space-y-3'>
      <h3 className='font-semibold'>Receive cash from a rider</h3>
      <p className='text-sm text-muted-foreground'>
        Select actual unsettled cash collections for one rider. The system calculates the expected
        amount.
      </p>
      <RecordViewControls controls={presentation} />
      {q.isError ? (
        <p role='alert' className='text-sm text-destructive'>
          {q.error.message}{' '}
          <Button variant='outline' onClick={() => q.refetch()}>
            Retry
          </Button>
        </p>
      ) : q.isPending ? (
        <p>Loading collections...</p>
      ) : presentation.records.length === 0 ? (
        <p className='text-sm text-muted-foreground'>
          No matching unsettled cash collections on this page.
        </p>
      ) : (
        <div
          className={
            presentation.cardMode
              ? 'grid gap-2 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
              : 'grid gap-2'
          }
        >
          {presentation.records.map((row) => (
            <label
              key={row.order_id}
              className={
                presentation.cardMode
                  ? 'flex flex-wrap items-start gap-2 rounded-lg border p-3 text-sm'
                  : 'flex items-center gap-3 rounded-lg border p-3 text-sm'
              }
            >
              <input
                type='checkbox'
                checked={chosen.some((x) => x.order_id === row.order_id)}
                disabled={
                  busy ||
                  (!!rider && rider !== row.rider_id) ||
                  (chosen.length >= 200 && !chosen.some((x) => x.order_id === row.order_id))
                }
                onChange={(e) => {
                  setChosen((a) =>
                    e.target.checked ? [...a, row] : a.filter((x) => x.order_id !== row.order_id)
                  );
                  setConfirmed(false);
                }}
              />
              <span className='min-w-0 flex-1 break-words'>
                <strong>{row.public_ref}</strong>
                <span className='block text-muted-foreground'>
                  {row.rider_name ?? 'Assigned rider'}
                </span>
              </span>
              <strong>{formatValue('amount_paise', row.amount_paise)}</strong>
            </label>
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
          disabled={!pages.length || busy || q.isFetching}
          onClick={() => setPages((a) => a.slice(0, -1))}
        >
          Previous
        </Button>
        <Button
          variant='outline'
          disabled={q.data?.length !== pageSize || busy || q.isFetching}
          onClick={() => {
            const last = q.data?.at(-1);
            if (last) setPages((a) => [...a, last.order_id]);
          }}
        >
          Next
        </Button>
      </div>
      {chosen.length > 0 && (
        <div className='grid gap-3 rounded-lg bg-muted/30 p-3'>
          <div className='flex flex-wrap gap-2 justify-between'>
            <strong>
              {chosen.length} orders selected / {chosen[0].rider_name ?? 'Rider'}
            </strong>
            <Button
              size='sm'
              variant='outline'
              disabled={busy}
              onClick={() => {
                setChosen([]);
                setConfirmed(false);
              }}
            >
              Clear selection
            </Button>
          </div>
          <p>
            Expected: <strong>{formatValue('amount_paise', expected)}</strong>
          </p>
          <label className='grid gap-1 text-sm'>
            Cash actually received (INR)
            <input
              value={amount}
              inputMode='decimal'
              className='rounded-lg border bg-background p-2'
              disabled={busy}
              onChange={(e) => {
                setAmount(e.target.value);
                setConfirmed(false);
              }}
            />
          </label>
          {valid && (
            <p className='text-sm'>Difference: {formatValue('variance_paise', cents - expected)}</p>
          )}
          <label className='flex items-center gap-2 text-sm'>
            <input
              type='checkbox'
              checked={confirmed}
              disabled={busy}
              onChange={(e) => setConfirmed(e.target.checked)}
            />
            I counted the cash physically and confirm the selected collections.
          </label>
          <Button disabled={busy || !valid || !confirmed} onClick={() => void save()}>
            {busy ? 'Recording...' : 'Record cash receipt'}
          </Button>
        </div>
      )}
      {notice && (
        <p role='status' className='text-sm border rounded-lg p-3'>
          {notice}
        </p>
      )}
    </section>
  );
}

'use client';

import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogTitle, DialogDescription } from '@/components/ui/dialog';
import { Icons } from '@/components/icons';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { RecordPageSize } from './record-page-size';
import { operationUrl, operationsRequest, GatewayError } from '@/features/operations/api/service';

export const supplierPath = '/v1/manager/stores/{store_id}/supplier-requests';
type Request = {
  id: string;
  name: string;
  phone: string;
  gstin: string | null;
  address: string;
  invoice_evidence_id: string;
  status: 'PENDING' | 'APPROVED' | 'REJECTED';
  requester_name: string | null;
  decision_reason: string | null;
  created_at: string;
  decided_at: string | null;
};
type Queue = {
  items: Request[];
  pending: number;
  approved: number;
  rejected: number;
  next_after: string | null;
};
export function SupplierQueue({
  store,
  initialRecord,
  initialCursor,
  initialPageSize
}: {
  store: string;
  initialRecord?: string;
  initialCursor?: string;
  initialPageSize?: number;
}) {
  const cache = useQueryClient();
  const [status, setStatus] = useState<'PENDING' | 'APPROVED' | 'REJECTED'>('PENDING');
  const [pages, setPages] = useState<string[]>(initialCursor ? [initialCursor] : []);
  const [pageSize, setPageSize] = useState(
    initialPageSize ?? (initialRecord || initialCursor ? 25 : 24)
  );
  const [choice, setSelected] = useState<Request | null>(null);
  const [dismissed, setDismissed] = useState(false);
  const [reason, setReason] = useState('');
  const [checked, setChecked] = useState(false);
  const [loaded, setLoaded] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [command, setCommand] = useState<{ signature: string; key: string } | null>(null);
  const after = pages.at(-1);
  const q = useQuery({
    queryKey: ['supplier-queue', store, status, after, pageSize],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(supplierPath, store, {
          status,
          limit: String(pageSize),
          ...(after ? { after } : {})
        }),
        { signal }
      ) as Promise<Queue>,
    refetchInterval: 30000,
    retry: false
  });
  const presentation = useRecordView(
    q.data?.items ?? [],
    ['name', 'requester_name', 'phone', 'address', 'status', 'created_at', 'decided_at'],
    true
  );
  const selected =
    choice ??
    (!dismissed && initialRecord ? q.data?.items.find((r) => r.id === initialRecord) : undefined) ??
    null;
  function open(row: Request) {
    setSelected(row);
    setReason('');
    setChecked(false);
    setLoaded(false);
    setCommand(null);
    setNotice('');
  }
  async function decide(outcome: 'APPROVED' | 'REJECTED') {
    if (
      !selected ||
      busy ||
      reason.trim().length < 3 ||
      (outcome === 'APPROVED' && (!loaded || !checked))
    )
      return;
    setBusy(true);
    setNotice('');
    const body = { outcome, reason: reason.trim() };
    const signature = JSON.stringify([selected.id, body]);
    const key = command?.signature === signature ? command.key : crypto.randomUUID();
    setCommand({ signature, key });
    try {
      await operationsRequest(
        operationUrl(supplierPath + '/{request_id}/decision', store, { request_id: selected.id }),
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
          body: JSON.stringify(body)
        }
      );
      setSelected(null);
      setDismissed(true);
      setNotice(
        outcome === 'APPROVED'
          ? 'Supplier approved and available for receiving.'
          : 'Request rejected. The Receiver can see the reason.'
      );
      await cache.invalidateQueries({ queryKey: ['supplier-queue', store] });
      await cache.invalidateQueries({ queryKey: ['supplier-alert', store] });
    } catch (e) {
      setNotice(
        e instanceof GatewayError && e.code === 'SUPPLIER_ALREADY_REGISTERED'
          ? 'A matching supplier is already registered. Reject the duplicate request with a reason.'
          : e instanceof Error
            ? e.message
            : 'Unable to save decision'
      );
    } finally {
      setBusy(false);
    }
  }
  const invoice = selected
    ? operationUrl('/v1/staff/ingestion/evidence/{evidence_id}', store, {
        evidence_id: selected.invoice_evidence_id
      })
    : '';
  return (
    <section className='grid gap-4'>
      <div className='rounded-2xl border bg-card p-5'>
        <div className='flex items-center justify-between gap-3'>
          <div>
            <h2 className='text-xl font-semibold'>Supplier onboarding</h2>
            <p className='text-sm text-muted-foreground'>
              Review requests from this store. Approved suppliers join the existing supplier
              catalogue.
            </p>
          </div>
          <Button variant='outline' onClick={() => q.refetch()} disabled={q.isFetching}>
            Refresh
          </Button>
        </div>
        <div className='mt-4 grid grid-cols-3 gap-3'>
          {(
            [
              ['PENDING', 'Pending', q.data?.pending],
              ['APPROVED', 'Approved', q.data?.approved],
              ['REJECTED', 'Rejected', q.data?.rejected]
            ] as const
          ).map(([v, label, n]) => (
            <button
              key={v}
              type='button'
              aria-pressed={status === v}
              onClick={() => {
                setStatus(v);
                setDismissed(true);
                setPages([]);
              }}
              className={
                'rounded-xl border p-3 text-left ' +
                (v === status ? 'border-primary bg-primary/5' : 'bg-muted/20')
              }
            >
              <p className='text-xs text-muted-foreground'>{label}</p>
              <p className='text-2xl font-semibold'>{n ?? '—'}</p>
            </button>
          ))}
        </div>
      </div>
      <RecordViewControls controls={presentation} />
      {!selected && notice && (
        <p role='status' className='rounded-xl border p-3 text-sm'>
          {notice}
        </p>
      )}
      {q.isError ? (
        <p role='alert' className='rounded-xl border p-4 text-destructive'>
          Supplier requests could not be loaded. {q.error.message}
        </p>
      ) : q.isPending ? (
        <p>Loading requests…</p>
      ) : presentation.records.length === 0 ? (
        <div className='rounded-xl border p-8 text-center'>
          <Icons.circleCheck className='mx-auto size-8 text-primary' />
          <p className='mt-2 font-medium'>
            {presentation.total
              ? 'No matching supplier requests'
              : 'No ' + status.toLowerCase() + ' supplier requests'}
          </p>
        </div>
      ) : (
        <div
          className={
            presentation.cardMode
              ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
              : 'grid gap-2'
          }
        >
          {presentation.records.map((row) => (
            <article
              key={row.id}
              className={
                presentation.cardMode
                  ? 'rounded-xl border bg-card p-3 grid gap-2'
                  : 'rounded-xl border bg-card p-3 grid gap-2 lg:grid-cols-[2fr_1fr_2fr_auto] lg:items-center'
              }
            >
              <div className='flex items-center gap-3'>
                <span className='rounded-xl bg-primary/10 p-3 text-primary'>
                  <Icons.workspace className='size-6' />
                </span>
                <div className='min-w-0 flex-1'>
                  <h3 className='font-semibold break-words'>{row.name}</h3>
                  <p className='text-xs text-muted-foreground'>
                    Requested by {row.requester_name ?? 'Receiver'}
                  </p>
                </div>
                <span className='text-xs font-medium rounded-full bg-muted px-2 py-1'>
                  {row.status}
                </span>
              </div>
              <p className='text-sm'>{row.phone}</p>
              <p className='text-sm break-words'>{row.address}</p>
              {row.decision_reason && (
                <p className='text-sm text-muted-foreground'>Decision: {row.decision_reason}</p>
              )}
              <Button variant='outline' onClick={() => open(row)}>
                {row.status === 'PENDING' ? 'Review supplier' : 'View details'}
              </Button>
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
            setDismissed(true);
          }}
        />
        <Button
          variant='outline'
          disabled={!pages.length || q.isFetching}
          onClick={() => setPages((p) => p.slice(0, -1))}
        >
          Previous
        </Button>
        <Button
          variant='outline'
          disabled={!q.data?.next_after || q.isFetching}
          onClick={() => setPages((p) => [...p, q.data!.next_after!])}
        >
          Next
        </Button>
      </div>
      {selected && (
        <Dialog
          open
          onOpenChange={(open) => {
            if (!open && !busy) {
              setSelected(null);
              setDismissed(true);
            }
          }}
        >
          <DialogContent className='max-h-[90dvh] overflow-y-auto sm:max-w-2xl'>
            <DialogTitle>{selected.name}</DialogTitle>
            <DialogDescription>
              Check the actual invoice and supplier information before making a decision.
            </DialogDescription>
            <div className='grid grid-cols-2 gap-2 rounded-xl bg-muted/30 p-3 text-sm'>
              <p>Phone: {selected.phone}</p>
              <p>GSTIN: {selected.gstin ?? 'Not provided'}</p>
              <p className='col-span-2'>Address: {selected.address}</p>
              <p className='col-span-2'>Requested by: {selected.requester_name ?? 'Receiver'}</p>
            </div>
            <a
              href={invoice}
              target='_blank'
              rel='noopener noreferrer'
              className='rounded-xl border p-3 block text-center'
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={invoice}
                alt='Supporting supplier invoice'
                className='h-64 w-full object-contain'
                onLoad={() => setLoaded(true)}
                onError={() => setLoaded(false)}
              />
              <span className='text-sm text-primary underline'>Open full invoice</span>
            </a>
            {selected.status === 'PENDING' ? (
              <>
                <label className='flex items-start gap-2 text-sm'>
                  <input
                    type='checkbox'
                    disabled={!loaded || busy}
                    checked={checked}
                    onChange={(e) => setChecked(e.target.checked)}
                  />
                  I have reviewed the invoice and supplier identity.
                </label>
                <label className='grid gap-2 text-sm'>
                  Decision reason
                  <textarea
                    value={reason}
                    onChange={(e) => setReason(e.target.value)}
                    disabled={busy}
                    maxLength={500}
                    className='rounded-lg border bg-background p-3'
                    rows={3}
                    placeholder='Record the reason for approval or rejection'
                  />
                </label>
                <div className='flex flex-wrap justify-end gap-2'>
                  <Button
                    variant='outline'
                    disabled={busy || reason.trim().length < 3}
                    onClick={() => decide('REJECTED')}
                  >
                    Reject
                  </Button>
                  <Button
                    disabled={busy || !loaded || !checked || reason.trim().length < 3}
                    onClick={() => decide('APPROVED')}
                  >
                    {busy ? 'Saving…' : 'Approve supplier'}
                  </Button>
                </div>
              </>
            ) : (
              <p className='text-sm'>
                Decision: {selected.status} · {selected.decision_reason}
              </p>
            )}
            {notice && (
              <p role='status' className='text-sm'>
                {notice}
              </p>
            )}
          </DialogContent>
        </Dialog>
      )}
    </section>
  );
}

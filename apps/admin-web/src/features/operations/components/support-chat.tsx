'use client';
import { useEffect, useRef, useState } from 'react';
import { CustomerReturnPanel } from './customer-return-panel';
import { supportSteps } from './support-steps';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Textarea } from '@/components/ui/textarea';
import { Badge } from '@/components/ui/badge';
import Link from 'next/link';
import {
  operationUrl,
  operationsRequest,
  formatValue,
  GatewayError,
  type RecordRow
} from '@/features/operations/api/service';
import type { ActionForm } from '@/features/operations/api/contract';

const base = '/v1/manager/stores/{store_id}/support-cases/{case_id}';
type Message = {
  id: string;
  sender?: 'CUSTOMER' | 'SUPPORT';
  visibility: string;
  message: string;
  created_at: string;
};
type Detail = {
  id: string;
  order_id: string;
  category: string;
  state: string;
  revision: number;
  order_reference?: string;
  order_status?: string;
  order_total_paise?: number;
  messages: Message[];
  return_status?: string | null;
  return_refund_cap_paise?: number | null;
  refund_status?: string | null;
  refund_amount_paise?: number | null;
  offline_refund_id?: string | null;
  payout_reference?: string | null;
  payout_recorded_at?: string | null;
  payout_same_operator?: boolean | null;
  payout_requires_other_operator?: boolean;
  credit_note_number?: string | null;
};
export function SupportChat({
  superAdmin,
  store,
  id,
  identity,
  forms,
  onAction
}: {
  store: string;
  id: string;
  identity: string;
  forms: ActionForm[];
  superAdmin: boolean;
  onAction: (f: ActionForm, r?: RecordRow) => void;
}) {
  const cache = useQueryClient();
  const key = ['operations', identity, store, 'support-chat', id];
  const q = useQuery({
    queryKey: key,
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(base, store, { case_id: id }), { signal }) as Promise<Detail>,
    refetchInterval: 3000,
    refetchIntervalInBackground: false,
    retry: false
  });
  const [draft, setDraft] = useState(''),
    [internal, setInternal] = useState(false),
    [busy, setBusy] = useState(false),
    [error, setError] = useState('');
  const [pending, setPending] = useState<{ body: string; key: string } | null>(null);
  const [transition, setTransition] = useState<{ body: string; key: string; label: string } | null>(null);
  const scroll = useRef<HTMLDivElement>(null);
  const last = useRef('');
  const data = q.data;
  const latest = data?.messages.at(-1)?.id ?? '';
  useEffect(() => {
    if (latest !== last.current) {
      const el = scroll.current;
      if (el && (!last.current || el.scrollHeight - el.scrollTop - el.clientHeight < 140))
        el.scrollTop = el.scrollHeight;
      last.current = latest;
    }
  }, [latest]);
  const canSend = forms.some((f) => f.path.endsWith('/messages'));
  const locked = !data || ['RESOLVED', 'CLOSED'].includes(data.state);
  async function send() {
    if (busy || !canSend || locked || draft.trim().length < 3 || draft.length > 2000) return;
    const body = JSON.stringify({ message: draft.trim(), internal });
    const request = pending ?? { body, key: crypto.randomUUID() };
    setPending(request);
    setBusy(true);
    setError('');
    try {
      await operationsRequest(operationUrl(base + '/messages', store, { case_id: id }), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': request.key },
        body: request.body
      });
      setDraft('');
      setPending(null);
      setInternal(false);
      await q.refetch();
      if (scroll.current) scroll.current.scrollTop = scroll.current.scrollHeight;
      void cache.invalidateQueries({ queryKey: ['overview'] });
    } catch (e) {
      setError(e instanceof GatewayError ? e.message : 'Result uncertain. Retry the same message.');
      if (e instanceof GatewayError && e.status < 500 && e.status !== 429) setPending(null);
    } finally {
      setBusy(false);
    }
  }
  async function changeState(step: { state: string; label: string; reason: string }) {
    if (!data || busy || pending) return;
    const request = transition ?? {
      body: JSON.stringify({ state: step.state, expected_revision: data.revision, reason: step.reason }),
      key: crypto.randomUUID(),
      label: step.label
    };
    setBusy(true);
    setTransition(request);
    setError('');
    try {
      await operationsRequest(operationUrl(base + '/state', store, { case_id: id }), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': request.key },
        body: request.body
      });
      await q.refetch();
      setTransition(null);
      void cache.invalidateQueries({ queryKey: ['operations', identity, store] });
      void cache.invalidateQueries({ queryKey: ['overview'] });
    } catch (e) {
      setError(e instanceof GatewayError ? e.message : 'Result uncertain. Retry the same action.');
      if (e instanceof GatewayError && e.status < 500 && e.status !== 429) {
        setTransition(null);
        await q.refetch();
      }
    } finally {
      setBusy(false);
    }
  }
  if (!data)
    return (
      <section className='rounded-xl border p-5'>
        {q.isError ? (
          <>
            <p>{q.error.message}</p>
            <Button onClick={() => q.refetch()}>Retry</Button>
          </>
        ) : (
          <p>Loading conversation...</p>
        )}
      </section>
    );
  const steps = supportSteps(data, superAdmin);
  const canUpdate = forms.some(f => f.path.endsWith('/state'));
  return (
    <section className='overflow-hidden rounded-xl border bg-card'>
      <header className='flex flex-wrap items-center justify-between gap-3 border-b p-4'>
        <div>
          <h3 className='font-semibold text-lg'>Customer conversation</h3>
          <p className='text-sm text-muted-foreground'>
            {formatValue('category', data.category)} / {data.order_reference ?? 'Order'}
          </p>
        </div>
        <Badge variant='secondary'>{formatValue('state', data.state)}</Badge>
      </header>
      <div className='flex flex-wrap items-center gap-2 border-b p-3 text-sm'>
        <span>
          {formatValue('status', data.order_status)} |{' '}
          {formatValue('amount_paise', data.order_total_paise)}
        </span>
        <Link
          className='ml-auto underline text-primary'
          href={
            '/dashboard/orders?' +
            new URLSearchParams({ store, q: data.order_reference ?? data.order_id })
          }
        >
          View order
        </Link>
      </div>
      <div
        ref={scroll}
        className='h-[360px] overflow-y-auto bg-muted/20 p-4 space-y-3'
        role='log'
        aria-label='Conversation messages'
      >
        {data.messages.length === 100 && (
          <p className='text-center text-xs text-muted-foreground'>
            Showing the latest 100 messages.
          </p>
        )}
        {data.messages.map((m) => (
          <div
            key={m.id}
            className={
              'flex ' +
              (m.sender === 'SUPPORT' || m.visibility === 'INTERNAL'
                ? 'justify-end'
                : 'justify-start')
            }
          >
            <div
              className={
                'max-w-[85%] rounded-2xl px-4 py-3 ' +
                (m.visibility === 'INTERNAL'
                  ? 'border border-dashed bg-muted text-foreground'
                  : m.sender === 'SUPPORT'
                    ? 'bg-primary text-primary-foreground'
                    : 'bg-card border')
              }
            >
              <p className='text-xs font-semibold opacity-80'>
                {m.visibility === 'INTERNAL'
                  ? 'Internal note'
                  : m.sender === 'SUPPORT'
                    ? 'Support'
                    : m.sender === 'CUSTOMER'
                      ? 'Customer'
                      : 'Message'}
              </p>
              <p className='whitespace-pre-wrap break-words text-sm mt-1'>{m.message}</p>
              <p className='text-xs opacity-70 mt-2'>
                {new Date(m.created_at).toLocaleString('en-IN')}
              </p>
            </div>
          </div>
        ))}
      </div>
      <div className='p-4 space-y-2'>
        {q.isError && (
          <p role='alert' className='text-destructive text-sm'>
            Refresh failed.{' '}
            <button className='underline' onClick={() => q.refetch()}>
              Retry
            </button>
          </p>
        )}
        {!locked && canSend ? (
          <>
            <label className='flex gap-2 items-center text-sm'>
              <input
                type='checkbox'
                checked={internal}
                disabled={busy || !!pending}
                onChange={(e) => setInternal(e.target.checked)}
              />
              Internal note (not visible to customer)
            </label>
            <Textarea
              value={draft}
              disabled={busy || !!pending}
              maxLength={2000}
              onChange={(e) => setDraft(e.target.value)}
              placeholder={internal ? 'Write a private staff note...' : 'Reply to customer...'}
            />
            <div className='flex justify-between items-center gap-2'>
              <span className='text-xs text-muted-foreground'>
                {draft.length}/2000 - Refreshes every 3 seconds
              </span>
              <Button
                disabled={busy || !!transition || (!pending && draft.trim().length < 3)}
                onClick={() => void send()}
              >
                {busy && pending
                  ? 'Sending...'
                  : pending
                    ? 'Retry same message'
                    : internal
                      ? 'Save note'
                      : 'Send reply'}
              </Button>
            </div>
          </>
        ) : (
          <p className='text-sm text-muted-foreground'>Conversation is read-only.</p>
        )}
        {error && (
          <p role='alert' className='text-sm text-destructive'>
            {error}
          </p>
        )}
        {data.category === 'RETURN' && data.order_status === 'DELIVERED' && (
          <CustomerReturnPanel store={store} id={id} identity={identity} superAdmin={superAdmin} />
        )}
        {data.refund_status && (
          <div className='rounded-lg border p-3 text-sm'>
            <strong>Refund: {formatValue('state', data.refund_status)}</strong>
            <p>{formatValue('amount_paise', data.refund_amount_paise)}</p>
            {data.credit_note_number && <p>Credit note: {data.credit_note_number}</p>}
            {data.refund_status === 'PAYOUT_REQUIRED' && (
              <p className='text-muted-foreground'>
                {data.payout_requires_other_operator
                  ? 'Above the manager limit. A different authorized operator must record the payout.'
                  : 'After paying the customer, record the transaction ID or cash receipt number here.'}
              </p>
            )}
            {data.payout_reference && data.payout_recorded_at && (
              <div className='mt-2 space-y-1 border-t pt-2'>
                <p className='break-all'>Payout reference <strong>{data.payout_reference}</strong></p>
                <p>Recorded {new Date(data.payout_recorded_at).toLocaleString('en-IN')}</p>
                <p className='text-muted-foreground'>
                  {data.payout_same_operator
                    ? 'The same person approved and recorded this payout.'
                    : 'A second person recorded this payout.'}
                </p>
              </div>
            )}
          </div>
        )}
        {steps.hint && <p className='text-sm text-muted-foreground'>{steps.hint}</p>}
        <div className='flex flex-wrap gap-2 border-t pt-3'>
          {canUpdate && (transition ? (
            <Button disabled={busy} onClick={() => void changeState(JSON.parse(transition.body))}>
              {busy ? 'Updating…' : 'Retry ' + transition.label.toLowerCase()}
            </Button>
          ) : steps.actions.map(step => (
            <Button key={step.state} size='sm'
              variant={['UNDER_REVIEW', 'RESOLVED', 'CLOSED'].includes(step.state) ? 'default' : 'outline'}
              disabled={busy || !!pending || (!!draft.trim() && step.state === 'RESOLVED')}
              onClick={() => void changeState(step)}>
              {step.label}
            </Button>
          )))}
          {forms
            .filter((f) => !f.path.endsWith('/messages') && !f.path.endsWith('/state'))
            .filter((f) => !f.path.endsWith('/refund') || steps.canRefund)
            .filter(
              (f) =>
                !f.path.endsWith('/payout-evidence') ||
                (data.offline_refund_id && data.refund_status === 'PAYOUT_REQUIRED' &&
                  !data.payout_requires_other_operator)
            )
            .map((f) => (
              <Button
                key={f.path}
                variant='outline'
                size='sm'
                disabled={busy || !!pending || !!transition || !!draft.trim()}
                onClick={() =>
                  onAction(f, {
                    ...data,
                    ...(f.path.endsWith('/refund')
                      ? { amount_paise: data.return_refund_cap_paise }
                      : {}),
                    ...(f.path.endsWith('/payout-evidence')
                      ? { refund_id: data.offline_refund_id }
                      : {})
                  })
                }
              >
                {f.path.endsWith('/refund')
                    ? 'Review refund'
                    : f.path.endsWith('/payout-evidence') ? 'Record payout' : f.title}
              </Button>
            ))}
        </div>
      </div>
    </section>
  );
}

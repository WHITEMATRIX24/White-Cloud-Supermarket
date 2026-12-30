'use client';

import { useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { DecisionNote } from './decision-note';
import { Button } from '@/components/ui/button';
import { GatewayError, operationUrl, operationsRequest, type RecordRow } from '../api/service';

const path = '/v1/manager/stores/{store_id}/inventory/requests/{request_id}';
const states = {
  RECOVER: 'Set aside for inspection',
  DISCARD: 'Discard on approval',
  BLOCKED: 'Waiting for inspection',
  WASTED: 'Discarded',
  RELEASED: 'Released to stock'
};
type Part = {
  name: string;
  lot_id: string;
  quantity: number;
  batch: string;
  expiry: string | null;
  bin_code: string;
  state: keyof typeof states;
  note?: string;
};
type Request = {
  id: string;
  state: string;
  maker_id: string;
  evidence_id: string;
  revision: number;
  recovery: Part[];
};
type Action = 'approve' | 'reject' | 'release' | 'discard';

export function RecoveryPanel({
  record,
  store,
  identity
}: {
  record: RecordRow;
  store: string;
  identity: string;
}) {
  const [request, setRequest] = useState(record as Request);
  const [note, setNote] = useState('');
  const [choice, setChoice] = useState<{ action: Action; part?: Part }>();
  const [pending, setPending] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const cache = useQueryClient();
  const maker = identity === request.maker_id;
  const needsNote = choice?.action === 'reject' || choice?.action === 'discard';
  const waiting = request.state === 'PENDING';
  const blocked = request.recovery.some((part) => part.state === 'BLOCKED');
  const labels = {
    approve: 'Approve dismantling',
    reject: 'Reject request',
    release: 'Verify and release',
    discard: 'Record wastage'
  };
  function choose(action: Action, part?: Part) {
    setChoice({ action, part });
    setNote('');
    setError('');
  }
  async function submit() {
    if (!choice || busy || maker || (needsNote && !note.trim())) return;
    const { part, action } = choice;
    const key = pending || crypto.randomUUID();
    setBusy(true);
    setPending(key);
    setError('');
    const url = operationUrl(part ? path + '/recovery/{lot_id}' : path + '/decision', store, {
      request_id: request.id,
      ...(part ? { lot_id: part.lot_id } : {})
    });
    try {
      const updated = (await operationsRequest(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
        body: JSON.stringify({
          action,
          reason: note.trim() || labels[action],
          ...(part ? { confirmed: true } : { expected_revision: request.revision })
        })
      })) as Request;
      setRequest(updated);
      setChoice(undefined);
      setPending('');
      await Promise.all(
        ['operations', 'overview'].map((k) => cache.invalidateQueries({ queryKey: [k] }))
      );
    } catch (e) {
      if (e instanceof GatewayError && e.status < 500 && e.status !== 429) {
        setPending('');
        setError(
          e.status === 403
            ? 'An independent manager must complete this step.'
            : e.status === 409
              ? 'Stock changed or the batch is no longer eligible. Recheck the batch and refresh the request.'
              : 'Check your decision and try again.'
        );
      } else setError('Decision not confirmed. Retry the same request.');
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className='grid min-w-0 gap-3 rounded-xl border bg-card p-4'>
      <h3 className='font-semibold'>Pack contents</h3>
      <p role='status' className='text-sm text-muted-foreground'>
        {waiting
          ? 'Approval removes the selected packs. Only the units marked for inspection will be kept. They stay blocked until verified.'
          : request.state === 'REJECTED'
            ? 'Request rejected. No stock was changed.'
            : blocked
              ? 'Keep the items separate. Check their condition, batch and expiry before release. You can return to this task in Recovered items.'
              : 'Inspection complete.'}
      </p>
      <a
        className='text-sm font-medium text-primary underline'
        target='_blank'
        rel='noreferrer'
        href={operationUrl('/v1/staff/ingestion/evidence/{evidence_id}', store, {
          evidence_id: request.evidence_id
        })}
      >
        View receiver photo
      </a>
      {request.recovery.map((part) => (
        <div key={part.lot_id} className='grid gap-1 border-t pt-3 text-sm'>
          <p className='font-semibold'>
            {part.name} × {part.quantity}
          </p>
          <p>
            Batch {part.batch} · Bin {part.bin_code}
            {part.expiry && ' · Expires ' + part.expiry}
          </p>
          <p>{request.state === 'REJECTED' ? 'Rejected' : states[part.state]}</p>
          {part.note && <p className='break-words text-muted-foreground'>{part.note}</p>}
          {part.state === 'BLOCKED' && !maker && !choice && (
            <div className='flex flex-wrap gap-2 pt-2'>
              <Button onClick={() => choose('release', part)}>Verify and release</Button>
              <Button variant='outline' onClick={() => choose('discard', part)}>
                Discard
              </Button>
            </div>
          )}
        </div>
      ))}
      {maker && (waiting || blocked) && <p>A different manager must review this request.</p>}
      {!maker && waiting && !choice && (
        <div className='flex flex-wrap gap-2'>
          <Button onClick={() => choose('approve')}>Approve dismantling</Button>
          <Button variant='outline' onClick={() => choose('reject')}>
            Reject request
          </Button>
        </div>
      )}
      {choice && (
        <div className='grid gap-3 rounded-lg bg-muted/40 p-3 text-sm'>
          <strong>
            {labels[choice.action]}
            {choice.part && ' · ' + choice.part.name + ' × ' + choice.part.quantity}
          </strong>
          {choice.action === 'release' && (
            <p>
              Confirm that you physically inspected all these units and they are intact and suitable
              for sale.
            </p>
          )}
          {needsNote ? (
          <label className='grid gap-1'>
            Review note
            <textarea
              className='rounded-md border bg-background p-2'
              maxLength={500}
              value={note}
              disabled={!!pending}
              onChange={(e) => setNote(e.target.value)}
            />
          </label>
          ) : <DecisionNote value={note} onChange={setNote} disabled={!!pending} />}
          <div className='flex flex-wrap gap-2'>
            <Button disabled={(needsNote && !note.trim()) || busy} onClick={submit}>
              {busy ? 'Saving…' : pending ? 'Retry same decision' : labels[choice.action]}
            </Button>
            <Button
              variant='outline'
              disabled={!!pending}
              onClick={() => {
                setChoice(undefined);
                setError('');
              }}
            >
              Cancel
            </Button>
          </div>
          {error && <p role='alert'>{error}</p>}
        </div>
      )}
    </section>
  );
}

'use client';

import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { operationUrl } from '@/features/operations/api/service';
import { reportsOperation } from '@/features/operations/api/workspaces';
import { useState } from 'react';

const reports = {
  orders: 'Order summary',
  inventory: 'Current inventory snapshot',
  'stock-exceptions': 'Stock exceptions',
  expiry: 'Stock expiry',
  'cash-settlements': 'Cash settlements',
  'delivery-exceptions': 'Delivery exceptions',
  reconciliation: 'Stock reconciliation runs',
  payments: 'Payment and refund summary'
};

export function Reports({ store }: { store: string }) {
  const [kind, setKind] = useState<keyof typeof reports>('orders');
  const [from, setFrom] = useState('');
  const [through, setThrough] = useState('');
  const badRange = !!from && !!through && from > through;
  const filters =
    kind === 'inventory'
      ? { kind }
      : {
          kind,
          ...(from ? { from_date: from } : {}),
          ...(through ? { through_date: through } : {})
        };
  return (
    <section className='bg-card grid max-w-2xl gap-5 rounded-xl border p-5 sm:p-6'>
      <div className='grid gap-2'>
        <Label htmlFor='report-kind'>Report</Label>
        <select
          id='report-kind'
          value={kind}
          onChange={(event) => setKind(event.target.value as keyof typeof reports)}
          className='bg-background h-9 rounded-md border px-2'
        >
          {Object.entries(reports).map(([id, title]) => (
            <option key={id} value={id}>
              {title}
            </option>
          ))}
        </select>
      </div>
      {kind !== 'inventory' && (
        <div className='grid gap-4 sm:grid-cols-2'>
          <div className='grid gap-2'>
            <Label htmlFor='report-from'>From date</Label>
            <Input
              id='report-from'
              type='date'
              value={from}
              max={through || undefined}
              onChange={(event) => setFrom(event.target.value)}
            />
          </div>
          <div className='grid gap-2'>
            <Label htmlFor='report-through'>Through date</Label>
            <Input
              id='report-through'
              type='date'
              value={through}
              min={from || undefined}
              onChange={(event) => setThrough(event.target.value)}
            />
          </div>
          <p className='text-muted-foreground text-sm sm:col-span-2'>
            Dates use the store time zone. The default covers today and the previous seven days.
          </p>
        </div>
      )}
      {badRange && kind !== 'inventory' ? (
        <p role='alert' className='text-destructive'>
          Choose a through date on or after the from date.
        </p>
      ) : (
        <Button
          render={
            <a
              href={operationUrl(reportsOperation, store, filters)}
              aria-label='Open printable report'
              target='_blank'
              rel='noopener noreferrer'
            />
          }
        >
          Open printable report
        </Button>
      )}
    </section>
  );
}

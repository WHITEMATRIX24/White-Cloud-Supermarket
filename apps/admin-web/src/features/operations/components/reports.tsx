'use client';

import { buttonVariants } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { operationUrl } from '@/features/operations/api/service';
import { reportsOperation } from '@/features/operations/api/workspaces';
import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { operationsRequest, formatValue } from '@/features/operations/api/service';
import { Button } from '@/components/ui/button';

const reports = {
  orders: 'Order summary',
  inventory: 'Current inventory snapshot',
  'stock-exceptions': 'Stock exceptions',
  expiry: 'Stock expiry',
  'cash-settlements': 'Cash settlements',
  'delivery-exceptions': 'Delivery exceptions',
  reconciliation: 'Stock reconciliation runs',
  payments: 'Payment and refund summary',
  wastage: 'Wastage and stock deductions'
};

export function Reports({ store }: { store: string }) {
  const [period, setPeriod] = useState('7');
  const analytics = useQuery({
    queryKey: ['report-performance', store, period],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl('/v1/manager/stores/{store_id}/dashboard', store, { days: period }),
        { signal }
      ) as Promise<{
        orders: number;
        delivered: number;
        invoiced_paise: number;
        credit_paise: number;
        stock_skus: number;
        stock_physical_units: number;
        stock_available_units: number;
        stock_blocked_units: number;
        wastage_units: number;
        adjustment_units: number;
        daily: {
          day: string;
          orders: number;
          delivered: number;
          invoiced_paise: number;
          credit_paise: number;
        }[];
      }>,
    retry: false
  });
  const [exporting, setExporting] = useState(false);
  const [exportNotice, setExportNotice] = useState('');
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
  async function downloadCsv() {
    setExporting(true);
    setExportNotice('');
    try {
      const response = await fetch(
        operationUrl(reportsOperation, store, { ...filters, output: 'csv' }),
        { cache: 'no-store' }
      );
      if (!response.ok || !response.headers.get('content-type')?.startsWith('text/csv'))
        throw new Error('Export failed');
      const file = await response.blob();
      const url = URL.createObjectURL(file);
      const link = document.createElement('a');
      link.href = url;
      link.download = 'white-cloud-' + kind + '.csv';
      document.body.append(link);
      link.click();
      link.remove();
      window.setTimeout(() => URL.revokeObjectURL(url), 1000);
      setExportNotice(
        response.headers.get('x-report-truncated') === 'true'
          ? 'Downloaded the first 500 records. Narrow the date range for remaining records.'
          : 'CSV downloaded.'
      );
    } catch {
      setExportNotice('CSV export unavailable. Check the report dates and try again.');
    } finally {
      setExporting(false);
    }
  }
  return (
    <div className='grid gap-4'>
      <section className='rounded-xl border bg-card p-5 space-y-4'>
        <div className='flex flex-wrap items-center justify-between gap-3'>
          <div>
            <h2 className='text-lg font-semibold'>Performance analytics</h2>
            <p className='text-xs text-muted-foreground'>
              Store-local calendar days / issued documents, not cash revenue
            </p>
          </div>
          <select
            aria-label='Analytics period'
            className='h-9 rounded-md border bg-background px-2'
            value={period}
            onChange={(e) => setPeriod(e.target.value)}
          >
            <option value='7'>Last 7 days</option>
            <option value='30'>Last 30 days</option>
          </select>
        </div>
        {analytics.isError ? (
          <p role='alert' className='text-sm text-destructive'>
            Analytics unavailable.{' '}
            <Button variant='outline' onClick={() => void analytics.refetch()}>
              Retry
            </Button>
          </p>
        ) : analytics.data ? (
          <>
            <div className='grid gap-3 sm:grid-cols-2 xl:grid-cols-4'>
              {Object.entries({
                Orders: analytics.data.orders,
                Delivered: analytics.data.delivered,
                'Gross invoiced': formatValue('amount_paise', analytics.data.invoiced_paise),
                'Credit notes': formatValue('amount_paise', analytics.data.credit_paise)
              }).map(([k, v]) => (
                <div key={k} className='rounded-lg border p-3'>
                  <p className='text-xs text-muted-foreground'>{k}</p>
                  <p className='text-xl font-semibold'>{v}</p>
                </div>
              ))}
            </div>
            <div className='max-h-80 overflow-auto'>
              <table className='w-full text-left text-sm'>
                <thead className='sticky top-0 bg-card'>
                  <tr>
                    {['Date', 'Orders', 'Delivered', 'Gross invoiced', 'Credits'].map((k) => (
                      <th key={k} className='p-2'>
                        {k}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {analytics.data.daily.map((r) => (
                    <tr key={r.day} className='border-t'>
                      <td className='p-2'>{r.day}</td>
                      <td>{r.orders}</td>
                      <td>{r.delivered}</td>
                      <td>{formatValue('amount_paise', r.invoiced_paise)}</td>
                      <td>{formatValue('amount_paise', r.credit_paise)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        ) : (
          <p className='text-sm text-muted-foreground'>Loading analytics...</p>
        )}
      </section>
      <section className='rounded-xl border bg-card p-5 space-y-3'>
        <h2 className='text-lg font-semibold'>Inventory and wastage</h2>
        <p className='text-xs text-muted-foreground'>
          Stock balances are current. Wastage and adjustments use recorded physical deductions in
          the selected period.
        </p>
        {analytics.data ? (
          <div className='grid gap-3 sm:grid-cols-2 xl:grid-cols-3'>
            {Object.entries({
              'Stocked SKUs': analytics.data.stock_skus,
              'Physical units': analytics.data.stock_physical_units,
              'Unreserved sellable units': analytics.data.stock_available_units,
              'Blocked units': analytics.data.stock_blocked_units,
              'Wastage units': analytics.data.wastage_units,
              'Adjustment deductions': analytics.data.adjustment_units
            }).map(([k, v]) => (
              <div key={k} className='rounded-lg border p-3'>
                <p className='text-xs text-muted-foreground'>{k}</p>
                <p className='text-xl font-semibold'>{v ?? 'Unavailable'}</p>
              </div>
            ))}
          </div>
        ) : (
          <p className='text-sm text-muted-foreground'>
            Inventory statistics unavailable until analytics loads.
          </p>
        )}
      </section>
      <section className='bg-card grid max-w-3xl gap-5 rounded-xl border p-5 sm:p-6'>
        <h2 className='text-lg font-semibold'>Export operational reports</h2>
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
          <div className='flex flex-wrap gap-2'>
            <a
              data-slot='button'
              className={buttonVariants()}
              href={operationUrl(reportsOperation, store, filters)}
              target='_blank'
              rel='noopener noreferrer'
            >
              Open printable report
            </a>
            <Button variant='outline' disabled={exporting} onClick={() => void downloadCsv()}>
              {exporting ? 'Preparing export...' : 'Download CSV'}
            </Button>
          </div>
        )}
        {exportNotice && (
          <p role='status' className='text-sm'>
            {exportNotice}
          </p>
        )}
        <p className='text-xs text-muted-foreground'>
          Exports contain up to 500 records. Narrow the date range for larger reports. Currency
          amounts in operational CSV exports remain in paise where indicated.
        </p>
      </section>
    </div>
  );
}

'use client';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { label } from '@/features/operations/api/service';

export const serverSorts: Record<string, string[]> = {
  '/v1/manager/review-queue': ['name', 'version'],
  '/v1/admin/staff': ['display_name', 'login_name', 'employee_code', 'status'],
  '/v1/manager/stores/{store_id}/inventory/requests': [
    'product_name',
    'created_at',
    'quantity',
    'cause',
    'state',
    'kind'
  ],
  '/v1/manager/stores/{store_id}/inventory/damage-reports': [
    'product_name',
    'created_at',
    'quantity',
    'cause'
  ],
  '/v1/manager/stores/{store_id}/orders': [
    'created_at',
    'public_ref',
    'payable_paise',
    'status',
    'window_start'
  ],
  '/v1/staff/stores/{store_id}/inventory/summaries': [
    'product_name',
    'sku_code',
    'physical_on_hand',
    'available',
    'blocked_on_hand'
  ],
  '/v1/staff/stores/{store_id}/inventory/lots': [
    'product_name',
    'batch_no',
    'expires_on',
    'physical_on_hand',
    'available',
    'blocked_on_hand'
  ]
};
const field = 'h-9 rounded-md border bg-background px-2 text-sm text-foreground';
export function AdvancedRecordFilters({
  path,
  applied,
  onApply
}: {
  path: string;
  applied: Record<string, string>;
  onApply: (filters: Record<string, string>) => void;
}) {
  const sorts = serverSorts[path];
  if (!sorts) return null;
  const orders = path.endsWith('/orders');
  const lots = path.endsWith('/lots');
  const stock = lots || path.endsWith('/summaries');
  const staff = path === '/v1/admin/staff';
  const requests = path.endsWith('/inventory/requests');
  const damage = path.endsWith('/inventory/damage-reports');
  return (
    <details
      className='border-b bg-muted/10 p-4'
      open={Object.keys(applied).length > 0 || undefined}
    >
      <summary className='cursor-pointer text-sm font-semibold'>
        Advanced filters / All records
      </summary>
      <form
        key={JSON.stringify(applied)}
        className='mt-3 flex flex-wrap items-end gap-3'
        onSubmit={(e) => {
          e.preventDefault();
          const f = new FormData(e.currentTarget);
          const next: Record<string, string> = {};
          for (const [k, v] of f) if (String(v).trim()) next[k] = String(v).trim();
          if (!next.sort_by) delete next.direction;
          if (next.from_date) next.from_date += 'T00:00:00+05:30';
          if (next.through_date) {
            const date = new Date(next.through_date + 'T00:00:00Z');
            date.setUTCDate(date.getUTCDate() + 1);
            next.through_date = date.toISOString().slice(0, 10) + 'T00:00:00+05:30';
          }
          onApply(next);
        }}
      >
        <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
          Sort entire dataset
          <select name='sort_by' className={field} defaultValue={applied.sort_by ?? ''}>
            <option value=''>Default order</option>
            {sorts.map((k) => (
              <option key={k} value={k}>
                {label(k)}
              </option>
            ))}
          </select>
        </label>
        <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
          Direction
          <select name='direction' className={field} defaultValue={applied.direction ?? 'asc'}>
            <option value='asc'>Ascending</option>
            <option value='desc'>Descending</option>
          </select>
        </label>
        {orders ? (
          <>
            <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
              Channel
              <select name='channel' className={field} defaultValue={applied.channel ?? ''}>
                <option value=''>All channels</option>
                <option value='APP'>App</option>
                <option value='PHONE'>Phone</option>
              </select>
            </label>
            <label
              htmlFor='advanced-from_date'
              className='grid gap-1 text-xs font-medium text-muted-foreground'
            >
              From date (IST)
              <Input
                id='advanced-from_date'
                name='from_date'
                type='date'
                defaultValue={applied.from_date?.slice(0, 10)}
              />
            </label>
            <label
              htmlFor='advanced-through_date'
              className='grid gap-1 text-xs font-medium text-muted-foreground'
            >
              Through date (IST)
              <Input
                id='advanced-through_date'
                name='through_date'
                type='date'
                defaultValue={
                  applied.through_date
                    ? new Date(
                        Date.parse(applied.through_date.slice(0, 10) + 'T00:00:00Z') - 86400000
                      )
                        .toISOString()
                        .slice(0, 10)
                    : ''
                }
              />
            </label>
          </>
        ) : stock ? (
          <>
            <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
              Stock condition
              <select name='stock_state' className={field} defaultValue={applied.stock_state ?? ''}>
                <option value=''>All stock</option>
                <option value='AVAILABLE'>Unreserved sellable units</option>
                <option value='OUT_OF_STOCK'>No unreserved sellable units</option>
                <option value='BLOCKED'>Blocked units present</option>
              </select>
            </label>
            <label
              htmlFor='advanced-min_available'
              className='grid gap-1 text-xs font-medium text-muted-foreground'
            >
              Min. available
              <Input
                id='advanced-min_available'
                name='min_available'
                type='number'
                min={0}
                step={1}
                defaultValue={applied.min_available}
              />
            </label>
            <label
              htmlFor='advanced-max_available'
              className='grid gap-1 text-xs font-medium text-muted-foreground'
            >
              Max. available
              <Input
                id='advanced-max_available'
                name='max_available'
                type='number'
                min={0}
                step={1}
                defaultValue={applied.max_available}
              />
            </label>
            {lots && (
              <>
                <label
                  htmlFor='advanced-expires_before'
                  className='grid gap-1 text-xs font-medium text-muted-foreground'
                >
                  Expiry on or before
                  <Input
                    id='advanced-expires_before'
                    name='expires_before'
                    type='date'
                    defaultValue={applied.expires_before}
                  />
                </label>
                <label
                  htmlFor='advanced-shelf'
                  className='grid gap-1 text-xs font-medium text-muted-foreground'
                >
                  Shelf / bin
                  <Input
                    id='advanced-shelf'
                    name='shelf'
                    maxLength={100}
                    defaultValue={applied.shelf}
                  />
                </label>
              </>
            )}
          </>
        ) : requests || damage ? (
          <>
            {requests && (
              <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
                Request state
                <select
                  name='request_state'
                  className={field}
                  defaultValue={applied.request_state ?? ''}
                >
                  <option value=''>Use existing request scope</option>
                  <option value='PENDING'>Pending</option>
                  <option value='APPROVED'>Approved</option>
                  <option value='REJECTED'>Rejected</option>
                </select>
              </label>
            )}
            <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
              Cause
              <select name='cause' className={field} defaultValue={applied.cause ?? ''}>
                <option value=''>All causes</option>
                {(requests ? ['DAMAGE', 'EXPIRY', 'SHORT_SHELF_LIFE', 'RETURNED'] : ['DAMAGE']).map(
                  (k) => (
                    <option key={k} value={k}>
                      {label(k.toLowerCase())}
                    </option>
                  )
                )}
              </select>
            </label>
            <label
              htmlFor='advanced-min-quantity'
              className='grid gap-1 text-xs font-medium text-muted-foreground'
            >
              Minimum affected units
              <Input
                id='advanced-min-quantity'
                name='min_quantity'
                type='number'
                min={0}
                step={1}
                defaultValue={applied.min_quantity}
              />
            </label>
          </>
        ) : staff ? (
          <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
            Account status
            <select
              name='account_status'
              className={field}
              defaultValue={applied.account_status ?? ''}
            >
              <option value=''>All statuses</option>
              <option value='ACTIVE'>Active</option>
              <option value='DISABLED'>Disabled</option>
            </select>
          </label>
        ) : null}
        <Button type='submit'>Apply to all records</Button>
        <Button variant='outline' type='button' onClick={() => onApply({})}>
          Reset advanced filters
        </Button>
        <p className='basis-full text-xs text-muted-foreground'>
          Applied before pagination. Sorted pages may shift if live records change. Other page
          controls filter the loaded page only.
        </p>
      </form>
    </details>
  );
}

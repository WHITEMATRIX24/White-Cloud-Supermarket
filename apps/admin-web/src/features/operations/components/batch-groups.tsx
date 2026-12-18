import Image from 'next/image';
import { operationUrl } from '@/features/operations/api/service';
import {
  IconCalendar,
  IconChevronDown,
  IconPackage,
  IconArrowUpRight,
  IconPackages,
  IconMapPin
} from '@tabler/icons-react';
import { label, type RecordRow } from '@/features/operations/api/service';
import { sortRecords } from './record-view-controls';

export function groupBatches(records: RecordRow[]) {
  const groups = new Map<string, RecordRow[]>();
  for (const row of records) {
    const key = String(row.store_id) + '/' + String(row.sku_id ?? row.id);
    const group = groups.get(key);
    if (group) group.push(row);
    else groups.set(key, [row]);
  }
  return Array.from(groups, ([id, rows]) => {
    const batches = sortRecords(rows, 'expires_on', 'asc');
    const sum = (key: string) => rows.reduce((total, row) => total + Number(row[key] ?? 0), 0);
    return {
      id,
      batches,
      product_name: rows[0].product_name,
      pack_size: rows[0].pack_size,
      available: sum('available'),
      physical_on_hand: sum('physical_on_hand'),
      blocked_on_hand: sum('blocked_on_hand'),
      reserved: sum('reserved'),
      expires_on: batches.find((row) => Number(row.physical_on_hand) > 0)?.expires_on
    };
  });
}

function ProductPhoto({ row }: { row: RecordRow }) {
  return (
    <span className='relative grid size-14 shrink-0 place-items-center overflow-hidden rounded-xl border bg-muted/50 text-primary'>
      <IconPackage className='size-6' />
      {row.media_id && row.store_id ? (
        <Image
          width={96}
          height={96}
          unoptimized
          alt=''
          className='absolute inset-0 size-full bg-white object-contain p-1'
          src={operationUrl(
            '/v1/manager/stores/{store_id}/media/{media_id}/preview',
            String(row.store_id),
            { media_id: String(row.media_id) }
          )}
          onError={(e) => {
            e.currentTarget.hidden = true;
          }}
        />
      ) : null}
    </span>
  );
}

const dateText = (v: unknown) =>
  v
    ? new Date(String(v) + 'T00:00:00').toLocaleDateString('en-GB', {
        day: 'numeric',
        month: 'short',
        year: 'numeric'
      })
    : 'No date';
export function BatchGroups({
  records,
  cards,
  openBatch,
  sortKey,
  direction
}: {
  records: RecordRow[];
  cards: boolean;
  openBatch: (row: RecordRow) => void;
  sortKey: string;
  direction: 'asc' | 'desc';
}) {
  const items = sortRecords(groupBatches(records), sortKey, direction);
  const layout = 'grid grid-cols-[minmax(0,1fr)_auto] items-center gap-3 px-4 py-4';
  const wide = cards ? '' : ' @4xl:grid-cols-[minmax(0,1fr)_6rem_16rem_9rem_10rem] @4xl:py-3';
  return (
    <section aria-label='Stock by product' className='@container min-w-0 bg-muted/25 p-3 sm:p-4'>
      <div className='mb-3 flex flex-wrap items-center justify-between gap-2 text-xs text-muted-foreground'>
        <span className='flex items-center gap-2'>
          <IconPackages className='size-4 text-primary' />
          <strong className='text-foreground'>
            {items.length} {items.length === 1 ? 'product' : 'products'}
          </strong>
          <span className='border-l pl-2'>{records.length} matching {records.length === 1 ? 'batch' : 'batches'} on this page</span>
        </span>
        <span>Batches are sorted by earliest expiry.</span>
      </div>
      <div
        className={
          cards
            ? 'grid items-start gap-4 [grid-template-columns:repeat(auto-fill,minmax(min(100%,310px),1fr))]'
            : 'divide-y overflow-hidden rounded-xl border bg-card'
        }
      >
        {!cards && (
          <div
            aria-hidden='true'
            className={
              layout +
              wide +
              ' hidden bg-muted/60 text-xs font-medium text-muted-foreground @4xl:grid'
            }
          >
            <span>Product</span>
            <span className='text-right'>Available</span>
            <span className='grid grid-cols-3 text-center'>
              <span>On hand</span>
              <span>Reserved</span>
              <span>On hold</span>
            </span>
            <span>Earliest expiry</span>
            <span>Batch details</span>
          </div>
        )}
        {items.map((item) => {
          const imageRow = item.batches.find((b) => b.media_id) ?? item.batches[0];
          return (
            <details
              key={item.id}
              className={
                'group min-w-0 bg-card open:bg-primary/[0.02] ' +
                (cards ? 'overflow-hidden rounded-2xl border shadow-sm open:border-primary/50' : '')
              }
            >
              <summary
                className={
                  layout +
                  wide +
                  ' cursor-pointer list-none transition-colors hover:bg-muted/40 focus-visible:outline-2 focus-visible:-outline-offset-2 [&::-webkit-details-marker]:hidden'
                }
              >
                <span className='flex min-w-0 items-center gap-3'>
                  <ProductPhoto row={imageRow} />
                  <span className='min-w-0'>
                    <strong className='block text-sm leading-snug font-semibold break-words'>
                      {String(item.product_name ?? 'Unnamed product')}
                    </strong>
                    <span className='mt-1 block text-xs text-muted-foreground'>
                      {String(item.pack_size ?? '')}
                    </span>
                  </span>
                </span>
                <span className='text-right'>
                  <strong
                    className={
                      'block text-2xl leading-tight font-bold tracking-tight tabular-nums ' +
                      (item.available ? 'text-primary' : 'text-muted-foreground')
                    }
                  >
                    {item.available}
                  </strong>
                  <span
                    className={'text-xs text-muted-foreground ' + (cards ? '' : '@4xl:sr-only')}
                  >
                    Available
                  </span>
                </span>
                <span
                  className={
                    'col-span-2 grid grid-cols-3 divide-x rounded-xl bg-muted/60 py-2.5 text-center tabular-nums ' +
                    (cards ? '' : '@4xl:col-span-1 @4xl:divide-none @4xl:bg-transparent')
                  }
                >
                  {(
                    [
                      ['On hand', item.physical_on_hand],
                      ['Reserved', item.reserved],
                      ['On hold', item.blocked_on_hand]
                    ] as const
                  ).map(([name, value]) => (
                    <span key={name} className='grid gap-0.5'>
                      <span
                        className={'text-xs text-muted-foreground ' + (cards ? '' : '@4xl:sr-only')}
                      >
                        {name}
                      </span>
                      <strong
                        className={
                          'text-sm font-semibold ' +
                          (name === 'On hold' && value
                            ? 'text-destructive'
                            : value
                              ? ''
                              : 'text-muted-foreground')
                        }
                      >
                        {value}
                      </strong>
                    </span>
                  ))}
                </span>
                <span
                  className={
                    'col-span-2 flex flex-wrap items-center gap-1.5 text-xs text-muted-foreground ' +
                    (cards ? '' : '@4xl:col-span-1')
                  }
                >
                  <IconCalendar className='size-4' />
                  <span className={cards ? '' : '@4xl:sr-only'}>Earliest expiry</span>
                  <span className='font-medium text-foreground'>{dateText(item.expires_on)}</span>
                </span>
                <span
                  className={
                    'col-span-2 flex items-center justify-between gap-1 rounded-lg bg-primary/[0.07] px-3 py-2 text-sm font-medium text-primary group-open:bg-primary group-open:text-primary-foreground ' +
                    (cards ? '' : '@4xl:col-span-1')
                  }
                >
                  <span className='group-open:hidden'>View batches ({item.batches.length})</span>
                  <span className='hidden group-open:inline'>Hide batches</span>
                  <IconChevronDown className='size-4 transition-transform group-open:rotate-180' />
                </span>
              </summary>
              <div className='divide-y border-t bg-muted/25'>
                {item.batches.map((row) => (
                  <button
                    type='button'
                    key={String(row.id)}
                    onClick={() => openBatch(row)}
                    className={
                      'grid w-full min-w-0 items-center gap-2 px-4 py-3 text-left text-sm hover:bg-primary/5 focus-visible:outline-2 focus-visible:-outline-offset-2 ' +
                      (cards ? '' : '@4xl:grid-cols-[minmax(0,1fr)_12rem_16rem_7rem] @4xl:gap-4')
                    }
                  >
                    <span className='grid min-w-0 gap-1'>
                      <span className='flex flex-wrap items-center gap-2'>
                        <strong className='font-semibold'>
                          {row.assembly_id ? 'Assembled' : 'Received'}
                        </strong>
                        <span
                          className={
                            'rounded-full border bg-card px-2 py-0.5 text-xs font-medium ' +
                            (row.status === 'LIVE' ? 'text-primary' : 'text-foreground')
                          }
                        >
                          {label(String(row.status))}
                        </span>
                      </span>
                      <span className='break-all font-mono text-xs text-muted-foreground'>
                        {String(row.batch_no)}
                      </span>
                    </span>
                    <span className='flex flex-wrap gap-x-3 gap-y-1 text-xs'>
                      <span className='flex items-center gap-1'>
                        <IconMapPin className='size-3.5 text-muted-foreground' />
                        {String(row.original_bin_code ?? 'No bin')}
                      </span>
                      <span>Expires {dateText(row.expires_on)}</span>
                    </span>
                    <span className='grid grid-cols-4 gap-1 text-xs text-muted-foreground'>
                      {(
                        ['available', 'physical_on_hand', 'reserved', 'blocked_on_hand'] as const
                      ).map((key, i) => (
                        <span key={key}>
                          <strong
                            className={
                              'block text-sm tabular-nums ' +
                              (i === 0 ? 'text-primary' : 'text-foreground')
                            }
                          >
                            {String(row[key] ?? 0)}
                          </strong>
                          {['Available', 'On hand', 'Reserved', 'On hold'][i]}
                        </span>
                      ))}
                    </span>
                    <span className='flex items-center gap-1 text-xs font-semibold text-primary'>
                      View details <IconArrowUpRight className='size-4' />
                    </span>
                  </button>
                ))}
              </div>
            </details>
          );
        })}
      </div>
    </section>
  );
}

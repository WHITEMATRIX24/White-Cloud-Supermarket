'use client';

import Link from 'next/link';
import { Icons } from '@/components/icons';
import { destination } from '@/features/operations/api/admin-navigation';
import { cn } from '@/lib/utils';

export const inventoryAreas = [
  {
    id: 'stock',
    title: 'Stock overview',
    description: 'Explore products, quantities, batches and bins.',
    icon: Icons.product,
    tone: 'bg-primary/10 text-primary',
    views: ['Stock batches & bins', 'Stock summaries'],
    detail: 'Stock balances ? Verify and release'
  },
  {
    id: 'expiry',
    title: 'Expiry management',
    description: 'Monitor expiry dates and shelf-life issues.',
    icon: Icons.calendar,
    tone: 'bg-amber-100 text-amber-800 dark:bg-amber-950/50 dark:text-amber-200',
    views: ['Expiry'],
    detail: 'Expired ? Near expiry ? Shelf-life checks'
  },
  {
    id: 'counts',
    title: 'Stock counting',
    description: 'Review physical stock counts and discrepancies.',
    icon: Icons.forms,
    tone: 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950/50 dark:text-emerald-200',
    views: ['Counts'],
    detail: 'Count reviews ? Recounts ? Adjustments'
  },
  {
    id: 'damage',
    title: 'Damage & wastage',
    description: 'Review damaged stock and authorize disposal.',
    icon: Icons.trash,
    tone: 'bg-rose-100 text-rose-800 dark:bg-rose-950/50 dark:text-rose-200',
    views: ['Damage observations', 'Adjustment and disposal requests'],
    detail: 'Damage evidence ? Adjustments ? Disposal history'
  },
  {
    id: 'health',
    title: 'Inventory health',
    description: 'Investigate exceptions and verify stock consistency.',
    icon: Icons.badgeCheck,
    tone: 'bg-indigo-100 text-indigo-800 dark:bg-indigo-950/50 dark:text-indigo-200',
    views: ['Exceptions', 'Reconciliation'],
    detail: 'Stock exceptions ? Reconciliation'
  }
] as const;

export const inventoryViewGuidance: Record<string, string> = {
  'Stock summaries': 'Compare physical, sellable, reserved, picked and blocked units for each SKU.',
  'Stock batches & bins':
    'Find stock by product, batch or shelf. Open a batch to inspect custody and verify eligible stock for release.',
  Expiry:
    'Inspect expired, near-expiry and shelf-life exceptions. Ineligible stock is handled by the existing expiry checks.',
  Counts:
    'Review the Receiver?s physical counts and accept or request a recount. Inventory adjustments are separate decisions.',
  'Damage observations':
    'Open the original damage report, review the Receiver?s evidence and approve eligible disposal directly.',
  'Adjustment and disposal requests':
    'Review pending inventory deductions and browse approved or rejected adjustment and disposal records.',
  Exceptions:
    'Investigate stock and safety exceptions. Acknowledging an issue does not resolve the underlying cause.',
  Reconciliation:
    'Run a consistency check across stock balances and movement records, then inspect the findings.'
};

type Area = (typeof inventoryAreas)[number];
function availableViews(area: Area, available: readonly string[]) {
  return area.views.filter((view) => available.includes(view));
}
function inventoryLink(store: string | undefined, view?: string) {
  return destination(store, 'inventory', view ? { view } : {});
}

export function InventoryHub({
  store,
  storeName,
  available
}: {
  store?: string;
  storeName?: string;
  available: readonly string[];
}) {
  const [stock, ...rest] = inventoryAreas;
  const stockView = availableViews(stock, available)[0];
  return (
    <section className='grid gap-6' aria-label='Inventory management areas'>
      {stockView && (
        <Link
          href={inventoryLink(store, stockView)}
          aria-label='View stock overview'
          className='group relative isolate overflow-hidden rounded-2xl bg-gradient-to-br from-[#383075] via-[#483d91] to-[#5545a1] p-6 text-white shadow-sm transition-shadow hover:shadow-lg focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-primary sm:p-8'
        >
          <div
            aria-hidden='true'
            className='absolute -right-12 -top-20 size-64 rounded-full border border-white/15 bg-white/5'
          />
          <div
            aria-hidden='true'
            className='absolute -bottom-24 right-28 size-48 rounded-full border border-white/10'
          />
          <div className='relative flex items-center justify-between gap-4'>
            <div className='max-w-xl space-y-3'>
              <p className='text-xs font-semibold uppercase tracking-widest text-white/85'>
                {storeName || 'Selected store'}
              </p>
              <h2 className='text-2xl font-semibold tracking-tight sm:text-3xl'>{stock.title}</h2>
              <p className='max-w-md text-sm leading-relaxed text-white/85 sm:text-base'>
                {stock.description}
              </p>
              <div className='flex flex-wrap gap-2 text-xs text-white/90'>
                {availableViews(stock, available).map((view) => (
                  <span
                    key={view}
                    className='rounded-full border border-white/25 bg-white/10 px-3 py-1.5'
                  >
                    {view}
                  </span>
                ))}
              </div>
              <span className='inline-flex items-center gap-2 rounded-lg bg-white px-4 py-2.5 text-sm font-semibold text-[#383075] transition-transform group-hover:translate-x-0.5'>
                View inventory <Icons.arrowRight className='size-4' aria-hidden='true' />
              </span>
            </div>
            <span
              aria-hidden='true'
              className='hidden size-28 shrink-0 place-items-center rounded-3xl border border-white/20 bg-white/10 sm:grid lg:size-36'
            >
              <Icons.product stroke={1.3} className='size-16 text-white/85 lg:size-20' />
            </span>
          </div>
        </Link>
      )}
      <div className='space-y-3'>
        <h2 className='text-lg font-semibold tracking-tight'>Manage inventory</h2>
        <div className='grid gap-4 sm:grid-cols-2'>
          {rest.map((area) => {
            const first = availableViews(area, available)[0];
            if (!first) return null;
            const Icon = area.icon;
            return (
              <Link
                key={area.id}
                href={inventoryLink(store, first)}
                className='group flex min-h-44 flex-col gap-3 rounded-2xl border bg-card p-5 transition-colors hover:border-primary/50 hover:bg-muted/20 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary'
              >
                <div className='flex items-start justify-between'>
                  <span className={cn('grid size-12 place-items-center rounded-xl', area.tone)}>
                    <Icon className='size-7' stroke={1.7} aria-hidden='true' />
                  </span>
                  <Icons.arrowRight
                    className='mt-2 size-5 text-muted-foreground transition-transform group-hover:translate-x-1 group-hover:text-primary'
                    aria-hidden='true'
                  />
                </div>
                <div>
                  <h3 className='text-lg font-semibold tracking-tight'>{area.title}</h3>
                  <p className='mt-1 text-sm leading-relaxed text-muted-foreground'>
                    {area.description}
                  </p>
                </div>
                <p className='mt-auto border-t pt-3 text-xs font-medium text-muted-foreground'>
                  {area.detail}
                </p>
              </Link>
            );
          })}
        </div>
      </div>
    </section>
  );
}

export function InventoryAreaNavigation({
  store,
  current,
  available
}: {
  store?: string;
  current: string;
  available: readonly string[];
}) {
  const area = inventoryAreas.find((entry) => (entry.views as readonly string[]).includes(current));
  if (!area) return null;
  const Icon = area.icon;
  const tabs = availableViews(area, available);
  return (
    <section className='space-y-3 rounded-xl border bg-card p-4 sm:p-5'>
      <nav aria-label='Inventory breadcrumb' className='flex flex-wrap items-center gap-2 text-sm'>
        <Link
          href={inventoryLink(store)}
          className='inline-flex items-center gap-1.5 font-medium text-primary hover:underline'
        >
          <Icons.chevronLeft className='size-4' aria-hidden='true' /> Inventory
        </Link>
        <Icons.chevronRight className='size-4 text-muted-foreground' aria-hidden='true' />
        <span aria-current='page' className='text-muted-foreground'>
          {area.title}
        </span>
      </nav>
      <div className='flex flex-wrap items-center gap-3'>
        <span className={cn('grid size-12 shrink-0 place-items-center rounded-xl', area.tone)}>
          <Icon className='size-7' aria-hidden='true' />
        </span>
        <div className='min-w-0 flex-1'>
          <h2 className='text-lg font-semibold tracking-tight'>{area.title}</h2>
          <p className='text-sm text-muted-foreground'>{area.description}</p>
        </div>
      </div>
      {tabs.length > 1 && (
        <nav aria-label={area.title + ' pages'} className='flex flex-wrap gap-2 border-t pt-3'>
          {tabs.map((view) => (
            <Link
              key={view}
              href={inventoryLink(store, view)}
              aria-current={view === current ? 'page' : undefined}
              className={cn(
                'rounded-lg px-3 py-2 text-sm font-medium',
                view === current
                  ? 'bg-primary text-primary-foreground'
                  : 'bg-muted/50 hover:bg-muted'
              )}
            >
              {view}
            </Link>
          ))}
        </nav>
      )}
      {area.id === 'counts' && available.includes('Adjustment and disposal requests') && (
        <Link
          href={inventoryLink(store, 'Adjustment and disposal requests')}
          className='inline-flex items-center gap-1 text-sm font-medium text-primary hover:underline'
        >
          View related adjustment requests{' '}
          <Icons.arrowRight className='size-4' aria-hidden='true' />
        </Link>
      )}
    </section>
  );
}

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
    views: ['Stock batches & bins', 'Stock summaries', 'Combo assemblies'],
    detail: 'Stock balances / Verify and release'
  },
  {
    id: 'expiry',
    title: 'Expiry management',
    description: 'Monitor expiry dates and shelf-life issues.',
    icon: Icons.calendar,
    tone: 'bg-amber-100 text-amber-800 dark:bg-amber-950/50 dark:text-amber-200',
    views: ['Expiry'],
    detail: 'Expired / Near expiry / Shelf-life checks'
  },
  {
    id: 'counts',
    title: 'Stock counting',
    description: 'Review physical stock counts and discrepancies.',
    icon: Icons.forms,
    tone: 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950/50 dark:text-emerald-200',
    views: ['Counts'],
    detail: 'Count reviews / Recounts / Adjustments'
  },
  {
    id: 'damage',
    title: 'Damage & wastage',
    description: 'Review damaged stock and authorize disposal.',
    icon: Icons.trash,
    tone: 'bg-rose-100 text-rose-800 dark:bg-rose-950/50 dark:text-rose-200',
    views: ['Damage observations', 'Adjustment and disposal requests', 'Recovered items'],
    detail: 'Damage evidence / Adjustments / Disposal history'
  },
  {
    id: 'health',
    title: 'Inventory health',
    description: 'See which stock records need attention and what to check next.',
    icon: Icons.badgeCheck,
    tone: 'bg-indigo-100 text-indigo-800 dark:bg-indigo-950/50 dark:text-indigo-200',
    views: ['Exceptions', 'Reconciliation'],
    detail: 'Open issues / Previous stock checks'
  }
] as const;

export const inventoryViewGuidance: Record<string, string> = {
  'Stock summaries': 'Compare physical, sellable, reserved, picked and blocked units for each SKU.',
  'Stock batches & bins':
    'Find stock by product, batch or shelf. Expand a product to see its batches in expiry order, then open a batch to inspect or release stock.',
  'Combo assemblies': 'Historical packs only. New hampers are packed during order fulfilment.',
  Expiry:
    'Inspect expired, near-expiry and shelf-life exceptions. Ineligible stock is handled by the existing expiry checks.',
  Counts:
    'Review the Receiver’s physical counts and accept or request a recount. Inventory adjustments are separate decisions.',
  'Damage observations':
    'Open the original damage report, review the Receiver’s evidence and approve eligible disposal directly.',
  'Adjustment and disposal requests':
    'Review stock deductions and pack contents. After approving dismantling, verify the separated stock in Recovered items.',
  'Recovered items':
    'Inspect separated items before returning them to sale. Open a pack to verify each original batch.',
  Exceptions:
    'Investigate stock and safety exceptions. Acknowledging an issue does not resolve the underlying cause.',
  Reconciliation:
    'Run a consistency check across stock balances and movement records, then inspect the findings.'
};

type Area = (typeof inventoryAreas)[number];
function availableViews(area: Area, available: readonly string[]) {
  return area.views.filter((view) => view !== 'Combo assemblies' && available.includes(view));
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
  return (
    <section className='grid gap-3' aria-label='Inventory management areas'>
      <div className='flex flex-wrap items-center justify-between gap-2'>
        <h2 className='text-lg font-semibold tracking-tight'>Manage inventory</h2>
        {storeName && <span className='text-xs text-muted-foreground'>{storeName}</span>}
      </div>
      <div className='grid min-w-0 gap-4 sm:grid-cols-2'>
        {inventoryAreas.map((area) => {
          const views = availableViews(area, available);
          const first = views[0];
          if (!first) return null;
          const Icon = area.icon;
          return (
            <Link
              key={area.id}
              href={inventoryLink(store, first)}
              className='wc-record-card group flex min-h-36 min-w-0 flex-col gap-3 rounded-xl border bg-card p-5 transition-colors hover:border-primary/50 hover:bg-muted/20 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary'
            >
              <div className='flex items-start justify-between gap-3'>
                <span className='grid size-10 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary'>
                  <Icon className='size-5' aria-hidden='true' />
                </span>
                <Icons.chevronRight className='mt-2 size-5 shrink-0 text-muted-foreground group-hover:text-primary' aria-hidden='true' />
              </div>
              <div className='min-w-0 flex-1'>
                <h3 className='text-base font-semibold tracking-tight'>{area.title}</h3>
                <p className='mt-1 text-sm text-muted-foreground'>{area.description}</p>
              </div>
              <p className='border-t pt-3 text-xs leading-relaxed text-muted-foreground'>
                {area.id === 'health' ? area.detail : views.join(' / ')}
              </p>
            </Link>
          );
        })}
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
  const tabs = availableViews(area, available);
  return (
    <section className='grid min-w-0 gap-3'>
      <nav aria-label='Inventory navigation'>
        <Link
          href={inventoryLink(store)}
          className='inline-flex min-h-9 items-center gap-2 rounded-md px-2 text-sm font-medium text-muted-foreground hover:bg-muted hover:text-foreground focus-visible:outline-2 focus-visible:outline-ring'
        >
          <Icons.chevronLeft className='size-4' aria-hidden='true' /> Back to Inventory
        </Link>
      </nav>
      <div className='min-w-0'>
        <h2 className='text-lg font-semibold tracking-tight'>{area.title}</h2>
        <p className='mt-1 text-sm text-muted-foreground'>{area.description}</p>
      </div>
      {area.id !== 'health' && tabs.length > 1 && (
        <nav aria-label={area.title + ' pages'} className='flex min-w-0 flex-wrap gap-1 border-b pb-2'>
          {tabs.map((view) => (
            <Link
              key={view}
              href={inventoryLink(store, view)}
              aria-current={view === current ? 'page' : undefined}
              className={cn(
                'inline-flex min-h-10 max-w-full items-center rounded-md px-3 py-2 text-sm font-medium focus-visible:outline-2 focus-visible:outline-ring',
                view === current
                  ? 'bg-secondary text-secondary-foreground'
                  : 'hover:bg-muted'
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

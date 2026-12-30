'use client';

import { InventoryHealth } from './inventory-health';
import { BatchGroups } from './batch-groups';
import { BannerManager } from './banner-manager';
import { Button, buttonVariants } from '@/components/ui/button';
import {
  DropdownMenu,
  DropdownMenuTrigger,
  DropdownMenuContent,
  DropdownMenuItem
} from '@/components/ui/dropdown-menu';
import { CashReceiptPanel } from './cash-receipt-panel';
import { RecoveryPanel } from './recovery-panel';
import { DamageDisposalPanel } from './damage-disposal-panel';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { AdvancedRecordFilters, serverSorts } from './advanced-record-filters';
import {
  InventoryHub,
  InventoryAreaNavigation,
  inventoryViewGuidance
} from './inventory-navigation';
import { SupportChat } from './support-chat';
import { OrderWorkflow } from './order-workflow';
import { productActionGroups } from './product-action-menu';
import Link from 'next/link';
import { Icons } from '@/components/icons';
import { PublicationAssistant, GuidedLot } from './publication-assistant';
import {
  StoreReadinessPanel,
  EmployeeAccessPanel,
  TaxSummary,
  AuditSummary
} from './super-admin-details';
import {
  BusinessRecordPresentation,
  recordGuidance,
  cardRecordTitle,
  actionTitle,
  actionHelp,
  relatedTitle
} from './record-presentation';
import { StatusBadge } from './status-badge';
import { Dialog, DialogContent, DialogDescription, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow
} from '@/components/ui/table';
import { Skeleton } from '@/components/ui/skeleton';
import type { ActionForm } from '@/features/operations/api/contract';
import type { Store } from '@/features/operations/api/session';
import {
  formatValue,
  label,
  operationUrl,
  operationsRequest,
  rows,
  type RecordRow
} from '@/features/operations/api/service';
import { printableDocuments, type View } from '@/features/operations/api/workspaces';
import { ActionDialog } from './action-dialog';
import { CategoryManager, categoryPath, categoryRequestPath } from './category-manager';
import { SupplierQueue, supplierPath } from './supplier-queue';
import { FulfilmentCentre } from './fulfilment-centre';
import { isProductDecision } from './product-decision-fields';
import { useQuery } from '@tanstack/react-query';
import { tableFeatures, useTable } from '@tanstack/react-table';
import { useState } from 'react';
import { cn } from '@/lib/utils';

type OperationalView = View & { forms: ActionForm[]; paginated: boolean; limit: boolean };
const recordFeatures = tableFeatures({});

function allowsRecordAction(form: ActionForm, record: RecordRow): boolean {
  if (!form.fields.some((field) => field.location === 'path')) return false;
  if (form.path.endsWith('/assemblies/{assembly_id}/reverse')) return record.state === 'PENDING';
  if (form.path.endsWith('/replay')) return record.state === 'DEAD';
  if (form.path.endsWith('/attempts/{attempt_id}/check')) return !!record.remote_link_id;
  if (form.path.endsWith('/roles/{assignment_id}/revoke'))
    return Array.isArray(record.roles) && record.roles.length > 0;
  if (form.path.endsWith('/credential-reset')) return record.status === 'ACTIVE';
  return true;
}
export function WorkspaceView({
  superAdmin = false,
  views,
  store,
  stores,
  identity,
  orderReference = '',
  initialView,
  initialTab,
  initialRecord,
  initialCursor,
  initialPageSize,
  initialFilters
}: {
  views: OperationalView[];
  superAdmin?: boolean;
  store?: string;
  stores: Store[];
  identity: string;
  orderReference?: string;
  initialView?: string;
  initialTab?: string;
  initialRecord?: string;
  initialCursor?: string;
  initialPageSize?: number;
  initialFilters?: Record<string, string>;
}) {
  const [index, setIndex] = useState(() =>
    Math.max(
      0,
      views.findIndex(
        (v) =>
          v.title ===
          (initialView ??
            (views.some((v) => v.title === 'Stock batches & bins')
              ? 'Stock batches & bins'
              : undefined))
      )
    )
  );
  const inventoryWorkspace = views.some(
    (v) => v.path === '/v1/staff/stores/{store_id}/inventory/summaries'
  );
  const availableInventoryViews = views.map((v) => v.title);
  if (inventoryWorkspace && !availableInventoryViews.includes(initialView ?? '')) {
    return (
      <InventoryHub
        store={store}
        storeName={stores.find((item) => item.id === store)?.name}
        available={availableInventoryViews}
      />
    );
  }
  const view = views[index];
  if (!view) return <p>There are no available records for this workspace.</p>;
  if (inventoryWorkspace && ['Exceptions', 'Reconciliation'].includes(view.title)) {
    const paths = views.flatMap((entry) => entry.forms.map((form) => form.path));
    return store ? (
      <div className='grid min-w-0 gap-4'>
        <InventoryAreaNavigation
          store={store}
          current={view.title}
          available={availableInventoryViews}
        />
        <InventoryHealth
          key={[identity, store, view.title, initialRecord].join('/')}
          store={store}
          identity={identity}
          actions={paths}
          history={view.title === 'Reconciliation'}
          record={initialRecord}
        />
      </div>
    ) : <p>Select a store to check inventory.</p>;
  }
  if (view.path === '/v1/fulfilment/stores/{store_id}/pick-tasks')
    return store ? (
      <FulfilmentCentre
        key={identity + store}
        store={store}
        identity={identity}
        forms={view.forms.map((f) => f.path)}
        initialTab={initialTab}
        initialRecord={initialRecord}
        orderId={initialFilters?.order_id}
      />
    ) : (
      <p>Select a store to manage fulfilment.</p>
    );
  return (
    <div className='grid min-w-0 gap-4'>
      {inventoryWorkspace && (
        <InventoryAreaNavigation
          store={store}
          current={view.title}
          available={availableInventoryViews}
        />
      )}
      {!inventoryWorkspace && views.length > 1 && (
        <nav aria-label='Related records' className='flex min-w-0 flex-wrap gap-1 border-b pb-2'>
          {views.map((item, position) => (
            <Button
              key={item.title}
              variant={position === index ? 'secondary' : 'ghost'}
              className='min-h-10 max-w-full text-wrap'
              aria-pressed={position === index}
              onClick={() => setIndex(position)}
            >
              {item.title}
            </Button>
          ))}
        </nav>
      )}
      {store && view.path === '/v1/manager/review-queue' && <BannerManager store={store} key={'banners'+store}/> }
      <section className='bg-card rounded-xl border p-4 flex items-start gap-3'>
        <Icons.info className='size-5 text-primary shrink-0 mt-0.5' />
        <div className='min-w-0'>
          <p className='font-semibold text-sm'>{view.title}</p>
          <p className='text-sm text-muted-foreground'>
            {inventoryWorkspace && inventoryViewGuidance[view.title]
              ? inventoryViewGuidance[view.title]
              : view.searchOrders
                ? 'Find an order by its reference or status. Open a record to review available actions and related information.'
                : view.detail?.length || view.forms.length
                  ? 'Choose a record below to review its information and available actions. Review the details before confirming any change.'
                  : 'Browse the records below. Use search or filters to find what you need.'}
          </p>
        </div>
      </section>
      {view.title === 'Mobile push deliveries' && store && <PushStatus store={store} />}
      {view.title === 'Cash settlements' && store && (
        <CashReceiptPanel store={store} superAdmin={superAdmin} />
      )}
      {store && (view.path === categoryPath || view.path === categoryRequestPath) ? (
        <CategoryManager
          key={store + view.path}
          store={store}
          requests={view.path === categoryRequestPath}
          initialRecord={initialRecord}
          initialCursor={view.title === initialView ? initialCursor : undefined}
          initialPageSize={view.title === initialView ? initialPageSize : undefined}
        />
      ) : view.path === supplierPath && store ? (
        <SupplierQueue
          key={store}
          store={store}
          initialRecord={initialRecord}
          initialCursor={view.title === initialView ? initialCursor : undefined}
          initialPageSize={view.title === initialView ? initialPageSize : undefined}
        />
      ) : (
        <RecordList
          key={view.title}
          {...{ view, store, stores, identity, superAdmin }}
          initialSearch={
            view.searchOrders || (view.searchLabel && view.title === initialView)
              ? orderReference
              : ''
          }
          initialRecord={view.title === initialView ? initialRecord : undefined}
          initialCursor={view.title === initialView ? initialCursor : undefined}
          initialPageSize={view.title === initialView ? initialPageSize : undefined}
          initialFilters={view.title === initialView ? initialFilters : undefined}
        />
      )}
    </div>
  );
}

function RecordList({
  superAdmin,
  view,
  store,
  stores,
  identity,
  initialSearch,
  initialRecord,
  initialCursor,
  initialPageSize,
  initialFilters
}: {
  view: OperationalView;
  store?: string;
  stores: Store[];
  identity: string;
  superAdmin: boolean;
  initialSearch: string;
  initialRecord?: string;
  initialCursor?: string;
  initialPageSize?: number;
  initialFilters?: Record<string, string>;
}) {
  const [pages, setPages] = useState<string[]>(
    initialCursor && view.paginated ? [initialCursor] : []
  );
  const [pageSize, setPageSize] = useState(
    initialPageSize ?? (initialRecord || initialCursor ? (view.paginated ? 25 : 100) : 24)
  );
  const [dismissed, setDismissed] = useState(false);
  const [search, setSearch] = useState(initialSearch);
  const [status, setStatus] = useState('');
  const [serverFilters, setServerFilters] = useState<Record<string, string>>(initialFilters ?? {});
  const [advanced, setAdvanced] = useState<Record<string, string>>({});
  const isLots = view.title === 'Stock batches & bins';
  const [showSaved, setShowSaved] = useState(false);
  const [byProduct, setByProduct] = useState(!initialCursor && !initialRecord);
  const grouped = isLots && byProduct;
  const sorted = !!advanced.sort_by || grouped;
  const [record, setRecord] = useState<RecordRow | null>(null);
  const [action, setAction] = useState<ActionForm | null>(null);
  const [actionContext, setActionContext] = useState<RecordRow | null>(null);
  const [notice, setNotice] = useState('');
  const result = useQuery({
    queryKey: [
      'operations',
      identity,
      store,
      view.path,
      view.filters,
      serverFilters,
      advanced,
      grouped,
      grouped ? pages.length : pages.at(-1),
      pageSize,
      search,
      status
    ],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(view.path, store, {
          ...(view.limit ? { limit: String(pageSize) } : {}),
          ...(grouped ? { group_by_sku: 'true' } : {}),
          ...(sorted
            ? { offset: String(pages.length * pageSize) }
            : pages.length
              ? { after: pages.at(-1)! }
              : {}),
          ...(search ? { q: search } : {}),
          ...(status ? { state: status } : {}),
          ...serverFilters,
          ...advanced,
          ...view.filters
        }),
        { signal }
      ),
    refetchInterval: view.title === 'Support cases' ? 5000 : false,
    refetchIntervalInBackground: false,
    retry: false
  });
  const next =
    (result.data as { next_after?: string } | undefined)?.next_after ??
    (view.paginated && Array.isArray(result.data) && result.data.length === pageSize
      ? String(rows(result.data).at(-1)?.id)
      : undefined);
  const presentation = useRecordView(
    rows(result.data),
    view.columns,
    ['Stock summaries', 'Stock batches & bins', 'Product reviews', 'Products on sale'].includes(
      view.title
    )
  );
  const records = presentation.records;
  const cardMode = presentation.cardMode;
  const requested =
    !dismissed && initialRecord
      ? rows(result.data).find(
          (row) =>
            row.id === initialRecord ||
            row.product_version_id === initialRecord ||
            row.sku_id === initialRecord
        )
      : undefined;
  const selectedRecord = record ?? requested;
  const freshRecord = selectedRecord
    ? rows(result.data).find((row) =>
        typeof selectedRecord.id === 'string'
          ? row.id === selectedRecord.id
          : typeof selectedRecord.product_version_id === 'string'
            ? row.product_version_id === selectedRecord.product_version_id
            : typeof selectedRecord.sku_id === 'string' && row.sku_id === selectedRecord.sku_id
      )
    : undefined;
  const activeSubmissionView = ['Product reviews', 'Receiver submissions'].includes(view.title);
  const currentRecord = selectedRecord
    ? (freshRecord ?? (activeSubmissionView && result.isSuccess ? null : selectedRecord))
    : null;
  const [showReferences, setShowReferences] = useState(false);
  const [hiddenColumns, setHiddenColumns] = useState<string[]>([]);
  const preferenceKey = 'wc.admin.view.v1:' + [identity, store ?? 'global', view.title].join(':');
  const [preferenceNotice, setPreferenceNotice] = useState('');
  function savePreference() {
    try {
      localStorage.setItem(
        preferenceKey,
        JSON.stringify({
          cardMode,
          byProduct,
          pageSize,
          showReferences,
          hiddenColumns,
          sortKey: presentation.sortKey,
          direction: presentation.direction,
          advanced: Object.fromEntries(Object.entries(advanced).filter(([k]) => k !== 'shelf'))
        })
      );
      setPreferenceNotice('View saved in this browser.');
    } catch {
      setPreferenceNotice('Browser storage unavailable.');
    }
  }
  function restorePreference() {
    try {
      const raw = localStorage.getItem(preferenceKey);
      if (!raw) {
        setPreferenceNotice('No saved view for this page.');
        return;
      }
      const saved = JSON.parse(raw);
      if (typeof saved.byProduct === 'boolean') setByProduct(saved.byProduct);
      if (typeof saved.cardMode === 'boolean') presentation.setCardMode(saved.cardMode);
      if ([12, 24, 25, 48, 96, 100].includes(saved.pageSize)) setPageSize(saved.pageSize);
      if (typeof saved.showReferences === 'boolean') setShowReferences(saved.showReferences);
      if (Array.isArray(saved.hiddenColumns))
        setHiddenColumns(
          view.columns
            .filter((k) => saved.hiddenColumns.includes(k))
            .slice(0, Math.max(0, view.columns.length - 1))
        );
      presentation.setSortKey(view.columns.includes(saved.sortKey) ? saved.sortKey : '');
      presentation.setDirection(saved.direction === 'desc' ? 'desc' : 'asc');
      if (serverSorts[view.path] && saved.advanced && typeof saved.advanced === 'object') {
        const allowed = [
          'direction',
          'stock_state',
          'min_available',
          'max_available',
          'expires_before',
          'from_date',
          'through_date',
          'channel',
          'account_status',
          'cause',
          'min_quantity',
          'request_state'
        ];
        const next: Record<string, string> = {};
        for (const [k, v] of Object.entries(saved.advanced))
          if (
            typeof v === 'string' &&
            (allowed.includes(k) || (k === 'sort_by' && serverSorts[view.path].includes(v)))
          )
            next[k] = v;
        setAdvanced(next);
      }
      setPages([]);
      setDismissed(true);
      setRecord(null);
      setPreferenceNotice('Saved view restored.');
    } catch {
      setPreferenceNotice('Saved view could not be restored.');
    }
  }
  const hasNamedColumn = view.columns.some((k) =>
    [
      'name',
      'product_name',
      'display_name',
      'public_ref',
      'number',
      'normalized_barcode',
      'batch_no',
      'label'
    ].includes(k)
  );
  const baseColumns = view.columns.filter(
    (key) =>
      (records.length === 0 || records.some((row) => key in row)) &&
      (showReferences ||
        !hasNamedColumn ||
        (!['id', 'revision'].includes(key) && !key.endsWith('_id')))
  );
  const chosenColumns = baseColumns.filter((k) => !hiddenColumns.includes(k));
  const columns = chosenColumns.length ? chosenColumns : baseColumns.slice(0, 1);
  const table = useTable(
    {
      features: recordFeatures,
      data: records,
      columns: (columns.length ? columns : ['id']).map((id) => ({
        id,
        accessorFn: (row: RecordRow) => row[id]
      }))
    },
    () => ({})
  );
  const completed = () => {
    setAction(null);
    setActionContext(null);
    setRecord(null);
    setDismissed(true);
    setNotice('Saved');
    void result.refetch();
  };
  return (
    <section className='bg-card min-w-0 rounded-xl border'>
      <div className='flex flex-wrap items-center justify-between gap-3 border-b p-4'>
        <h2 className='text-base font-semibold'>{view.title}</h2>
        <div className='flex min-w-0 flex-wrap items-center gap-2'>
          {view.searchOrders || view.searchLabel ? (
            <>
              <form
                className='flex min-w-0 flex-wrap gap-2'
                onSubmit={(event) => {
                  event.preventDefault();
                  const value = String(
                    new FormData(event.currentTarget).get('search') ?? ''
                  ).trim();
                  if (value && value.length < 2) return;
                  setPages([]);
                  setSearch(value);
                }}
              >
                <Input
                  name='search'
                  defaultValue={initialSearch}
                  placeholder={view.searchLabel ?? 'Order reference'}
                  aria-label={view.searchLabel ?? 'Order reference'}
                  maxLength={view.searchOrders ? 48 : view.path === '/v1/admin/staff' ? 64 : 100}
                  className='w-56 max-w-full'
                />
                <Button type='submit' variant='outline'>
                  Search
                </Button>
              </form>
              {view.searchOrders && (
                <select
                  aria-label='Order status'
                  value={status}
                  onChange={(event) => {
                    setStatus(event.target.value);
                    setPages([]);
                  }}
                  className='bg-background h-8 rounded-md border px-2 text-sm'
                >
                  <option value=''>Any status</option>
                  {[
                    'PENDING_PAYMENT',
                    'CONFIRMED',
                    'PICKING',
                    'CANCEL_REQUESTED',
                    'CANCELLED',
                    'PACKED',
                    'OUT_FOR_DELIVERY',
                    'DELIVERED',
                    'DELIVERY_FAILED',
                    'RETURN_RECEIVED',
                    'PAYMENT_EXPIRED',
                    'CLOSED_FAILED'
                  ].map((state) => (
                    <option key={state} value={state}>
                      {formatValue('status', state)}
                    </option>
                  ))}
                </select>
              )}
            </>
          ) : null}
          {(hasNamedColumn || cardMode) &&
            view.columns.some((k) => k === 'id' || k.endsWith('_id') || k === 'revision') && (
              <Button variant='outline' onClick={() => setShowReferences((v) => !v)}>
                {showReferences ? 'Hide references' : 'Show references'}
              </Button>
            )}
          <Button variant='outline' onClick={() => result.refetch()} disabled={result.isFetching}>
            Refresh
          </Button>
          {view.forms
            .filter(
              (form) =>
                !form.fields.some((field) => field.location === 'path') &&
                view.title !== 'Combo assemblies' &&
                !(store && view.title === 'Cash settlements' && form.path === view.path)
            )
            .map((form) => (
              <Button
                key={form.path}
                onClick={() => {
                  setRecord(null);
                  setAction(form);
                }}
              >
                {form.title}
              </Button>
            ))}
        </div>
      </div>
      <div className='border-b p-3'>
        <RecordViewControls controls={presentation} paginated={view.paginated || view.limit}
          groupByProduct={isLots ? grouped : undefined}
          onGroupingChange={(value) => {
            setByProduct(value);
            setPages([]);
            setRecord(null);
            setDismissed(true);
          }}
        />
        {!grouped && !cardMode && baseColumns.length > 1 && (
          <details className='mt-2 rounded-lg border p-3'>
            <summary className='cursor-pointer text-sm font-medium'>Visible table columns</summary>
            <div className='mt-2 flex flex-wrap gap-x-5 gap-y-2'>
              {baseColumns.map((k) => (
                <label className='flex items-center gap-2 text-sm' key={k}>
                  <input
                    type='checkbox'
                    checked={columns.includes(k)}
                    disabled={columns.length === 1 && columns.includes(k)}
                    onChange={(e) =>
                      setHiddenColumns((old) =>
                        e.target.checked ? old.filter((x) => x !== k) : [...old, k]
                      )
                    }
                  />
                  {label(k)}
                </label>
              ))}
            </div>
            <Button size='sm' variant='ghost' onClick={() => setHiddenColumns([])}>
              Reset columns
            </Button>
          </details>
        )}
        <div>
            <button
              type='button'
              className='mt-2 text-xs font-medium text-primary'
              aria-expanded={showSaved}
              onClick={() => setShowSaved(!showSaved)}
            >
              {showSaved ? 'Hide saved views' : 'Saved views'}
            </button>
          {showSaved && (
            <div className='mt-2 flex flex-wrap items-center gap-2'>
              <Button size='sm' variant='outline' onClick={savePreference}>
                Save view
              </Button>
              <Button size='sm' variant='ghost' onClick={restorePreference}>
                Restore saved view
              </Button>
              <Button
                size='sm'
                variant='ghost'
                onClick={() => {
                  try {
                    localStorage.removeItem(preferenceKey);
                    setPreferenceNotice('Saved view removed.');
                  } catch {
                    setPreferenceNotice('Browser storage unavailable.');
                  }
                }}
              >
                Forget saved view
              </Button>
              <span role='status' className='text-xs text-muted-foreground'>
                {preferenceNotice || 'Saved on this browser for this store.'}
              </span>
            </div>
          )}
        </div>
      </div>
      <AdvancedRecordFilters
        path={view.path}
        applied={advanced}
        onApply={(filters) => {
          setAdvanced(filters);
          setPages([]);
          setRecord(null);
          setDismissed(true);
          presentation.reset();
        }}
      />
      {!!view.serverFilters?.length && (
        <details className='border-b px-4 py-3'>
          <summary className='cursor-pointer text-sm font-medium'>
            Filter all records {Object.values(serverFilters).some(Boolean) ? '· Active' : ''}
          </summary>
        <form
          className='flex flex-wrap items-end gap-3 border-b p-4'
          onSubmit={(event) => {
            event.preventDefault();
            const data = new FormData(event.currentTarget);
            const filters: Record<string, string> = {};
            for (const item of view.serverFilters ?? []) {
              const value = String(data.get(item.key) ?? '').trim();
              if (value) filters[item.key] = item.type === 'date' ? value + 'T00:00:00Z' : value;
            }
            setPages([]);
            setServerFilters(filters);
          }}
        >
          {view.serverFilters.map((field) => (
            <div className='grid gap-2' key={field.key}>
              <Label htmlFor={'filter-' + field.key}>{field.label}</Label>
              {field.choices ? (
                <select
                  id={'filter-' + field.key}
                  name={field.key}
                  defaultValue={serverFilters[field.key] ?? ''}
                  className='bg-background h-8 rounded-md border px-2 text-sm'
                >
                  <option value=''>Any</option>
                  {field.choices.map((choice) => (
                    <option key={choice} value={choice}>
                      {field.key === 'pending_only'
                        ? choice === 'true'
                          ? 'Pending only'
                          : 'All requests including history'
                        : formatValue('status', choice)}
                    </option>
                  ))}
                </select>
              ) : (
                <Input
                  id={'filter-' + field.key}
                  name={field.key}
                  type={field.type ?? 'text'}
                  maxLength={64}
                  pattern={
                    field.key.endsWith('_id')
                      ? '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
                      : undefined
                  }
                />
              )}
            </div>
          ))}
          <Button type='submit' variant='outline'>
            Apply filters
          </Button>
        </form>
        </details>
      )}
      {notice && (
        <p className='text-muted-foreground p-4 text-sm' role='status'>
          {notice}
        </p>
      )}
      {serverFilters.order_id && (
        <div className='px-4 py-2 flex items-center justify-between gap-2 bg-muted/30 text-sm'>
          <span>Showing work for the selected order.</span>
          <Button
            variant='outline'
            size='sm'
            onClick={() => {
              setServerFilters({});
              setPages([]);
              setDismissed(true);
            }}
          >
            Show all records
          </Button>
        </div>
      )}
      {initialRecord && !dismissed && !record && !requested && result.isSuccess && (
        <p className='p-3 text-sm text-muted-foreground'>
          The requested record is no longer on this page. Refresh or browse the current queue.
        </p>
      )}
      {result.isPending ? (
        <div className='grid gap-3 p-4' role='status' aria-label='Loading records'>
          {[1, 2, 3].map((key) => (
            <Skeleton key={key} className='h-10' />
          ))}
        </div>
      ) : result.isError ? (
        <div className='grid justify-items-start gap-3 p-5'>
          <p className='text-destructive' role='alert'>
            {result.error.message}
          </p>
          <Button variant='outline' onClick={() => result.refetch()} disabled={result.isFetching}>
            Retry
          </Button>
        </div>
      ) : records.length === 0 ? (
        <p className='text-muted-foreground p-5'>
          {presentation.total ? 'No records match the view filters.' : 'No records found.'}
        </p>
      ) : grouped ? (
        <BatchGroups records={records} cards={cardMode} openBatch={setRecord}
          sortKey={presentation.sortKey} direction={presentation.direction} />
      ) : cardMode ? (
        <div className='grid items-start gap-3 p-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'>
          {records.map((row, i) => (
            <button
              type='button'
              key={String(row.id ?? row.product_version_id ?? row.sku_id ?? i)}
              className='wc-record-card min-w-0 text-left rounded-xl border bg-card p-3 hover:bg-muted/20 focus-visible:outline-2'
              onClick={() => setRecord(row)}
            >
              <div className='flex items-start gap-2'>
                <span className='rounded-lg bg-primary/10 p-1.5 text-primary shrink-0'>
                  <Icons.product className='size-5' />
                </span>
                <div className='min-w-0 flex-1'>
                  <p className='text-sm font-semibold break-words'>
                    {cardRecordTitle(row, view.title)}
                  </p>
                  {(row.pack_size != null || row.sku_code != null) && (
                    <p className='text-xs text-muted-foreground break-words'>
                      {[row.sku_code, row.pack_size].filter(Boolean).join(' / ')}
                    </p>
                  )}
                </div>
                <Icons.chevronRight className='size-4 text-muted-foreground' />
              </div>
              <dl
                className={cn(
                  'mt-3 grid gap-x-2 gap-y-2 text-sm',
                  view.title === 'Stock summaries' ? 'grid-cols-3' : 'grid-cols-2'
                )}
              >
                {columns
                  .filter(
                    (k) =>
                      !['name', 'product_name', 'pack_size', 'sku_code'].includes(k) &&
                      (showReferences || (!['id', 'revision'].includes(k) && !k.endsWith('_id')))
                  )
                  .map((k) => (
                    <div
                      key={k}
                      className={cn(
                        'min-w-0',
                        ['reason', 'description', 'last_error', 'roles', 'intervals'].includes(k) &&
                          'col-span-full'
                      )}
                    >
                      <dt className='text-xs text-muted-foreground'>{label(k)}</dt>
                      <dd
                        className={cn(
                          'font-medium break-words tabular-nums',
                          k === 'available' && 'text-primary',
                          k === 'blocked_on_hand' && Number(row[k]) > 0 && 'text-destructive'
                        )}
                      >
                        {['status', 'state', 'review_status', 'expiry_state'].includes(k) &&
                        typeof row[k] === 'string' ? (
                          <StatusBadge field={k} value={String(row[k])} />
                        ) : (
                          formatValue(k, row[k])
                        )}
                      </dd>
                    </div>
                  ))}
              </dl>
              <p className='mt-3 border-t pt-2 text-xs font-medium text-primary'>
                {view.title === 'Product reviews' ? 'Review product' : 'View details'}
              </p>
            </button>
          ))}
        </div>
      ) : (
        <Table aria-label={view.title} scrollLabel={view.title + ' records'}>
          <TableHeader className='bg-muted/40'>
            <TableRow>
              {table.getAllLeafColumns().map((column) => (
                <TableHead key={column.id} scope='col'>
                  {label(column.id)}
                </TableHead>
              ))}
              <TableHead scope='col'>Details</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {table.getRowModel().rows.map(({ id, original: row }) => (
              <TableRow key={id}>
                {table.getAllLeafColumns().map(({ id: key }) => (
                  <TableCell key={key} className='max-w-40 truncate sm:max-w-xs'>
                    {(key === 'status' || key === 'state') && typeof row[key] === 'string' ? (
                      <StatusBadge field={key} value={String(row[key])} />
                    ) : (
                      formatValue(key, row[key])
                    )}
                  </TableCell>
                ))}
                <TableCell>
                  <Button variant='ghost' onClick={() => setRecord(row)}>
                    {view.path === '/v1/manager/review-queue' ? 'Review product' : 'View details'}
                  </Button>
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      )}
      {(view.limit || view.paginated) && (
        <footer className='flex flex-wrap items-center justify-end gap-2 border-t p-3'>
          {view.limit && (
            <label className='mr-auto flex items-center gap-2 text-sm text-muted-foreground'>
              {grouped ? 'Products per page' : view.paginated ? 'Per page' : 'Record limit'}
              <select
                className='h-8 rounded-md border bg-background px-2 text-sm text-foreground'
                value={pageSize}
                onChange={(event) => {
                  setPageSize(Number(event.target.value));
                  setPages([]);
                  setDismissed(true);
                  setRecord(null);
                }}
              >
                {[...new Set([12, 24, 48, 96, pageSize])]
                  .toSorted((a, b) => a - b)
                  .map((size) => (
                    <option key={size} value={size}>
                      {size}
                    </option>
                  ))}
              </select>
            </label>
          )}
          {view.paginated && (
            <>
              <Button
                variant='outline'
                disabled={!pages.length || result.isFetching}
                onClick={() => setPages((current) => current.slice(0, -1))}
              >
                Previous
              </Button>
              <span className='text-muted-foreground text-sm'>Page {pages.length + 1}</span>
              <Button
                variant='outline'
                disabled={!next || result.isFetching}
                onClick={() => next && setPages((current) => [...current, next])}
              >
                Next
              </Button>
            </>
          )}
        </footer>
      )}
      {currentRecord && !action && (
        <RecordWorkspace
          superAdmin={superAdmin}
          view={view}
          record={currentRecord}
          store={store}
          identity={identity}
          stores={stores}
          onClose={() => {
            setRecord(null);
            setDismissed(true);
          }}
          onAction={(form, context) => {
            setActionContext(context ?? null);
            setAction(form);
          }}
        />
      )}
      {action && (
        <ActionDialog
          form={action}
          record={
            currentRecord && actionContext ? { ...currentRecord, ...actionContext } : currentRecord
          }
          store={store}
          stores={stores}
          onClose={() => {
            setAction(null);
            setActionContext(null);
          }}
          onComplete={completed}
          reloadRecord={async () => {
            const refreshed = await result.refetch({ throwOnError: true });
            if (!currentRecord) return null;
            const key = typeof currentRecord.id === 'string' ? 'id' : 'product_version_id';
            const fresh = rows(refreshed.data).find((row) => row[key] === currentRecord[key]);
            return fresh ? { ...fresh, ...actionContext } : null;
          }}
        />
      )}
    </section>
  );
}

function RecordWorkspace({
  superAdmin,
  view,
  record,
  store,
  identity,
  stores,
  onClose,
  onAction
}: {
  view: OperationalView;
  record: RecordRow;
  store?: string;
  identity: string;
  superAdmin: boolean;
  stores: Store[];
  onClose: () => void;
  onAction: (form: ActionForm, context?: RecordRow) => void;
}) {
  const historicalProduct = view.path === '/v1/manager/review-queue' && record.superseded === true;
  const guidedProduct =
    !historicalProduct &&
    view.path === '/v1/manager/review-queue' &&
    !!store &&
    typeof record.product_version_id === 'string';
  const assemblyRow = view.title === 'Combo assemblies';
  const reviewId = assemblyRow ? record.lot_id : record.id;
  const reviewTitle = assemblyRow || record.assembly_id ? 'Assembly verification' : 'Verify & release stock';
  const guidedLot =
    (view.title === 'Stock batches & bins' || assemblyRow || (view.title === 'Expiry' && !!record.assembly_id)) &&
    !!store &&
    typeof reviewId === 'string' &&
    typeof record.product_version_id === 'string';
  const [tab, setTab] = useState(guidedProduct || guidedLot ? 'guided' : 'summary');
  const guided = guidedProduct || guidedLot;
  const taskFirst = [
    'Counts',
    'Adjustment and disposal requests',
    'Recovered items',
    'Cash settlements',
    'Support cases',
    'Delivery tasks',
    'Order board',
    'Staff accounts',
    'Stores',
    'Order payments'
  ].includes(view.title);
  const related = (view.detail ?? []).filter(
    (d) => typeof record[d.key] === 'string' && !(guidedProduct && d.path.endsWith('/media'))
  );
  const forms = view.forms.filter((form) => {
    if (historicalProduct || Array.isArray(record.recovery)) return false;
    if (!allowsRecordAction(form, record)) return false;
    if (
      view.title === 'Order payments' &&
      (form.path.endsWith('/payment-captures/{capture_id}/refunds') ||
        form.path.endsWith('/invoices/{invoice_id}/credit-notes'))
    )
      return false;
    if (
      view.title === 'Counts' &&
      form.path.endsWith('/review') &&
      record.review_status !== 'PENDING'
    )
      return false;
    if (
      view.title === 'Adjustment and disposal requests' &&
      form.path.endsWith('/decision') &&
      record.state !== 'PENDING'
    )
      return false;
    if (
      view.title === 'Cash settlements' &&
      form.path.endsWith('/variance-review') &&
      record.state !== 'VARIANCE'
    )
      return false;
    if (
      view.title === 'Delivery tasks' &&
      ['CLOSED', 'DELIVERED', 'CANCELLED'].includes(String(record.state))
    )
      return false;
    if (view.title === 'Staff accounts' && form.path.endsWith('/roles/{assignment_id}/revoke'))
      return false;
    if (form.path.endsWith('/disposition') && related.some((d) => d.path.endsWith('/returns')))
      return false;
    if (isProductDecision(form.path) && form.path.includes('/approval/')) {
      const approval = record.approval as { outcome?: string } | null;
      if (['APPROVED', 'REJECTED'].includes(approval?.outcome ?? '')) return false;
    }
    return true;
  });
  const { issues, advanced } = productActionGroups(guidedProduct ? forms : []);
  const primary = related.find(
    (d) =>
      !['/history', '/media', '/payment', '/returns', '/credit-notes', '/invoice'].some((end) =>
        d.path.endsWith(end)
      )
  );
  const secondary = related.filter((d) => d !== primary);
  const tabs = [
    ...(guidedProduct || guidedLot
      ? [
          {
            id: 'guided',
            title: guidedProduct ? 'Publication assistant' : reviewTitle
          }
        ]
      : []),
    {
      id: 'summary',
      title: guidedProduct ? 'Product details' : guidedLot ? 'Batch details' : 'Overview'
    },
    ...secondary.map((d) => ({ id: d.path, title: relatedTitle(d.path) })),
    ...((!guided || assemblyRow) && !taskFirst && forms.length
      ? [{ id: 'actions', title: 'Actions (' + forms.length + ')' }]
      : []),
    ...(!guided ? [{ id: 'technical', title: 'Full record' }] : [])
  ];
  const title = cardRecordTitle(record, view.title);
  const recordState = record.status ?? record.state ?? record.review_status ?? record.outcome;
  const DetailIcon =
    view.title === 'Staff accounts'
      ? Icons.account
      : view.title === 'Order board' || view.title === 'Order payments'
        ? Icons.post
        : view.title === 'Support cases'
          ? Icons.chat
          : Icons.product;
  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent className='flex max-h-[92dvh] flex-col gap-0 overflow-hidden p-0 sm:max-w-6xl'>
        <div className='border-b bg-card px-5 pb-4 pt-5 pr-12 sm:px-6 sm:pr-12 shrink-0'>
          <p className='text-xs text-muted-foreground font-semibold uppercase tracking-wider'>
            {view.title}
          </p>
          <div className='flex items-center gap-2'>
            <span className='grid size-10 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary'>
              <DetailIcon className='size-6' />
            </span>
            <DialogTitle className='mt-1 min-w-0 flex-1 break-words text-xl sm:text-2xl'>
              {title}
            </DialogTitle>
            {typeof recordState === 'string' && <StatusBadge value={recordState} />}
            {guided && (
              <DropdownMenu>
                <DropdownMenuTrigger
                  render={<Button variant='outline' size='sm' aria-label='More record options' />}
                >
                  <Icons.moreHorizontal className='size-4' aria-hidden='true' />
                  <span>More</span>
                </DropdownMenuTrigger>
                <DropdownMenuContent align='end' className='min-w-48'>
                  {advanced.length > 0 && (
                    <DropdownMenuItem onClick={() => setTab('advanced')}>
                      Advanced settings
                    </DropdownMenuItem>
                  )}
                  <DropdownMenuItem onClick={() => setTab('technical')}>
                    Technical records
                  </DropdownMenuItem>
                </DropdownMenuContent>
              </DropdownMenu>
            )}
          </div>
          <DialogDescription className='mt-1'>
            {historicalProduct
              ? 'Previous product version. Open the active corrected version to request changes. Existing stock remains accessible in Inventory.'
              : guided
                ? 'Complete routine checks in the assistant. Use Report an issue for exceptions.'
                : 'Review information, related activity and available actions.'}
          </DialogDescription>
        </div>
        <nav
          aria-label='Record sections'
          className='flex gap-1 overflow-x-auto border-b px-3 py-2 shrink-0'
        >
          {tabs.map((t) => (
            <Button
              key={t.id}
              variant={tab === t.id ? 'default' : 'ghost'}
              aria-pressed={tab === t.id}
              onClick={() => setTab(t.id)}
              className='shrink-0'
            >
              {t.title}
            </Button>
          ))}
        </nav>
        <div className='min-h-0 flex-1 overflow-y-auto p-4 sm:p-6 space-y-4 bg-muted/10'>
          {guidedProduct && issues.length > 0 && (tab === 'guided' || tab === 'summary') && (
            <div className='flex flex-wrap items-center justify-between gap-2 rounded-xl border bg-card p-3'>
              <div className='flex-1'>
                <p className='font-semibold text-sm'>Report a problem</p>
                <p className='text-xs text-muted-foreground'>
                  Report incorrect information, authenticity concerns or rejection.
                </p>
              </div>
              <Button variant='outline' onClick={() => setTab('issues')}>
                Report an issue
              </Button>
            </div>
          )}
          {(tab === 'issues' || tab === 'advanced') && guidedProduct && (
            <section className='rounded-xl border bg-card p-4 space-y-3'>
              <h3 className='font-semibold text-lg'>
                {tab === 'issues' ? 'Report an issue' : 'Advanced settings'}
              </h3>
              <p className='text-sm text-muted-foreground'>
                {tab === 'issues'
                  ? 'Choose a concern and review supporting evidence before making a decision.'
                  : 'Routine publication is handled by the assistant. These controls are for changes after review.'}
              </p>
              <div className='grid gap-2 sm:grid-cols-2'>
                {(tab === 'issues' ? issues : advanced).map((form) => (
                  <button
                    key={form.path + form.fixedAction}
                    type='button'
                    className='text-left rounded-xl border p-4 hover:border-primary'
                    onClick={() => onAction(form)}
                  >
                    <p className='font-semibold text-sm'>{form.title}</p>
                    <p className='text-xs text-muted-foreground mt-1'>{actionHelp(form)}</p>
                  </button>
                ))}
              </div>
              <Button variant='outline' onClick={() => setTab('guided')}>
                Back to publication assistant
              </Button>
            </section>
          )}
          {tab === 'guided' && guidedProduct && (
            <PublicationAssistant
              store={store!}
              version={String(record.product_version_id)}
              identity={identity}
            />
          )}
          {tab === 'guided' && guidedLot && (
            <GuidedLot
              store={store!}
              key={String(reviewId)}
              lotId={String(reviewId)}
              version={String(record.product_version_id)}
              identity={identity}
            />
          )}
          {tab === 'summary' && (
            <>
              <div className='rounded-xl border bg-card p-4 flex items-start gap-3'>
                <span className='rounded-lg bg-primary/10 text-primary p-2 shrink-0'>
                  <Icons.sparkles className='size-5' />
                </span>
                <div className='flex-1 min-w-0'>
                  <p className='font-semibold'>Next steps</p>
                  <p className='mt-1 text-sm text-muted-foreground'>
                    {recordGuidance(record, view.title)}
                  </p>
                </div>
                {(!guided || assemblyRow) && !taskFirst && forms.length > 0 && (
                  <Button variant='outline' onClick={() => setTab('actions')}>
                    Actions <Icons.chevronRight className='size-4' />
                  </Button>
                )}
              </div>
              <section className='rounded-xl border bg-card p-4 space-y-3'>
                <h3 className='font-semibold'>At a glance</h3>
                <BusinessRecordPresentation
                  data={record}
                  store={store}
                  view={view.title}
                  detail={!primary}
                />
                {view.title === 'Staff accounts' && (
                  <EmployeeAccessPanel
                    record={record}
                    stores={stores}
                    revoke={view.forms.find((f) =>
                      f.path.endsWith('/roles/{assignment_id}/revoke')
                    )}
                    onAction={onAction}
                  />
                )}
                {view.title === 'Delivery tax profiles' && <TaxSummary record={record} />}
                {view.title === 'Audit events' && <AuditSummary record={record} stores={stores} />}
              </section>
              {view.title === 'Stores' && typeof record.id === 'string' && (
                <div className='rounded-xl border bg-card p-4 flex flex-wrap items-center gap-3'>
                  <div className='flex-1'>
                    <p className='font-semibold'>Manage this branch</p>
                    <p className='text-sm text-muted-foreground'>
                      Open its own dashboard and operating settings.
                    </p>
                  </div>
                  <Link
                    className={buttonVariants()}
                    href={'/dashboard/overview?store=' + encodeURIComponent(record.id)}
                  >
                    Open store dashboard
                  </Link>
                </div>
              )}
              {Array.isArray(record.recovery) && store && (
                <RecoveryPanel key={String(record.id)} record={record} store={store} identity={identity} />
              )}
              {view.title === 'Damage observations' && store && typeof record.id === 'string' && (
                <DamageDisposalPanel
                  key={record.id}
                  store={store}
                  id={record.id}
                  identity={identity}
                />
              )}
              {view.title === 'Support cases' && store && typeof record.id === 'string' && (
                <SupportChat
                  superAdmin={superAdmin}
                  key={record.id}
                  store={store}
                  id={record.id}
                  identity={identity}
                  forms={forms}
                  onAction={onAction}
                />
              )}
              {primary && view.title !== 'Support cases' && (
                <RelatedRecord
                  relatedForms={view.forms}
                  onAction={onAction}
                  businessView={view.title}
                  path={primary.path}
                  parameter={primary.parameter}
                  id={String(record[primary.key])}
                  store={store}
                  identity={identity}
                />
              )}
              {view.title === 'Adjustment and disposal requests' &&
                store &&
                typeof record.lot_id === 'string' && (
                  <RelatedRecord
                    path='/v1/staff/stores/{store_id}/inventory/lots/{lot_id}'
                    parameter='lot_id'
                    id={record.lot_id}
                    store={store}
                    identity={identity}
                  />
                )}
              {view.title === 'Order board' && store && (
                <OrderWorkflow store={store} record={record} />
              )}
              {taskFirst && view.title !== 'Support cases' && forms.length > 0 && (
                <section className='rounded-xl border bg-card p-4 space-y-3'>
                  <h3 className='font-semibold'>Next actions</h3>
                  <p className='text-sm text-muted-foreground'>
                    Review the record above before confirming an operation.
                  </p>
                  <div className='grid gap-2 sm:grid-cols-2'>
                    {forms.map((form) => (
                      <button
                        type='button'
                        key={form.path}
                        className='text-left rounded-xl border p-3 hover:border-primary'
                        onClick={() => onAction(form)}
                      >
                        <p className='font-medium text-sm'>{actionTitle(form)}</p>
                        <p className='text-xs text-muted-foreground mt-1'>{actionHelp(form)}</p>
                      </button>
                    ))}
                  </div>
                </section>
              )}
              {secondary.length > 0 && (
                <section className='rounded-xl border bg-card p-4'>
                  <h3 className='font-semibold'>Related information</h3>
                  <div className='mt-3 grid gap-2 sm:grid-cols-2'>
                    {secondary.map((d) => (
                      <Button
                        key={d.path}
                        variant='outline'
                        className='justify-between'
                        onClick={() => setTab(d.path)}
                      >
                        {relatedTitle(d.path)}
                        <Icons.chevronRight className='size-4' />
                      </Button>
                    ))}
                  </div>
                </section>
              )}
            </>
          )}
          {tab === 'actions' && (
            <section className='rounded-xl border bg-card p-4 space-y-3'>
              <h3 className='font-semibold'>Actions</h3>
              <div className='grid gap-3 sm:grid-cols-2'>
                {forms.map((form) => (
                  <button
                    type='button'
                    key={form.path}
                    onClick={() => onAction(form)}
                    className='text-left rounded-xl border p-4 hover:border-primary hover:bg-muted/30 focus-visible:outline-2'
                  >
                    <div className='flex gap-2 items-start'>
                      <Icons.forms className='size-5 shrink-0 text-primary' />
                      <p className='flex-1 font-semibold text-sm'>{actionTitle(form)}</p>
                      <Icons.chevronRight className='size-4 shrink-0' />
                    </div>
                    <p className='mt-2 text-sm text-muted-foreground'>{actionHelp(form)}</p>
                  </button>
                ))}
              </div>
            </section>
          )}

          {tab === 'technical' && (
            <section className='rounded-xl border bg-card p-4 space-y-3'>
              <h3 className='font-semibold'>Original record</h3>
              <p className='text-sm text-muted-foreground'>
                All fields returned in the list record. Related records include their own
                full-record view.
              </p>
              <RecordDetail data={record} store={store} />
            </section>
          )}
          {secondary
            .filter((d) => d.path === tab)
            .map((d) => (
              <RelatedRecord
                key={d.path}
                path={d.path}
                parameter={d.parameter}
                id={String(record[d.key])}
                store={store}
                identity={identity}
                returnForm={
                  d.path.endsWith('/returns')
                    ? view.forms.find((f) => f.path.endsWith('/disposition'))
                    : undefined
                }
                relatedForms={view.forms}
                onAction={onAction}
              />
            ))}
        </div>
        <footer className='shrink-0 flex justify-end gap-2 border-t bg-card p-3'>
          <Button variant='outline' onClick={onClose}>
            Back to list
          </Button>
          {guided
            ? tab !== 'guided' && (
                <Button onClick={() => setTab('guided')}>
                  {guidedProduct ? 'Publication assistant' : reviewTitle}
                </Button>
              )
            : tab !== 'summary' && <Button onClick={() => setTab('summary')}>Overview</Button>}
        </footer>
      </DialogContent>
    </Dialog>
  );
}

function RelatedRecord({
  path,
  parameter,
  id,
  store,
  identity,
  returnForm,
  relatedForms,
  businessView,
  onAction
}: {
  path: string;
  parameter: string;
  id: string;
  store?: string;
  identity: string;
  returnForm?: ActionForm;
  relatedForms?: ActionForm[];
  businessView?: string;
  onAction?: (form: ActionForm, context?: RecordRow) => void;
}) {
  const result = useQuery({
    queryKey: ['operations', identity, store, path, id],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(path, store, { [parameter]: id }), { signal }),
    retry: false
  });
  const title = relatedTitle(path);
  const printable = printableDocuments.get(path);
  return (
    <section className='rounded-xl border bg-card p-4'>
      <h3 className='mb-3 font-semibold'>{title}</h3>
      {result.isPending ? (
        <Skeleton className='h-10' />
      ) : result.isError ? (
        <div role='alert' className='flex flex-wrap items-center gap-3 text-sm text-destructive'>
          <span>{result.error.message}</span>
          <Button variant='outline' onClick={() => void result.refetch()}>
            Retry
          </Button>
        </div>
      ) : (
        <>
          {printable && (
            <a
              className='text-primary underline'
              target='_blank'
              rel='noopener noreferrer'
              href={operationUrl(path + '/print', store, { [parameter]: id })}
            >
              Open printable {printable}
            </a>
          )}
          {returnForm &&
            onAction &&
            path.endsWith('/returns') &&
            rows(result.data).some((r) => r.decision == null) && (
              <div className='mb-4 rounded-xl border bg-muted/20 p-4'>
                <h4 className='font-semibold'>Returned units awaiting review</h4>
                <p className='text-sm text-muted-foreground mt-1'>
                  Select a specific receipt line. Bag and scan references are filled from that
                  record.
                </p>
                <div className='grid gap-2 mt-3'>
                  {rows(result.data)
                    .filter(
                      (r) =>
                        r.decision == null &&
                        typeof r.receipt_id === 'string' &&
                        typeof r.pick_scan_id === 'string'
                    )
                    .map((r) => (
                      <div
                        key={String(r.receipt_id) + String(r.pick_scan_id)}
                        className='flex flex-wrap items-center gap-3 rounded-lg border bg-card p-3'
                      >
                        <div className='flex-1'>
                          <p className='font-semibold text-sm break-all'>
                            {String(r.label_code ?? 'Returned bag')}
                          </p>
                          <p className='text-sm text-muted-foreground'>
                            Received {String(r.received ?? 'Not available')} of{' '}
                            {String(r.expected ?? 'Not available')} units
                          </p>
                        </div>
                        <Button
                          variant='outline'
                          onClick={() =>
                            onAction(returnForm, {
                              task_id: id,
                              receipt_id: r.receipt_id,
                              scan_id: r.pick_scan_id,
                              name:
                                'Return: ' +
                                String(r.label_code ?? 'Bag') +
                                ' / ' +
                                String(r.received ?? 'Not available') +
                                ' units received'
                            })
                          }
                        >
                          Review units
                        </Button>
                      </div>
                    ))}
                </div>
              </div>
            )}
          {relatedForms &&
            onAction &&
            path.endsWith('/payment') &&
            (() => {
              const refund = relatedForms.find((f) =>
                f.path.endsWith('/payment-captures/{capture_id}/refunds')
              );
              const captures = rows((result.data as RecordRow)?.captures);
              return refund && captures.length > 0 ? (
                <div className='grid gap-2 mb-3'>
                  <h4 className='font-semibold'>Captured payments</h4>
                  {captures.map((c) => (
                    <div
                      key={String(c.id)}
                      className='border rounded-lg p-3 flex flex-wrap gap-2 justify-between items-center'
                    >
                      <span>
                        {formatValue('amount_paise', c.amount_paise)} -{' '}
                        {formatValue('outcome', c.outcome)}
                      </span>
                      <Button
                        variant='outline'
                        onClick={() =>
                          onAction(refund, { capture_id: c.id, name: 'Selected payment capture' })
                        }
                      >
                        Review refund
                      </Button>
                    </div>
                  ))}
                </div>
              ) : null;
            })()}
          {relatedForms &&
            onAction &&
            path.endsWith('/invoice') &&
            typeof (result.data as RecordRow)?.id === 'string' &&
            (() => {
              const form = relatedForms.find((f) =>
                f.path.endsWith('/invoices/{invoice_id}/credit-notes')
              );
              return form ? (
                <Button
                  variant='outline'
                  className='mb-3'
                  onClick={() =>
                    onAction(form, {
                      invoice_id: (result.data as RecordRow).id,
                      name: String((result.data as RecordRow).number ?? 'Selected invoice')
                    })
                  }
                >
                  Issue credit note
                </Button>
              ) : null;
            })()}
          {path.includes('/inventory/counts/') && (
            <div className='mb-4 space-y-3'>
              <h4 className='font-semibold'>Counted stock versus expected</h4>
              <div className='overflow-x-auto'>
                <table className='w-full text-sm'>
                  <thead>
                    <tr className='border-b text-left text-muted-foreground'>
                      <th className='p-2'>Product / batch</th>
                      <th className='p-2 text-right'>Expected</th>
                      <th className='p-2 text-right'>Counted</th>
                      <th className='p-2 text-right'>Difference</th>
                      <th className='p-2'>Evidence</th>
                    </tr>
                  </thead>
                  <tbody>
                    {rows((result.data as RecordRow)?.lines).map((r, i) => (
                      <tr key={String(r.id ?? i)} className='border-b'>
                        <td className='p-2'>
                          <strong>{String(r.product_name ?? 'Counted product')}</strong>
                          <span className='block text-xs text-muted-foreground'>
                            {[r.batch_no, r.bin_code].filter(Boolean).join(' / ')}
                          </span>
                        </td>
                        <td className='p-2 text-right'>{String(r.expected ?? 'Not available')}</td>
                        <td className='p-2 text-right'>{String(r.observed ?? 'Not available')}</td>
                        <td
                          className={
                            'p-2 text-right font-medium ' +
                            (Number(r.discrepancy ?? 0) !== 0 ? 'text-destructive' : '')
                          }
                        >
                          {String(r.discrepancy ?? 'Not available')}
                        </td>
                        <td className='p-2'>
                          {store && typeof r.evidence_id === 'string' ? (
                            <a
                              className='text-primary underline'
                              target='_blank'
                              rel='noreferrer'
                              href={operationUrl(
                                '/v1/staff/ingestion/evidence/{evidence_id}',
                                store,
                                { evidence_id: r.evidence_id }
                              )}
                            >
                              Photo
                            </a>
                          ) : (
                            'Not available'
                          )}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          )}
          {path.includes('/support-cases/{case_id}') && (
            <div className='mb-4 space-y-2'>
              <h4 className='font-semibold'>Customer conversation</h4>
              {rows((result.data as RecordRow)?.messages).map((m, i) => (
                <div key={String(m.id ?? i)} className='rounded-xl border p-3'>
                  <div className='flex justify-between gap-2 text-xs text-muted-foreground'>
                    <strong>{formatValue('visibility', m.visibility)}</strong>
                    <span>{formatValue('created_at', m.created_at)}</span>
                  </div>
                  <p className='whitespace-pre-wrap text-sm mt-2'>{String(m.message ?? '')}</p>
                </div>
              ))}
            </div>
          )}
          {path.endsWith('/lifecycle') ? (
            <StoreReadinessPanel data={(result.data ?? {}) as RecordRow} store={id} />
          ) : (
            <BusinessRecordPresentation
              data={result.data}
              store={store}
              view={
                businessView ??
                (path.endsWith('/payment')
                  ? 'Payment'
                  : path.includes('/inventory/lots/')
                    ? 'Stock batches & bins'
                    : title)
              }
              detail
            />
          )}
          <details className='mt-4 rounded-lg border p-3'>
            <summary className='cursor-pointer text-sm font-medium text-muted-foreground'>
              Full related record & technical references
            </summary>
            <div className='mt-3'>
              {Array.isArray(result.data) ? (
                <RecordArray values={result.data} store={store} />
              ) : (
                <RecordDetail data={result.data as RecordRow} store={store} />
              )}
            </div>
          </details>
        </>
      )}
    </section>
  );
}

function RecordArray({ values, store }: { values: unknown[]; store?: string }) {
  if (!values.length) return <span className='text-muted-foreground'>None</span>;
  return (
    <div className='grid gap-2'>
      {values.map((value, index) => (
        <div key={index} className='rounded-md border p-2'>
          {value && typeof value === 'object' && !Array.isArray(value) ? (
            <RecordDetail data={value as RecordRow} store={store} />
          ) : (
            String(value)
          )}
        </div>
      ))}
    </div>
  );
}

const isTechnical = (key: string, value: unknown) =>
  key !== 'evidence_id' &&
  key !== 'evidence_ids' &&
  (key === 'revision' ||
    key.endsWith('_revision') ||
    key === 'id' ||
    (key.endsWith('_id') && typeof value === 'string'));

function RecordDetail({
  data,
  store,
  technical = false
}: {
  data: RecordRow;
  store?: string;
  technical?: boolean;
}) {
  if (!data || typeof data !== 'object')
    return <p className='text-sm text-muted-foreground'>No details available.</p>;
  const entries = Object.entries(data);
  const visible = technical ? entries : entries.filter(([key, value]) => !isTechnical(key, value));
  const hidden = technical ? [] : entries.filter(([key, value]) => isTechnical(key, value));
  return (
    <div className='grid gap-3'>
      <dl className='grid gap-x-4 gap-y-3 text-sm sm:grid-cols-2'>
        {visible.map(([key, value]) => (
          <div
            key={key}
            className={cn(
              'min-w-0 break-words',
              value && typeof value === 'object' ? 'sm:col-span-2' : ''
            )}
          >
            <dt className='text-muted-foreground'>{label(key)}</dt>
            <dd>
              {store && (key === 'evidence_id' || key === 'evidence_ids') ? (
                (Array.isArray(value) ? value : [value])
                  .filter((id): id is string => typeof id === 'string')
                  .map((id) => (
                    <a
                      className='text-primary block underline'
                      target='_blank'
                      rel='noopener noreferrer'
                      key={id}
                      href={operationUrl('/v1/staff/ingestion/evidence/{evidence_id}', store, {
                        evidence_id: id
                      })}
                    >
                      {id}
                    </a>
                  ))
              ) : Array.isArray(value) ? (
                <RecordArray values={value} store={store} />
              ) : value && typeof value === 'object' ? (
                <div className='rounded-md border p-2'>
                  <RecordDetail data={value as RecordRow} store={store} />
                </div>
              ) : (
                formatValue(key, value)
              )}
            </dd>
          </div>
        ))}
      </dl>
      {hidden.length > 0 && (
        <details className='rounded-lg border p-3'>
          <summary className='cursor-pointer text-sm text-muted-foreground font-medium'>
            Technical references ({hidden.length})
          </summary>
          <div className='mt-3'>
            <RecordDetail data={Object.fromEntries(hidden)} store={store} technical />
          </div>
        </details>
      )}
    </div>
  );
}

function PushStatus({ store }: { store: string }) {
  const result = useQuery({
    queryKey: ['operations', store, 'push-status'],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl('/v1/manager/stores/{store_id}/push-status', store), {
        signal
      }) as Promise<{ provider: string }>,
    retry: false
  });
  return (
    <div className='rounded-xl border bg-card p-4 text-sm'>
      <p className='font-semibold'>Mobile push provider</p>
      <p className='mt-1 text-muted-foreground'>
        {result.isPending
          ? 'Loading configuration...'
          : result.isError
            ? 'Configuration unavailable.'
            : result.data?.provider === 'fcm'
              ? 'Firebase configured. Accepted means provider submission, not confirmed device delivery.'
              : result.data?.provider === 'local'
                ? 'Local simulation only. No phone notifications are sent.'
                : 'Disabled. In-app inbox remains available.'}
      </p>
    </div>
  );
}

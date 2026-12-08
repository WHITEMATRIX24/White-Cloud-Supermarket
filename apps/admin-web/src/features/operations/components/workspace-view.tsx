'use client';

import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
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
import { useQuery } from '@tanstack/react-query';
import { tableFeatures, useTable } from '@tanstack/react-table';
import { useState } from 'react';
import { cn } from '@/lib/utils';

type OperationalView = View & { forms: ActionForm[]; paginated: boolean; limit: boolean };
const recordFeatures = tableFeatures({});

function allowsRecordAction(form: ActionForm, record: RecordRow): boolean {
  if (!form.fields.some((field) => field.location === 'path')) return false;
  if (form.path.endsWith('/replay')) return record.state === 'DEAD';
  if (form.path.endsWith('/attempts/{attempt_id}/check')) return !!record.remote_link_id;
  if (form.path.endsWith('/roles/{assignment_id}/revoke'))
    return Array.isArray(record.roles) && record.roles.length > 0;
  if (form.path.endsWith('/credential-reset')) return record.status === 'ACTIVE';
  return true;
}
export function WorkspaceView({
  views,
  store,
  stores,
  identity,
  orderReference = ''
}: {
  views: OperationalView[];
  store?: string;
  stores: Store[];
  identity: string;
  orderReference?: string;
}) {
  const [index, setIndex] = useState(0);
  const view = views[index];
  if (!view) return <p>There are no available records for this workspace.</p>;
  return (
    <div className='grid min-w-0 gap-4'>
      {views.length > 1 && (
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
      <RecordList
        key={view.title}
        {...{ view, store, stores, identity }}
        initialSearch={view.searchOrders ? orderReference : ''}
      />
    </div>
  );
}

function RecordList({
  view,
  store,
  stores,
  identity,
  initialSearch
}: {
  view: OperationalView;
  store?: string;
  stores: Store[];
  identity: string;
  initialSearch: string;
}) {
  const [pages, setPages] = useState<string[]>([]);
  const [filter, setFilter] = useState('');
  const [search, setSearch] = useState(initialSearch);
  const [status, setStatus] = useState('');
  const [serverFilters, setServerFilters] = useState<Record<string, string>>({});
  const [record, setRecord] = useState<RecordRow | null>(null);
  const [action, setAction] = useState<ActionForm | null>(null);
  const [notice, setNotice] = useState('');
  const result = useQuery({
    queryKey: [
      'operations',
      identity,
      store,
      view.path,
      view.filters,
      serverFilters,
      pages.at(-1),
      search,
      status
    ],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(view.path, store, {
          ...(view.limit ? { limit: '25' } : {}),
          ...(pages.length ? { after: pages.at(-1)! } : {}),
          ...(search ? { q: search } : {}),
          ...(status ? { state: status } : {}),
          ...serverFilters,
          ...view.filters
        }),
        { signal }
      ),
    retry: false
  });
  const next = (result.data as { next_after?: string } | undefined)?.next_after;
  const records = rows(result.data).filter((row) =>
    view.columns.some((key) =>
      formatValue(key, row[key]).toLowerCase().includes(filter.trim().toLowerCase())
    )
  );
  const columns = view.columns.filter(
    (key) => records.length === 0 || records.some((row) => key in row)
  );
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
    setRecord(null);
    setNotice('The server accepted the operation.');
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
                  maxLength={view.searchOrders ? 48 : 64}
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
                    'PACKED',
                    'OUT_FOR_DELIVERY',
                    'DELIVERED',
                    'DELIVERY_FAILED',
                    'RETURN_RECEIVED'
                  ].map((state) => (
                    <option key={state} value={state}>
                      {formatValue('status', state)}
                    </option>
                  ))}
                </select>
              )}
            </>
          ) : (
            <Input
              placeholder='Filter this page'
              aria-label='Filter this page'
              value={filter}
              onChange={(event) => setFilter(event.target.value)}
              className='w-44'
            />
          )}
          <Button variant='outline' onClick={() => result.refetch()} disabled={result.isFetching}>
            Refresh
          </Button>
          {view.forms
            .filter((form) => !form.fields.some((field) => field.location === 'path'))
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
      {!!view.serverFilters?.length && (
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
                  className='bg-background h-8 rounded-md border px-2 text-sm'
                >
                  <option value=''>Any</option>
                  {field.choices.map((choice) => (
                    <option key={choice} value={choice}>
                      {formatValue('status', choice)}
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
      )}
      {notice && (
        <p className='text-muted-foreground p-4 text-sm' role='status'>
          {notice}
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
        <p className='text-muted-foreground p-5'>No records found.</p>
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
                      <Badge variant='secondary'>{formatValue(key, row[key])}</Badge>
                    ) : (
                      formatValue(key, row[key])
                    )}
                  </TableCell>
                ))}
                <TableCell>
                  <Button variant='ghost' onClick={() => setRecord(row)}>
                    View
                  </Button>
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      )}
      {view.paginated && (
        <footer className='flex items-center justify-end gap-2 border-t p-3'>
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
        </footer>
      )}
      {record && !action && (
        <Dialog open onOpenChange={(open) => !open && setRecord(null)}>
          <DialogContent className='max-h-[85dvh] overflow-y-auto sm:max-w-3xl'>
            <DialogTitle>{String(record.name ?? record.public_ref ?? view.title)}</DialogTitle>
            <DialogDescription>Server record and related information</DialogDescription>
            <div className='flex flex-wrap gap-2'>
              {view.forms
                .filter((form) => allowsRecordAction(form, record))
                .map((form) => (
                  <Button key={form.path} variant='outline' onClick={() => setAction(form)}>
                    {form.title}
                  </Button>
                ))}
            </div>
            <div className='bg-muted/20 rounded-lg border p-4'>
              <RecordDetail data={record} store={store} />
            </div>
            {(view.detail ?? []).map(
              (detail) =>
                typeof record[detail.key] === 'string' && (
                  <RelatedRecord
                    key={detail.path}
                    path={detail.path}
                    parameter={detail.parameter}
                    id={String(record[detail.key])}
                    store={store}
                    identity={identity}
                  />
                )
            )}
          </DialogContent>
        </Dialog>
      )}
      {action && (
        <ActionDialog
          form={action}
          record={record}
          store={store}
          stores={stores}
          onClose={() => setAction(null)}
          onComplete={completed}
          reloadRecord={async () => {
            const refreshed = await result.refetch({ throwOnError: true });
            if (!record) return null;
            const key = typeof record.id === 'string' ? 'id' : 'product_version_id';
            return rows(refreshed.data).find((row) => row[key] === record[key]) ?? null;
          }}
        />
      )}
    </section>
  );
}

function RelatedRecord({
  path,
  parameter,
  id,
  store,
  identity
}: {
  path: string;
  parameter: string;
  id: string;
  store?: string;
  identity: string;
}) {
  const result = useQuery({
    queryKey: ['operations', identity, store, path, id],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(path, store, { [parameter]: id }), { signal }),
    retry: false
  });
  const title = label(
    path
      .split('/')
      .filter((part) => !part.startsWith('{'))
      .at(-1) ?? 'Record'
  );
  const printable = printableDocuments.get(path);
  return (
    <section className='rounded-lg border p-4'>
      <h3 className='mb-2 text-sm font-semibold'>{title}</h3>
      {result.isPending ? (
        <Skeleton className='h-10' />
      ) : result.isError ? (
        <p className='text-muted-foreground'>{result.error.message}</p>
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
          {Array.isArray(result.data) ? (
            <RecordArray values={result.data} store={store} />
          ) : (
            <RecordDetail data={result.data as RecordRow} store={store} />
          )}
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

function RecordDetail({ data, store }: { data: RecordRow; store?: string }) {
  return (
    <dl className='grid gap-x-4 gap-y-3 text-sm sm:grid-cols-2'>
      {Object.entries(data).map(([key, value]) => (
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
  );
}

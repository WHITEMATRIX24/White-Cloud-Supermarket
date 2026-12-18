'use client';
import { useState, useRef, type ReactNode } from 'react';
import {
  IconChevronRight,
  IconChevronDown,
  IconFolder,
  IconFolderOpen,
  IconFolderPlus
} from '@tabler/icons-react';
import { categoryTree, type CategoryBranch } from './category-tree';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogTitle, DialogDescription } from '@/components/ui/dialog';
import { RecordViewControls, useRecordView } from './record-view-controls';
import { RecordPageSize } from './record-page-size';
import {
  operationUrl,
  operationsRequest,
  label,
  GatewayError
} from '@/features/operations/api/service';
export const categoryPath = '/v1/manager/stores/{store_id}/categories';
export const categoryRequestPath = '/v1/manager/stores/{store_id}/category-requests';
type Category = {
  id: string;
  name: string;
  parent_id: string | null;
  is_active: boolean;
  revision: number;
  presentation_revision?: number;
  image_checksum?: string | null;
  icon_key?: string | null;
  display_order?: number | null;
  declarations: Record<string, string[]>;
  expiry_required: boolean;
  min_shelf_life_days: number;
};
type Request = {
  id: string;
  name: string;
  parent_id: string | null;
  reason: string;
  status: string;
  decision_reason: string | null;
};
const optional = [
  'importer',
  'country_of_origin',
  'storage_instructions',
  'consumer_care',
  'ingredients',
  'nutrition',
  'nutrition_basis',
  'allergens',
  'veg_non_veg',
  'fssai',
  'serving_size',
  'may_contain'
];
function title(c: Category, all: Category[]): string {
  const path = [c.name];
  let parent = c.parent_id;
  const seen = new Set([c.id]);
  while (parent && !seen.has(parent)) {
    seen.add(parent);
    const r = all.find((x) => x.id === parent);
    if (!r) break;
    path.unshift(r.name);
    parent = r.parent_id;
  }
  return path.join(' / ');
}
export function CategoryManager({
  store,
  requests = false,
  initialRecord,
  initialCursor,
  initialPageSize
}: {
  store: string;
  requests?: boolean;
  initialRecord?: string;
  initialCursor?: string;
  initialPageSize?: number;
}) {
  const cache = useQueryClient();
  const [editing, setEditing] = useState<Category | null | undefined>(undefined);
  const [selection, setSelection] = useState<Request | null>(null);
  const [presentation, setPresentation] = useState<Category | null>(null);
  const [expanded, setExpanded] = useState<Set<string>>(new Set());
  const [name, setName] = useState(''),
    [parent, setParent] = useState(''),
    [food, setFood] = useState(false),
    [expiry, setExpiry] = useState(false),
    [days, setDays] = useState('0'),
    [extra, setExtra] = useState<string[]>([]),
    [reason, setReason] = useState(''),
    [checked, setChecked] = useState(false),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState('');
  const [pages, setPages] = useState<string[]>(initialCursor ? [initialCursor] : []);
  const [pageSize, setPageSize] = useState(
    initialPageSize ?? (initialRecord || initialCursor ? 25 : 24)
  );
  const keys = useRef(new Map<string, string>());
  const cats = useQuery({
    queryKey: ['operations', store, 'categories'],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(categoryPath, store), { signal }) as Promise<Category[]>,
    retry: false
  });
  const queue = useQuery({
    queryKey: ['operations', store, 'category-requests', pages.at(-1), pageSize],
    enabled: requests,
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(categoryRequestPath, store, {
          limit: String(pageSize),
          ...(pages.length ? { after: pages.at(-1)! } : {})
        }),
        { signal }
      ) as Promise<{ items: Request[]; next_after: string | null }>,
    retry: false,
    refetchInterval: 30000
  });
  const all = cats.data ?? [];
  const namedCategories = all
    .map((c) => ({ ...c, name_path: title(c, all) }))
    .toSorted((a, b) => a.name_path.localeCompare(b.name_path));
  const categories = useRecordView(namedCategories, [
    'name_path',
    'name',
    'is_active',
    'expiry_required',
    'min_shelf_life_days',
    'revision'
  ]);
  const categoryRequests = useRecordView(queue.data?.items ?? [], [
    'name',
    'status',
    'reason',
    'decision_reason'
  ]);

  const tree = categoryTree(namedCategories, categories.records);
  const filtering = !!categories.text.trim() || (!!categories.facet && !!categories.value);
  const branchIds = new Set(all.flatMap((c) => (c.parent_id ? [c.parent_id] : [])));
  const initialAncestors = new Set<string>();
  let ancestor = all.find((c) => c.id === initialRecord)?.parent_id;
  while (ancestor && !initialAncestors.has(ancestor)) {
    initialAncestors.add(ancestor);
    ancestor = all.find((c) => c.id === ancestor)?.parent_id;
  }
  const [initialCollapsed, setInitialCollapsed] = useState(false);
  function toggle(id: string) {
    setExpanded((previous) => {
      const next = new Set([...previous, ...(!initialCollapsed ? initialAncestors : [])]);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
    setInitialCollapsed(true);
  }
  function open(c: Category | null) {
    setPresentation(null);
    setEditing(c);
    setSelection(null);
    setName(c?.name ?? '');
    setParent(c?.parent_id ?? '');
    setFood(!!c?.declarations.fssai);
    setExpiry(c?.expiry_required ?? false);
    setDays(String(c?.min_shelf_life_days ?? 0));
    setExtra(Object.keys(c?.declarations ?? {}).filter((k) => optional.includes(k)));
    setReason('');
    setChecked(false);
    setNotice('');
  }
  function review(r: Request) {
    open(null);
    setEditing(undefined);
    setSelection(r);
    setName(r.name);
    setParent(r.parent_id ?? '');
  }
  async function save(outcome?: 'APPROVED' | 'REJECTED') {
    if (busy || !checked || reason.trim().length < 3) return;
    setBusy(true);
    setNotice('');
    const params: Record<string, string> = selection
      ? { request_id: selection.id }
      : editing
        ? { category_id: editing.id }
        : {};
    const path = selection
      ? categoryRequestPath + '/{request_id}/decision'
      : editing
        ? categoryPath + '/{category_id}'
        : categoryPath;
    const data = selection
      ? {
          outcome,
          reason: reason.trim(),
          food,
          expiry_required: expiry,
          min_shelf_life_days: Number(days)
        }
      : {
          name: name.trim(),
          parent_id: parent || null,
          food,
          expiry_required: expiry,
          min_shelf_life_days: Number(days),
          additional_fields: extra,
          reason: reason.trim(),
          expected_revision: editing?.revision ?? 0
        };
    const body = JSON.stringify(data),
      fingerprint = path + JSON.stringify(params) + body;
    const key = keys.current.get(fingerprint) ?? crypto.randomUUID();
    keys.current.set(fingerprint, key);
    try {
      await operationsRequest(operationUrl(path, store, params), {
        method: editing && !selection ? 'PUT' : 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
        body
      });
      setNotice('Saved. The shared category catalogue is updated.');
      setEditing(undefined);
      setSelection(null);
      await cache.invalidateQueries({ queryKey: ['operations'] });
    } catch (e) {
      setNotice(
        e instanceof GatewayError
          ? [e.message, ...e.reasons].join(' / ')
          : 'Unable to confirm result. Retry uses the same request key.'
      );
    } finally {
      setBusy(false);
    }
  }
  const form = editing !== undefined || !!selection;
  const ready =
    checked &&
    name.trim().length >= 2 &&
    reason.trim().length >= 3 &&
    /^\d+$/.test(days) &&
    Number(days) <= 3650 &&
    !busy;
  return (
    <section className='grid gap-4 rounded-xl border bg-card p-4'>
      <header className='flex flex-wrap justify-between items-center gap-2'>
        <div>
          <h2 className='font-semibold text-xl'>
            {requests ? 'Category requests' : 'Category management'}
          </h2>
          <p className='text-sm text-muted-foreground'>
            Admin manages a shared catalogue across stores. Existing safety rules cannot be removed
            through this screen.
          </p>
        </div>
        <div className='flex gap-2'>
          <Button
            variant='outline'
            onClick={() => {
              void cats.refetch();
              if (requests) void queue.refetch();
            }}
          >
            Refresh
          </Button>
          {!requests && (
            <Button disabled={busy} onClick={() => open(null)}>
              Add category
            </Button>
          )}
        </div>
      </header>
      {notice && !form && (
        <p role='status' className='rounded-lg border p-3 text-sm'>
          {notice}
        </p>
      )}
      {cats.isError && (
        <p role='alert' className='text-destructive'>
          {cats.error.message}
        </p>
      )}
      {presentation && (
        <CategoryPresentation
          key={presentation.id}
          store={store}
          category={presentation}
          onClose={() => setPresentation(null)}
          onSaved={async () => {
            setPresentation(null);
            setNotice(
              'Category appearance saved. Customers will see it when the catalogue refreshes.'
            );
            await cache.invalidateQueries({ queryKey: ['operations'] });
          }}
        />
      )}
      {form && (
        <Dialog
          open
          onOpenChange={(open) => {
            if (!open && !busy) {
              setEditing(undefined);
              setSelection(null);
              setNotice('');
            }
          }}
        >
          <DialogContent
            className='max-h-[90dvh] sm:max-w-2xl overflow-y-auto'
            showCloseButton={!busy}
          >
            <DialogTitle>
              {selection
                ? 'Review ' + selection.name
                : editing
                  ? 'Edit ' + editing.name
                  : 'Create category'}
            </DialogTitle>
            <DialogDescription>
              Manage the category name, optional parent and applicable safety requirements.
            </DialogDescription>
            {notice && (
              <p
                role='alert'
                className='rounded-lg border border-destructive/40 p-3 text-sm text-destructive'
              >
                {notice}
              </p>
            )}
            {selection ? (
              <p className='text-sm'>Receiver reason: {selection.reason}</p>
            ) : (
              <label className='grid gap-1 text-sm'>
                Category name
                <input
                  className='rounded-lg border bg-background p-2'
                  value={name}
                  maxLength={120}
                  disabled={busy}
                  onChange={(e) => {
                    setName(e.target.value);
                    setChecked(false);
                  }}
                />
              </label>
            )}
            <label className='grid gap-1 text-sm'>
              Parent category
              <select
                className='rounded-lg border bg-background p-2'
                value={parent}
                disabled={busy || !!selection}
                onChange={(e) => {
                  setParent(e.target.value);
                  setChecked(false);
                }}
              >
                <option value=''>Top-level category</option>
                {all
                  .filter((c) => c.is_active && c.id !== editing?.id)
                  .map((c) => (
                    <option key={c.id} value={c.id}>
                      {title(c, all)}
                    </option>
                  ))}
              </select>
            </label>
            <label className='flex gap-2 text-sm'>
              <input
                type='checkbox'
                checked={food}
                disabled={busy || !!editing?.declarations.fssai}
                onChange={(e) => {
                  setFood(e.target.checked);
                  setChecked(false);
                }}
              />
              Packaged food category (food label declarations required)
            </label>
            <label className='flex gap-2 text-sm'>
              <input
                type='checkbox'
                checked={expiry || food}
                disabled={busy || food || !!editing?.expiry_required}
                onChange={(e) => {
                  setExpiry(e.target.checked);
                  setChecked(false);
                }}
              />
              Expiry date required
            </label>
            <label className='grid gap-1 text-sm'>
              Minimum remaining shelf life (days)
              <input
                className='rounded-lg border bg-background p-2'
                type='number'
                min={editing?.min_shelf_life_days ?? 0}
                max={3650}
                value={days}
                onChange={(e) => {
                  setDays(e.target.value);
                  setChecked(false);
                }}
                disabled={busy}
              />
            </label>
            {!selection && (
              <details className='rounded-lg border p-3'>
                <summary className='cursor-pointer text-sm font-medium'>
                  Additional required label fields
                </summary>
                <div className='grid gap-2 mt-3 sm:grid-cols-2'>
                  {optional.map((k) => (
                    <label key={k} className='flex items-center gap-2 text-sm'>
                      <input
                        type='checkbox'
                        checked={extra.includes(k)}
                        disabled={busy || !!editing?.declarations[k]}
                        onChange={(e) => {
                          setExtra((a) =>
                            e.target.checked ? [...a, k] : a.filter((x) => x !== k)
                          );
                          setChecked(false);
                        }}
                      />
                      {label(k)}
                    </label>
                  ))}
                </div>
              </details>
            )}
            <p className='text-xs text-muted-foreground'>
              Manufacturer remains mandatory. A child inherits its parent rules when created or
              edited. New category rules apply when products are reviewed and published.
            </p>
            <label className='grid gap-1 text-sm'>
              Decision reason
              <textarea
                className='rounded-lg border bg-background p-2'
                rows={2}
                maxLength={500}
                disabled={busy}
                value={reason}
                onChange={(e) => {
                  setReason(e.target.value);
                  setChecked(false);
                }}
              />
            </label>
            <label className='flex gap-2 text-sm'>
              <input
                type='checkbox'
                checked={checked}
                disabled={busy}
                onChange={(e) => setChecked(e.target.checked)}
              />
              I reviewed the category name, parent and applicable safety requirements.
            </label>
            <div className='flex flex-wrap gap-2'>
              {selection ? (
                <>
                  <Button disabled={!ready} onClick={() => void save('APPROVED')}>
                    Approve request
                  </Button>
                  <Button
                    variant='destructive'
                    disabled={!ready}
                    onClick={() => void save('REJECTED')}
                  >
                    Reject request
                  </Button>
                </>
              ) : (
                <Button disabled={!ready} onClick={() => void save()}>
                  {busy ? 'Saving...' : 'Save category'}
                </Button>
              )}
              <Button
                variant='outline'
                disabled={busy}
                onClick={() => {
                  setEditing(undefined);
                  setSelection(null);
                }}
              >
                Cancel
              </Button>
            </div>
          </DialogContent>
        </Dialog>
      )}
      {requests ? (
        <>
          <RecordViewControls controls={categoryRequests} />
          {queue.isError ? (
            <p role='alert'>{queue.error.message}</p>
          ) : queue.isPending ? (
            <p>Loading requests...</p>
          ) : categoryRequests.records.length === 0 ? (
            <p className='text-muted-foreground'>No matching category requests on this page.</p>
          ) : (
            <div
              className={
                categoryRequests.cardMode
                  ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4'
                  : 'grid gap-2'
              }
            >
              {categoryRequests.records.map((r) => (
                <article
                  key={r.id}
                  className={
                    'rounded-xl border p-3 ' + (r.id === initialRecord ? 'border-primary' : '')
                  }
                >
                  <div className='flex items-center justify-between gap-2'>
                    <div>
                      <p className='font-semibold'>{r.name}</p>
                      <p className='text-xs text-muted-foreground'>
                        {r.parent_id
                          ? (all.find((c) => c.id === r.parent_id)?.name ?? 'Parent category')
                          : 'Top-level category'}{' '}
                        / {r.status}
                      </p>
                    </div>
                    {r.status === 'PENDING' && (
                      <Button variant='outline' disabled={busy} onClick={() => review(r)}>
                        Review
                      </Button>
                    )}
                  </div>
                  <p className='text-sm mt-2'>{r.reason}</p>
                  {r.decision_reason && (
                    <p className='text-sm text-muted-foreground'>Decision: {r.decision_reason}</p>
                  )}
                </article>
              ))}
            </div>
          )}
          <div className='flex flex-wrap items-center justify-end gap-2'>
            <RecordPageSize
              size={pageSize}
              disabled={busy}
              onChange={(n) => {
                setPageSize(n);
                setPages([]);
              }}
            />
            <Button
              variant='outline'
              disabled={!pages.length || busy}
              onClick={() => setPages((a) => a.slice(0, -1))}
            >
              Previous
            </Button>
            <Button
              variant='outline'
              disabled={!queue.data?.next_after || busy}
              onClick={() => setPages((a) => [...a, queue.data!.next_after!])}
            >
              Next
            </Button>
          </div>
        </>
      ) : (
        <>
          <RecordViewControls controls={categories} paginated={false} />
          {cats.isPending ? (
            <p>Loading categories...</p>
          ) : (
            <div className='grid gap-3'>
              <div className='flex flex-wrap items-center justify-between gap-2'>
                <p className='text-sm text-muted-foreground'>
                  {tree.length} top-level {tree.length === 1 ? 'category' : 'categories'} in view
                </p>
                <div className='flex flex-wrap gap-2'>
                  <Button
                    size='sm'
                    variant='outline'
                    disabled={filtering || !branchIds.size}
                    onClick={() => {
                      setExpanded(new Set(branchIds));
                      setInitialCollapsed(true);
                    }}
                  >
                    Expand all
                  </Button>
                  <Button
                    size='sm'
                    variant='outline'
                    disabled={filtering || !branchIds.size}
                    onClick={() => {
                      setExpanded(new Set());
                      setInitialCollapsed(true);
                    }}
                  >
                    Collapse all
                  </Button>
                </div>
              </div>
              {filtering && (
                <p className='text-xs text-muted-foreground'>
                  Matching categories are shown with their parent categories.
                </p>
              )}
              <div
                className={
                  categories.cardMode
                    ? 'grid gap-3 sm:grid-cols-2 xl:grid-cols-3 items-start'
                    : 'grid gap-2'
                }
              >
                {tree.map((branch) => (
                  <CategoryTreeBranch
                    key={branch.record.id}
                    branch={branch}
                    openIds={expanded}
                    initialIds={initialCollapsed ? new Set() : initialAncestors}
                    filtering={filtering}
                    toggle={toggle}
                    busy={busy}
                    cardMode={categories.cardMode}
                    initialRecord={initialRecord}
                    onEdit={open}
                    onAppearance={(c) => {
                      setEditing(undefined);
                      setSelection(null);
                      setPresentation(c);
                    }}
                    onAddChild={(c) => {
                      open(null);
                      setParent(c.id);
                      setExpanded((previous) => new Set([...previous, c.id]));
                    }}
                    depth={0}
                  />
                ))}
                {!tree.length && (
                  <p className='text-sm text-muted-foreground'>No matching categories.</p>
                )}
              </div>
            </div>
          )}
        </>
      )}
    </section>
  );
}

function CategoryTreeBranch({
  branch,
  openIds,
  initialIds,
  filtering,
  toggle,
  busy,
  cardMode,
  initialRecord,
  onEdit,
  onAppearance,
  onAddChild,
  depth
}: {
  branch: CategoryBranch<Category>;
  openIds: ReadonlySet<string>;
  initialIds: ReadonlySet<string>;
  filtering: boolean;
  toggle: (id: string) => void;
  busy: boolean;
  cardMode: boolean;
  initialRecord?: string;
  onEdit: (c: Category) => void;
  onAppearance: (c: Category) => void;
  onAddChild: (c: Category) => void;
  depth: number;
}): ReactNode {
  const c = branch.record;
  const hasChildren = branch.children.length > 0;
  const isOpen = hasChildren && (filtering || openIds.has(c.id) || initialIds.has(c.id));
  const rules = Object.keys(c.declarations).length;
  return (
    <article
      className={
        'min-w-0 rounded-xl border ' +
        (depth === 0 ? 'bg-card' : 'bg-muted/20') +
        (c.id === initialRecord ? ' border-primary' : '')
      }
    >
      <div
        className={
          'flex min-w-0 gap-3 p-3 ' +
          (cardMode ? 'flex-col' : 'flex-wrap items-center justify-between')
        }
      >
        <div className='flex min-w-0 flex-1 items-start gap-2'>
          {hasChildren ? (
            <Button
              variant='ghost'
              size='icon'
              aria-label={(isOpen ? 'Collapse ' : 'Expand ') + c.name}
              aria-expanded={isOpen}
              disabled={filtering}
              onClick={() => toggle(c.id)}
              className='mt-0.5 shrink-0'
            >
              {isOpen ? (
                <IconChevronDown className='size-4' />
              ) : (
                <IconChevronRight className='size-4' />
              )}
            </Button>
          ) : (
            <span className='w-9 shrink-0' />
          )}
          {isOpen ? (
            <IconFolderOpen className='mt-2 size-5 shrink-0 text-primary' />
          ) : (
            <IconFolder className='mt-2 size-5 shrink-0 text-primary' />
          )}
          <div className='min-w-0 space-y-1'>
            <div className='flex flex-wrap items-center gap-2'>
              <p className='break-words font-semibold'>{c.name}</p>
              <span className='rounded-md bg-muted px-2 py-0.5 text-xs text-muted-foreground'>
                {depth === 0 ? 'Category' : 'Subcategory'}
              </span>
              {hasChildren && (
                <span className='text-xs text-muted-foreground'>
                  {branch.children.length}{' '}
                  {branch.children.length === 1 ? 'subcategory' : 'subcategories'}
                </span>
              )}
            </div>
            <p className='flex flex-wrap items-center gap-x-2 gap-y-1 text-sm text-muted-foreground'>
              <span>{c.expiry_required ? 'Expiry required' : 'Expiry if applicable'}</span>
              <span
                aria-hidden='true'
                className='size-1 shrink-0 rounded-full bg-muted-foreground/60'
              />
              <span>
                {rules} label {rules === 1 ? 'rule' : 'rules'}
              </span>
            </p>
          </div>
        </div>
        <div className='flex flex-wrap gap-2'>
          {c.is_active && (
            <Button size='sm' variant='ghost' disabled={busy} onClick={() => onAddChild(c)}>
              <IconFolderPlus className='size-4' /> Add subcategory
            </Button>
          )}
          <Button size='sm' variant='outline' disabled={busy} onClick={() => onEdit(c)}>
            Edit
          </Button>
          <Button size='sm' variant='outline' disabled={busy} onClick={() => onAppearance(c)}>
            Appearance
          </Button>
        </div>
      </div>
      {isOpen && (
        <div className='mb-3 ml-3 mr-3 grid gap-2 border-l border-border pl-3 sm:ml-7'>
          {branch.children.map((child) => (
            <CategoryTreeBranch
              key={child.record.id}
              branch={child}
              {...{
                openIds,
                initialIds,
                filtering,
                toggle,
                busy,
                cardMode,
                initialRecord,
                onEdit,
                onAppearance,
                onAddChild
              }}
              depth={depth + 1}
            />
          ))}
        </div>
      )}
    </article>
  );
}

const categoryPresentationPath = categoryPath + '/{category_id}/presentation';
const categoryImagePath = categoryPath + '/{category_id}/image';
const categoryIcons = [
  ['', 'Automatic (category symbol)'],
  ['produce', 'Leaf'],
  ['dairy', 'Egg'],
  ['pantry', 'Pantry'],
  ['snacks', 'Cookie'],
  ['drinks', 'Drink'],
  ['personal', 'Personal care'],
  ['home', 'Home'],
  ['basket', 'Shopping basket']
];

function CategoryPresentation({
  store,
  category,
  onClose,
  onSaved
}: {
  store: string;
  category: Category;
  onClose: () => void;
  onSaved: () => Promise<void>;
}) {
  const [icon, setIcon] = useState(category.icon_key ?? '');
  const [order, setOrder] = useState(category.display_order?.toString() ?? '');
  const [file, setFile] = useState<File | null>(null);
  const [remove, setRemove] = useState(false);
  const [reason, setReason] = useState('');
  const [rights, setRights] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const requestKey = useRef<string | null>(null);
  const inputRef = useRef<HTMLInputElement>(null);
  const preview = useRef<string | null>(null);
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  // FileReader avoids retaining object URLs after the form is closed.
  function selectFile(value: File | null) {
    setFile(null);
    setPreviewUrl(null);
    setRights(false);
    requestKey.current = null;
    if (!value) return;
    if (
      !['image/png', 'image/jpeg', 'image/webp'].includes(value.type) ||
      !value.size ||
      value.size > 4 * 1024 * 1024
    ) {
      setError('Choose a PNG, JPG or WebP image up to 4 MB.');
      return;
    }
    setFile(value);
    setRemove(false);
    setError('');
    const reader = new FileReader();
    reader.onload = () => {
      if (preview.current === value.name) setPreviewUrl(String(reader.result));
    };
    preview.current = value.name;
    reader.readAsDataURL(value);
  }
  const validOrder = order === '' || (/^\d+$/.test(order) && Number(order) <= 10000);
  async function save() {
    if (busy || !validOrder || reason.trim().length < 3 || (file && !rights)) return;
    setBusy(true);
    setError('');
    const body = new FormData();
    body.set('expected_revision', String(category.presentation_revision ?? 0));
    body.set('reason', reason.trim());
    body.set('image_action', file ? 'replace' : remove ? 'remove' : 'keep');
    if (icon) body.set('icon_key', icon);
    if (order) body.set('display_order', order);
    if (file) body.set('file', file);
    requestKey.current ??= crypto.randomUUID();
    try {
      await operationsRequest(
        operationUrl(categoryPresentationPath, store, { category_id: category.id }),
        {
          method: 'PUT',
          headers: { 'Idempotency-Key': requestKey.current },
          body
        }
      );
      await onSaved();
    } catch (e) {
      setError(
        e instanceof GatewayError
          ? [e.message, ...e.reasons].join(' / ')
          : 'Unable to confirm the result. Retry to use the same request key.'
      );
    } finally {
      setBusy(false);
    }
  }
  const image = remove
    ? null
    : (previewUrl ??
      (category.image_checksum
        ? operationUrl(categoryImagePath, store, { category_id: category.id })
        : null));
  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open && !busy) onClose();
      }}
    >
      <DialogContent
        className='max-h-[90dvh] min-w-0 grid-cols-1 gap-5 overflow-y-auto overflow-x-hidden sm:max-w-2xl sm:p-6'
        showCloseButton={!busy}
        onChange={() => {
          requestKey.current = null;
        }}
      >
        <div className='min-w-0 space-y-1'>
          <DialogTitle className='break-words'>Appearance: {category.name}</DialogTitle>
          <DialogDescription>
            Changes apply to the shared customer catalogue across stores. Category safety rules are
            unchanged.
          </DialogDescription>
        </div>
        <div className='grid min-w-0 items-start gap-4 sm:grid-cols-[160px_minmax(0,1fr)]'>
          <div className='flex min-h-32 min-w-0 items-center justify-center rounded-lg border bg-muted/30 p-3 sm:min-h-36'>
            {image ? (
              <img src={image} alt={category.name} className='max-h-40 w-full object-contain' />
            ) : (
              <span className='text-sm text-muted-foreground'>Default illustration</span>
            )}
          </div>
          <div className='grid min-w-0 gap-2'>
            <label className='grid min-w-0 gap-2 text-sm font-medium'>
              Category image
              <input
                ref={inputRef}
                type='file'
                accept='image/png,image/jpeg,image/webp'
                disabled={busy}
                onChange={(e) => selectFile(e.target.files?.[0] ?? null)}
                className='block min-w-0 w-full max-w-full overflow-hidden rounded-lg border bg-background p-2 text-sm file:mr-2 file:rounded-md file:border-0 file:bg-muted file:px-3 file:py-1.5 file:font-medium'
              />
            </label>
            <p className='min-w-0 break-words text-xs font-normal leading-relaxed text-muted-foreground'>
              PNG, JPG or WebP, up to 4 MB. Transparent artwork is supported.
            </p>
            {file && (
              <label className='flex items-start gap-2 text-sm'>
                <input
                  type='checkbox'
                  checked={rights}
                  disabled={busy}
                  onChange={(e) => setRights(e.target.checked)}
                />
                I have permission to use this image in the customer app.
              </label>
            )}
            {(category.image_checksum || file) && (
              <Button
                type='button'
                variant='outline'
                disabled={busy}
                onClick={() => {
                  setRemove(true);
                  setFile(null);
                  setPreviewUrl(null);
                  preview.current = null;
                  requestKey.current = null;
                  if (inputRef.current) inputRef.current.value = '';
                }}
              >
                Use default illustration
              </Button>
            )}
          </div>
        </div>
        <div className='grid min-w-0 items-start gap-4 border-t pt-5 sm:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]'>
          <label className='grid min-w-0 content-start gap-2 text-sm font-medium'>
            Home category icon
            <select
              className='h-10 w-full min-w-0 max-w-full rounded-lg border bg-background px-3 text-sm font-normal'
              disabled={busy}
              value={icon}
              onChange={(e) => setIcon(e.target.value)}
            >
              {categoryIcons.map(([key, label]) => (
                <option key={key} value={key}>
                  {label}
                </option>
              ))}
            </select>
            <span className='min-w-0 break-words text-xs font-normal leading-relaxed text-muted-foreground'>
              Home always shows a symbol. Automatic selects an icon from the category name. Uploaded
              images appear on the Categories page.
            </span>
          </label>
          <label className='grid min-w-0 content-start gap-2 text-sm font-medium'>
            Display order
            <input
              className='h-10 w-full min-w-0 max-w-full rounded-lg border bg-background px-3 text-sm font-normal'
              type='number'
              min={0}
              max={10000}
              step={1}
              value={order}
              placeholder='Automatic'
              disabled={busy}
              onChange={(e) => setOrder(e.target.value)}
            />
            <span className='min-w-0 break-words text-xs font-normal leading-relaxed text-muted-foreground'>
              Lower numbers appear first; blank uses the default order.
            </span>
          </label>
        </div>
        <label className='grid min-w-0 gap-2 border-t pt-5 text-sm font-medium'>
          Change reason
          <input
            className='h-10 w-full min-w-0 max-w-full rounded-lg border bg-background px-3 text-sm font-normal'
            value={reason}
            maxLength={500}
            disabled={busy}
            onChange={(e) => setReason(e.target.value)}
          />
        </label>
        {error && (
          <p role='alert' className='text-sm text-destructive'>
            {error}
          </p>
        )}
        <div className='flex flex-wrap justify-end gap-2 border-t pt-4'>
          <Button
            disabled={busy || !validOrder || reason.trim().length < 3 || (!!file && !rights)}
            onClick={() => void save()}
          >
            {busy ? 'Saving...' : 'Save appearance'}
          </Button>
          <Button variant='outline' disabled={busy} onClick={onClose}>
            Cancel
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}

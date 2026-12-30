'use client';
import { DecisionNote } from './decision-note';
import { SmartConsumer, type ReviewBarcode } from './smart-consumer';
import { BannerManager } from './banner-manager';
import { CatalogueGenerator } from './catalogue-generator';

import { parseRupees, rupeeInput, savingsPercent } from '@/features/operations/api/money';
import { useRef, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Icons } from '@/components/icons';
import {
  operationUrl,
  operationsRequest,
  type RecordRow,
  label,
  GatewayError
} from '@/features/operations/api/service';
import { loadEvidence, hasReceivingPair, type Evidence } from './product-decision-fields';
import { ProductMarketingImages } from './product-marketing-images';
import { RecordPresentation, asRecord } from './record-presentation';

type Decision = { decision_id: string; outcome: string; evidence_ids: string[] };
type Product = RecordRow & {
  manager_offer?: boolean;
  offer_available?: number;
  offer_products?: string[];
  offer_price_paise?: number | null;
  barcodes?: ReviewBarcode[];
  name: string;
  product_version_id: string;
  product_type?: string;
  combo_revision?: number;
  combo_tax_mode?: string;
  combo_tax_review_ref?: string | null;
  combo_recipe_editable?: boolean;
  combo_components?: {sku_code: string; quantity: number; free_quantity: number}[];
  approval: Decision | null;
  correction_in_progress?: boolean;
  authenticity: Decision | null;
  listing_revision: number;
  ineligibility: string[];
  mrp_paise: number | null;
  missing_label_fields?: string[];
  required_label_fields?: Record<string, string[]>;
  current_price?: { id: string; price_paise: number; starts_at: string; ends_at: string } | null;
  lot_ids: string[];
  more_lots: boolean;
};
type Lot = RecordRow & {
  id: string;
  batch_no: string;
  status: string;
  physical_on_hand: number;
  blocked_on_hand: number;
  safety_hold: boolean;
  product_version_id: string;
  original_bin_code: string | null;
  expires_on: string | null;
};
type Assembly = {
  assembly_id: string;
  quantity: number;
  expiry_state: string;
  blocked: string[];
  sources: Array<{
    product_version_id: string;
    name: string;
    batch_no: string;
    quantity: number;
    expires_on: string | null;
    expiry_state: string;
    available_for_review: boolean;
  }>;
};
type LotReview = { status: string; authenticity: Decision | null; assembly?: Assembly | null };
type Media = { id: string; state: string; alt_text: string };
const productPath = '/v1/manager/products/{version_id}';
const lotPath = '/v1/manager/lots/{lot_id}';
const stockPath = '/v1/staff/stores/{store_id}/inventory/lots/{lot_id}';
const mediaPrefix = '/v1/manager/stores/{store_id}';
const evidencePath = '/v1/staff/ingestion/evidence';
function declarationText(value: unknown): string {
  const obj = asRecord(value);
  if (obj && 'state' in obj && obj.state !== 'CAPTURED') return label(String(obj.state));
  const v = obj && 'value' in obj ? obj.value : value;
  if (v == null) return 'Not recorded';
  if (Array.isArray(v)) return v.map(declarationText).join('• ');
  const row = asRecord(v);
  if (row)
    return Object.entries(row)
      .map(([k, x]) => label(k) + ': ' + declarationText(x))
      .join(' / ');
  return String(v);
}
const money = (n: number | null | undefined) =>
  n == null
    ? 'Not recorded'
    : new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR' }).format(n / 100);
const front = ['FRONT', 'PRODUCT_IMAGE'],
  back = ['LABEL', 'BACK'],
  batch = ['LOT', 'BATCH_MANUFACTURE'];
const errorText = (e: unknown) =>
  e instanceof GatewayError
    ? [e.message, ...(e.reasons ?? [])].join(' · ')
    : e instanceof Error
      ? e.message
      : 'Unable to complete the action.';
const read = async <T,>(
  store: string,
  path: string,
  params: Record<string, string>,
  signal?: AbortSignal
) => operationsRequest(operationUrl(path, store, params), { signal }) as Promise<T>;
function useCommands(store: string) {
  const keys = useRef(new Map<string, string>());
  const post = async <T,>(
    path: string,
    params: Record<string, string>,
    body: Record<string, unknown>
  ) => {
    const url = operationUrl(path, store, params),
      payload = JSON.stringify(body),
      signature = url + payload;
    const key = keys.current.get(signature) ?? crypto.randomUUID();
    keys.current.set(signature, key);
    return operationsRequest(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
      body: payload
    }) as Promise<T>;
  };
  return post;
}
function Photos({
  store,
  entries,
  selected,
  onSelect,
  disabled
}: {
  store: string;
  entries: Evidence[];
  selected: string[];
  onSelect: (ids: string[]) => void;
  disabled: boolean;
}) {
  return (
    <div className='grid gap-2 sm:grid-cols-3'>
      {entries.map((e) => (
        <div key={e.id} className='rounded-xl border p-2'>
          <a
            href={operationUrl(evidencePath + '/{evidence_id}', store, { evidence_id: e.id })}
            target='_blank'
            rel='noreferrer'
          >
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={operationUrl(evidencePath + '/{evidence_id}', store, { evidence_id: e.id })}
              alt={label(e.category)}
              className='h-40 w-full rounded-lg bg-muted object-contain'
            />
            <span className='text-xs text-primary underline'>Open / zoom photo</span>
          </a>
          <label className='mt-2 flex items-center gap-2 text-sm'>
            <input
              type='checkbox'
              checked={selected.includes(e.id)}
              disabled={disabled}
              onChange={(event) =>
                onSelect(
                  event.target.checked ? [...selected, e.id] : selected.filter((x) => x !== e.id)
                )
              }
            />
            {label(e.category)}
          </label>
        </div>
      ))}
    </div>
  );
}
function Upload({
  store,
  category,
  onSaved,
  disabled
}: {
  store: string;
  category: string;
  onSaved: (e: Evidence) => void;
  disabled: boolean;
}) {
  const [busy, setBusy] = useState(false),
    [error, setError] = useState('');
  const pending = useRef<{ file: File; key: string } | null>(null);
  const [canRetry, setCanRetry] = useState(false);
  async function upload(file: File) {
    if (
      !['image/jpeg', 'image/png'].includes(file.type) ||
      file.size < 1 ||
      file.size > 8 * 1024 * 1024
    ) {
      setCanRetry(false);
      setError('Choose a JPEG or PNG photo up to 8 MiB.');
      return;
    }
    if (pending.current?.file !== file) pending.current = { file, key: crypto.randomUUID() };
    setBusy(true);
    setError('');
    try {
      const body = new FormData();
      body.set('category', category);
      body.set('file', file);
      const result = (await operationsRequest(operationUrl(evidencePath, store), {
        method: 'POST',
        headers: { 'Idempotency-Key': pending.current.key },
        body
      })) as { evidence_id: string; category: string };
      onSaved({ id: result.evidence_id, category: result.category });
      pending.current = null;
      setCanRetry(false);
    } catch (e) {
      setError(e instanceof GatewayError && e.status === 422
        ? 'Photo rejected. Choose a valid JPEG or PNG up to 8 MiB and 20 megapixels.'
        : errorText(e));
      setCanRetry(true);
    } finally {
      setBusy(false);
    }
  }
  return (
    <div className='grid gap-2 rounded-lg border p-3'>
      <label className='text-sm font-medium'>
        Add {label(category).toLowerCase()} photo{' '}
        <span className='text-xs text-muted-foreground'>JPEG or PNG, up to 8 MiB and 20 megapixels</span>
        <input
          className='mt-2 block w-full text-sm'
          type='file'
          accept='image/jpeg,image/png'
          disabled={busy || disabled}
          onChange={(e) => {
            const f = e.target.files?.[0];
            if (f) void upload(f);
            e.target.value = '';
          }}
        />
      </label>
      {busy && <p className='text-sm'>Uploading photo…</p>}
      {error && (
        <p role='alert' className='text-sm text-destructive'>
          {error}
        </p>
      )}
      {error && canRetry && (
        <Button
          variant='outline'
          disabled={busy || disabled}
          onClick={() => {
            if (pending.current) void upload(pending.current.file);
          }}
        >
          Retry upload
        </Button>
      )}
    </div>
  );
}
function Check({
  value,
  onChange,
  children,
  disabled
}: {
  value: boolean;
  onChange: (v: boolean) => void;
  children: React.ReactNode;
  disabled?: boolean;
}) {
  return (
    <label className='flex items-start gap-3 rounded-lg border p-3 text-sm'>
      <input
        type='checkbox'
        className='mt-1'
        checked={value}
        disabled={disabled}
        onChange={(e) => onChange(e.target.checked)}
      />
      <span>{children}</span>
    </label>
  );
}
function Step({
  number,
  title,
  done,
  children
}: {
  number: number;
  title: string;
  done: boolean;
  children: React.ReactNode;
}) {
  return (
    <section className='rounded-2xl border bg-card p-4 space-y-3'>
      <div className='flex items-center gap-3'>
        <span className='grid size-8 place-items-center rounded-full bg-primary/10 text-primary font-semibold'>
          {done ? <Icons.circleCheck className='size-5' /> : number}
        </span>
        <h3 className='font-semibold text-lg flex-1'>{title}</h3>
        {done && <span className='text-sm text-primary'>Complete</span>}
      </div>
      {children}
    </section>
  );
}
export function GuidedLot({
  store,
  lotId,
  version,
  identity,
  onChanged
}: {
  store: string;
  lotId: string;
  version: string;
  identity: string;
  onChanged?: () => void;
}) {
  const cache = useQueryClient(),
    post = useCommands(store);
  const [selected, setSelected] = useState<string[]>([]),
    [uploaded, setUploaded] = useState<Evidence[]>([]),
    [checks, setChecks] = useState([false, false, false]),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState(''),
    [issueOpen, setIssueOpen] = useState(false),
    [issueAction, setIssueAction] = useState<'hold' | 'reject'>('hold'),
    [holdCause, setHoldCause] = useState(''),
    [issueReason, setIssueReason] = useState(''),
    [issueChecked, setIssueChecked] = useState(false);
  const lot = useQuery({
    queryKey: ['operations', identity, store, 'guided-lot', lotId],
    queryFn: async ({ signal }) => ({
      stock: await read<Lot>(store, stockPath, { lot_id: lotId }, signal),
      review: await read<LotReview>(store, lotPath, { lot_id: lotId }, signal)
    }),
    retry: false
  });
  const evidence = useQuery({
    queryKey: ['operations', 'guided-product-evidence', identity, store, version],
    queryFn: ({ signal }) => loadEvidence(store, version, signal),
    retry: false
  });
  const options = [
    ...new Map(
      [...(evidence.data ?? []).filter((e) => batch.includes(e.category)), ...uploaded].map((e) => [
        e.id,
        e
      ])
    ).values()
  ];
  const data = lot.data;
  const assembly = data?.review.assembly;
  const current = data?.review.authenticity;
  const held = data?.stock.status === 'HELD';
  const qualified = (assembly && !issueOpen ? uploaded : options).filter((e) => selected.includes(e.id) && batch.includes(e.category));
  const fresh = !held || qualified.some((e) => !current?.evidence_ids.includes(e.id));
  const blocker = assembly?.blocked[0] ||
    (!qualified.length ? 'Select or upload a photo of this batch.' :
      qualified.length > 20 ? 'Select at most 20 photos.' :
      !fresh ? 'Upload a new photo for this held batch.' :
      !checks.every(Boolean) ? 'Complete the batch checks.' : '');
  async function release() {
    if (
      busy ||
      !data ||
      blocker ||
      !checks.every(Boolean) ||
      !qualified.length ||
      qualified.length > 20 ||
      !fresh
    )
      return;
    setBusy(true);
    setNotice('');
    try {
      let expected = current?.decision_id ?? null;
      const ids = qualified.map((e) => e.id);
      const packing = assembly ? { packing_check: {
        assembly_id: assembly.assembly_id,
        components_checked: checks[0],
        dates_checked: checks[1],
        packing_checked: checks[2]
      }} : {};
      if (current?.outcome !== 'VERIFIED') {
        const result = await post<{ decision_id: string }>(
          lotPath + '/{action}',
          { lot_id: lotId, action: 'verify' },
          {
            expected_decision_id: expected,
            evidence_ids: ids,
            risk_reasons: [],
            ...packing,
            reason: 'Manager inspected physical batch and confirmed matching batch evidence.'
          }
        );
        expected = result.decision_id;
      }
      const result = await post<{ moved_quantity: number }>(
        lotPath + '/{action}',
        { lot_id: lotId, action: 'release' },
        {
          expected_decision_id: expected,
          evidence_ids: ids,
          risk_reasons: [],
          ...packing,
          reason:
            'Manager confirmed batch inspection and requested release into sellable inventory.'
        }
      );
      setNotice('Released ' + result.moved_quantity + ' units into sellable inventory.');
    } catch (e) {
      setNotice(
        errorText(e) +
          ' — any completed verification is retained. Refresh and review the current state before retrying.'
      );
    } finally {
      await lot.refetch();
      void cache.invalidateQueries({ queryKey: ['operations'] });
      void cache.invalidateQueries({ queryKey: ['overview'] });
      onChanged?.();
      setBusy(false);
      setChecks([false, false, false]);
    }
  }
  async function reportIssue() {
    if (
      busy ||
      !data ||
      lot.isFetching ||
      ['REJECTED', 'EXPIRED'].includes(data.stock.status) ||
      !qualified.length ||
      qualified.length > 20 ||
      !issueReason.trim() ||
      !issueChecked ||
      (issueAction === 'hold' && !holdCause)
    )
      return;
    setBusy(true);
    setNotice('');
    try {
      await post(
        lotPath + '/{action}',
        { lot_id: lotId, action: issueAction },
        {
          expected_decision_id: current?.decision_id ?? null,
          evidence_ids: qualified.map((e) => e.id),
          risk_reasons: [issueReason.trim()],
          reason: issueReason.trim(),
          ...(issueAction === 'hold' ? { hold_cause: holdCause } : {})
        }
      );
      setNotice(
        issueAction === 'hold'
          ? 'Batch placed on hold. Stock is unavailable for sale.'
          : 'Batch rejected. Stock is unavailable for sale.'
      );
      setIssueOpen(false);
      setIssueReason('');
      setHoldCause('');
    } catch (e) {
      setNotice(errorText(e) + '; review the current status before retrying.');
    } finally {
      await lot.refetch();
      void cache.invalidateQueries({ queryKey: ['operations'] });
      void cache.invalidateQueries({ queryKey: ['overview'] });
      onChanged?.();
      setBusy(false);
      setChecks([false, false, false]);
      setIssueChecked(false);
    }
  }
  if (lot.isError)
    return (
      <div role='alert' className='rounded-xl border p-3'>
        Could not load batch details.{' '}
        <Button variant='outline' onClick={() => lot.refetch()}>
          Retry
        </Button>
      </div>
    );
  if (!data) return <p>Loading batch information…</p>;
  const stock = data.stock;
  return (
    <div className='rounded-xl border p-4 space-y-3'>
      <div className='flex items-start gap-3'>
        <Icons.product className='size-6 text-primary shrink-0' />
        <div className='flex-1'>
          <h4 className='font-semibold'>Batch {stock.batch_no}</h4>
          <p className='text-sm text-muted-foreground'>
            {stock.original_bin_code ?? 'Shelf not recorded'} · Expiry{' '}
            {stock.expires_on ?? 'Not recorded'} · {stock.physical_on_hand} physical units
          </p>
        </div>
        <span className='rounded-full bg-muted px-2 py-1 text-xs'>{label(stock.status)}</span>
      </div>
      {notice && (
        <p role='status' className='rounded-lg border p-3 text-sm'>
          {notice}
        </p>
      )}
      {!['REJECTED', 'EXPIRED'].includes(stock.status) && (
        <div className='flex justify-end'>
          <Button
            variant='outline'
            disabled={busy}
            onClick={() => {
              setIssueOpen((v) => !v);
              setChecks([false, false, false]);
              setIssueChecked(false);
            }}
          >
            {issueOpen ? 'Back to verification' : 'Report an issue'}
          </Button>
        </div>
      )}
      {assembly && (
        <section className='grid gap-3 rounded-xl border bg-muted/20 p-4'>
          <div className='flex flex-wrap items-center justify-between gap-2'>
            <h4 className='font-semibold'>Assembly verification</h4>
            <span className='rounded-full bg-primary/10 px-3 py-1 text-xs font-medium text-primary'>
              {assembly.quantity} {assembly.quantity === 1 ? 'pack' : 'packs'} &middot; {label(assembly.expiry_state)}
            </span>
          </div>
          <p className='text-sm text-muted-foreground'>Components used for the entire batch</p>
          {assembly.sources.map((source) => (
            <div key={source.product_version_id + source.batch_no} className='flex flex-wrap items-center justify-between gap-2 rounded-lg border bg-card p-3 text-sm'>
              <div><strong>{source.quantity} &times; {source.name}</strong>
                <p className='text-xs text-muted-foreground'>Batch {source.batch_no}</p></div>
              <div className='text-sm'>
                <p>{source.expires_on ? 'Expires ' + source.expires_on : 'No date recorded'}</p>
                <span className={source.available_for_review ? 'text-xs text-muted-foreground' : 'text-xs text-destructive'}>
                  {source.available_for_review ? label(source.expiry_state) : 'Review required'}
                </span>
              </div>
            </div>
          ))}
          {['PENDING','HELD'].includes(stock.status) && assembly.blocked.map((reason) =>
            <p key={reason} role='alert' className='rounded-lg border border-destructive/30 bg-destructive/5 p-3 text-sm font-medium text-destructive'>{reason}</p>
          )}
        </section>
      )}
      {issueOpen && !['REJECTED', 'EXPIRED'].includes(stock.status) ? (
        <section className='grid gap-3 rounded-xl border p-3'>
          <h4 className='font-semibold'>Report a batch issue</h4>
          <p className='text-sm text-muted-foreground'>
            Hold stock while investigating, or reject it if it cannot be accepted. Select actual
            evidence and explain the concern.
          </p>
          <label className='grid gap-1 text-sm'>
            Decision
            <select
              className='rounded-lg border bg-background p-2'
              value={issueAction}
              disabled={busy}
              onChange={(e) => {
                setIssueAction(e.target.value as 'hold' | 'reject');
                setIssueChecked(false);
              }}
            >
              <option value='hold'>Place on hold</option>
              <option value='reject'>Reject batch (final)</option>
            </select>
          </label>
          {issueAction === 'hold' && (
            <label className='grid gap-1 text-sm'>
              Reason for hold
              <select
                className='rounded-lg border bg-background p-2'
                value={holdCause}
                disabled={busy}
                onChange={(e) => {
                  setHoldCause(e.target.value);
                  setIssueChecked(false);
                }}
              >
                <option value=''>Select cause</option>
                <option value='AUTHENTICITY_HOLD'>Authenticity concern</option>
                <option value='DAMAGE'>Damaged packaging or stock</option>
                <option value='EXPIRY'>Expiry concern</option>
                <option value='OTHER'>Other issue</option>
              </select>
            </label>
          )}
          <Photos
            store={store}
            entries={options}
            selected={selected}
            onSelect={(v) => {
              setSelected(v);
              setIssueChecked(false);
            }}
            disabled={busy}
          />
          {evidence.isError && (
            <Button variant='outline' onClick={() => evidence.refetch()}>
              Retry loading photos
            </Button>
          )}
          <Upload
            store={store}
            category='LOT'
            disabled={busy}
            onSaved={(e) => {
              setUploaded((a) => [...a, e]);
              setSelected((a) => [...a, e.id]);
              setIssueChecked(false);
            }}
          />
          <label className='grid gap-1 text-sm'>
            Describe the issue
            <textarea
              rows={3}
              maxLength={500}
              className='rounded-lg border bg-background p-2'
              value={issueReason}
              disabled={busy}
              onChange={(e) => {
                setIssueReason(e.target.value);
                setIssueChecked(false);
              }}
            />
          </label>
          <Check value={issueChecked} onChange={setIssueChecked} disabled={busy}>
            I reviewed the actual batch evidence and understand that this decision blocks stock from
            sale{issueAction === 'reject' ? ' and rejection is final.' : '.'}
          </Check>
          <Button
            variant='destructive'
            disabled={
              busy ||
              lot.isFetching ||
              !qualified.length ||
              qualified.length > 20 ||
              !issueReason.trim() ||
              !issueChecked ||
              (issueAction === 'hold' && !holdCause)
            }
            onClick={() => void reportIssue()}
          >
            {busy
              ? 'Saving decision...'
              : issueAction === 'hold'
                ? 'Confirm stock hold'
                : 'Confirm rejection'}
          </Button>
        </section>
      ) : stock.status === 'LIVE' && !stock.safety_hold ? (
        <p className='flex items-center gap-2 text-sm text-primary'>
          <Icons.circleCheck className='size-5' />
          Released stock · {stock.available as number} available to sell
        </p>
      ) : assembly?.blocked.length && ['PENDING', 'HELD'].includes(stock.status) ? (
        <p className='text-sm text-muted-foreground'>Release is unavailable. Resolve the issue above before continuing.</p>
      ) : stock.status === 'PENDING' || stock.status === 'HELD' ? (
        <>
          <p className='text-sm text-muted-foreground'>
            {assembly ? 'Attach a photo of the finished pack showing its batch label and seal.' :
              'Select a photo of this exact batch or upload a new one.'}
          </p>
          {!assembly && evidence.isError && (
            <p className='text-sm text-destructive'>
              Existing photographs unavailable.{' '}
              <Button variant='outline' onClick={() => evidence.refetch()}>
                Retry
              </Button>
            </p>
          )}
          {!assembly && evidence.isPending && <p className='text-sm'>Loading existing photos…</p>}
          <Photos
            store={store}
            entries={assembly ? uploaded : options}
            selected={selected}
            onSelect={(v) => {
              setSelected(v);
              setChecks([false, false, false]);
            }}
            disabled={busy || Boolean(assembly?.blocked.length)}
          />
          <Upload
            store={store}
            category='LOT'
            disabled={busy || Boolean(assembly?.blocked.length)}
            onSaved={(e) => {
              setUploaded((old) => [...old, e]);
              setSelected([e.id]);
              setChecks([false, false, false]);
            }}
          />
          <Check
            value={checks[0]}
            onChange={(v) => setChecks((a) => [v, a[1], a[2]])}
            disabled={busy || Boolean(assembly?.blocked.length)}
          >
            {assembly ? 'Contents and quantities match the source batches.' :
              'Batch number and dates match the photo and records.'}
          </Check>
          <Check
            value={checks[1]}
            onChange={(v) => setChecks((a) => [a[0], v, a[2]])}
            disabled={busy || Boolean(assembly?.blocked.length)}
          >
            {assembly ? 'Pack expiry is on or before the earliest component expiry.' :
              'Printed MRP, packaging and storage checked.'}
          </Check>
          <Check
            value={checks[2]}
            onChange={(v) => setChecks((a) => [a[0], a[1], v])}
            disabled={busy || Boolean(assembly?.blocked.length)}
          >
            {assembly ? 'Seal, label, MRP and condition checked. Safe for sale.' :
              'Supplier and stock checked. No safety or authenticity concerns.'}
          </Check>
          {blocker && !assembly?.blocked.length && (
            <p role='status' className='text-sm font-medium text-muted-foreground'>{blocker}</p>
          )}
          <Button
            className='w-full'
            disabled={
              busy ||
              lot.isFetching ||
              Boolean(blocker)
            }
            onClick={() => void release()}
          >
            {busy
              ? 'Checking and releasing…'
              : current?.outcome === 'VERIFIED'
                ? 'Release verified stock'
                : assembly ? 'Verify & release assembly' : 'Verify & release stock'}
          </Button>
          <p className='text-xs text-muted-foreground'>
            If a check fails, choose Report an issue.
          </p>
        </>
      ) : (
        <p className='text-sm text-muted-foreground'>
          This batch cannot be released through routine approval. Review its existing safety or
          final decision.
        </p>
      )}
    </div>
  );
}
function ComboRecipeEditor({product, store, reload}: {product: Product; store: string; reload: () => Promise<void>}) {
  const [type, setType] = useState(product.product_type ?? 'STANDARD');
  const [parts, setParts] = useState(product.combo_components ?? []);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const post = useCommands(store);
  const hasRecipe = ['CUSTOM_COMBO', 'PROMOTIONAL_COMBO', 'PREASSEMBLED_COMBO'].includes(type);
  const save = async () => {
    setBusy(true);
    setMessage('');
    try {
      await post(productPath + '/combo-recipe', {version_id: product.product_version_id}, {
        store_id: store, expected_revision: product.combo_revision ?? 0,
        product_type: type, components: hasRecipe ? parts.map(p => ({
          sku_code: p.sku_code.trim(), quantity: p.quantity,
          free_quantity: type === 'PROMOTIONAL_COMBO' ? p.free_quantity : 0
        })) : [], reason: reason.trim() || 'Draft recipe updated'
      });
      await reload();
      setMessage(['CUSTOM_COMBO', 'PROMOTIONAL_COMBO'].includes(type)
        ? 'Recipe saved. Set the price and end date to publish.'
        : 'Recipe saved. Product approval is required before publication.');
    } catch (error) { setMessage(errorText(error)); }
    finally { setBusy(false); }
  };
  return (
    <section className='rounded-2xl border bg-card p-4 space-y-3'>
      <h3 className='font-semibold'>Product type and recipe</h3>
      <label className='grid gap-1 text-sm'>
        Product type
        <select className='rounded-md border bg-background p-2' value={type} disabled={busy}
          onChange={e => {setType(e.target.value); setParts([]);}}>
          {[
            ...(product.product_type === 'STANDARD' ? ['STANDARD'] : []),
            'CUSTOM_COMBO', 'PROMOTIONAL_COMBO',
            ...(product.product_type === 'PREASSEMBLED_COMBO' ? ['PREASSEMBLED_COMBO'] : [])
          ].map(t =>
            <option key={t} value={t}>{t === 'CUSTOM_COMBO' ? 'Custom combo (includes hampers)' : label(t)}</option>)}
        </select>
      </label>
      {hasRecipe && <>
        <p className='text-sm text-muted-foreground'>Enter SKU codes of products currently on sale in this store.</p>
        {parts.map((part, index) => (
          <div key={index} className='grid gap-2 sm:grid-cols-[2fr_1fr_1fr_auto]'>
            <label className='grid gap-1 text-sm'>Component SKU
              <input className='min-w-0 rounded-md border bg-background p-2' value={part.sku_code}
                onChange={e => setParts(old => old.map((p,i) => i === index ? {...p,sku_code:e.target.value} : p))}/>
            </label>
            <label className='grid gap-1 text-sm'>Units
              <input className='min-w-0 rounded-md border bg-background p-2' type='number' min={1} max={100}
                value={part.quantity} onChange={e => setParts(old => old.map((p,i) => i === index ? {...p,quantity:Number(e.target.value)} : p))}/>
            </label>
            {type === 'PROMOTIONAL_COMBO' && <label className='grid gap-1 text-sm'>Free units
              <input className='min-w-0 rounded-md border bg-background p-2' type='number' min={0} max={99}
                value={part.free_quantity} onChange={e => setParts(old => old.map((p,i) => i === index ? {...p,free_quantity:Number(e.target.value)} : p))}/>
            </label>}
            <Button className='self-end' variant='outline' onClick={() => setParts(old => old.filter((_,i) => i !== index))}>Remove</Button>
          </div>
        ))}
        <Button variant='outline' disabled={parts.length >= (type === 'PROMOTIONAL_COMBO' ? 1 : 20)}
          onClick={() => setParts(old => [...old,{sku_code:'',quantity:type === 'PROMOTIONAL_COMBO' ? 3 : 1,free_quantity:type === 'PROMOTIONAL_COMBO' ? 1 : 0}])}>Add component</Button>
      </>}
      <DecisionNote value={reason} onChange={setReason} disabled={busy} />
      <Button onClick={save} disabled={busy || (hasRecipe && (!parts.length || parts.some(p => !p.sku_code.trim() || p.quantity < 1)))}>Save draft recipe</Button>
      {message && <p role='status' className='text-sm'>{message}</p>}
    </section>
  );
}

export function PublicationAssistant({
  store,
  version,
  identity
}: {
  store: string;
  version: string;
  identity: string;
}) {
  const cache = useQueryClient(),
    post = useCommands(store);
  const [selected, setSelected] = useState<string[]>([]),
    [uploaded, setUploaded] = useState<Evidence[]>([]),
    [dataCheck, setDataCheck] = useState(false),
    [authCheck, setAuthCheck] = useState(false),
    [busy, setBusy] = useState(false),
    [notice, setNotice] = useState(''),
    [enteredPrice, setPrice] = useState(''),
    [until, setUntil] = useState(''),
    [changingPrice, setChangingPrice] = useState(false),
    [keepPriceEnd, setKeepPriceEnd] = useState(true),
    [priceReason, setPriceReason] = useState(''),
    [discountCheck, setDiscountCheck] = useState(false),
    [publishCheck, setPublishCheck] = useState(false),
    [mediaId, setMediaId] = useState(''),
    [mediaCheck, setMediaCheck] = useState(false);
  const product = useQuery({
    queryKey: ['operations', identity, store, 'publication-assistant', version],
    queryFn: ({ signal }) => read<Product>(store, productPath, { version_id: version }, signal),
    retry: false
  });
  const evidence = useQuery({
    queryKey: ['operations', 'guided-product-evidence', identity, store, version],
    queryFn: ({ signal }) => loadEvidence(store, version, signal),
    retry: false
  });
  const media = useQuery({
    queryKey: ['operations', identity, store, 'publication-images', version],
    queryFn: ({ signal }) =>
      read<Media[]>(
        store,
        mediaPrefix + '/products/{version_id}/media',
        { version_id: version },
        signal
      ),
    retry: false
  });
  const p = product.data;
  const managed = p?.manager_offer === true;
  const promo = managed && p.product_type === 'PROMOTIONAL_COMBO';
  const custom = managed && p.product_type === 'CUSTOM_COMBO';
  const priceLimit = custom ? p.offer_price_paise : p?.mrp_paise;
  const price = promo && p.offer_price_paise != null ? rupeeInput(p.offer_price_paise) : enteredPrice;
  const approved = p?.approval?.outcome === 'APPROVED',
    verified = p?.authenticity?.outcome === 'VERIFIED';
  const blockers = p?.ineligibility ?? [];
  const stockReady = !!p && !blockers.includes('NO_ELIGIBLE_STOCK');
  const current = p?.current_price;
  const priceReady = !!current && !blockers.includes('PRICE_UNAVAILABLE') && !blockers.includes('COMBO_PRICE_INVALID');
  const currentDiscount =
    current && p?.mrp_paise != null ? savingsPercent(p.mrp_paise, current.price_paise) : 0;
  const canPublishAfterPrice =
    (managed || (approved && verified)) &&
    stockReady &&
    blockers.every((b) => ['PRICE_UNAVAILABLE', 'LISTING_DISABLED'].includes(b));
  const visible = !!p && blockers.length === 0;
  const imageReady = media.data?.some((m) => m.state === 'PUBLISHED') ?? false;
  const stages = managed ? [stockReady, priceReady, visible] : [approved && verified, stockReady, priceReady, visible, imageReady];
  const done = stages.filter(
    Boolean
  ).length;
  const options = [
    ...new Map(
      [...(evidence.data ?? []), ...uploaded]
        .filter((e) => [...front, ...back, 'PRODUCT'].includes(e.category))
        .map((e) => [e.id, e])
    ).values()
  ];
  const chosen = options.filter((e) => selected.includes(e.id));
  const pair = hasReceivingPair(chosen);
  const dataEvidence =
    chosen.some((e) => front.includes(e.category)) && chosen.some((e) => back.includes(e.category));
  const authEvidence =
    (!p?.authenticity && pair) ||
    chosen.some((e) => e.category === 'PRODUCT' && !p?.authenticity?.evidence_ids.includes(e.id));
  const canReview =
    !!p &&
    !p.correction_in_progress &&
    p.approval?.outcome !== 'REJECTED' &&
    (approved || !p.missing_label_fields?.length) &&
    (approved || (dataCheck && dataEvidence)) &&
    (verified || (authCheck && authEvidence)) &&
    chosen.length <= 20;
  const reload = async () => {
    await Promise.all([product.refetch(), media.refetch()]);
    void cache.invalidateQueries({ queryKey: ['operations'] });
    void cache.invalidateQueries({ queryKey: ['overview'] });
  };
  async function run(fn: () => Promise<void>, success: string) {
    if (busy) return;
    setBusy(true);
    setNotice('');
    try {
      await fn();
      setNotice(success);
    } catch (e) {
      setNotice(
        errorText(e) + ' — completed steps remain saved. Review refreshed status before retrying.'
      );
    } finally {
      await reload();
      setBusy(false);
    }
  }
  const review = () =>
    run(async () => {
      if (!p || !canReview) return;
      const ids = chosen.map((e) => e.id);
      if (!approved)
        await post(
          productPath + '/approval/{action}',
          { version_id: version, action: 'approve' },
          {
            expected_decision_id: p.approval?.decision_id ?? null,
            evidence_ids: ids,
            reason: 'Manager reviewed product information and packaging evidence.'
          }
        );
      if (!verified)
        await post(
          productPath + '/authenticity/{action}',
          { version_id: version, action: 'verify' },
          {
            expected_decision_id: p.authenticity?.decision_id ?? null,
            evidence_ids: ids,
            risk_reasons: [],
            reason:
              'Manager reviewed product and supplier authenticity and found no unresolved risks.'
          }
        );
    }, 'Product information approved and authenticity verified.');
  const cents = parseRupees(price) ?? -1;
  const discount = p?.mrp_paise != null && cents >= 0 ? savingsPercent(p.mrp_paise, cents) : 0;
  const unusual = discount >= 50 || cents === 0;
  const end =
    changingPrice && keepPriceEnd && current
      ? new Date(current.ends_at)
      : until
        ? new Date(until + 'T23:59:59+05:30')
        : null;
  const priceValid =
    /^\d+(\.\d{1,2})?$/.test(price) &&
    p?.mrp_paise != null &&
    (managed ? cents > 0 && stockReady && cents <= (p.offer_price_paise ?? 0) : cents >= 0) &&
    cents <= p.mrp_paise &&
    !!end &&
    Number.isFinite(end.getTime());
  if (product.isError)
    return (
      <p role='alert'>
        Unable to load publication status.{' '}
        <Button variant='outline' onClick={() => product.refetch()}>
          Retry
        </Button>
      </p>
    );
  if (!p) return <p>Loading publication assistant…</p>;
  const pendingImages = (media.data ?? []).filter(
    (m) => m.state === 'UPLOADED' || m.state === 'APPROVED'
  );
  return (
    <div className='grid gap-4'>
      {p.combo_recipe_editable && p.product_type !== 'MANUFACTURER_COMBO' && (
        <details>
          <summary className='cursor-pointer font-medium text-primary'>Edit product type and recipe</summary>
          <ComboRecipeEditor key={p.product_version_id + ':' + p.combo_revision} product={p} store={store} reload={reload}/>
        </details>
      )}
      {p.ineligibility.includes('COMBO_COMPONENT_CHECKOUT_NOT_ENABLED') && (
        <p role='status' className='rounded-lg border border-warning/30 bg-warning/10 p-3 text-sm'>
          This combo is a draft. Component reservations and promotional pricing are not enabled.
        </p>
      )}
      <section className='rounded-2xl bg-primary text-primary-foreground p-5'>
        <div className='flex items-center gap-3'>
          <Icons.sparkles className='size-7' />
          <div className='flex-1'>
            <h2 className='font-semibold text-xl'>Publication readiness</h2>
            <p className='text-sm opacity-90'>
              Review only what is missing. Completed work stays completed.
            </p>
          </div>
          <strong className='text-2xl'>{done}/{stages.length}</strong>
        </div>
        <div className='mt-4 h-2 rounded-full bg-primary-foreground/20'>
          <div
            className='h-full rounded-full bg-primary-foreground'
            style={{ width: (done * 100 / stages.length) + '%' }}
          />
        </div>
        <p className='mt-3 text-sm'>
          {visible ? 'Available to customers now.' : 'Not currently available to customers.'}
        </p>
      </section>
      {notice && (
        <p role='status' className='rounded-xl border bg-card p-4 text-sm'>
          {notice}
        </p>
      )}
      {!!p.missing_label_fields?.length && (
        <section role='alert' className='rounded-xl border border-destructive/40 p-4 space-y-2'>
          <h3 className='font-semibold'>Missing required label information</h3>
          <p className='text-sm'>
            The selected category and food classification require the following:
          </p>
          {p.missing_label_fields.map((field) => (
            <p key={field} className='text-sm font-medium'>
              / {label(field)}
            </p>
          ))}
          <p className='text-sm'>
            Use Report an issue / Request correction. Ask the Receiver to verify the actual
            packaging or supplier documentation. Never invent a label value.
          </p>
        </section>
      )}
      {p.correction_in_progress && (
        <p role='status' className='rounded-lg border p-3 text-sm'>
          Awaiting Receiver correction. Review becomes available after resubmission.
        </p>
      )}
      {managed ? (
        <Step number={1} title='Included products' done={stockReady}>
          {p.offer_products?.map((name, index) => <p key={index}>{name}</p>)}
          {stockReady ? (
            <p className='text-sm'>{p.offer_available} combos available from verified stock. Staff pack each set after the order arrives.</p>
          ) : (
            <p role='alert'>Check product availability, stock and tax settings before pricing this offer.</p>
          )}
        </Step>
      ) : <>
      <Step number={1} title='Review product & authenticity' done={approved && verified}>
        <SmartConsumer media={media.data} store={store} version={version} barcodes={p.barcodes} />
        {approved && verified ? (
          <p className='text-sm text-muted-foreground'>
            Both approvals are already recorded. No need to repeat them.
          </p>
        ) : (
          <>
            <RecordPresentation data={p} store={store} overview />
            <details className='rounded-lg border p-3'>
              <summary className='cursor-pointer text-sm font-semibold'>
                Review complete product declarations
              </summary>
              <div className='mt-3'>
                <RecordPresentation data={p} store={store} />
                <dl className='mt-3 grid gap-2'>
                  {Object.entries(asRecord(asRecord(p.label)?.declarations) ?? {}).map(([k, v]) => (
                    <div key={k} className='rounded-lg bg-muted/40 p-3'>
                      <dt className='text-xs text-muted-foreground'>{label(k)}</dt>
                      <dd className='mt-1 text-sm whitespace-pre-wrap break-words'>
                        {declarationText(v)}
                      </dd>
                    </div>
                  ))}
                </dl>
              </div>
            </details>
            <p className='text-sm text-muted-foreground'>
              Select the photos you inspected. The front and label photos can be reused for an
              initial authenticity decision. Repeat verification requires dedicated fresh evidence.
            </p>
            {evidence.isError && (
              <p role='alert' className='text-sm'>
                Could not retrieve registration photos.{' '}
                <Button variant='outline' onClick={() => evidence.refetch()}>
                  Retry
                </Button>
              </p>
            )}
            <Photos
              store={store}
              entries={options}
              selected={selected}
              onSelect={(ids) => {
                setSelected(ids);
                setDataCheck(false);
                setAuthCheck(false);
              }}
              disabled={busy}
            />
            <details className='rounded-lg border p-3'>
              <summary className='cursor-pointer text-sm'>Add missing photos if needed</summary>
              <div className='mt-3 grid gap-2'>
                {(approved ? ['PRODUCT'] : ['FRONT', 'LABEL', 'PRODUCT']).map((category) => (
                  <Upload
                    key={category}
                    store={store}
                    category={category}
                    disabled={busy}
                    onSaved={(e) => {
                      setUploaded((a) => [...a, e]);
                      setSelected((a) => [...a, e.id]);
                      setDataCheck(false);
                      setAuthCheck(false);
                    }}
                  />
                ))}
              </div>
            </details>
            {!approved && (
              <Check value={dataCheck} onChange={setDataCheck} disabled={busy}>
                Name, brand, category, declarations and MRP match the pack.
              </Check>
            )}
            {!verified && (
              <Check value={authCheck} onChange={setAuthCheck} disabled={busy}>
                Photos and supplier checked. No authenticity concerns.
              </Check>
            )}
            <Button
              disabled={busy || product.isFetching || !canReview}
              onClick={() => void review()}
            >
              {busy ? 'Saving…' : 'Complete product review'}
            </Button>
            <p className='text-xs text-muted-foreground'>
              Need a correction or hold? Choose Report an issue.
            </p>
          </>
        )}
      </Step>
      <Step number={2} title='Release received stock' done={stockReady}>
        {!approved || !verified ? (
          <p className='text-sm text-muted-foreground'>
            Finish product review before releasing stock.
          </p>
        ) : p.lot_ids.length === 0 ? (
          <p className='text-sm text-muted-foreground'>
            Waiting for Receiver to record physical stock. No stock can be created from a product
            registration.
          </p>
        ) : (
          <div className='grid gap-3'>
            {p.lot_ids.slice(0, 20).map((id) => (
              <GuidedLot
                key={id}
                store={store}
                lotId={id}
                version={version}
                identity={identity}
                onChanged={() => void product.refetch()}
              />
            ))}
          </div>
        )}
        {(p.more_lots || p.lot_ids.length > 20) && (
          <p className='text-sm'>
            Additional batches are available in Inventory → Stock batches & bins.
          </p>
        )}
      </Step>
      </>}
      <Step number={managed ? 2 : 3} title='Set selling price' done={priceReady}>
        {current && (
          <div className='rounded-xl border p-3 space-y-2'>
            <div className='flex flex-wrap justify-between gap-2'>
              <span className='text-sm text-muted-foreground'>Current selling price</span>
              <strong className='text-xl'>{money(current.price_paise)}</strong>
            </div>
            <p className='text-sm'>
              {custom ? 'Combined MRP' : 'Printed MRP'} {money(p.mrp_paise)} - Customer savings{' '}
              {money((p.mrp_paise ?? current.price_paise) - current.price_paise)} (
              {currentDiscount.toFixed(2)}%)
            </p>
            {currentDiscount >= 50 && (
              <p role='alert' className='rounded-lg border border-destructive/40 p-3 text-sm'>
                Unusually large discount. Verify this rupee amount before publishing or accepting
                new orders.
              </p>
            )}
            {!changingPrice && (
              <Button
                variant='outline'
                disabled={busy || product.isFetching}
                onClick={() => {
                  setChangingPrice(true);
                  setKeepPriceEnd(true);
                  setPrice(rupeeInput(current.price_paise));
                  setUntil(
                    new Intl.DateTimeFormat('en-CA', {
                      timeZone: 'Asia/Kolkata',
                      year: 'numeric',
                      month: '2-digit',
                      day: '2-digit'
                    }).format(new Date(current.ends_at))
                  );
                  setDiscountCheck(false);
                  setPublishCheck(false);
                  setPriceReason('');
                }}
              >
                Change selling price
              </Button>
            )}
          </div>
        )}
        {(!priceReady || changingPrice) && (
          <>
            {promo ? <p className='text-sm'>Calculated from the paid units. The free units add no charge.</p> : <>
            {custom ? (
              <p className='text-sm'>
                Combined MRP {money(p.mrp_paise)} · {priceLimit == null
                  ? 'Check the stock and prices of the included products.'
                  : <>Maximum selling price <strong>{money(priceLimit)}</strong></>}
              </p>
            ) : (
              <p className='text-sm'>Printed MRP <strong>{money(p.mrp_paise)}</strong>. Enter the selling price in rupees.</p>
            )}
            {priceLimit != null && (
              <Button
                variant='outline'
                disabled={busy}
                onClick={() => {
                  setPrice(rupeeInput(priceLimit));
                  setDiscountCheck(false);
                  setPublishCheck(false);
                }}
              >
                {custom ? 'Use regular total' : 'Use printed MRP'} ({money(priceLimit)})
              </Button>
            )}
            </>}
            <div className='grid gap-3 sm:grid-cols-2'>
              <label className='grid gap-1 text-sm'>
                Selling price (₹)
                <input
                  readOnly={promo}
                  className='rounded-lg border bg-background p-2'
                  inputMode='decimal'
                  value={price}
                  onChange={(e) => {
                    setPrice(e.target.value);
                    setDiscountCheck(false);
                    setPublishCheck(false);
                  }}
                  disabled={busy}
                  placeholder='Enter selling price'
                />
              </label>
              <label className='grid gap-1 text-sm'>
                Price valid until (IST)
                <input
                  type='date'
                  className='rounded-lg border bg-background p-2'
                  value={until}
                  onChange={(e) => {
                    setUntil(e.target.value);
                    setKeepPriceEnd(false);
                    setPublishCheck(false);
                  }}
                  disabled={busy}
                />
              </label>
            </div>
            {changingPrice && keepPriceEnd && current && (
              <p className='text-xs text-muted-foreground'>
                Keeping original end time:{' '}
                {new Date(current.ends_at).toLocaleString('en-IN', { timeZone: 'Asia/Kolkata' })}{' '}
                IST. Change the date to choose a different end.
              </p>
            )}
            {custom && priceLimit != null && cents > priceLimit && (
              <p role='alert' className='text-sm text-destructive'>
                Enter {money(priceLimit)} or less. This is the total if bought separately.
              </p>
            )}
            {custom && cents > 0 && cents <= (priceLimit ?? 0) && !end && (
              <p className='text-sm text-muted-foreground'>Choose an end date to save the price.</p>
            )}
            {cents >= 0 && p.mrp_paise != null && priceLimit != null && cents <= priceLimit && (
              <div className='rounded-xl border bg-muted/30 p-3'>
                <p className='text-xs text-muted-foreground'>Customer price preview</p>
                <p className='text-2xl font-semibold'>{money(cents)}</p>
                <p className='text-sm'>
                  MRP {money(p.mrp_paise)} - Saves {money(p.mrp_paise - cents)} (
                  {discount.toFixed(2)}%)
                </p>
              </div>
            )}
            {unusual && cents >= 0 && (
              <Check value={discountCheck} onChange={setDiscountCheck} disabled={busy}>
                This is an unusually large discount. I verified the exact rupee price and intend to
                offer it.
              </Check>
            )}
            {changingPrice && <DecisionNote value={priceReason} onChange={setPriceReason} disabled={busy} />}
            {end && Number.isFinite(end.getTime()) && (
              <p className='text-sm text-muted-foreground'>
                Valid until {end.toLocaleString('en-IN', {timeZone:'Asia/Kolkata'})} IST
              </p>
            )}
            {canPublishAfterPrice && (
              <Check value={publishCheck} onChange={setPublishCheck} disabled={busy}>
                Make this product available to customers as soon as this price is saved.
              </Check>
            )}
            <Button
              disabled={
                busy ||
                product.isFetching ||
                !priceValid ||
                (unusual && !discountCheck) ||
                (changingPrice && !current)
              }
              onClick={() =>
                void run(
                  async () => {
                    const now = new Date();
                    if (end!.getTime() <= now.getTime())
                      throw new Error('Choose a price end date in the future.');
                    const result = await post<{ listing_revision: number }>(
                      '/v1/manager/prices/{version_id}',
                      { version_id: version },
                      {
                        expected_revision: p.listing_revision,
                        price_paise: cents,
                        currency: 'INR',
                        starts_at: now.toISOString(),
                        ends_at: end!.toISOString(),
                        ...(changingPrice && current ? { replace_price_id: current.id } : {}),
                        reason: changingPrice
                          ? priceReason.trim() || 'Selling price updated to ' + money(cents)
                          : 'Manager confirmed selling price and validity in publication assistant.'
                      }
                    );
                    setChangingPrice(false);
                    setDiscountCheck(false);
                    if (
                      canPublishAfterPrice &&
                      publishCheck &&
                      blockers.includes('LISTING_DISABLED')
                    ) {
                      await post(
                        '/v1/manager/listings/{version_id}/{action}',
                        { version_id: version, action: 'enable' },
                        {
                          expected_revision: result.listing_revision,
                          reason: 'Manager confirmed price and customer publication together.'
                        }
                      );
                    }
                  },
                  canPublishAfterPrice && publishCheck
                    ? 'Price saved and customer publication checked.'
                    : 'Selling price saved.'
                )
              }
            >
              {canPublishAfterPrice && publishCheck ? 'Publish at ' : 'Save price '}
              {priceValid ? money(cents) : ''}
            </Button>
            {changingPrice && (
              <Button
                variant='outline'
                disabled={busy}
                onClick={() => {
                  setChangingPrice(false);
                  setDiscountCheck(false);
                }}
              >
                Cancel price change
              </Button>
            )}
          </>
        )}
      </Step>
      {(!managed || current || !canPublishAfterPrice) && <Step number={managed ? 3 : 4} title='Make available to customers' done={visible}>
        {visible ? (
          <p className='text-sm text-primary'>
            Product is eligible and the store listing is enabled.
          </p>
        ) : (
          <>
            <p className='text-sm text-muted-foreground'>Remaining eligibility checks:</p>
            <div className='flex flex-wrap gap-2'>
              {blockers.map((b) => (
                <span key={b} className='rounded-lg bg-muted px-3 py-2 text-sm'>
                  {b === 'LABEL_FIELDS_MISSING' ? 'Required label information missing' : label(b)}
                </span>
              ))}
            </div>
            <Check value={publishCheck} onChange={setPublishCheck} disabled={busy}>
              I want this product to be available for customers at the current price in this store.
            </Check>
            <Button
              disabled={
                busy ||
                product.isFetching ||
                !publishCheck ||
                !blockers.length ||
                blockers.some((b) => b !== 'LISTING_DISABLED')
              }
              onClick={() =>
                void run(async () => {
                  await post(
                    '/v1/manager/listings/{version_id}/{action}',
                    { version_id: version, action: 'enable' },
                    {
                      expected_revision: p.listing_revision,
                      reason: 'Manager confirmed customer publication in publication assistant.'
                    }
                  );
                }, 'Store listing enabled.')
              }
            >
              Enable customer listing
            </Button>
          </>
        )}
      </Step>}
      <BannerManager key={store+version} store={store} product={{id:version,name:p.name,price:p.current_price?.price_paise}}/>
      <Step number={managed ? 4 : 5} title={managed ? 'Combo marketing image (optional)' : 'Customer catalogue image'} done={imageReady}>
        {managed && !imageReady && <p className='text-sm'>Customers see the published product photos until you publish a combo image.</p>}
        {p.product_type && p.product_type !== 'STANDARD' && (
          <CatalogueGenerator key={store + version + p.combo_revision} store={store} version={version}
            name={p.name} kind={p.product_type} parts={p.combo_components ?? []} refresh={media.refetch} />
        )}
        {imageReady ? (
          <p className='text-sm text-primary'>A customer-facing image is published.</p>
        ) : (
          <>
            <p className='text-sm text-muted-foreground'>
              Choose a saved, reviewed catalogue image. Images can only publish when the product is
              eligible.
            </p>
            {media.isError && (
              <p className='text-sm'>
                Unable to load saved images.{' '}
                <Button variant='outline' onClick={() => media.refetch()}>
                  Retry
                </Button>
              </p>
            )}
            <div className='grid gap-2 sm:grid-cols-3'>
              {pendingImages.map((m) => (
                <label key={m.id} className='rounded-lg border p-2 grid gap-2'>
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={operationUrl(mediaPrefix + '/media/{media_id}/preview', store, {
                      media_id: m.id
                    })}
                    alt={m.alt_text}
                    className='h-40 w-full object-contain bg-muted rounded-lg'
                  />
                  <span className='flex gap-2 text-sm'>
                    <input
                      type='radio'
                      name='publication-image'
                      checked={mediaId === m.id}
                      onChange={() => {
                        setMediaId(m.id);
                        setMediaCheck(false);
                      }}
                      disabled={busy}
                    />
                    {m.alt_text || 'Saved image'}
                  </span>
                </label>
              ))}
            </div>
            {pendingImages.length > 0 && (
              <>
                <Check value={mediaCheck} onChange={setMediaCheck} disabled={busy}>
                  The selected image accurately represents the product and is cleared for catalogue
                  use.
                </Check>
                <Button
                  disabled={
                    busy || !visible || !mediaCheck || !pendingImages.some((m) => m.id === mediaId)
                  }
                  onClick={() =>
                    void run(async () => {
                      await post(
                        mediaPrefix + '/media/{media_id}/state',
                        { media_id: mediaId },
                        { action: 'publish' }
                      );
                    }, 'Customer image published.')
                  }
                >
                  Publish selected image
                </Button>
              </>
            )}
          </>
        )}
        <details className='rounded-lg border p-3'>
          <summary className='cursor-pointer text-sm font-semibold'>
            Manage catalogue images
          </summary>
          <div className='mt-3'>
            <ProductMarketingImages store={store} version={version} barcodes={p.barcodes} />
            <Button variant='outline' onClick={() => media.refetch()}>
              Refresh saved images
            </Button>
          </div>
        </details>
      </Step>
    </div>
  );
}

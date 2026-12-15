'use client';

import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import type { ActionForm } from '@/features/operations/api/contract';
import {
  formatValue,
  label,
  operationUrl,
  operationsRequest,
  rows,
  type RecordRow
} from '@/features/operations/api/service';
import { useQuery } from '@tanstack/react-query';
import { useState, type SubmitEvent } from 'react';

export type Evidence = { id: string; category: string; draftIds?: string[] };
const maxPhotoBytes = 8 * 1024 * 1024;
const frontKinds = ['FRONT', 'PRODUCT_IMAGE'];
const labelKinds = ['BACK', 'LABEL'];
export function hasReceivingPair(entries: Evidence[]) {
  return entries.some(
    (front) =>
      frontKinds.includes(front.category) &&
      entries.some(
        (back) =>
          labelKinds.includes(back.category) &&
          front.draftIds?.some((id) => back.draftIds?.includes(id))
      )
  );
}
const uploadPath = '/v1/staff/ingestion/evidence';
const evidenceUrl = (store: string, id: string) =>
  operationUrl(uploadPath + '/{evidence_id}', store, { evidence_id: id });
const names: Record<string, string> = {
  approve: 'Approve product data',
  reject: 'Reject',
  'request-correction': 'Request changes',
  verify: 'Verify authenticity',
  hold: 'Place on hold'
};
export const decisionName = (action: string) => names[action] ?? label(action);
export const isProductDecision = (path: string) =>
  path.includes('/manager/products/') &&
  (path.includes('/approval/') || path.includes('/authenticity/'));

export async function loadEvidence(
  store: string,
  version: string,
  signal: AbortSignal
): Promise<Evidence[]> {
  const found = new Map<string, Evidence>();
  let after: string | undefined;
  const visited = new Set<string>();
  do {
    const page = (await operationsRequest(
      operationUrl('/v1/manager/ingestion/drafts', store, {
        limit: '100',
        include_superseded: 'true',
        ...(after ? { after } : {})
      }),
      { signal }
    )) as { next_after?: string };
    for (const draft of rows(page)) {
      if (
        draft.submitted_version_id !== version ||
        draft.state !== 'SUBMITTED' ||
        typeof draft.id !== 'string'
      )
        continue;
      const details = (await operationsRequest(
        operationUrl('/v1/staff/ingestion/drafts/{draft_id}/comparison', store, {
          draft_id: draft.id
        }),
        { signal }
      )) as { evidence_categories?: Record<string, string> };
      for (const [id, category] of Object.entries(details.evidence_categories ?? {}))
        found.set(id, { id, category, draftIds: [...(found.get(id)?.draftIds ?? []), draft.id] });
    }
    after = page.next_after;
    if (after && visited.has(after))
      throw new Error('Evidence search could not finish. Refresh and try again.');
    if (after) visited.add(after);
  } while (after);
  return [...found.values()];
}

export function ProductDecisionFields({
  form,
  record,
  store,
  onReview
}: {
  form: ActionForm;
  record: RecordRow;
  store: string;
  onReview: (event: SubmitEvent<HTMLFormElement>) => void;
}) {
  const version = String(record.product_version_id ?? '');
  const query = useQuery({
    queryKey: ['operations', 'guided-product-review', store, version],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl('/v1/manager/products/{version_id}', store, { version_id: version }),
        { signal }
      ) as Promise<RecordRow>,
    enabled: !!version,
    retry: false,
    refetchOnWindowFocus: false
  });
  const evidence = useQuery({
    queryKey: ['operations', 'guided-product-evidence', store, version],
    queryFn: ({ signal }) => loadEvidence(store, version, signal),
    enabled: !!version,
    retry: false,
    refetchOnWindowFocus: false
  });
  if (!version || query.isError)
    return (
      <div role='alert' className='grid gap-3'>
        <p>Unable to load the selected product. Close this window and refresh the product list.</p>
        <Button variant='outline' onClick={() => query.refetch()}>
          Retry
        </Button>
      </div>
    );
  if (!query.data || query.isFetching) return <p role='status'>Loading product information…</p>;
  const approval = form.path.includes('/approval/');
  const current = (approval ? query.data.approval : query.data.authenticity) as {
    decision_id?: string;
    outcome?: string;
    evidence_ids?: string[];
  } | null;
  return (
    <DecisionForm
      key={version + ':' + (current?.decision_id ?? 'new')}
      form={form}
      product={query.data}
      store={store}
      previous={current}
      evidence={evidence.data ?? []}
      evidencePending={evidence.isFetching}
      evidenceError={evidence.isError}
      onRetry={() => void evidence.refetch()}
      onReview={onReview}
    />
  );
}

function DecisionForm({
  form,
  product,
  store,
  previous,
  evidence,
  evidencePending,
  evidenceError,
  onRetry,
  onReview
}: {
  form: ActionForm;
  product: RecordRow;
  store: string;
  previous: { decision_id?: string; outcome?: string; evidence_ids?: string[] } | null;
  evidence: Evidence[];
  evidencePending: boolean;
  evidenceError: boolean;
  onRetry: () => void;
  onReview: (event: SubmitEvent<HTMLFormElement>) => void;
}) {
  const approval = form.path.includes('/approval/');
  const actions = (form.fields.find((f) => f.key === 'action')?.choices ?? []).map(String);
  const [action, setAction] = useState(form.fixedAction ?? '');
  const [selected, setSelected] = useState<string[]>([]);
  const [uploaded, setUploaded] = useState<Evidence[]>([]);
  const [checks, setChecks] = useState<string[]>([]);
  const [reason, setReason] = useState('');
  const [categoryOverride, setCategory] = useState('');
  const [file, setFile] = useState<File | null>(null);
  const [uploadKey, setUploadKey] = useState('');
  const [uploading, setUploading] = useState(false);
  const [problem, setProblem] = useState('');
  const options = [
    ...new Map(
      [
        ...evidence,
        ...uploaded,
        ...(previous?.evidence_ids ?? [])
          .filter((id) => !evidence.some((e) => e.id === id) && !uploaded.some((e) => e.id === id))
          .map((id) => ({ id, category: 'PREVIOUS_EVIDENCE' }))
      ].map((e) => [e.id, e])
    ).values()
  ];
  const chosen = options.filter((e) => selected.includes(e.id));
  const positive = action === 'approve' || action === 'verify';
  const checklist = approval
    ? [
        'Product name and information match the packaging',
        'Label declarations and printed MRP are correct',
        'I reviewed the selected evidence'
      ]
    : [
        'Product and supplier authenticity checked',
        'I reviewed the selected evidence and found no unresolved concerns'
      ];
  const categories = new Set(chosen.map((e) => e.category));
  const canReuse = !approval && !previous?.decision_id;
  const reuseAvailable = canReuse && hasReceivingPair(options);
  const reuseSelected = canReuse && hasReceivingPair(chosen);
  const dedicatedSelected = chosen.some(
    (e) =>
      e.category === 'PRODUCT' &&
      (!['HELD', 'REJECTED'].includes(previous?.outcome ?? '') ||
        !previous?.evidence_ids?.includes(e.id))
  );
  const requirements = positive
    ? approval
      ? [
          { name: 'Packaging label / back photo', kinds: ['LABEL', 'BACK'], upload: 'LABEL' },
          {
            name: 'Front product photo',
            kinds: ['PRODUCT_IMAGE', 'FRONT'],
            upload: 'PRODUCT_IMAGE'
          }
        ]
      : [{ name: 'Product authenticity evidence', kinds: ['PRODUCT'], upload: 'PRODUCT' }]
    : [];
  const missing = requirements.filter((requirement) =>
    approval
      ? !requirement.kinds.some((kind) => categories.has(kind))
      : !dedicatedSelected && !reuseSelected
  );
  const availableFor = (kinds: string[]) =>
    approval
      ? options.some((entry) => kinds.includes(entry.category))
      : reuseAvailable ||
        options.some(
          (entry) =>
            entry.category === 'PRODUCT' &&
            (!['HELD', 'REJECTED'].includes(previous?.outcome ?? '') ||
              !previous?.evidence_ids?.includes(entry.id))
        );
  const missingPhoto = requirements.find((requirement) => !availableFor(requirement.kinds));
  const category = categoryOverride || missingPhoto?.upload || (approval ? 'LABEL' : 'PRODUCT');
  const evidenceOK = chosen.length > 0 && missing.length === 0;
  const remaining = [
    ...(evidencePending ? ['Wait for the supporting photos to load.'] : []),
    ...missing.map((requirement) =>
      availableFor(requirement.kinds)
        ? !approval && reuseAvailable
          ? 'Select the reviewed front and back photos from the same receiving record, or dedicated authenticity evidence.'
          : 'Select a reviewed ' + requirement.name.toLowerCase() + '.'
        : 'Add a ' + requirement.name.toLowerCase() + ', then review and select it.'
    ),
    ...(!positive && !chosen.length ? ['Select at least one supporting photograph.'] : []),
    ...(positive && checks.length !== checklist.length
      ? ['Complete all review checkboxes after selecting your photos.']
      : []),
    ...(!positive && !reason.trim() ? ['Enter the reason for your decision.'] : []),
    ...(uploading ? ['Wait for the photo upload to finish.'] : [])
  ];
  const finalDataDecision = approval && ['APPROVED', 'REJECTED'].includes(previous?.outcome ?? '');
  const ready =
    actions.includes(action) &&
    evidenceOK &&
    (!positive ? !!reason.trim() : checks.length === checklist.length) &&
    !uploading &&
    !evidencePending &&
    !finalDataDecision;
  const defaultReason = approval
    ? 'Reviewed product information and selected packaging evidence.'
    : 'Reviewed product authenticity and selected evidence; no unresolved concerns.';
  const name = String(product.name ?? 'Product');
  const declarations =
    product.label && typeof product.label === 'object' ? (product.label as RecordRow) : {};
  async function upload() {
    if (!file || uploading || !uploadKey) return;
    setUploading(true);
    setProblem('');
    try {
      const body = new FormData();
      body.set('category', category);
      body.set('file', file);
      const result = (await operationsRequest(operationUrl(uploadPath, store), {
        method: 'POST',
        headers: { 'Idempotency-Key': uploadKey },
        body
      })) as { evidence_id: string; category: string };
      if (typeof result.evidence_id !== 'string' || result.category !== category)
        throw new Error('Unexpected evidence response.');
      setUploaded((old) => [
        ...old.filter((e) => e.id !== result.evidence_id),
        { id: result.evidence_id, category: result.category }
      ]);
      setFile(null);
      setUploadKey('');
      setCategory('');
      setChecks([]);
    } catch (error) {
      setProblem(
        error instanceof Error
          ? error.message + ' Try again with the same file.'
          : 'Upload failed. Try again.'
      );
    } finally {
      setUploading(false);
    }
  }
  return (
    <form
      className='grid gap-5'
      onSubmit={(event) => {
        if (!ready) {
          event.preventDefault();
          return;
        }
        onReview(event);
      }}
    >
      <input type='hidden' name='version_id' value={String(product.product_version_id)} />
      <input type='hidden' name='expected_decision_id' value={previous?.decision_id ?? ''} />
      <input type='hidden' name='action' value={action} />
      <input
        type='hidden'
        name='evidence_ids'
        value={JSON.stringify(chosen.map((entry) => entry.id))}
      />
      <input type='hidden' name='reason' value={reason.trim() || (positive ? defaultReason : '')} />
      <section className='rounded-xl border bg-muted/25 p-4'>
        <h3 className='text-lg font-semibold break-words'>{name}</h3>
        <p className='text-sm text-muted-foreground'>
          {formatValue('status', previous?.outcome ?? 'AWAITING_REVIEW')}
        </p>
        <dl className='mt-3 grid gap-3 sm:grid-cols-2 text-sm'>
          {['brand', 'variant', 'mrp_paise', 'sku_code'].map((key) => (
            <div key={key}>
              <dt className='text-muted-foreground'>{label(key)}</dt>
              <dd className='font-medium break-words'>{formatValue(key, product[key])}</dd>
            </div>
          ))}
        </dl>
        {!!Object.keys(declarations).length && (
          <details className='mt-3'>
            <summary className='cursor-pointer text-sm font-semibold'>
              Read label declarations
            </summary>
            <dl className='mt-3 grid gap-3 text-sm'>
              {Object.entries(declarations).map(([key, value]) => (
                <div key={key}>
                  <dt className='text-muted-foreground'>{label(key)}</dt>
                  <dd className='break-words'>
                    {typeof value === 'object' &&
                    value !== null &&
                    formatValue(key, value) === 'View details'
                      ? JSON.stringify(value)
                      : formatValue(key, value)}
                  </dd>
                </div>
              ))}
            </dl>
          </details>
        )}
      </section>
      {finalDataDecision ? (
        <p role='status'>
          This product version already has a final data decision. Open a new version to make
          material changes.
        </p>
      ) : (
        <>
          <fieldset className='grid gap-2'>
            <legend className='mb-2 font-semibold'>1. Choose your decision</legend>
            <div className='grid gap-2 sm:grid-cols-2'>
              {actions.map((choice) => (
                <label
                  key={choice}
                  className={
                    'flex min-h-12 cursor-pointer items-center gap-3 rounded-lg border p-3 text-sm font-medium ' +
                    (action === choice ? 'border-primary bg-primary/5' : '')
                  }
                >
                  <input
                    type='radio'
                    name='decision-choice'
                    className='size-4 accent-primary'
                    checked={action === choice}
                    onChange={() => {
                      setAction(choice);
                      setChecks([]);
                      setReason('');
                    }}
                  />
                  {decisionName(choice)}
                </label>
              ))}
            </div>
          </fieldset>
          <fieldset className='grid gap-3'>
            <legend className='mb-2 font-semibold'>2. Review and select supporting photos</legend>
            <p className='text-sm text-muted-foreground'>
              {approval
                ? 'Approval needs both a label/back photo and a front/product image.'
                : canReuse
                  ? 'For an initial authenticity review, use the existing front and back photos from the same submitted receiving record, or add dedicated authenticity evidence.'
                  : 'This is a repeat authenticity review. Select dedicated authenticity evidence; a prior hold or rejection requires fresh evidence.'}{' '}
              Select only evidence you have reviewed.
            </p>
            {positive && (
              <div className='grid gap-2 rounded-lg border p-3 text-sm' aria-live='polite'>
                {requirements.map((requirement) => {
                  const complete = !missing.includes(requirement);
                  const available = availableFor(requirement.kinds);
                  return (
                    <div
                      key={requirement.upload}
                      className='flex flex-wrap items-center justify-between gap-2'
                    >
                      <span className='font-medium'>
                        {!approval && reuseAvailable
                          ? 'Existing receiving photos can be reused'
                          : requirement.name}
                      </span>
                      <span
                        className={
                          complete ? 'font-medium text-foreground' : 'font-medium text-destructive'
                        }
                      >
                        {complete
                          ? 'Selected ✓'
                          : available
                            ? 'Not selected'
                            : evidencePending
                              ? 'Checking…'
                              : 'Missing photo'}
                      </span>
                      {!available && !evidencePending && (
                        <Button
                          type='button'
                          size='sm'
                          variant='outline'
                          disabled={uploading || !!file}
                          onClick={() => {
                            setCategory(requirement.upload);
                            document.getElementById('review-evidence-file')?.click();
                          }}
                        >
                          Add {requirement.name.toLowerCase()}
                        </Button>
                      )}
                    </div>
                  );
                })}
              </div>
            )}
            {evidencePending && (
              <p role='status' className='text-sm'>
                Finding Receiver photos…
              </p>
            )}
            {evidenceError && (
              <div role='alert' className='text-sm'>
                Receiver photos could not be loaded.{' '}
                <Button type='button' variant='outline' onClick={onRetry}>
                  Retry
                </Button>
              </div>
            )}
            {!options.length && !evidencePending && (
              <p className='text-sm text-muted-foreground'>
                No supporting photos found. Add the required evidence below.
              </p>
            )}
            <div className='grid gap-2 sm:grid-cols-2'>
              {options.map((entry, index) => (
                <div key={entry.id} className='rounded-lg border p-2 grid gap-2'>
                  <a
                    href={evidenceUrl(store, entry.id)}
                    target='_blank'
                    rel='noopener noreferrer'
                    className='block text-sm text-primary underline'
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={evidenceUrl(store, entry.id)}
                      alt={label(entry.category) + ' evidence ' + (index + 1)}
                      className='h-44 w-full rounded bg-muted object-contain'
                      loading='lazy'
                    />
                    Open evidence {index + 1}
                  </a>
                  <label className='flex min-h-10 cursor-pointer items-center gap-2 text-sm'>
                    <input
                      className='size-4 accent-primary'
                      type='checkbox'
                      checked={selected.includes(entry.id)}
                      disabled={!selected.includes(entry.id) && selected.length >= 20}
                      onChange={(event) => {
                        setSelected((old) =>
                          event.target.checked
                            ? [...old, entry.id]
                            : old.filter((id) => id !== entry.id)
                        );
                        setChecks([]);
                      }}
                    />
                    {label(entry.category.toLowerCase())}
                  </label>
                </div>
              ))}
            </div>
            <section className='rounded-lg border p-3' aria-label='Add supporting photo'>
              <h3 className='font-medium'>
                {missingPhoto ? 'Add missing photo: ' + missingPhoto.name : 'Add supporting photo'}
              </h3>
              <div className='mt-3 grid gap-3'>
                <Label htmlFor='review-evidence-category'>Photo type</Label>
                <select
                  id='review-evidence-category'
                  value={category}
                  disabled={uploading}
                  onChange={(e) => {
                    setCategory(e.target.value);
                    setUploadKey(crypto.randomUUID());
                  }}
                  className='min-h-11 rounded-md border bg-background px-3'
                >
                  {['LABEL', 'PRODUCT_IMAGE', 'PRODUCT'].map((kind) => (
                    <option key={kind} value={kind}>
                      {kind === 'PRODUCT'
                        ? 'Product authenticity'
                        : kind === 'LABEL'
                          ? 'Packaging label'
                          : 'Front product image'}
                    </option>
                  ))}
                </select>
                <Label htmlFor='review-evidence-file'>Choose JPEG or PNG (up to 8 MiB)</Label>
                <input
                  id='review-evidence-file'
                  key={uploaded.length}
                  type='file'
                  accept='image/jpeg,image/png'
                  disabled={uploading}
                  onChange={(e) => {
                    const f = e.target.files?.[0] ?? null;
                    const valid =
                      f &&
                      f.size > 0 &&
                      f.size <= maxPhotoBytes &&
                      ['image/jpeg', 'image/png'].includes(f.type);
                    setFile(valid ? f : null);
                    setProblem(
                      f && !valid ? 'Choose a non-empty JPEG or PNG photo up to 8 MiB.' : ''
                    );
                    setUploadKey(valid ? crypto.randomUUID() : '');
                    if (!valid) e.target.value = '';
                  }}
                />
                <Button
                  type='button'
                  variant='outline'
                  disabled={!file || uploading}
                  onClick={upload}
                >
                  {uploading ? 'Uploading…' : 'Upload supporting photo'}
                </Button>
                {file ? (
                  <div className='flex flex-wrap items-center gap-2'>
                    <p className='text-sm break-words flex-1'>Selected file: {file.name}</p>
                    <Button
                      type='button'
                      variant='ghost'
                      disabled={uploading}
                      onClick={() => {
                        setFile(null);
                        setUploadKey('');
                        const input = document.getElementById(
                          'review-evidence-file'
                        ) as HTMLInputElement | null;
                        if (input) input.value = '';
                      }}
                    >
                      Clear file
                    </Button>
                  </div>
                ) : (
                  <p className='text-xs text-muted-foreground'>
                    Choose a photo first to enable Upload. No extra photo is needed if the existing
                    evidence meets the requirement.
                  </p>
                )}
                {uploaded.length > 0 && (
                  <p role='status' className='text-sm'>
                    Photo uploaded. Review and select it above, then complete the verification
                    checkboxes.
                  </p>
                )}
                {problem && (
                  <p role='alert' className='text-destructive text-sm'>
                    {problem}
                  </p>
                )}
              </div>
            </section>
          </fieldset>
          {action && (
            <section className='grid gap-3'>
              <h3 className='font-semibold'>3. Confirm your review</h3>
              {positive &&
                checklist.map((item) => (
                  <label
                    key={item}
                    className='flex min-h-11 items-start gap-3 rounded-lg border p-3 text-sm cursor-pointer'
                  >
                    <input
                      type='checkbox'
                      className='mt-0.5 size-4 accent-primary'
                      checked={checks.includes(item)}
                      onChange={(e) =>
                        setChecks((old) =>
                          e.target.checked ? [...old, item] : old.filter((v) => v !== item)
                        )
                      }
                    />
                    {item}
                  </label>
                ))}
              <Label htmlFor='review-reason'>
                {positive ? 'Additional note (optional)' : 'Reason for this decision (required)'}
              </Label>
              <Textarea
                id='review-reason'
                value={reason}
                onChange={(e) => setReason(e.target.value)}
                maxLength={500}
                required={!positive}
                placeholder={positive ? 'Add a note if needed' : 'Explain what needs attention'}
              />
              {remaining.length > 0 && (
                <div role='status' className='rounded-lg border border-destructive/40 p-3 text-sm'>
                  <p className='font-semibold'>Before you can continue</p>
                  <ul className='mt-2 list-disc space-y-1 pl-5'>
                    {remaining.map((item) => (
                      <li key={item}>{item}</li>
                    ))}
                  </ul>
                </div>
              )}
              <Button type='submit' disabled={!ready} className='min-h-11 w-full'>
                {decisionName(action)} — review decision
              </Button>
              <p className='text-xs text-muted-foreground'>
                Your decision is recorded with your account. Product approval alone does not release
                stock or publish the product.
              </p>
            </section>
          )}
        </>
      )}
    </form>
  );
}

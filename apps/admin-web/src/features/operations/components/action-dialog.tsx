'use client';

import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import type { ActionField, ActionForm } from '@/features/operations/api/contract';
import type { Store } from '@/features/operations/api/session';
import {
  GatewayError,
  formatValue,
  label,
  operationUrl,
  operationsRequest,
  type RecordRow
} from '@/features/operations/api/service';
import { useQueryClient } from '@tanstack/react-query';
import { useState, type SubmitEvent } from 'react';
import { isMoneyField, parseRupees, rupeeInput, moneyLabel } from '@/features/operations/api/money';
import { ComboDraft } from './combo-draft';
import { actionNote, reasonOptions } from './action-guidance';
import { StructuredField } from './structured-field';
import { hasLookup, LookupField } from './lookup-field';
import { ProductDecisionFields, decisionName, isProductDecision } from './product-decision-fields';

function initial(field: ActionField, row: RecordRow | null, path: string) {
  if (!row) return field.initial ?? '';
  if (field.key === 'active' && typeof row.is_active === 'boolean') return String(!row.is_active);
  if (field.key === 'expected_active' && typeof row.is_active === 'boolean')
    return String(row.is_active);
  if (field.key === 'status' && ['ACTIVE', 'SUSPENDED', 'DISABLED'].includes(String(row.status)))
    return '';
  if (field.key === 'expected_decision_id') {
    const decision = path.includes('/approval/') ? row.approval : row.authenticity;
    if (decision && typeof decision === 'object' && 'decision_id' in decision)
      return String(decision.decision_id);
  }
  const value =
    row[field.key] ??
    (field.key === 'expected_status' ? row.status : undefined) ??
    (field.key === 'version_id' || field.key === 'base_id'
      ? row.product_version_id
      : field.key === 'expected_revision'
        ? (row.listing_revision ?? row.order_revision ?? row.revision)
        : field.location === 'path' &&
            [
              'order_id',
              'task_id',
              'case_id',
              'attempt_id',
              'user_id',
              'lot_id',
              'run_id',
              'exception_id',
              'request_id',
              'session_id',
              'draft_id',
              'target_store_id',
              'settlement_id',
              'closure_id',
              'event_id'
            ].includes(field.key)
          ? row.id
          : undefined);
  return typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean'
    ? String(value)
    : (field.initial ?? '');
}

interface Command {
  url: string;
  body: string | FormData;
  values: Record<string, unknown>;
  key: string;
}

function structuredValue(field: ActionField, value: unknown): unknown {
  if (field.item && Array.isArray(value)) {
    const item = field.item;
    return value.map((entry) => structuredValue(item, entry));
  }
  if (field.children && typeof value === 'object' && value !== null) {
    const byName = value as Record<string, unknown>;
    return Object.fromEntries(
      field.children
        .filter((child) => child.key in byName)
        .map((child) => [child.key, structuredValue(child, byName[child.key])])
    );
  }
  if (
    isMoneyField(field.key) &&
    value !== null &&
    (!Number.isSafeInteger(value) || Number(value) < 0)
  )
    throw new Error(moneyLabel(field.key) + ' must be a valid rupee amount.');
  if (field.type === 'object' && typeof value === 'string') {
    try {
      const parsed: unknown = JSON.parse(value);
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) return parsed;
    } catch {
      // The form reports the field whose JSON could not be read.
    }
    throw new Error(field.label + ' requires a valid object.');
  }
  return value;
}

function reviewValue(key: string, value: unknown): string {
  if (Array.isArray(value)) return value.map((v) => reviewValue(key, v)).join('; ');
  if (value && typeof value === 'object')
    return Object.entries(value)
      .map(([k, v]) => (isMoneyField(k) ? moneyLabel(k) : label(k)) + ': ' + reviewValue(k, v))
      .join(' / ');
  return formatValue(key, value);
}

export function commandFor(form: ActionForm, input: FormData, store?: string): Command {
  const params: Record<string, string> = {};
  const payload: Record<string, unknown> = {};
  const files = new FormData();
  for (const field of form.fields) {
    const entry = input.get(field.key);
    if (entry instanceof File) {
      if (!entry.size || entry.size > 4 * 1024 * 1024)
        throw new Error('Select an image up to 4 MiB.');
      files.set(field.key, entry);
      payload[field.key] = entry.name;
      continue;
    }
    const value = String(entry ?? '').trim() ||
      (field.key === 'reason' && !field.choices ? actionNote(form.path) : '');
    if (field.location === 'path') {
      params[field.key] = value;
      continue;
    }
    if (form.multipart) files.set(field.key, value);
    if (!value) {
      if (field.nullable && field.required) payload[field.key] = null;
      continue;
    }
    if (['integer', 'number'].includes(field.type)) {
      const currency = isMoneyField(field.key);
      const number = currency ? parseRupees(value) : Number(value);
      if (number === null) throw new Error('Enter a rupee amount with up to two decimal places.');
      if (!Number.isFinite(number) || (field.type === 'integer' && !Number.isSafeInteger(number))) {
        throw new Error(field.label + ' requires a valid number.');
      }
      payload[field.key] = number;
    } else if (field.type === 'boolean') {
      payload[field.key] = value === 'true';
    } else if (field.type === 'date-time') {
      const selected = new Date(value);
      if (Number.isNaN(selected.getTime()))
        throw new Error(field.label + ' requires a valid time.');
      payload[field.key] = selected.toISOString();
    } else if (['array', 'object'].includes(field.type)) {
      let parsed: unknown;
      try {
        parsed = JSON.parse(value);
      } catch {
        throw new Error(field.label + ' requires valid JSON.');
      }
      if (
        field.type === 'array'
          ? !Array.isArray(parsed)
          : !parsed || typeof parsed !== 'object' || Array.isArray(parsed)
      ) {
        throw new Error(field.label + ' requires a JSON ' + field.type + '.');
      }
      payload[field.key] = structuredValue(field, parsed);
    } else {
      payload[field.key] = value;
    }
  }
  return {
    url: operationUrl(form.path, store, params),
    body: form.multipart ? files : JSON.stringify(payload),
    values: { ...params, ...payload },
    key: crypto.randomUUID()
  };
}

export function ActionDialog({
  form,
  record,
  store,
  stores,
  onClose,
  onComplete,
  reloadRecord
}: {
  form: ActionForm;
  record: RecordRow | null;
  store?: string;
  stores: Store[];
  onClose: () => void;
  onComplete: () => void;
  reloadRecord: () => Promise<RecordRow | null>;
}) {
  const [command, setCommand] = useState<Command | null>(null);
  const pricing = form.path.includes('/manager/prices/');
  const [pending, setPending] = useState(false);
  const [problem, setProblem] = useState('');
  const [revisionConflict, setRevisionConflict] = useState('');
  const [freshRecord, setFreshRecord] = useState<RecordRow | null>(null);
  const [enrollment, setEnrollment] = useState<{
    enrollment_code: string;
    expires_at: string;
  } | null>(null);
  const cache = useQueryClient();
  const combo = form.path.endsWith('/combo-recipes');
  const guided = isProductDecision(form.path) && !!record && !!store;

  function review(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    setProblem('');
    try {
      setCommand(commandFor(form, new FormData(event.currentTarget), store));
    } catch (error) {
      setProblem((error as Error).message);
    }
  }

  async function confirm() {
    if (!command || pending || revisionConflict) return;
    setPending(true);
    setProblem('');
    try {
      const result = await operationsRequest(command.url, {
        method: form.method,
        headers: {
          ...(form.multipart ? {} : { 'Content-Type': 'application/json' }),
          'Idempotency-Key': command.key
        },
        body: command.body
      });
      void cache.invalidateQueries({ queryKey: ['operations'] });
      void cache.invalidateQueries({ queryKey: ['overview'] });
      const offer = result as { enrollment_code?: string; expires_at?: string } | null;
      if (offer?.enrollment_code && offer.expires_at)
        setEnrollment({ enrollment_code: offer.enrollment_code, expires_at: offer.expires_at });
      else onComplete();
    } catch (error) {
      if (
        error instanceof GatewayError &&
        error.status === 409 &&
        /REVISION|STALE|STATUS_CHANGED|EXPECTED.*DECISION/.test(error.code ?? '')
      ) {
        setRevisionConflict(error.message);
        try {
          setFreshRecord(await reloadRecord());
          setProblem('The record changed. Review its current state and confirm a new decision.');
        } catch {
          setProblem('The record changed. The updated state is temporarily unavailable.');
        }
      } else if (error instanceof GatewayError && error.status < 500) {
        setCommand(null);
        setProblem([error.message, ...error.reasons].join(' · '));
      } else {
        setProblem('The result is uncertain. Retry sends the same operation and request key.');
      }
    } finally {
      setPending(false);
    }
  }

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open && !pending) {
          if (enrollment) onComplete();
          else onClose();
        }
      }}
    >
      <DialogContent
        className={
          guided || combo
            ? 'max-h-[90dvh] overflow-y-auto sm:max-w-3xl'
            : 'max-h-[90dvh] overflow-y-auto sm:max-w-xl'
        }
        showCloseButton={!pending}
      >
        <DialogTitle>
          {guided
            ? form.path.includes('/approval/')
              ? 'Review product data'
              : 'Check product authenticity'
            : form.path.endsWith('/payout-evidence') ? 'Record payout' : form.title}
        </DialogTitle>
        <DialogDescription className={form.path.endsWith('/payout-evidence') ? '' : 'sr-only'}>
          {form.path.endsWith('/payout-evidence')
            ? 'Record a completed payment only. This does not send money.'
            : command
            ? 'Check the change before saving.'
            : guided
              ? 'Review the product, select supporting evidence and confirm your decision.'
              : 'Complete the required fields.'}
        </DialogDescription>
        {problem && (
          <p
            role='alert'
            className='text-destructive border-destructive/20 bg-destructive/5 rounded-lg border p-3'
          >
            {problem}
          </p>
        )}
        {enrollment ? (
          <div className='grid gap-3'>
            <p>
              Give this one-time code to the staff member through an approved private channel. They
              enter it on the Staff enrollment page.
            </p>
            <p>Expires {new Date(enrollment.expires_at).toLocaleString()}.</p>
            <output className='bg-muted rounded-md p-3 font-mono break-all'>
              {enrollment.enrollment_code}
            </output>
            <Button onClick={onComplete}>Done</Button>
          </div>
        ) : revisionConflict ? (
          <div className='grid gap-4'>
            <p>{revisionConflict}</p>
            {freshRecord ? (
              <>
                <dl className='grid gap-2 break-words' aria-label='Updated record'>
                  {Object.entries(freshRecord)
                    .filter(([, value]) => typeof value !== 'object')
                    .map(([key, value]) => (
                      <div key={key}>
                        <dt className='text-muted-foreground'>
                          {isMoneyField(key) ? moneyLabel(key) : label(key)}
                        </dt>
                        <dd>{formatValue(key, value)}</dd>
                      </div>
                    ))}
                </dl>
                <Button
                  onClick={() => {
                    setCommand(null);
                    setProblem('');
                    setRevisionConflict('');
                  }}
                >
                  Review updated record
                </Button>
              </>
            ) : (
              <Button onClick={onClose}>Back to records</Button>
            )}
          </div>
        ) : combo ? (
          store ? (
            <>
              <ComboDraft key={store} store={store} locked={!!command} review={review} />
              {command && (
                <div className='flex justify-end gap-2'>
                  <Button variant='outline' disabled={pending || !!problem} onClick={() => setCommand(null)}>
                    Edit draft
                  </Button>
                  <Button onClick={confirm} disabled={pending}>
                    {pending ? 'Saving…' : problem ? 'Retry same request' : 'Save combo draft'}
                  </Button>
                </div>
              )}
            </>
          ) : (
            <p>Select a store to create a combo.</p>
          )
        ) : command ? (
          <div className='grid gap-4'>
            <dl className='bg-muted/30 grid gap-3 rounded-lg border p-4 break-words sm:grid-cols-2'>
              {record && (
                <div className='sm:col-span-2 font-semibold'>
                  {String(
                    record.name ?? record.public_ref ?? record.display_name ?? 'Selected record'
                  )}
                </div>
              )}
              {Object.entries(command.values)
                .filter(([key]) => !['expected_revision', 'expected_decision_id'].includes(key))
                .map(([key, value]) => (
                  <div key={key}>
                    <dt className='text-muted-foreground text-sm'>
                      {isMoneyField(key) ? moneyLabel(key) : label(key)}
                    </dt>
                    <dd>
                      {guided && key === 'evidence_ids' && Array.isArray(value)
                        ? value.length + ' selected photos'
                        : key === 'action'
                          ? decisionName(String(value))
                          : reviewValue(key, value)}
                    </dd>
                  </div>
                ))}
            </dl>
            <Button
              onClick={confirm}
              disabled={pending}
              className='w-full sm:w-auto sm:justify-self-end'
            >
              {pending
                ? 'Submitting…'
                : problem
                  ? 'Retry same request'
                  : guided
                    ? 'Confirm ' + decisionName(String(command.values.action)).toLowerCase()
                    : pricing ? 'Save price ' + formatValue('price_paise', command.values.price_paise)
                    : form.path.endsWith('/payout-evidence') ? 'Confirm payout recorded'
                    : form.path.endsWith('/refund') ? 'Approve refund ' + formatValue('amount_paise', command.values.amount_paise)
                    : 'Confirm'}
            </Button>
          </div>
        ) : guided && record && store ? (
          <ProductDecisionFields
            form={form}
            record={freshRecord ?? record}
            store={store}
            onReview={review}
          />
        ) : (
          <form className='grid gap-4' onSubmit={review}>
            {form.fields.map((field) => {
              const id = 'operation-' + field.location + '-' + field.key;
              if (field.key === 'replace_price_id') return null;
              if (field.key === 'reason' && !field.choices && actionNote(form.path)) {
                return <details key={id} className='text-sm'>
                  <summary className='cursor-pointer font-medium text-primary'>Add a note</summary>
                  <Textarea name='reason' aria-label='Optional note' rows={2} className='mt-2'
                    placeholder={actionNote(form.path)} />
                </details>;
              }
              const original = initial(field, freshRecord ?? record, form.path);
              let value =
                isMoneyField(field.key) && original !== ''
                  ? rupeeInput(Number(original))
                  : original;
              if (field.type === 'date-time' && original) {
                const timestamp = new Date(original);
                if (!Number.isNaN(timestamp.getTime()))
                  value = new Date(timestamp.getTime() - timestamp.getTimezoneOffset() * 60000)
                    .toISOString()
                    .slice(0, 16);
              }
              if (
                field.key === 'reason' &&
                form.path.endsWith('/support-cases/{case_id}/refund') &&
                record?.category
              ) {
                return (
                  <input key={id} type='hidden' name='reason'
                    value={'Refund approved for ' + String(record.category).toLowerCase().replaceAll('_', ' ')} />
                );
              }
              if (
                record &&
                original &&
                ((field.location === 'path' && field.key !== 'action') ||
                  field.key === 'expected_revision' ||
                  field.key === 'expected_decision_id')
              ) {
                return <input key={id} type='hidden' name={field.key} value={original} />;
              }
              if (field.key === 'action' && (form.fixedAction || field.choices?.length === 1))
                return (
                  <input
                    key={id}
                    type='hidden'
                    name={field.key}
                    value={form.fixedAction ?? String(field.choices?.[0])}
                  />
                );
              const required = field.required && !field.nullable;
              const choices =
                field.choices ?? (field.type === 'boolean' ? ['true', 'false'] : undefined);
              const options =
                field.key === 'store_id'
                  ? stores
                      .filter((item) => item.is_active)
                      .map((item) => ({ value: item.id, label: item.name }))
                  : field.key === 'assignment_id' && Array.isArray(record?.roles)
                    ? (
                        record.roles as { id: string; role_code: string; store_id: string | null }[]
                      ).map((grant) => ({
                        value: grant.id,
                        label:
                          grant.role_code +
                          ' · ' +
                          (stores.find((item) => item.id === grant.store_id)?.name ??
                            grant.store_id ??
                            'Global')
                      }))
                    : choices?.map((option) => ({
                        value: String(option),
                        label:
                          field.key === 'action'
                            ? decisionName(String(option))
                            : formatValue(field.key, option)
                      }));
              return (
                <div key={id} className='grid gap-2'>
                  {!field.children && !field.item && (
                    <Label htmlFor={id} className='capitalize'>
                      {isMoneyField(field.key) ? moneyLabel(field.key) : label(field.key)}
                    </Label>
                  )}
                  {field.key === 'payout_reference' ? (
                    <input id={id} name={field.key} required pattern='[A-Za-z0-9_\-]{8,96}'
                      className='h-10 rounded-md border bg-background px-3'
                      placeholder='Transaction ID or cash receipt number'
                      title='Use 8 to 96 letters, numbers, hyphens or underscores' />
                  ) : field.children || field.item ? (
                    <StructuredField id={id} field={field} store={store} />
                  ) : options ? (
                    <select
                      id={id}
                      name={field.key}
                      required={required}
                      defaultValue={value || (field.key === 'store_id' ? store : '')}
                      className='bg-background h-9 rounded-md border px-2'
                    >
                      <option value=''>Choose an option</option>
                      {options.map((option) => (
                        <option key={option.value} value={option.value}>
                          {option.label}
                        </option>
                      ))}
                    </select>
                  ) : field.location === 'body' && hasLookup(field.key, store) ? (
                    <LookupField
                      field={field.key}
                      id={id}
                      store={store}
                      value={value}
                      required={required}
                    />
                  ) : field.key === 'reason' && reasonOptions(form.path).length ? (
                    <>
                      <Input id={id} list={id + '-options'} name={field.key}
                        required={required} placeholder='Choose or type a reason' />
                      <datalist id={id + '-options'}>
                        {reasonOptions(form.path).map(option => <option key={option} value={option}>{option}</option>)}
                      </datalist>
                    </>
                  ) : ['reason', 'message', 'review_reason', 'decision_reason'].includes(
                      field.key
                    ) ? (
                    <Textarea
                      id={id}
                      name={field.key}
                      defaultValue={field.key.includes('reason') ? '' : value}
                      required={required}
                      rows={2}
                      placeholder={
                        field.key === 'message' ? 'Write the message' : 'Explain the decision'
                      }
                    />
                  ) : field.type === 'binary' ? (
                    <Input
                      id={id}
                      name={field.key}
                      type='file'
                      accept='image/jpeg,image/png,image/webp'
                      required={required}
                    />
                  ) : ['array', 'object'].includes(field.type) ? (
                    <Textarea
                      id={id}
                      name={field.key}
                      defaultValue={value}
                      required={required}
                      readOnly={field.location === 'path' && field.key !== 'action' && !!value}
                      placeholder={field.type === 'array' ? '[]' : '{}'}
                    />
                  ) : (
                    <Input
                      id={id}
                      name={field.key}
                      defaultValue={value}
                      required={required}
                      inputMode={isMoneyField(field.key) ? 'decimal' : undefined}
                      type={
                        isMoneyField(field.key)
                          ? 'text'
                          : field.type === 'date'
                            ? 'date'
                            : field.type === 'date-time'
                              ? 'datetime-local'
                              : ['integer', 'number'].includes(field.type)
                                ? 'number'
                                : 'text'
                      }
                      step={
                        field.key.endsWith('_paise')
                          ? '0.01'
                          : field.type === 'number'
                            ? 'any'
                            : undefined
                      }
                    />
                  )}
                </div>
              );
            })}
            {form.fields.some((field) => field.type === 'date-time') && (
              <p className='text-muted-foreground text-xs'>
                Times on this form use your device time zone.
              </p>
            )}
            <Button type='submit' className='w-full sm:w-auto sm:justify-self-end'>
              Review
            </Button>
          </form>
        )}
      </DialogContent>
    </Dialog>
  );
}

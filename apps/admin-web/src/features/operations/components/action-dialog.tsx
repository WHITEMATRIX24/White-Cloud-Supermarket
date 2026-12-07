'use client';

import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import type { ActionField, ActionForm } from '@/features/operations/api/contract';
import {
  GatewayError,
  operationUrl,
  operationsRequest,
  type RecordRow
} from '@/features/operations/api/service';
import { useQueryClient } from '@tanstack/react-query';
import { useState, type SubmitEvent } from 'react';

function initial(field: ActionField, row: RecordRow | null) {
  if (!row) return field.initial ?? '';
  const value =
    row[field.key] ??
    (field.key === 'version_id' || field.key === 'base_id'
      ? row.product_version_id
      : field.key === 'expected_revision'
        ? (row.listing_revision ?? row.order_revision ?? row.revision)
        : field.location === 'path' && field.key !== 'action'
          ? row.id
          : undefined);
  return typeof value === 'string' || typeof value === 'number'
    ? String(value)
    : (field.initial ?? '');
}

interface Command {
  url: string;
  body: string | FormData;
  values: Record<string, unknown>;
  key: string;
}

function commandFor(form: ActionForm, input: FormData, store?: string): Command {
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
    const value = String(entry ?? '').trim();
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
      const number = Number(value);
      if (!Number.isFinite(number) || (field.type === 'integer' && !Number.isSafeInteger(number))) {
        throw new Error(field.label + ' requires a valid number.');
      }
      payload[field.key] = number;
    } else if (field.type === 'boolean') {
      payload[field.key] = value === 'true';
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
      payload[field.key] = parsed;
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
  onClose,
  onComplete
}: {
  form: ActionForm;
  record: RecordRow | null;
  store?: string;
  onClose: () => void;
  onComplete: () => void;
}) {
  const [command, setCommand] = useState<Command | null>(null);
  const [pending, setPending] = useState(false);
  const [problem, setProblem] = useState('');
  const [revisionConflict, setRevisionConflict] = useState(false);
  const cache = useQueryClient();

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
      await operationsRequest(command.url, {
        method: form.method,
        headers: {
          ...(form.multipart ? {} : { 'Content-Type': 'application/json' }),
          'Idempotency-Key': command.key
        },
        body: command.body
      });
      void cache.invalidateQueries({ queryKey: ['operations'] });
      void cache.invalidateQueries({ queryKey: ['overview'] });
      onComplete();
    } catch (error) {
      if (error instanceof GatewayError && error.status === 409) {
        setRevisionConflict(true);
        void cache.invalidateQueries({ queryKey: ['operations'] });
        setProblem(
          error.message +
            ' Close this dialog and refresh the record before submitting another decision.'
        );
      } else if (error instanceof GatewayError && error.status < 500) {
        setCommand(null);
        setProblem(error.message);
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
        if (!open && !pending) onClose();
      }}
    >
      <DialogContent
        className='max-h-[90dvh] overflow-y-auto sm:max-w-xl'
        showCloseButton={!pending}
      >
        <DialogTitle>{form.title}</DialogTitle>
        <DialogDescription>
          {command
            ? 'Confirm the exact request below.'
            : 'Complete the fields for this operation and review before submitting.'}
        </DialogDescription>
        {problem && (
          <p role='alert' className='text-destructive'>
            {problem}
          </p>
        )}
        {command ? (
          <div className='grid gap-4'>
            <dl className='grid gap-2 break-words'>
              {Object.entries(command.values).map(([key, value]) => (
                <div key={key}>
                  <dt className='text-muted-foreground'>{key.replaceAll('_', ' ')}</dt>
                  <dd>{typeof value === 'string' ? value : JSON.stringify(value)}</dd>
                </div>
              ))}
            </dl>
            <Button onClick={confirm} disabled={pending || revisionConflict}>
              {pending ? 'Submitting…' : problem ? 'Retry same request' : 'Confirm operation'}
            </Button>
          </div>
        ) : (
          <form className='grid gap-4' onSubmit={review}>
            {form.fields.map((field) => {
              const id = 'operation-' + field.location + '-' + field.key;
              const value = initial(field, record);
              const required = field.required && !field.nullable;
              const choices =
                field.choices ?? (field.type === 'boolean' ? ['true', 'false'] : undefined);
              return (
                <div key={id} className='grid gap-2'>
                  <Label htmlFor={id} className='capitalize'>
                    {field.label}
                  </Label>
                  {choices ? (
                    <select
                      id={id}
                      name={field.key}
                      required={required}
                      defaultValue={value}
                      className='bg-background h-9 rounded-md border px-2'
                    >
                      {!value && <option value=''>Choose an option</option>}
                      {choices.map((option) => (
                        <option key={String(option)} value={String(option)}>
                          {String(option)}
                        </option>
                      ))}
                    </select>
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
                      placeholder={field.type === 'array' ? '[]' : '{}'}
                    />
                  ) : (
                    <Input
                      id={id}
                      name={field.key}
                      defaultValue={value}
                      required={required}
                      type={
                        field.type === 'date'
                          ? 'date'
                          : ['integer', 'number'].includes(field.type)
                            ? 'number'
                            : 'text'
                      }
                      step={field.type === 'number' ? 'any' : undefined}
                      placeholder={
                        field.type === 'date-time' ? '2027-01-01T09:00:00+05:30' : undefined
                      }
                    />
                  )}
                </div>
              );
            })}
            <Button type='submit'>Review operation</Button>
          </form>
        )}
      </DialogContent>
    </Dialog>
  );
}

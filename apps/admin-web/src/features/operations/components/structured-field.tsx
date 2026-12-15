'use client';

import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import type { ActionField } from '@/features/operations/api/contract';
import { useId, useState } from 'react';
import { isMoneyField, parseRupees, rupeeInput, moneyLabel } from '@/features/operations/api/money';
import { hasLookup, LookupField } from './lookup-field';

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

function defaultValue(field: ActionField): unknown {
  if (field.type === 'array') return [];
  if (field.children)
    return Object.fromEntries(
      field.children
        .filter((child) => child.initial !== undefined)
        .map((child) => [child.key, defaultValue(child)])
    );
  if (field.initial === undefined) return undefined;
  if (isMoneyField(field.key)) return rupeeInput(Number(field.initial));
  if (field.type === 'boolean') return field.initial === 'true';
  if (['integer', 'number'].includes(field.type)) return Number(field.initial);
  return field.initial;
}

export function toWire(field: ActionField, value: unknown): unknown {
  if (value === undefined || value === null) return value;
  if (field.item && Array.isArray(value)) return value.map((v) => toWire(field.item!, v));
  if (field.children && typeof value === 'object')
    return Object.fromEntries(
      field.children
        .filter((f) => Object.hasOwn(value, f.key))
        .map((f) => [f.key, toWire(f, (value as Record<string, unknown>)[f.key])])
    );
  if (isMoneyField(field.key)) {
    const amount = parseRupees(String(value));
    return amount === null ? 'INVALID_AMOUNT' : amount;
  }
  return value;
}
export function StructuredField({
  id,
  field,
  store
}: {
  id: string;
  field: ActionField;
  store?: string;
}) {
  const [value, setValue] = useState<unknown>(() =>
    field.required ? defaultValue(field) : undefined
  );
  return (
    <>
      <Editor id={id} field={field} store={store} value={value} onChange={setValue} />
      {value !== undefined && (
        <input type='hidden' name={field.key} value={JSON.stringify(toWire(field, value))} />
      )}
    </>
  );
}

function Editor({
  id,
  field,
  value,
  store,
  onChange
}: {
  id: string;
  field: ActionField;
  value: unknown;
  store?: string;
  onChange: (value: unknown) => void;
}) {
  const options =
    field.key === 'weekday'
      ? weekdayNames.map((label, index) => ({ value: String(index), label }))
      : (field.choices ?? (field.type === 'boolean' ? ['true', 'false'] : [])).map((choice) => ({
          value: String(choice),
          label: String(choice)
        }));
  const listId = useId();
  const [keys, setKeys] = useState<number[]>([]);
  const [sequence, setSequence] = useState(0);
  if (field.item) {
    const item = field.item;
    const rows = Array.isArray(value) ? value : [];
    return (
      <fieldset id={id} className='grid gap-3 rounded-lg border p-3'>
        <legend className='px-1 text-sm font-medium capitalize'>{field.label}</legend>
        {keys.map((key, index) => (
          <div className='grid gap-2 rounded-md border p-3' key={key}>
            <Editor
              id={listId + '-' + key}
              field={item}
              store={store}
              value={rows[index]}
              onChange={(entry) =>
                onChange(rows.map((current, position) => (index === position ? entry : current)))
              }
            />
            <Button
              type='button'
              variant='outline'
              onClick={() => {
                setKeys(keys.filter((current) => current !== key));
                onChange(rows.filter((_, position) => index !== position));
              }}
            >
              Remove {item.label}
            </Button>
          </div>
        ))}
        <Button
          type='button'
          variant='outline'
          disabled={keys.length >= (field.maxItems ?? 100)}
          onClick={() => {
            setKeys([...keys, sequence]);
            setSequence(sequence + 1);
            onChange([...rows, defaultValue(item) ?? '']);
          }}
        >
          Add {item.label}
        </Button>
      </fieldset>
    );
  }
  if (field.children) {
    if (value === undefined && !field.required)
      return (
        <Button type='button' variant='outline' onClick={() => onChange(defaultValue(field))}>
          Specify {field.label}
        </Button>
      );
    const object = (value ?? {}) as Record<string, unknown>;
    return (
      <fieldset id={id} className='grid gap-3 rounded-lg border p-3'>
        <legend className='px-1 text-sm font-medium capitalize'>{field.label}</legend>
        {field.children.map((child) => (
          <Editor
            key={child.key}
            id={id + '-' + child.key}
            field={child}
            store={store}
            value={object[child.key]}
            onChange={(entry) => onChange({ ...object, [child.key]: entry })}
          />
        ))}
      </fieldset>
    );
  }

  const money = isMoneyField(field.key);
  const number = !money && ['number', 'integer'].includes(field.type);
  const clock = /^(opens|closes)_at$/.test(field.key);
  const text = value == null ? '' : String(value);
  const change = (raw: string) =>
    onChange(
      raw === ''
        ? undefined
        : number
          ? Number(raw)
          : field.type === 'boolean'
            ? raw === 'true'
            : raw
    );
  return (
    <div className='grid gap-2'>
      <Label className='capitalize' htmlFor={id}>
        {money ? moneyLabel(field.key) : field.label}
      </Label>
      {options.length ? (
        <select
          id={id}
          className='bg-background h-9 rounded-md border px-2'
          value={text}
          required={field.required && !field.nullable}
          onChange={(event) => change(event.target.value)}
        >
          <option value=''>Choose an option</option>
          {options.map((option) => (
            <option key={option.value} value={option.value}>
              {option.label}
            </option>
          ))}
        </select>
      ) : hasLookup(field.key, store) ? (
        <LookupField
          field={field.key}
          id={id}
          store={store}
          value={text}
          required={field.required && !field.nullable}
          onChange={change}
        />
      ) : field.type === 'object' ? (
        <Textarea
          id={id}
          required={field.required && !field.nullable}
          value={text}
          placeholder='Enter technical key and value data'
          onChange={(event) => change(event.target.value)}
        />
      ) : (
        <Input
          id={id}
          inputMode={money ? 'decimal' : undefined}
          type={
            clock && field.key === 'opens_at'
              ? 'time'
              : number
                ? 'number'
                : field.type === 'date'
                  ? 'date'
                  : 'text'
          }
          pattern={
            money
              ? '[0-9]+(?:[.][0-9]{1,2})?'
              : clock && field.key === 'closes_at'
                ? '([01][0-9]|2[0-3]):[0-5][0-9]|24:00'
                : undefined
          }
          placeholder={clock && field.key === 'closes_at' ? 'HH:MM or 24:00' : undefined}
          step={field.type === 'number' ? 'any' : undefined}
          value={text}
          required={field.required && !field.nullable}
          onChange={(event) => change(event.target.value)}
        />
      )}
    </div>
  );
}

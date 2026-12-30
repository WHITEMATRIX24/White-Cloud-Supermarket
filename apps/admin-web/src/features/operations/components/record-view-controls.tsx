'use client';

import { useState } from 'react';
import { IconLayoutGrid, IconList, IconFilter, IconArrowsSort } from '@tabler/icons-react';
import { Button } from '@/components/ui/button';
import { formatValue, label, type RecordRow } from '@/features/operations/api/service';
import { cn } from '@/lib/utils';

const collator = new Intl.Collator('en', { numeric: true, sensitivity: 'base' });
const facetKeys = [
  'status',
  'state',
  'review_status',
  'expiry_state',
  'kind',
  'cause',
  'category',
  'channel',
  'provider',
  'outcome',
  'is_active',
  'mfa_enrolled',
  'code',
  'original_bin_code',
  'bin_code',
  'reconciliation',
  'safety_blocked',
  'expiry_required',
  'picker',
  'rider_name'
];
const isScalar = (value: unknown): value is string | number | boolean =>
  ['string', 'number', 'boolean'].includes(typeof value);
const dateKey = (key: string) => /(_at|_on|_from|_to|_start|_end)$/.test(key);

export function sortRecords<T extends RecordRow>(
  rows: readonly T[],
  key: string,
  direction: 'asc' | 'desc'
): T[] {
  if (!key) return [...rows];
  return rows.toSorted((a, b) => {
    const x = a[key],
      y = b[key];
    const xEmpty = !isScalar(x) || x === '',
      yEmpty = !isScalar(y) || y === '';
    if (xEmpty || yEmpty) return xEmpty === yEmpty ? 0 : xEmpty ? 1 : -1;
    let order: number;
    if (typeof x === 'number' && typeof y === 'number') order = x - y;
    else if (
      dateKey(key) &&
      typeof x === 'string' &&
      typeof y === 'string' &&
      Number.isFinite(Date.parse(x)) &&
      Number.isFinite(Date.parse(y))
    )
      order = Date.parse(x) - Date.parse(y);
    else order = collator.compare(String(x), String(y));
    return direction === 'asc' ? order : -order;
  });
}

export function filterRecords<T extends RecordRow>(
  rows: readonly T[],
  columns: readonly string[],
  facet: string,
  value: string,
  text: string
): T[] {
  const term = text.trim().toLowerCase();
  return rows.filter(
    (r) =>
      (!facet || !value || String(r[facet]) === value) &&
      (!term ||
        columns.some(
          (k) =>
            formatValue(k, r[k]).toLowerCase().includes(term) ||
            (isScalar(r[k]) && String(r[k]).toLowerCase().includes(term))
        ))
  );
}

export function useRecordView<T extends RecordRow>(
  rows: readonly T[],
  columns: readonly string[],
  defaultCard = false
) {
  const [cardMode, setCardMode] = useState(defaultCard);
  const [sortKey, setSortKey] = useState('');
  const [direction, setDirection] = useState<'asc' | 'desc'>('asc');
  const [facet, setFacet] = useState('');
  const [value, setValue] = useState('');
  const [text, setText] = useState('');
  const sortFields = columns.filter(
    (k) => k !== 'id' && !k.endsWith('_id') && rows.some((r) => isScalar(r[k]))
  );
  const facets = facetKeys.filter((k) => columns.includes(k) && rows.some((r) => isScalar(r[k])));
  const values = [
    ...new Set(rows.flatMap((r) => (isScalar(r[facet]) ? [String(r[facet])] : [])))
  ].toSorted(collator.compare);
  if (value && !values.includes(value)) values.push(value);
  const filtered = filterRecords(rows, columns, facet, value, text);
  return {
    cardMode,
    setCardMode,
    sortKey,
    setSortKey,
    direction,
    setDirection,
    facet,
    setFacet: (key: string) => {
      setFacet(key);
      setValue('');
    },
    value,
    setValue,
    text,
    setText,
    sortFields,
    facets,
    values,
    records: sortRecords(filtered, sortKey, direction),
    total: rows.length,
    reset: () => {
      setSortKey('');
      setDirection('asc');
      setFacet('');
      setValue('');
      setText('');
    }
  };
}

type Controls = ReturnType<typeof useRecordView>;
export function RecordViewControls({
  controls: c,
  paginated = true,
  groupByProduct,
  onGroupingChange
}: {
  controls: Controls;
  paginated?: boolean;
  groupByProduct?: boolean;
  onGroupingChange?: (value: boolean) => void;
}) {
  const fieldClass = 'h-9 max-w-full rounded-md border bg-background px-2 text-sm';
  return (
    <div
      className={cn(
        'flex flex-wrap items-end gap-3',
        groupByProduct === undefined && 'rounded-lg border bg-card p-3'
      )}
    >
      {groupByProduct !== undefined && (
        <div className='grid gap-1'>
          <span className='text-xs font-medium text-muted-foreground'>Group by</span>
          <div
            className='flex rounded-lg border bg-background p-0.5'
            role='group'
            aria-label='Inventory grouping'
          >
            {['Product', 'Batch'].map((name, i) => (
              <Button
                key={name}
                size='sm'
                aria-pressed={groupByProduct === (i === 0)}
                variant={groupByProduct === (i === 0) ? 'default' : 'ghost'}
                onClick={() => {
                  if (groupByProduct !== (i === 0)) onGroupingChange?.(i === 0);
                }}
              >
                {name}
              </Button>
            ))}
          </div>
        </div>
      )}
      <div className='grid gap-1'>
        <span className='text-xs font-medium text-muted-foreground'>View</span>
        <div
          className='flex rounded-lg border bg-background p-0.5'
          role='group'
          aria-label='Record layout'
        >
          <Button
            size='sm'
            variant={c.cardMode ? 'default' : 'ghost'}
            aria-pressed={c.cardMode}
            onClick={() => c.setCardMode(true)}
          >
            <IconLayoutGrid className='size-4' /> Cards
          </Button>
          <Button
            size='sm'
            variant={!c.cardMode ? 'default' : 'ghost'}
            aria-pressed={!c.cardMode}
            onClick={() => c.setCardMode(false)}
          >
            <IconList className='size-4' /> List
          </Button>
        </div>
      </div>
      <details className='min-w-0 rounded-lg border px-3 py-2 text-sm'>
        <summary className='cursor-pointer font-medium'>
          Sort &amp; filter {c.sortKey || c.facet ? '· Active' : ''}
        </summary>
        <div className='mt-3 flex flex-wrap gap-2'>
      <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
        <span className='flex items-center gap-1'>
          <IconArrowsSort className='size-3.5' /> Sort by
        </span>
        <select
          className={fieldClass}
          value={c.sortKey}
          onChange={(e) => c.setSortKey(e.target.value)}
        >
          <option value=''>Default order</option>
          {c.sortKey && !c.sortFields.includes(c.sortKey) && (
            <option value={c.sortKey}>{label(c.sortKey)}</option>
          )}
          {c.sortFields.map((k) => (
            <option key={k} value={k}>
              {label(k)}
            </option>
          ))}
        </select>
      </label>
      {c.sortKey && (
        <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
          Direction
          <select
            className={fieldClass}
            value={c.direction}
            onChange={(e) => c.setDirection(e.target.value === 'desc' ? 'desc' : 'asc')}
          >
            <option value='asc'>Ascending</option>
            <option value='desc'>Descending</option>
          </select>
        </label>
      )}
      {(c.facets.length > 0 || c.facet) && (
        <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
          <span className='flex items-center gap-1'>
            <IconFilter className='size-3.5' /> Filter by
          </span>
          <select
            className={fieldClass}
            value={c.facet}
            onChange={(e) => c.setFacet(e.target.value)}
          >
            <option value=''>All records</option>
            {c.facet && !c.facets.includes(c.facet) && (
              <option value={c.facet}>{label(c.facet)}</option>
            )}
            {c.facets.map((k) => (
              <option key={k} value={k}>
                {label(k)}
              </option>
            ))}
          </select>
        </label>
      )}
      {c.facet && (
        <label className='grid gap-1 text-xs font-medium text-muted-foreground'>
          Value
          <select
            className={fieldClass}
            value={c.value}
            onChange={(e) => c.setValue(e.target.value)}
          >
            <option value=''>Any</option>
            {c.values.map((v) => (
              <option key={v} value={v}>
                {v === 'true' ? 'Yes' : v === 'false' ? 'No' : formatValue(c.facet, v)}
              </option>
            ))}
          </select>
        </label>
      )}
        </div>
      </details>
      <label className='grid min-w-0 gap-1 text-xs font-medium text-muted-foreground'>
        Search {paginated ? 'this page' : 'records'}
        <input
          className={cn(fieldClass, 'w-44')}
          value={c.text}
          onChange={(e) => c.setText(e.target.value)}
          placeholder='Find records'
        />
      </label>
      {(c.sortKey || c.facet || c.text) && (
        <Button variant='ghost' size='sm' onClick={c.reset}>
          Reset filters
        </Button>
      )}
      {!groupByProduct && (
        <p className='basis-full text-xs text-muted-foreground' role='status'>
          {c.records.length} of {c.total} records
          {paginated ? ' on this page' : ''}
        </p>
      )}
    </div>
  );
}

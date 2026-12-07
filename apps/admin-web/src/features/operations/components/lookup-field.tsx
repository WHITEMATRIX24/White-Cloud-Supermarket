'use client';

import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { operationUrl, operationsRequest, rows } from '@/features/operations/api/service';
import { catalogueOptions, staffOptions } from '@/features/operations/api/workspaces';
import { useQuery } from '@tanstack/react-query';
import { useDeferredValue, useState } from 'react';

const choiceSets: Record<string, string> = {
  rider_id: 'riders',
  picker_id: 'pickers',
  category_id: 'categories',
  supplier_id: 'suppliers',
  classification_id: 'tax',
  tax_classification_id: 'tax',
  sku_id: 'skus',
  product_version_id: 'versions',
  legal_entity_id: 'legal-entities',
  service_area_id: 'service-areas'
};

export function hasLookup(key: string, store?: string): boolean {
  return (
    Object.hasOwn(choiceSets, key) &&
    (!!store || ['legal_entity_id', 'service_area_id'].includes(key))
  );
}

export function LookupField({
  id,
  field,
  store,
  value,
  required,
  onChange
}: {
  id: string;
  field: string;
  store?: string;
  value: string;
  required: boolean;
  onChange?: (value: string) => void;
}) {
  const kind = choiceSets[field];
  const global = kind === 'legal-entities' || kind === 'service-areas';
  const path = global
    ? '/v1/admin/platform/' + kind
    : ['riders', 'pickers'].includes(kind)
      ? staffOptions
      : catalogueOptions;
  const [search, setSearch] = useState('');
  const [selection, setSelection] = useState(value);
  const q = useDeferredValue(search.trim());
  const query = useQuery({
    queryKey: ['operations', 'options', store, kind, q],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(path, store, global ? { limit: '200' } : { kind, q, limit: '30' }),
        { signal }
      ),
    retry: false
  });
  const selected = onChange ? value : selection;
  const options = rows(query.data)
    .filter((row) => row.is_active !== false)
    .map((row) => ({
      value: String(row.id),
      label: [row.label ?? row.name, row.detail ?? row.code].filter(Boolean).join(' · ')
    }));
  return (
    <div className='grid gap-2'>
      {!global && (
        <>
          <Label htmlFor={id + '-lookup'} className='sr-only'>
            Search {field.replaceAll('_', ' ')}
          </Label>
          <Input
            id={id + '-lookup'}
            value={search}
            placeholder='Search available records'
            onChange={(event) => setSearch(event.target.value)}
          />
        </>
      )}
      <select
        id={id}
        name={onChange ? undefined : field}
        className='bg-background h-9 rounded-md border px-2'
        value={selected}
        required={required}
        onChange={(event) => {
          if (onChange) onChange(event.target.value);
          else setSelection(event.target.value);
        }}
      >
        <option value=''>{query.isPending ? 'Loading choices…' : 'Choose a record'}</option>
        {selected && !options.some((option) => option.value === selected) && (
          <option value={selected}>{selected}</option>
        )}
        {options.map((option) => (
          <option key={option.value} value={option.value}>
            {option.label}
          </option>
        ))}
      </select>
      {query.isError && (
        <p className='text-destructive text-sm' role='alert'>
          {query.error.message}
        </p>
      )}
    </div>
  );
}

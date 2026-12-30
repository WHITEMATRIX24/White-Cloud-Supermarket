'use client';

import { useEffect, useState, type SubmitEvent } from 'react';
import { useQuery } from '@tanstack/react-query';
import Image from 'next/image';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { operationUrl, operationsRequest, rows } from '../api/service';
import { rupeeInput } from '../api/money';

const prefix = '/v1/manager/stores/{store_id}';
const types = {
  CUSTOM_COMBO: 'Custom combo (includes hampers)',
  PROMOTIONAL_COMBO: 'Buy some, get some free'
};
type Kind = keyof typeof types;
type Product = {
  name: string;
  sku_code: string;
  product_version_id: string;
  product_type: string;
  price_paise: number;
  mrp_paise: number;
  available: number;
  net_quantity: string;
  quantity_unit: string;
};
type Part = Product & { quantity: number; free_quantity: number };
const money = (n: number) => '₹' + rupeeInput(n);
const selectClass = 'h-10 w-full min-w-0 rounded-md border bg-background px-2 text-sm';

function useRead(path: string, store: string, params: Record<string, string>) {
  const url = operationUrl(path, store, params);
  return useQuery({
    queryKey: ['operations', 'combo', url],
    queryFn: ({ signal }) => operationsRequest(url, { signal }),
    staleTime: 30000,
    retry: false,
    refetchOnWindowFocus: false
  });
}

function Photo({ store, product }: { store: string; product: Product }) {
  const media = useRead(prefix + '/products/{version_id}/media', store, {
    version_id: product.product_version_id
  });
  const image = rows(media.data).find((m) => m.state === 'PUBLISHED');
  const [failed, setFailed] = useState(false);
  if (!image || failed)
    return (
      <span
        aria-hidden
        className='grid size-12 shrink-0 place-items-center rounded-lg bg-primary/10 font-semibold text-primary'
      >
        {product.name[0]}
      </span>
    );
  return (
    <Image
      unoptimized
      width={48}
      height={48}
      alt=''
      className='size-12 shrink-0 rounded-lg bg-white object-contain'
      src={operationUrl(prefix + '/media/{media_id}/preview', store, {
        media_id: String(image.id)
      })}
      onError={() => setFailed(true)}
    />
  );
}

function Search({ store, parts, add }: { store: string; parts: Part[]; add: (p: Part) => void }) {
  const [input, setInput] = useState('');
  const [q, setQ] = useState('');
  const [after, setAfter] = useState('');
  useEffect(() => {
    const timer = setTimeout(() => {
      setQ(input.trim());
      setAfter('');
    }, 250);
    return () => clearTimeout(timer);
  }, [input]);
  const result = useRead('/v1/catalogue', store, { q, limit: '6', ...(after ? { after } : {}) });
  const next = (result.data as { next_after?: string } | undefined)?.next_after;
  const products = (rows(result.data) as Product[]).filter(
    (p) => ['STANDARD', 'MANUFACTURER_COMBO'].includes(p.product_type) && p.available > 0
  );
  function choose(product: Product) {
    add({ ...product, quantity: 1, free_quantity: 0 });
    setInput('');
    setAfter('');
  }
  return (
    <section className='grid gap-2'>
      <Input
        type='search'
        aria-label='Find products'
        placeholder='Search products on sale by name'
        value={input}
        maxLength={100}
        onChange={(e) => setInput(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Enter') e.preventDefault();
        }}
      />
      <div className='max-h-52 divide-y overflow-y-auto rounded-xl border' key={q + after}>
        {result.isPending ? (
          'Loading products…'
        ) : result.isError ? (
          <button type='button' onClick={() => result.refetch()}>
            Retry loading products
          </button>
        ) : !products.length ? (
          'No eligible products on this page.'
        ) : (
          products.map((p) => {
            const selected = parts.some((x) => x.sku_code === p.sku_code);
            return (
              <button
                type='button'
                key={p.sku_code}
                className='flex w-full items-center gap-3 p-2 text-left hover:bg-muted disabled:opacity-60'
                disabled={selected}
                onClick={() => choose(p)}
              >
                <Photo store={store} product={p} />
                <span className='flex-1'>
                  {p.name}
                  <small className='block text-muted-foreground'>
                    {Number(p.net_quantity)} {p.quantity_unit} · {money(p.price_paise)} ·{' '}
                    {p.available} available
                  </small>
                </span>
                <span className='font-medium text-primary'>{selected ? 'Added' : '+ Add'}</span>
              </button>
            );
          })
        )}
      </div>
      <div className='flex justify-between'>
        {after && (
          <button type='button' onClick={() => setAfter('')}>
            First page
          </button>
        )}
        {next && (
          <button type='button' onClick={() => setAfter(next)}>
            More products →
          </button>
        )}
      </div>
    </section>
  );
}

export function ComboDraft({
  store,
  locked,
  review
}: {
  store: string;
  locked: boolean;
  review: (e: SubmitEvent<HTMLFormElement>) => void;
}) {
  const [kind, setKind] = useState<Kind>('CUSTOM_COMBO');
  const [parts, setParts] = useState<Part[]>([]);
  const [title, setTitle] = useState('');
  const promo = kind === 'PROMOTIONAL_COMBO';
  const first = parts[0];
  const regular = parts.reduce((n, p) => n + p.price_paise * p.quantity, 0);
  const totalMrp = parts.reduce((n, p) => n + p.mrp_paise * p.quantity, 0);
  const valid = parts.every(
    (p) =>
      Number.isInteger(p.quantity) &&
      p.quantity >= 1 &&
      p.quantity <= 100 &&
      (!promo ||
        (Number.isInteger(p.free_quantity) && p.free_quantity > 0 && p.free_quantity < p.quantity))
  );
  const capacity =
    first && valid ? Math.min(...parts.map((p) => Math.floor(p.available / p.quantity))) : 0;
  const suggested = promo && first ? regular - first.price_paise * first.free_quantity : regular;
  const issue = !first
    ? 'Add a product to continue.'
    : !valid
      ? promo ? 'Free units must be fewer than total units.' : 'Enter whole units from 1 to 100.'
      : promo && suggested % first.quantity !== 0
        ? 'This offer cannot split evenly into paise. Adjust the quantities.'
        : totalMrp > 2147483647 ? 'Combined MRP is too high.' : '';
  return (
    <form
      onSubmit={(e) => {
        if (issue || locked) {
          e.preventDefault();
          return;
        }
        review(e);
      }}
      className='grid gap-4 text-sm'
    >
      <fieldset disabled={locked} className='grid min-w-0 gap-4'>
        <div className='grid gap-3 sm:grid-cols-2'>
          <label>
            Combo type
            <select
              className={selectClass}
              name='product_type'
              value={kind}
              onChange={(e) => {
                setKind(e.target.value as Kind);
                setParts([]);
              }}
            >
              {Object.entries(types).map(([k, v]) => (
                <option key={k} value={k}>
                  {v}
                </option>
              ))}
            </select>
          </label>
          <label htmlFor='combo-0'>
            Combo name
            <Input
              id='combo-0'
              required
              name='name'
              pattern={String.raw`.*\S.*`}
              maxLength={200}
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder='Weekend breakfast pack'
            />
          </label>
        </div>
        {!locked && parts.length < (promo ? 1 : 20) && (
          <Search
            key={kind}
            store={store}
            parts={parts}
            add={(p) =>
              setParts([
                ...parts,
                { ...p, quantity: promo ? 3 : 1, free_quantity: promo ? 1 : 0 }
              ])
            }
          />
        )}
        {!locked && (
          <p className='text-xs text-muted-foreground'>
            Staff pack each set after the customer orders it. Include a basket or box here if you track its stock.
          </p>
        )}
        <input
          type='hidden'
          name='components'
          value={JSON.stringify(
            parts.map(({ sku_code, quantity, free_quantity }) => ({
              sku_code,
              quantity,
              free_quantity
            }))
          )}
        />
        {parts.map((p, i) => {
          function update(change: Partial<Part>) {
            setParts(parts.map((item, j) => (i === j ? { ...item, ...change } : item)));
          }
          return (
            <div
              key={p.sku_code}
              className='flex flex-wrap items-center gap-3 rounded-xl border p-3'
            >
              <Photo store={store} product={p} />
              <div className='min-w-32 flex-1'>
                {p.name}
                <p className='text-xs text-muted-foreground'>
                  {p.sku_code} · {money(p.price_paise)} each · {p.available} left
                </p>
              </div>
              <label htmlFor={'combo-1-' + i}>
                Total units
                <Input
                  id={'combo-1-' + i}
                  className='w-20'
                  type='number'
                  min={promo ? 2 : 1}
                  max={100}
                  required
                  value={p.quantity || ''}
                  onChange={(e) => update({ quantity: Number(e.target.value) })}
                />
              </label>
              {promo && (
                <label htmlFor={'combo-2-' + i}>
                  Free units
                  <Input
                    id={'combo-2-' + i}
                    className='w-20'
                    required
                    type='number'
                    min={1}
                    max={Math.max(1, p.quantity - 1)}
                    value={p.free_quantity || ''}
                    onChange={(e) => update({ free_quantity: Number(e.target.value) })}
                  />
                </label>
              )}
              {!locked && (
                <Button
                  type='button'
                  variant='outline'
                  onClick={() => setParts(parts.filter((x) => x !== p))}
                >
                  Remove
                </Button>
              )}
            </div>
          );
        })}
        <details>
          <summary className='cursor-pointer text-sm text-primary'>Add a note</summary>
          <Input id='combo-7' aria-label='Offer note' name='reason' maxLength={500} />
        </details>
      </fieldset>
      <section aria-live='polite' className='grid gap-2 rounded-2xl border bg-primary/5 p-4'>
        <span className='text-xs font-semibold uppercase tracking-wider text-primary'>
          {promo ? 'Customer preview' : 'Combos & Hampers'}
        </span>
        <strong className='text-lg'>{title || types[kind]}</strong>
        {first && valid && (
          <>
            <div className='flex flex-wrap gap-1'>
              {parts.slice(0, 4).map((p) => (
                <Photo key={p.sku_code} store={store} product={p} />
              ))}
            </div>
            <p>
              {promo
                ? 'Buy ' +
                  (first.quantity - first.free_quantity) +
                  ' ' +
                  first.name +
                  ', get ' +
                  first.free_quantity +
                  ' free'
                : parts.map((p) => p.quantity + ' × ' + p.name).join(' + ')}
            </p>
            <p>Combined MRP {money(totalMrp)} · Regular total {money(regular)}</p>
            {promo && <strong>Offer price {money(suggested)}</strong>}
            <p>
              {capacity} combos available from current stock
            </p>
          </>
        )}
        <p className='text-xs text-muted-foreground'>
          Save the draft, then set the price and end date to publish.
        </p>
      </section>
      {issue && (
        <p role='status' className='text-muted-foreground'>
          {issue}
        </p>
      )}
      {!locked && (
        <Button type='submit' disabled={!!issue}>
          Review draft
        </Button>
      )}
    </form>
  );
}

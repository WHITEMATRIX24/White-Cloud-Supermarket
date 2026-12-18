'use client';
import Image from 'next/image';
import {
  IconPhotoPlus,
  IconCalendar,
  IconPlayerStop,
  IconChevronDown,
  IconUpload
} from '@tabler/icons-react';
import { ComboImageStudio } from './combo-image-studio';
import { useEffect, useRef, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { operationUrl, operationsRequest } from '@/features/operations/api/service';

const base = '/v1/manager/stores/{store_id}';
type Campaign = {
  id: string;
  name: string;
  version_id: string;
  starts_at: string;
  ends_at: string;
};
type Product = { id: string; name: string; price?: number };
type Slide = {
  file: File;
  url: string;
  product?: Product;
  key: string;
  error?: string;
  done?: boolean;
};
function localDate(day: number) {
  const date = new Date();
  date.setDate(date.getDate() + day);
  return new Date(date.getTime() - date.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
}
function LinkProduct({ store, pick }: { store: string; pick: (p: Product) => void }) {
  const [q, setQ] = useState('');
  const [term, setTerm] = useState('');
  useEffect(() => {
    const id = setTimeout(() => setTerm(q.trim()), 320);
    return () => clearTimeout(id);
  }, [q]);
  const results = useQuery({
    queryKey: ['banner-products', store, term],
    enabled: term.length > 0,
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl('/v1/manager/review-queue', store, { q: term, limit: '12' }), {
        signal
      }) as Promise<{ items: { product_version_id: string; name: string }[] }>
  });
  return (
    <div className='grid gap-1'>
      <input
        aria-label='Find linked product'
        type='search'
        className='rounded border bg-background p-2'
        maxLength={100}
        value={q}
        placeholder='Find by product name or SKU'
        onChange={(e) => setQ(e.target.value)}
      />
      {results.isFetching && <span>Searching...</span>}
      {results.isError && <span>Product search unavailable.</span>}
      {term && results.data?.items.length === 0 && <span>No products found.</span>}
      {term && (
        <div className='max-h-36 overflow-auto'>
          {results.data?.items.map((p) => (
            <button
              key={p.product_version_id}
              type='button'
              className='block w-full rounded p-2 text-left hover:bg-muted'
              onClick={() => pick({ id: p.product_version_id, name: p.name })}
            >
              {p.name}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
const formatDate = (v: string) =>
  new Date(v).toLocaleString('en-IN', {
    day: 'numeric',
    month: 'short',
    hour: 'numeric',
    minute: '2-digit',
    hour12: true
  });
export function BannerManager({ store, product }: { store: string; product?: Product }) {
  const client = useQueryClient();
  const [slides, setSlides] = useState<Slide[]>([]);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const urls = useRef(new Set<string>());
  const queryKey = ['store-banners', store];
  const list = useQuery({
    queryKey,
    queryFn: () => operationsRequest(operationUrl(base + '/banners', store)) as Promise<Campaign[]>,
    refetchInterval: 60000,
    retry: false
  });
  useEffect(() => {
    const live = urls.current;
    return () => live.forEach((url) => URL.revokeObjectURL(url));
  }, []);
  function patch(url: string, change: Partial<Slide>) {
    setSlides((old) => old.map((s) => (s.url === url ? { ...s, ...change } : s)));
  }
  function remove(url: string) {
    URL.revokeObjectURL(url);
    urls.current.delete(url);
    setSlides((old) => old.filter((s) => s.url !== url));
  }
  function add(files: File[]) {
    setMessage('');
    const fresh = files.filter(
      (f, i) =>
        files.findIndex((a) => a.name === f.name && a.size === f.size) === i &&
        !slides.some((s) => s.file.name === f.name && s.file.size === f.size)
    );
    if (fresh.length + slides.length > 8) {
      setMessage('Choose up to eight images per batch.');
      return;
    }
    if (fresh.length !== files.length) setMessage('Duplicate files skipped.');
    setSlides([
      ...slides,
      ...fresh.map((file) => {
        const url = URL.createObjectURL(file);
        urls.current.add(url);
        const error =
          file.size > 4194304 || !['image/webp', 'image/png', 'image/jpeg'].includes(file.type)
            ? 'Choose a JPG, PNG or WebP up to 4 MB.'
            : undefined;
        return { file, url, product, key: crypto.randomUUID(), error };
      })
    ]);
  }
  async function stop(b: Campaign) {
    if (!window.confirm('Stop the banner for ' + b.name + ' now?')) return;
    setBusy(true);
    try {
      await operationsRequest(
        operationUrl(base + '/banners/{banner_id}/stop', store, { banner_id: b.id }),
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'Idempotency-Key': crypto.randomUUID() },
          body: '{}'
        }
      );
      await list.refetch();
      setMessage('Banner stopped.');
    } catch {
      setMessage('Unable to stop this banner.');
    } finally {
      setBusy(false);
    }
  }
  const [adding, setAdding] = useState(false);
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 30000);
    return () => clearInterval(timer);
  }, []);
  const rows = (list.data ?? [])
    .filter((b) => (!product || b.version_id === product.id) && Date.parse(b.ends_at) > now)
    .toSorted((a, b) => Date.parse(b.starts_at) - Date.parse(a.starts_at));
  const Wrap = product ? 'details' : 'section';
  const Heading = product ? 'summary' : 'h2';
  const pending = slides.filter((s) => !s.done);
  return (
    <Wrap className='min-w-0 rounded-2xl border bg-card p-4 text-sm shadow-sm sm:p-5'>
      <Heading
        className='group flex items-center gap-2 text-base font-semibold tracking-tight [&::-webkit-details-marker]:hidden data-[toggle=true]:cursor-pointer'
        data-toggle={!!product}
      >
        {product && <IconChevronDown className='size-4' />}Marketing banners
        <span className='rounded-full bg-primary/10 px-2 py-0.5 text-xs font-semibold text-primary'>
          {rows.length}
        </span>
      </Heading>
      <div className='mt-2 flex flex-wrap items-center justify-between gap-3'>
        <p className='max-w-xl text-sm text-muted-foreground'>
          {product
            ? 'Promote ' + product.name + ' on the customer home page.'
            : 'Home shows up to 8 banners for available products, newest start time first.'}
        </p>
        <div className='flex flex-wrap items-center gap-2'>
          {!product && <ComboImageStudio store={store} />}
          <Button
            type='button'
            aria-expanded={adding}
            disabled={busy}
            onClick={() => setAdding(!adding)}
          >
            <IconPhotoPlus className='size-4' />
            {adding ? 'Hide upload' : slides.length ? 'Resume upload' : 'Add banners'}
          </Button>
        </div>
      </div>
      <form
        hidden={!adding}
        className='mt-4 grid gap-3 rounded-xl border bg-muted/20 p-4 [&[hidden]]:hidden'
        onSubmit={async (e) => {
          e.preventDefault();
          e.stopPropagation();
          const form = e.currentTarget;
          const data = new FormData(form);
          const start = new Date(String(data.get('starts_at'))),
            end = new Date(String(data.get('ends_at')));
          if (!(end > start && end > new Date())) {
            setMessage('Choose an end time after the start and in the future.');
            return;
          }
          setBusy(true);
          let saved = 0;
          try {
            for (const slide of pending) {
              if (!slide.product) continue;
              const body = new FormData();
              body.set('file', slide.file);
              body.set('starts_at', start.toISOString());
              body.set('ends_at', end.toISOString());
              try {
                await operationsRequest(
                  operationUrl(base + '/products/{version_id}/banners', store, {
                    version_id: slide.product.id
                  }),
                  { method: 'POST', headers: { 'Idempotency-Key': slide.key }, body }
                );
                patch(slide.url, { done: true, error: undefined });
                saved++;
              } catch (err) {
                patch(slide.url, { error: err instanceof Error ? err.message : 'Upload failed.' });
              }
            }
            setMessage(
              saved +
                ' of ' +
                pending.length +
                ' scheduled.' +
                (saved < pending.length ? ' Only unsaved banners will be retried.' : '')
            );
            if (saved === pending.length) {
              slides.forEach((s) => remove(s.url));
              form.reset();
              setAdding(false);
            }
            await client.invalidateQueries({ queryKey });
          } finally {
            setBusy(false);
          }
        }}
      >
        <fieldset disabled={busy} className='grid gap-3'>
          <label className='relative flex cursor-pointer flex-col items-center gap-1.5 rounded-xl border-2 border-dashed border-primary/30 bg-background px-3 py-6 text-center hover:bg-primary/5 focus-within:ring-2 focus-within:ring-primary'>
            <IconUpload className='size-6 text-primary' />
            <strong>
              Drop images here or <span className='text-primary underline'>browse files</span>
            </strong>
            <span className='text-xs text-muted-foreground'>
              Up to 8 images &middot; JPG, PNG or WebP &middot; 4 MB each
            </span>
            <span className='text-xs text-muted-foreground'>
              Use a 2:1 landscape image at least 720 px wide. Leave the left half clear for text.
            </span>
            <input
              className='absolute inset-0 size-full cursor-pointer opacity-0'
              type='file'
              multiple
              aria-label='Choose banner images'
              accept='image/webp,image/jpeg,image/png'
              onChange={(e) => {
                add(Array.from(e.target.files ?? []));
                e.target.value = '';
              }}
            />
          </label>
          <div className='grid gap-3 md:grid-cols-2'>
            {slides.map((s) => (
              <div key={s.url} className='grid content-start gap-2 rounded-xl border p-3'>
                <div className='relative aspect-[2/1] overflow-hidden rounded-xl bg-primary text-white'>
                  <Image
                    fill
                    unoptimized
                    src={s.url}
                    alt={s.file.name}
                    className='absolute inset-0 size-full object-cover'
                  />
                  <div className='absolute inset-0 flex flex-col justify-center gap-1 bg-gradient-to-r from-black/70 to-transparent pr-[48%] pl-3'>
                    <strong className='line-clamp-2'>{s.product?.name}</strong>
                    {s.product?.price != null && (
                      <span>
                        {new Intl.NumberFormat('en-IN', {
                          style: 'currency',
                          currency: 'INR'
                        }).format(s.product.price / 100)}
                      </span>
                    )}
                    {s.product && (
                      <span className='w-fit rounded-full bg-accent px-2 py-1 text-xs font-bold text-accent-foreground'>
                        Shop now
                      </span>
                    )}
                  </div>
                </div>
                <p className='truncate'>{s.file.name}</p>
                {s.done ? (
                  <strong>Scheduled</strong>
                ) : s.product ? (
                  <div>
                    {s.product.name}{' '}
                    {!product && (
                      <button
                        type='button'
                        className='underline'
                        onClick={() =>
                          patch(s.url, { product: undefined, key: crypto.randomUUID() })
                        }
                      >
                        Change
                      </button>
                    )}
                  </div>
                ) : (
                  <LinkProduct store={store} pick={(p) => patch(s.url, { product: p })} />
                )}
                {s.error && (
                  <p role='alert' className='text-destructive'>
                    {s.error}
                  </p>
                )}
                <Button variant='outline' type='button' onClick={() => remove(s.url)}>
                  {s.done ? 'Dismiss' : 'Remove'}
                </Button>
              </div>
            ))}
          </div>
          {pending.length > 0 && (
            <>
              <div className='flex flex-wrap gap-3'>
                {['starts_at', 'ends_at'].map((field, i) => (
                  <label className='grid gap-1' key={field}>
                    {i ? 'Ends' : 'Starts'} (local time)
                    <input
                      className='rounded border bg-background p-2'
                      name={field}
                      type='datetime-local'
                      required
                      defaultValue={localDate(i * 7)}
                      onChange={() =>
                        setSlides((old) => old.map((s) => ({ ...s, key: crypto.randomUUID() })))
                      }
                    />
                  </label>
                ))}
              </div>
              <label>
                <input
                  required
                  type='checkbox'
                  key={pending.map((s) => s.url + s.product?.id).join()}
                />{' '}
                I have permission to use these images and each matches its linked product.
              </label>
              <Button
                disabled={busy || pending.some((s) => !s.product || s.file.size > 4194304)}
                type='submit'
              >
                {busy
                  ? 'Scheduling...'
                  : 'Schedule ' + pending.length + (pending.length === 1 ? ' banner' : ' banners')}
              </Button>
            </>
          )}
        </fieldset>
      </form>
      {message && (
        <p role='status' className='my-2'>
          {message}
        </p>
      )}

      {list.isError ? (
        <p className='mt-4 text-destructive' role='alert'>
          Unable to load banners. Check store publishing access.
        </p>
      ) : list.isLoading ? (
        <p className='mt-4'>Loading banners...</p>
      ) : !rows.length && !adding ? (
        <p className='mt-4 rounded-xl border border-dashed p-5 text-center text-muted-foreground'>
          No banners scheduled. Choose Add banners to get started.
        </p>
      ) : null}
      {!!rows.length && (
        <div
          className='mt-5 grid gap-4'
          style={{ gridTemplateColumns: 'repeat(auto-fill,minmax(min(100%, 265px),1fr))' }}
        >
          {rows.map((b) => {
            const future = Date.parse(b.starts_at) > now;
            return (
              <article
                key={b.id}
                className='flex min-w-0 flex-col overflow-hidden rounded-xl border bg-background'
              >
                <div className='relative aspect-[2/1] bg-muted'>
                  <Image
                    fill
                    unoptimized
                    className='absolute inset-0 size-full object-cover'
                    alt={b.name}
                    src={operationUrl(base + '/banners/{banner_id}/preview', store, {
                      banner_id: b.id
                    })}
                  />
                  <span className='absolute top-3 left-3 inline-flex items-center gap-1.5 rounded-full bg-card/95 px-2.5 py-1 text-xs font-semibold text-foreground shadow-sm'>
                    <span
                      className={
                        future ? 'size-2 rounded-full bg-primary' : 'size-2 rounded-full bg-chart-2'
                      }
                    />
                    {future ? 'Upcoming' : 'Started'}
                  </span>
                </div>
                <div className='flex flex-1 flex-col gap-3 p-3.5'>
                  <h3 className='grow font-semibold leading-snug break-words'>{b.name}</h3>
                  <div className='flex flex-wrap items-center gap-1.5 text-xs text-muted-foreground'>
                    <IconCalendar className='size-4' />
                    <time dateTime={b.starts_at}>{formatDate(b.starts_at)}</time>
                    <span>&ndash;</span>
                    <time dateTime={b.ends_at}>{formatDate(b.ends_at)}</time>
                  </div>
                  <Button
                    type='button'
                    size='sm'
                    variant='outline'
                    className='w-full hover:border-destructive/40 hover:bg-destructive/5 hover:text-destructive'
                    aria-label={'Stop banner for ' + b.name}
                    disabled={busy}
                    onClick={() => void stop(b)}
                  >
                    <IconPlayerStop className='size-4' />
                    Stop banner
                  </Button>
                </div>
              </article>
            );
          })}
        </div>
      )}
    </Wrap>
  );
}

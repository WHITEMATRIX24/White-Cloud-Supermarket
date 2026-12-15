'use client';
import { useState, useEffect } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Dialog, DialogContent, DialogTitle, DialogDescription } from '@/components/ui/dialog';
import { operationUrl, operationsRequest } from '@/features/operations/api/service';

const base = '/v1/manager/stores/{store_id}';
type Source = {
  id: string;
  version_id: string;
  name: string;
  brand: string | null;
  quantity: string | null;
  state: string;
};
function preview(store: string, id: string) {
  return operationUrl(base + '/media/{media_id}/preview', store, { media_id: id });
}
export function ComboImageStudio({ store }: { store: string }) {
  const [open, setOpen] = useState(false);
  const [search, setSearch] = useState('');
  const [query, setQuery] = useState('');
  const [selected, setSelected] = useState<Source[]>([]);
  const [layout, setLayout] = useState('auto');
  const [rights, setRights] = useState(false);
  const [image, setImage] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const sources = useQuery({
    queryKey: ['combo-sources', store, query],
    enabled: open,
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(base + '/combo-images/sources', store, query ? { q: query } : {}),
        { signal }
      ) as Promise<Source[]>,
    retry: false
  });
  useEffect(
    () => () => {
      if (image) URL.revokeObjectURL(image);
    },
    [image]
  );
  function invalidate() {
    setImage('');
    setRights(false);
    setError('');
  }
  async function render() {
    setBusy(true);
    setError('');
    setImage('');
    try {
      const response = await fetch(operationUrl(base + '/combo-images/render', store), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': crypto.randomUUID() },
        body: JSON.stringify({
          media_ids: selected.map((s) => s.id),
          layout,
          composition_rights_confirmed: true
        })
      });
      if (!response.ok) {
        const failure = await response.json().catch(() => null);
        throw new Error(failure?.detail?.code?.replaceAll('_', ' ') ?? 'Unable to generate image.');
      }
      if (response.headers.get('content-type')?.split(';')[0] !== 'image/webp')
        throw new Error('Unexpected image response.');
      setImage(URL.createObjectURL(await response.blob()));
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Unable to generate image.');
    } finally {
      setBusy(false);
    }
  }
  return (
    <>
      <div className='flex flex-wrap items-center justify-between gap-2 rounded-xl border bg-card p-4'>
        <div>
          <h3 className='font-semibold'>Combo image studio</h3>
          <p className='text-sm text-muted-foreground'>
            Create marketing graphics from 2–6 approved product images. No paid AI service.
          </p>
        </div>
        <Button onClick={() => setOpen(true)}>Create combo image</Button>
      </div>
      <Dialog
        open={open}
        onOpenChange={(value) => {
          if (!busy) setOpen(value);
        }}
      >
        <DialogContent className='max-h-[90dvh] overflow-y-auto sm:max-w-4xl'>
          <DialogTitle>Compose a combo packshot</DialogTitle>
          <DialogDescription>
            Only approved or published product images from this store. This creates an image, not a
            sellable combo or inventory item.
          </DialogDescription>
          <form
            className='flex gap-2'
            onSubmit={(e) => {
              e.preventDefault();
              setQuery(search.trim());
            }}
          >
            <Input
              aria-label='Search approved products'
              value={search}
              maxLength={120}
              onChange={(e) => setSearch(e.target.value)}
              placeholder='Search product name'
            />
            <Button type='submit' variant='outline'>
              Search
            </Button>
          </form>
          {sources.isFetching && <p role='status'>Loading approved images…</p>}
          {sources.isError && (
            <p role='alert'>
              Unable to load images.{' '}
              <Button variant='outline' onClick={() => void sources.refetch()}>
                Retry
              </Button>
            </p>
          )}
          {sources.data?.length === 0 && (
            <p className='text-sm'>
              No approved images match. Approve individual product images first.
            </p>
          )}
          <div className='grid max-h-64 gap-2 overflow-y-auto sm:grid-cols-2'>
            {sources.data?.map((s) => (
              <div key={s.id} className='flex items-center gap-2 rounded-lg border p-2'>
                <img
                  src={preview(store, s.id)}
                  alt=''
                  className='size-16 rounded bg-white object-contain'
                />
                <div className='min-w-0 flex-1'>
                  <p className='text-sm font-medium'>{s.name}</p>
                  <p className='text-xs text-muted-foreground'>
                    {[s.brand, s.quantity].filter(Boolean).join(' · ')}
                  </p>
                </div>
                <Button
                  size='sm'
                  variant='outline'
                  disabled={busy || selected.length >= 6}
                  onClick={() => {
                    setSelected((old) => [...old, s]);
                    invalidate();
                  }}
                >
                  Add
                </Button>
              </div>
            ))}
          </div>
          <h4 className='font-medium'>Selected items ({selected.length}/6)</h4>
          <div className='flex flex-wrap gap-2'>
            {selected.map((s, i) => (
              <div key={s.id + '-' + i} className='grid w-24 gap-1 rounded-lg border p-1'>
                <img
                  src={preview(store, s.id)}
                  alt={s.name}
                  className='h-16 w-full rounded bg-white object-contain'
                />
                <p className='truncate text-xs' title={s.name}>
                  {s.name}
                </p>
                <Button
                  size='sm'
                  variant='ghost'
                  disabled={busy}
                  onClick={() => {
                    setSelected((old) => old.filter((_, j) => i !== j));
                    invalidate();
                  }}
                >
                  Remove
                </Button>
              </div>
            ))}
          </div>
          <label className='grid gap-1 text-sm'>
            Layout
            <select
              className='rounded-md border bg-background p-2'
              value={layout}
              disabled={busy}
              onChange={(e) => {
                setLayout(e.target.value);
                invalidate();
              }}
            >
              <option value='auto'>Automatic</option>
              <option value='row'>Single row</option>
              <option value='grid'>Grid</option>
            </select>
          </label>
          <label className='flex items-start gap-2 text-sm'>
            <input
              type='checkbox'
              checked={rights}
              disabled={busy}
              onChange={(e) => {
                setRights(e.target.checked);
                setImage('');
              }}
            />
            I confirm the selected images may be combined for this promotion and all rights
            requirements are met.
          </label>
          <Button disabled={busy || selected.length < 2 || !rights} onClick={() => void render()}>
            {busy ? 'Generating…' : 'Generate combo image'}
          </Button>
          {error && (
            <p role='alert' className='text-sm text-destructive'>
              {error}
            </p>
          )}
          {image && (
            <div className='grid justify-items-center gap-2 rounded-lg border p-3'>
              <img
                src={image}
                alt='Generated combo product composition'
                className='max-h-80 w-full rounded bg-white object-contain'
              />
              <a
                download='white-cloud-combo.webp'
                href={image}
                className='rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground'
              >
                Download WebP
              </a>
              <p className='text-xs text-muted-foreground'>
                1000 × 1000 · Review the image before using it in marketing.
              </p>
            </div>
          )}
        </DialogContent>
      </Dialog>
    </>
  );
}

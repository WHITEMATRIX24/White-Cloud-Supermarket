import Image from 'next/image';
import { Button } from '@/components/ui/button';
import { Fragment, useRef, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { GatewayError, operationsRequest, operationUrl } from '@/features/operations/api/service';

export type ReviewBarcode = {
  scheme: string;
  normalized_code: string;
  retired_at: string | null;
};

export function activeGtins(barcodes: ReviewBarcode[]) {
  const codes = new Set<string>();
  for (const { scheme, normalized_code: gtin, retired_at } of barcodes) {
    if (scheme !== 'GTIN' || retired_at !== null || !/^\d{14}$/.test(gtin) || /^0+$/.test(gtin))
      continue;
    const sum = [...gtin].reduce((n, digit, i) => n + Number(digit) * (i % 2 ? 1 : 3), 0);
    if (sum % 10 === 0) codes.add(gtin);
  }
  return [...codes];
}

type Preview = {
  gtin: string;
  name: string;
  brand: string | null;
  manufacturer: string | null;
  country: string | null;
  description: string | null;
  category: string | null;
  photos: Record<string, string>;
  photo_status?: Record<string, string>;
  digests: Record<string, string>;
};

const route = '/v1/manager/stores/{store_id}/products/{version_id}/smart-consumer';

type SavedImage = { id: string; state: string; alt_text: string };

function PhotoApproval({
  item,
  store,
  version,
  published
}: {
  item: Preview;
  store: string;
  version: string;
  published: SavedImage[];
}) {
  const cache = useQueryClient();
  const [selected, setSelected] = useState<string[]>([]);
  const [confirmed, setConfirmed] = useState(false);
  const [permission, setPermission] = useState(false);
  const [reason, setReason] = useState('');
  const [replace, setReplace] = useState('');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const pending = useRef<{ body: string; key: string } | null>(null);
  const ready =
    selected.length > 0 &&
    confirmed &&
    permission &&
    reason.trim().length >= 10 &&
    (!replace || published.some((m) => m.id === replace));
  if (!item.digests || !Object.keys(item.photos).length) return null;

  async function submit(publish: boolean) {
    if (!ready || busy || (replace && !publish)) return;
    const body = JSON.stringify({
      gtin: item.gtin,
      photos: Object.fromEntries(selected.map((side) => [side, item.digests[side]])),
      exact_match_confirmed: confirmed,
      permission_confirmed: permission,
      rights_reason: reason.trim(),
      publish,
      replace_id: replace || null
    });
    if (pending.current?.body !== body) pending.current = { body, key: crypto.randomUUID() };
    setBusy(true);
    setNotice('');
    try {
      const response = (await operationsRequest(
        operationUrl(route, store, { version_id: version }),
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'Idempotency-Key': pending.current.key },
          body
        }
      )) as { images: SavedImage[] };
      pending.current = null;
      setNotice(
        publish
          ? replace
            ? 'Image replaced and published.'
            : 'Selected images published.'
          : response.images.some((m) => m.state === 'PUBLISHED')
            ? 'Already published photos remain live. Other selections are saved privately.'
            : 'Saved privately in catalogue images.'
      );
      setSelected([]);
      setConfirmed(false);
      setPermission(false);
      setReason('');
      setReplace('');
      await cache.invalidateQueries({
        predicate: ({ queryKey: k }) =>
          k.includes(store) &&
          k.includes(version) &&
          (k.includes('marketing-media') || k.includes('publication-images'))
      });
    } catch (error) {
      const code = error instanceof GatewayError ? error.code : '';
      setNotice(
        code === 'PRODUCT_MEDIA_PRODUCT_NOT_ELIGIBLE'
          ? 'Product not eligible. Clear replacement and save privately, or check approvals, stock, listing and price.'
          : code === 'PRODUCT_IMAGE_CHANGED'
            ? 'Photo or barcode changed. Refresh and check again.'
            : code === 'PRODUCT_IMAGE_REPLACEMENT_CHANGED'
              ? 'That photo has changed or is already selected. Check the published images.'
              : error instanceof GatewayError && error.status === 403
                ? 'You do not have permission for this action.'
                : 'Could not confirm the save. Retry with the same selection.'
      );
    } finally {
      setBusy(false);
    }
  }
  return (
    <fieldset disabled={busy} className='grid min-w-0 gap-3 border-t pt-3 text-sm'>
      <div className='grid grid-cols-2 gap-3'>
        {Object.keys(item.photos).map((side) => (
          <label key={side} className='flex items-center gap-2 rounded-md border px-3 py-2'>
            <input
              type='checkbox'
              checked={selected.includes(side)}
              onChange={(e) => {
                setSelected(
                  e.target.checked ? [...selected, side] : selected.filter((s) => s !== side)
                );
                setConfirmed(false);
                setPermission(false);
                setReplace('');
                setNotice('');
              }}
            />{' '}
            Select {side} image
          </label>
        ))}
      </div>
      {selected.length > 0 && (
        <>
          {published.length > 0 && (
            <label className='grid gap-1'>
              Published images
              <select
                className='w-full rounded-md border bg-background p-2'
                value={replace}
                onChange={(e) => setReplace(e.target.value)}
              >
                <option value=''>Keep existing images</option>
                {published.map((m, i) => (
                  <option key={m.id} value={m.id}>
                    Replace image {i + 1} - {m.alt_text}
                  </option>
                ))}
              </select>
            </label>
          )}
          {replace && (
            <p className='text-xs'>
              The {selected.includes('front') ? 'front' : 'back'} photo takes the selected image's
              place. Other published photos stay live.
            </p>
          )}
          <label className='flex items-start gap-2'>
            <input
              type='checkbox'
              checked={confirmed}
              onChange={(e) => setConfirmed(e.target.checked)}
            />
            I verified the product, variant and pack size.
          </label>
          <label className='flex items-start gap-2'>
            <input
              type='checkbox'
              checked={permission}
              onChange={(e) => setPermission(e.target.checked)}
            />
            I have permission to use the selected photos in the customer catalogue.
          </label>
          <label className='grid gap-1'>
            Permission source
            <input
              className='rounded-md border bg-background p-2'
              placeholder='Who granted permission and when? (10+ characters)'
              maxLength={500}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
          </label>
          <div className='flex flex-wrap gap-2'>
            {!replace && (
              <Button
                type='button'
                variant='outline'
                disabled={!ready || busy}
                onClick={() => void submit(false)}
              >
                Save privately
              </Button>
            )}
            <Button type='button' disabled={!ready || busy} onClick={() => void submit(true)}>
              {busy ? 'Saving...' : replace ? 'Replace and publish' : 'Save and publish'}
            </Button>
          </div>
        </>
      )}
      {notice && <p role='status'>{notice}</p>}
    </fieldset>
  );
}

export function SmartConsumer({
  media = [],
  barcodes = [],
  store,
  version
}: {
  media?: SavedImage[];
  barcodes?: ReviewBarcode[];
  store: string;
  version: string;
}) {
  const codes = activeGtins(barcodes);
  const query = useQuery({
    queryKey: ['smart-consumer', store, version, codes],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(route, store, { version_id: version }), { signal }) as Promise<
        Preview[]
      >,
    enabled: codes.length > 0,
    staleTime: 300000,
    gcTime: 60000,
    retry: false,
    refetchOnWindowFocus: false
  });
  if (!codes.length) return null;
  return (
    <section className='grid gap-3 rounded-lg border p-4' aria-label='GS1 Smart Consumer'>
      <div className='flex items-center justify-between gap-3'>
        <h4 className='text-sm font-semibold'>GS1 Smart Consumer</h4>
        <button
          type='button'
          disabled={query.isFetching}
          onClick={() => void query.refetch()}
          className='text-xs font-medium text-primary'
        >
          {query.isFetching ? 'Looking up barcode...' : 'Refresh'}
        </button>
      </div>
      {!query.isFetching && !query.data?.length && (
        <p className='text-sm text-muted-foreground'>
          No matching details available. Check the pack or retry.
        </p>
      )}
      {query.data
        ?.filter((item) => codes.includes(item.gtin))
        .map((item) => (
          <div key={item.gtin} className='grid gap-3'>
            <div className='grid gap-1'>
              <strong>{[item.brand, item.name].filter(Boolean).join(' ')}</strong>
              <span className='font-mono text-xs text-muted-foreground'>GTIN {item.gtin}</span>
            </div>
            {Object.keys(item.photos).length ? (
              <div className='grid grid-cols-2 gap-3'>
                {Object.entries(item.photos).map(([side, image]) => (
                  <figure key={side} className='grid gap-1'>
                    <button
                      type='button'
                      className='cursor-zoom-in'
                      aria-label={'Enlarge ' + side + ' photo'}
                      onClick={(event) =>
                        event.currentTarget.parentElement?.querySelector('dialog')?.showModal()
                      }
                    >
                      <Image
                        unoptimized
                        width={400}
                        height={160}
                        className='h-40 w-full rounded-md bg-white object-contain p-2'
                        alt={item.name + ' ' + side}
                        src={'data:image/jpeg;base64,' + image}
                      />
                    </button>
                    <dialog
                      aria-label={item.name + ' ' + side}
                      className='m-auto max-h-[92vh] max-w-[94vw] overflow-auto rounded-xl bg-white p-3 backdrop:bg-black/60'
                    >
                      <button
                        type='button'
                        className='sticky top-0 rounded-md bg-primary px-4 py-2 text-primary-foreground'
                        onClick={(event) => event.currentTarget.closest('dialog')?.close()}
                      >
                        Close
                      </button>
                      <Image
                        unoptimized
                        width={1400}
                        height={1400}
                        className='h-auto max-w-none'
                        alt={item.name + ' ' + side}
                        src={'data:image/jpeg;base64,' + image}
                      />
                    </dialog>
                    <figcaption className='text-center text-xs font-medium capitalize'>
                      {side}
                    </figcaption>
                  </figure>
                ))}
              </div>
            ) : !Object.values(item.photo_status ?? {}).includes('failed') ? (
              <p className='text-sm'>No product photo available.</p>
            ) : null}
            {Object.entries(item.photo_status ?? {}).map(([side, status]) => {
              if (
                status === 'available' ||
                (status === 'missing' && !Object.keys(item.photos).length)
              )
                return null;
              return (
                <p key={side} className='text-sm'>
                  {side === 'front' ? 'Front' : 'Back'} ·{' '}
                  {status === 'failed'
                    ? 'Photo could not load. Refresh to retry.'
                    : status === 'duplicate'
                      ? 'Same image as the front.'
                      : 'No photo available.'}
                </p>
              );
            })}
            <dl className='grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm'>
              {Object.entries({
                Manufacturer: item.manufacturer,
                Category: item.category,
                Origin: item.country,
                Description: item.description !== item.name ? item.description : null
              }).map(
                ([key, value]) =>
                  value && (
                    <Fragment key={key}>
                      <dt className='text-muted-foreground'>{key}</dt>
                      <dd>{value}</dd>
                    </Fragment>
                  )
              )}
            </dl>
            <PhotoApproval
              key={[store, version, item.gtin, ...Object.values(item.digests ?? {})].join(':')}
              item={item}
              store={store}
              version={version}
              published={media.filter((m) => m.state === 'PUBLISHED')}
            />
          </div>
        ))}
    </section>
  );
}

'use client';

import { SmartConsumer, type ReviewBarcode } from './smart-consumer';
import { previewFeatures, similarity, sizeConflict } from './packaging-match';
import { useEffect, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui/button';
import { GatewayError, operationUrl, operationsRequest } from '@/features/operations/api/service';

const prefix = '/v1/manager/stores/{store_id}';
const base = prefix + '/products/{version_id}/image-discovery';
const mediaPath = prefix + '/products/{version_id}/media';
type Choice = {
  provider: 'food' | 'beauty' | 'products' | 'commons' | 'receiver' | 'web';
  barcode?: string;
  token?: string;
  evidence_id?: string;
};
type Candidate = Choice & {
  source: string;
  source_url: string;
  product_name: string | null;
  brand: string | null;
  quantity: string | null;
  license: string;
};
type Discovery = {
  candidates: Candidate[];
  receiver_photos: string[];
  web_search_enabled: boolean;
  unavailable: string[];
  registered_name: string;
  registered_brand: string | null;
  registered_quantity: string | null;
  registered_variant: string | null;
};
type Media = {
  width: number;
  height: number;
  id: string;
  alt_text: string;
  state: 'UPLOADED' | 'APPROVED' | 'PUBLISHED' | 'ARCHIVED';
};
function publicationProblem(error: unknown) {
  if (error instanceof GatewayError && error.code === 'PRODUCT_MEDIA_PRODUCT_NOT_ELIGIBLE')
    return 'Saved privately. Complete product approval, authenticity, eligible stock and listing / price setup, then publish here.';
  return error instanceof Error ? error.message : 'Image action failed';
}
type Compare = { status: string; observed: Record<string, string>; checks: Record<string, string> };

async function post(
  path: string,
  store: string,
  params: Record<string, string>,
  body: unknown,
  key: string
) {
  return operationsRequest(operationUrl(path, store, params), {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Idempotency-Key': key
    },
    body: JSON.stringify(body)
  });
}

function choiceParams(choice: Choice): Record<string, string> {
  return Object.fromEntries(
    Object.entries(choice).filter(([, value]) => typeof value === 'string')
  ) as Record<string, string>;
}

function Suggestion({
  store,
  version,
  choice,
  title,
  detail,
  source,
  onPreview,
  conflict = false,
  rank,
  onSaved
}: {
  store: string;
  version: string;
  choice: Choice;
  title: string;
  detail: string;
  source?: string;
  onPreview: (features: Float32Array) => void;
  conflict?: boolean;
  rank?: number;
  onSaved: () => void;
}) {
  const [chosen, setChosen] = useState(false);
  const [rights, setRights] = useState('');
  const [match, setMatch] = useState(false);
  const [permitted, setPermitted] = useState(false);
  const [comparison, setComparison] = useState<Compare | null>(null);
  const [checksum, setChecksum] = useState('');
  const [image, setImage] = useState('');
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState('');
  const [importKey, setImportKey] = useState('');
  const [publishKey, setPublishKey] = useState('');
  const url = operationUrl(base + '/preview', store, {
    version_id: version,
    ...choiceParams(choice)
  });
  useEffect(() => {
    const controller = new AbortController();
    let objectUrl = '';
    let disposed = false;
    fetch(url, { signal: controller.signal, cache: 'no-store' })
      .then(async (response) => {
        if (!response.ok) throw new Error('Preview unavailable');
        const blob = await response.blob();
        const digest = await crypto.subtle.digest('SHA-256', await blob.arrayBuffer());
        if (disposed) return;
        objectUrl = URL.createObjectURL(blob);
        setImage(objectUrl);
        setChecksum(
          Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('')
        );
      })
      .catch(() => {
        if (!disposed)
          setProblem('Image preview unavailable. Try the original source or another photo.');
      });
    return () => {
      disposed = true;
      controller.abort();
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [url]);
  async function compare() {
    setBusy(true);
    setProblem('');
    try {
      setComparison(
        (await post(
          base + '/compare',
          store,
          { version_id: version },
          choice,
          crypto.randomUUID()
        )) as Compare
      );
    } catch (error) {
      setProblem(error instanceof Error ? error.message : 'AI check unavailable');
    } finally {
      setBusy(false);
    }
  }
  async function save() {
    setBusy(true);
    setProblem('');
    const key = importKey || crypto.randomUUID();
    setImportKey(key);
    try {
      const saved = (await post(
        base + '/import',
        store,
        { version_id: version },
        {
          ...choice,
          expected_checksum: checksum,
          exact_match_confirmed: true,
          rights_reason: rights.trim()
        },
        key
      )) as Media;
      const publicationKey = publishKey || crypto.randomUUID();
      setPublishKey(publicationKey);
      try {
        if (saved.state !== 'PUBLISHED') {
          await post(
            prefix + '/media/{media_id}/state',
            store,
            { media_id: saved.id },
            { action: 'publish' },
            publicationKey
          );
        }
        setProblem('Image published. It is visible whenever the product is eligible for sale.');
      } catch (error) {
        setProblem(
          'Image saved. ' +
            publicationProblem(error) +
            ' Check Saved catalogue images below before retrying.'
        );
      }
      setChosen(false);
      onSaved();
      setImportKey('');
      setPublishKey('');
    } catch (error) {
      setProblem(error instanceof Error ? error.message : 'Unable to save image');
    } finally {
      setBusy(false);
    }
  }
  return (
    <article className='grid min-w-0 content-start gap-2 rounded-xl border p-3'>
      {conflict ? (
        <p className='text-sm font-semibold text-destructive'>Possible size mismatch. Check the pack shown in the photo.</p>
      ) : rank ? (
        <p className='text-sm font-medium text-primary'>Visual similarity rank {rank}</p>
      ) : null}
      {image ? (
        <a href={image} target='_blank' rel='noopener noreferrer' aria-label='Open full image'>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={image} alt={title} className='h-44 w-full rounded-lg bg-white object-contain'
            onLoad={event => {
              const features = previewFeatures(event.currentTarget);
              if (features) onPreview(features);
            }} />
        </a>
      ) : (
        <p className='min-h-20 text-sm text-muted-foreground'>{problem ? 'Preview unavailable' : 'Preparing image preview…'}</p>
      )}
      <h4 className='font-semibold text-sm'>{title}</h4>
      <p className='text-sm text-muted-foreground'>{detail}</p>
      {source && (
        <a
          href={source}
          target='_blank'
          rel='noopener noreferrer'
          className='text-primary underline text-sm'
        >
          Original source and image rights
        </a>
      )}
      <div className='flex flex-wrap gap-2'>
        <Button type='button' variant='outline' disabled={busy || !checksum} onClick={compare}>
          AI label check
        </Button>
        <Button type='button' disabled={!checksum || busy} onClick={() => setChosen(!chosen)}>
          Use this image
        </Button>
      </div>
      {comparison && (
        <div className='rounded-lg bg-muted p-2 text-sm'>
          <p className='font-medium'>AI-read packaging — compare with registered details</p>
          {Object.entries(comparison.checks).map(([key, status]) => (
            <p key={key}>
              {key.replaceAll('_', ' ')}: {comparison.observed[key] ?? 'Unreadable'} —{' '}
              {status === 'MATCH'
                ? 'Matches'
                : status === 'DIFFERENT'
                  ? 'Check difference'
                  : 'Needs manual review'}
            </p>
          ))}
          {!Object.keys(comparison.observed).length && (
            <p>No readable identity details. Manual review required.</p>
          )}
        </div>
      )}
      {chosen && (
        <div className='grid gap-2 border-t pt-3 text-sm'>
          <label className='flex gap-2'>
            <input
              type='checkbox'
              checked={match}
              disabled={busy}
              onChange={(e) => {
                setMatch(e.target.checked);
                setImportKey('');
                setPublishKey('');
              }}
            />
            Exact product, variant, pack size and clean packaging match
          </label>
          <label className='flex gap-2'>
            <input
              type='checkbox'
              checked={permitted}
              disabled={busy}
              onChange={(e) => {
                setPermitted(e.target.checked);
                setImportKey('');
                setPublishKey('');
              }}
            />
            I confirm commercial reuse permission without unmet attribution or license obligations,
            and no private information or watermark is visible
          </label>
          <label className='grid gap-1'>
            Permission / own photo reference
            <textarea
              className='rounded-md border bg-background p-2'
              rows={2}
              maxLength={500}
              value={rights}
              disabled={busy}
              onChange={(e) => {
                setRights(e.target.value);
                setImportKey('');
                setPublishKey('');
              }}
              placeholder='Manufacturer permission, supplier asset authorization or own photograph'
            />
          </label>
          <Button
            type='button'
            disabled={busy || !match || !permitted || rights.trim().length < 10}
            onClick={save}
          >
            {busy ? 'Working…' : 'Save & publish image'}
          </Button>
          <p className='text-xs text-muted-foreground'>
            Review the photo before saving. If the product is not eligible yet, the image remains
            private until you publish it.
          </p>
        </div>
      )}
      {problem && (
        <p role='status' className='text-sm'>
          {problem}
        </p>
      )}
    </article>
  );
}

function ImageDiscoveryStudio({ data, store, version, onSaved }: {
  data: Discovery;
  store: string;
  version: string;
  onSaved: () => void;
}) {
  const [selected, select] = useState('');
  const [features, setFeatures] = useState<Record<string, Float32Array>>({});
  const reference = data.receiver_photos.includes(selected) ? selected : data.receiver_photos[0];
  const record = (id: string) => (value: Float32Array) =>
    setFeatures(previous => ({ ...previous, [id]: value }));
  const ranked = data.candidates.map(candidate => {
    const id = candidate.provider + candidate.token;
    const conflict = sizeConflict(data.registered_quantity,
      [candidate.product_name, candidate.quantity].join(' '));
    return { candidate, id, conflict, score: similarity(features[reference], features[id]) };
  }).toSorted((a, b) => Number(a.conflict) - Number(b.conflict) || b.score - a.score);
  return (
    <section className='grid gap-3' aria-label='Image discovery studio'>
      <h4 className='font-semibold'>Image discovery studio</h4>
      <p className='text-sm text-muted-foreground'>
        Searches use registered product details. This browser compares colours and layout with
        the receiver photo. Check the brand, variant, size and usage rights before publishing.
      </p>
      <div className={'grid items-start gap-3 ' + (reference ? 'md:grid-cols-2' : '')}>
        {reference && (
          <div className='grid min-w-0 gap-2 md:sticky md:top-2'>
            {data.receiver_photos.length > 1 && (
              <select aria-label='Reference photograph' className='rounded border bg-background p-2'
                value={reference} onChange={event => select(event.target.value)}>
                {data.receiver_photos.map((id, index) =>
                  <option key={id} value={id}>Receiver photo {index + 1}</option>)}
              </select>
            )}
            <Suggestion key={reference} store={store} version={version}
              choice={{ provider: 'receiver', evidence_id: reference }}
              title='Receiver front photo' detail='Reference for comparison. Check background and privacy before reuse.'
              onPreview={record(reference)} onSaved={onSaved} />
          </div>
        )}
        <div className='grid min-w-0 gap-3'>
          {!reference && <p className='text-sm'>No front photo available for visual comparison.</p>}
          {!ranked.length && <p className='text-sm'>No external suggestions found.</p>}
          {ranked.length > 0 && ranked.every(row => row.conflict) && (
            <p className='text-sm'>All listings mention a different size. You can still select any photo for review.</p>
          )}
          {ranked.map(({ candidate: c, id, conflict, score }, index) => (
            <Suggestion key={id} store={store} version={version}
              choice={{ provider: c.provider, barcode: c.barcode, token: c.token }}
              title={c.product_name ?? c.source}
              detail={[c.source, c.brand, c.quantity, c.license].filter(Boolean).join(' · ')}
              source={c.source_url} onSaved={onSaved} onPreview={record(id)}
              rank={score >= 0 && !conflict ? index + 1 : undefined} conflict={conflict} />
          ))}
        </div>
      </div>
    </section>
  );
}

export function ProductMarketingImages({ store, version, barcodes }: { store: string; version: string; barcodes?: ReviewBarcode[] }) {
  const cache = useQueryClient();
  const key = ['marketing-media', store, version];
  const discovery = useQuery({
    queryKey: ['marketing-discovery', store, version],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(base, store, { version_id: version }), {
        signal
      }) as Promise<Discovery>,
    retry: false,
    staleTime: 300000,
    refetchOnWindowFocus: false
  });
  const media = useQuery({
    queryKey: key,
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(mediaPath, store, { version_id: version }), {
        signal
      }) as Promise<Media[]>
  });
  const [notice, setNotice] = useState('');
  const [working, setWorking] = useState(false);
  const [command, setCommand] = useState<{ id: string; action: string; key: string } | null>(null);
  async function upload(form: HTMLFormElement) {
    const body = new FormData(form);
    const file = body.get('file');
    if (!(file instanceof File) || !file.size || file.size > 4194304) {
      setNotice('Choose a JPG, PNG or WebP file up to 4 MB.');
      return;
    }
    setWorking(true);
    setNotice('');
    try {
      await operationsRequest(operationUrl(mediaPath, store, { version_id: version }), {
        method: 'POST',
        headers: { 'Idempotency-Key': crypto.randomUUID() },
        body
      });
      form.reset();
      setNotice('Saved privately. Review the photo below before publishing.');
      await media.refetch();
      await cache.invalidateQueries({
        predicate: ({ queryKey }) => queryKey.includes('publication-images') && queryKey.includes(version)
      });
    } catch (e) {
      setNotice(e instanceof Error ? e.message : 'Upload failed.');
    } finally {
      setWorking(false);
    }
  }
  async function change(id: string, action: string) {
    setWorking(true);
    setNotice('');
    const request =
      command?.id === id && command.action === action
        ? command
        : { id, action, key: crypto.randomUUID() };
    setCommand(request);
    try {
      await post(
        prefix + '/media/{media_id}/state',
        store,
        { media_id: id },
        { action },
        request.key
      );
      setNotice(
        'Image ' +
          (action === 'approve' ? 'approved' : action === 'publish' ? 'published' : 'archived') +
          '.'
      );
      setCommand(null);
      await media.refetch();
    } catch (error) {
      setNotice(publicationProblem(error));
    } finally {
      setWorking(false);
    }
  }
  async function searchAgain() {
    setWorking(true);
    setNotice('');
    try {
      const data = (await operationsRequest(
        operationUrl(base, store, { version_id: version, refresh: 'true' })
      )) as Discovery;
      cache.setQueryData(['marketing-discovery', store, version], data);
    } catch (error) {
      setNotice(error instanceof Error ? error.message : 'Search failed');
    } finally {
      setWorking(false);
    }
  }
  return (
    <section className='grid gap-4 rounded-xl border p-4' aria-label='Customer marketing images'>
      <div className='flex flex-wrap justify-between gap-2'>
        <div>
          <h3 className='font-semibold'>Customer marketing images</h3>
          <p className='text-sm text-muted-foreground'>
            Automatic barcode suggestions and front packaging photos
          </p>
        </div>
        <Button
          type='button'
          variant='outline'
          disabled={working || discovery.isFetching}
          onClick={searchAgain}
        >
          Search again
        </Button>
      </div>
      <SmartConsumer media={media.data} store={store} version={version} barcodes={barcodes} />
      <details className='rounded-lg border p-3'>
        <summary className='cursor-pointer font-medium'>Upload a product photo</summary>
        <form className='mt-3 grid gap-3 text-sm' onSubmit={(event) => {
          event.preventDefault();
          event.stopPropagation();
          void upload(event.currentTarget);
        }}>
          <label className='grid gap-1'>JPG, PNG or WebP up to 4 MB
            <input type='file' name='file' accept='image/jpeg,image/png,image/webp' required />
          </label>
          <label className='grid gap-1'>Image description
            <input className='rounded border bg-background p-2' name='alt_text' required
              maxLength={160} pattern='.*\S.*' placeholder='Describe the product and pack size' />
          </label>
          <label><input type='checkbox' required /> I have permission to use this photo.</label>
          <Button type='submit' disabled={working}>Save privately</Button>
        </form>
      </details>
      {discovery.isFetching && <p role='status'>Finding matching product images…</p>}
      {discovery.isError && (
        <p role='alert'>Image discovery unavailable. Retry or upload an authorized packshot.</p>
      )}
      {discovery.data && (
        <>
          <p className='text-sm font-medium'>
            {[
              discovery.data.registered_name,
              discovery.data.registered_brand,
              discovery.data.registered_variant,
              discovery.data.registered_quantity
            ]
              .filter(Boolean)
              .join(' · ')}
          </p>
          {!discovery.data.candidates.some(
            (c) => c.provider !== 'web' && c.provider !== 'commons'
          ) && (
            <p className='text-sm'>
              No additional barcode matches. Review web suggestions, use a suitable
              front photo or upload an authorized manufacturer image.
            </p>
          )}
          {!discovery.data.web_search_enabled && (
            <p className='text-xs text-muted-foreground'>
              Free barcode sources, Wikimedia Commons and front photos are available. General web
              search is disabled.
            </p>
          )}
          {!!discovery.data.unavailable.length && (
            <p className='text-sm'>Unavailable sources: {discovery.data.unavailable.join(', ')}</p>
          )}
          <ImageDiscoveryStudio key={store + version + discovery.dataUpdatedAt}
            data={discovery.data} store={store} version={version}
            onSaved={() => void media.refetch()} />
        </>
      )}
      <h4 className='font-semibold'>Saved catalogue images</h4>
      {media.isFetching && <p role='status'>Loading saved images…</p>}
      {media.isError && <p role='alert'>Saved images could not be loaded.</p>}
      {!media.data?.filter((m) => m.state !== 'ARCHIVED').length && (
        <p className='text-sm text-muted-foreground'>No active marketing images saved yet.</p>
      )}
      <div className='grid gap-3 sm:grid-cols-2'>
        {media.data
          ?.filter((m) => m.state !== 'ARCHIVED')
          .map((m) => (
            <article key={m.id} className='grid gap-2 rounded-lg border p-3'>
              <div className='grid grid-cols-2 gap-2'>
                {(['original', 'studio'] as const).map(preset => (
                  <figure key={preset} className='min-w-0'>
                    <figcaption className='mb-1 text-xs font-semibold'>
                      {preset === 'original' ? 'Original' : 'Customer view'}
                    </figcaption>
                    <a
                      href={operationUrl(prefix + '/media/{media_id}/preview', store, {media_id: m.id, preset})}
                      target='_blank' rel='noreferrer'
                    >
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      <img
                        src={operationUrl(prefix + '/media/{media_id}/preview', store, {media_id: m.id, preset})}
                        loading='lazy' alt={m.alt_text + ' ' + preset}
                        className='aspect-square w-full rounded-lg border bg-white object-contain'
                      />
                    </a>
                  </figure>
                ))}
              </div>
              {Math.max(m.width, m.height) < 600 && (
                <p className='text-xs font-medium text-destructive'>Low resolution. Check that the label is readable.</p>
              )}
              {m.state !== 'PUBLISHED' && (
                <p className='text-xs text-muted-foreground'>Check the edges, label and pack count before publishing.</p>
              )}
              <p className='text-sm'>
                {m.state === 'UPLOADED'
                  ? 'Saved privately; ready to publish when product eligible'
                  : m.state === 'APPROVED'
                    ? 'Approved — ready to publish when product eligible'
                    : 'Visible to customers when product eligible'}
              </p>
              {(m.state === 'UPLOADED' || m.state === 'APPROVED') && (
                <Button type='button' disabled={working} onClick={() => change(m.id, 'publish')}>
                  Publish image
                </Button>
              )}
              <Button
                type='button'
                variant='outline'
                disabled={working}
                onClick={() => change(m.id, 'archive')}
              >
                Archive image
              </Button>
            </article>
          ))}
      </div>
      {notice && (
        <p role='status' className='text-sm'>
          {notice}
        </p>
      )}
      <p className='text-xs text-muted-foreground'>
        The original receiving evidence stays private. An authorized Manager can publish the
        reviewed catalogue copy directly. Product eligibility and private receiving evidence
        safeguards remain unchanged.
      </p>
    </section>
  );
}

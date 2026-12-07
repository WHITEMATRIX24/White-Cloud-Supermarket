import { targetFor } from '@/features/operations/api/contract';
import {
  currentSession,
  isSuperAdmin,
  permittedStore,
  staffFetch,
  validMutationOrigin
} from '@/features/operations/api/session';
import { printableDocuments, reportsOperation } from '@/features/operations/api/workspaces';
import { z } from 'zod';

const uuid = z.uuid();
const noCache = { 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff' };

class RequestTooLarge extends Error {}

async function boundedBody(request: Request, limit: number): Promise<ArrayBuffer> {
  const reader = request.body?.getReader();
  const bytes = new Uint8Array(limit);
  let size = 0;
  if (reader) {
    try {
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        if (size + value.length > limit) {
          await reader.cancel();
          throw new RequestTooLarge();
        }
        bytes.set(value, size);
        size += value.length;
      }
    } finally {
      reader.releaseLock();
    }
  }
  return bytes.buffer.slice(0, size);
}

async function exchange(request: Request, method: 'GET' | 'POST' | 'PUT' | 'PATCH') {
  try {
    const write = method !== 'GET';
    if (write && !validMutationOrigin(request))
      return new Response(null, { status: 403, headers: noCache });
    const params = new URL(request.url).searchParams;
    const template = params.get('operation');
    const store = params.get('workspace');
    if (
      !template ||
      params.getAll('operation').length !== 1 ||
      params.getAll('workspace').length > 1 ||
      (store && !uuid.safeParse(store).success)
    ) {
      return new Response(null, { status: 422, headers: noCache });
    }
    const session = await currentSession();
    if (!session) return new Response(null, { status: 401, headers: noCache });
    if (
      (store && !permittedStore(session.identity, store)) ||
      ((!store || template.startsWith('/v1/admin/')) && !isSuperAdmin(session.identity))
    ) {
      return new Response(null, { status: 403, headers: noCache });
    }
    const target = targetFor(method, template, params);
    if (!target) return new Response(null, { status: 404, headers: noCache });
    const headers = new Headers({ Authorization: 'Bearer ' + session.access });
    let body: string | FormData | undefined;
    if (write) {
      const key = request.headers.get('Idempotency-Key');
      const contentType = request.headers.get('content-type') ?? '';
      if (
        !uuid.safeParse(key).success ||
        !contentType.startsWith(target.multipart ? 'multipart/form-data;' : 'application/json')
      ) {
        return new Response(null, { status: 422, headers: noCache });
      }
      const input = await boundedBody(request, target.multipart ? 4 * 1024 * 1024 + 8192 : 65536);
      if (target.multipart) {
        const form = await new Response(input, {
          headers: { 'Content-Type': contentType }
        }).formData();
        const filename = form.get('file');
        const caption = form.get('alt_text');
        const displayOrder = form.get('display_order');
        if (
          [...form.keys()].some(
            (name) =>
              !['file', 'alt_text', 'display_order'].includes(name) ||
              form.getAll(name).length !== 1
          ) ||
          !(filename instanceof File) ||
          typeof caption !== 'string' ||
          filename.size > 4 * 1024 * 1024 ||
          !['image/jpeg', 'image/png', 'image/webp'].includes(filename.type) ||
          (displayOrder !== null && typeof displayOrder !== 'string')
        ) {
          return new Response(null, { status: 422, headers: noCache });
        }
        body = form;
      } else {
        const payload = z
          .record(z.string(), z.unknown())
          .parse(JSON.parse(new TextDecoder().decode(input)));
        if (target.bodyRequiresStore) {
          if (!store || (payload.store_id && payload.store_id !== store)) {
            return new Response(null, { status: 403, headers: noCache });
          }
          payload.store_id = store;
        }
        body = JSON.stringify(payload);
        headers.set('Content-Type', 'application/json');
      }
      headers.set('Idempotency-Key', key!);
    }
    const upstream = await staffFetch(target.path, {
      method,
      headers,
      body,
      signal: request.signal
    });
    const outgoing = new Headers(noCache);
    const type = upstream.headers.get('content-type')?.split(';')[0];
    if (type === 'text/html' && upstream.ok) {
      if (
        template !== reportsOperation &&
        (!template.endsWith('/print') || !printableDocuments.has(template.slice(0, -6)))
      )
        return new Response(null, { status: 502, headers: noCache });
      outgoing.set(
        'Content-Security-Policy',
        "default-src 'none'; img-src 'self' data:; style-src 'unsafe-inline'; sandbox allow-modals"
      );
    } else if (
      type &&
      !['application/json', 'application/pdf', 'image/png', 'image/jpeg', 'image/webp'].includes(
        type
      )
    ) {
      return new Response(null, { status: upstream.ok ? 502 : upstream.status, headers: noCache });
    }
    if (type) outgoing.set('Content-Type', type);
    if (type === 'application/pdf') outgoing.set('Content-Disposition', 'attachment');
    return new Response(upstream.body, { status: upstream.status, headers: outgoing });
  } catch (error) {
    const status =
      error instanceof RequestTooLarge
        ? 413
        : error instanceof SyntaxError || error instanceof z.ZodError
          ? 422
          : 503;
    return new Response(null, { status, headers: noCache });
  }
}

export const GET = (request: Request) => exchange(request, 'GET');
export const POST = (request: Request) => exchange(request, 'POST');
export const PUT = (request: Request) => exchange(request, 'PUT');
export const PATCH = (request: Request) => exchange(request, 'PATCH');

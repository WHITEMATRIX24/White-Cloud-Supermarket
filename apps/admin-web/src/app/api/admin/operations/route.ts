import { targetFor } from '@/features/operations/api/contract';
import {
  currentSession,
  isSuperAdmin,
  permittedStore,
  staffFetch,
  validMutationOrigin
} from '@/features/operations/api/session';
import { printableDocuments, reportsOperation } from '@/features/operations/api/workspaces';
import { boundedBody, RequestTooLarge } from '@/features/operations/api/request-body';
import { z } from 'zod';

const uuid = z.uuid();
const noCache = { 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff' };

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
      const evidenceUpload = template === '/v1/staff/ingestion/evidence';
      const returnDisposal =
        template ===
        '/v1/manager/stores/{store_id}/support-cases/{case_id}/return/disposal/{scan_id}';
      const maxFileBytes = (evidenceUpload || returnDisposal ? 8 : 4) * 1024 * 1024;
      const input = await boundedBody(request, target.multipart ? maxFileBytes + 8192 : 65536);
      if (target.multipart) {
        const form = await new Response(input, {
          headers: { 'Content-Type': contentType }
        }).formData();
        const filename = form.get('file');
        if (template === '/v1/manager/stores/{store_id}/products/{version_id}/banners') {
          if (!(filename instanceof File) || !filename.size || filename.size > maxFileBytes ||
              !['image/jpeg','image/png','image/webp'].includes(filename.type) ||
              [...form.keys()].some(k=>!['starts_at','ends_at','file'].includes(k)||form.getAll(k).length!==1) ||
              ['starts_at','ends_at'].some(k=>typeof form.get(k)!=='string'||!Number.isFinite(Date.parse(String(form.get(k)))))) {
            return new Response(null,{status:422,headers:noCache});
          }
          body=form;
        } else if (template === '/v1/staff/ingestion/evidence') {
          const category = form.get('category');
          if (
            !store ||
            [...form.keys()].some(
              (name) => !['file', 'category'].includes(name) || form.getAll(name).length !== 1
            ) ||
            typeof category !== 'string' ||
            !['LABEL', 'PRODUCT_IMAGE', 'PRODUCT', 'FRONT', 'LOT'].includes(category) ||
            !(filename instanceof File) ||
            !filename.size ||
            filename.size > maxFileBytes ||
            !['image/jpeg', 'image/png'].includes(filename.type)
          )
            return new Response(null, { status: 422, headers: noCache });
          form.set('store_id', store);
          body = form;
        } else if (returnDisposal) {
          const reason = form.get('reason');
          if (
            [...form.keys()].some(
              (name) => !['file', 'reason'].includes(name) || form.getAll(name).length !== 1
            ) ||
            typeof reason !== 'string' ||
            reason.trim().length < 4 ||
            reason.length > 240 ||
            !(filename instanceof File) ||
            !filename.size ||
            filename.size > maxFileBytes ||
            !['image/jpeg', 'image/png'].includes(filename.type)
          )
            return new Response(null, { status: 422, headers: noCache });
          body = form;
        } else if (template === '/v1/manager/stores/{store_id}/categories/{category_id}/presentation') {
          const mode = form.get('image_action');
          const icon = form.get('icon_key');
          const order = form.get('display_order');
          const revision = form.get('expected_revision');
          const reason = form.get('reason');
          if (
            [...form.keys()].some(name => !['file','image_action','icon_key','display_order','expected_revision','reason'].includes(name) || form.getAll(name).length !== 1) ||
            typeof mode !== 'string' || !['keep','replace','remove'].includes(mode) ||
            (icon !== null && (typeof icon !== 'string' || !['produce','dairy','pantry','snacks','drinks','personal','home','basket'].includes(icon))) ||
            (order !== null && (typeof order !== 'string' || !/^\d+$/.test(order) || Number(order) > 10000)) ||
            typeof revision !== 'string' || !/^\d+$/.test(revision) ||
            typeof reason !== 'string' || reason.trim().length < 3 || reason.length > 500 ||
            (mode === 'replace' ? !(filename instanceof File) || !filename.size || filename.size > maxFileBytes || !['image/jpeg','image/png','image/webp'].includes(filename.type) : filename !== null)
          ) return new Response(null, { status: 422, headers: noCache });
          body = form;
        } else {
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
        }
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
      type === 'text/csv' &&
      upstream.ok &&
      template === reportsOperation &&
      params.get('output') === 'csv'
    ) {
      outgoing.set('Content-Disposition', 'attachment; filename="white-cloud-report.csv"');
      const truncated = upstream.headers.get('x-report-truncated');
      if (truncated) outgoing.set('X-Report-Truncated', truncated);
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

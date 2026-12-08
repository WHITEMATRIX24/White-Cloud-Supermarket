import { staffFetch, validMutationOrigin } from '@/features/operations/api/session';
import { boundedBody, RequestTooLarge } from '@/features/operations/api/request-body';
import { z } from 'zod';

const input = z
  .object({
    login_name: z.string().min(3).max(64),
    enrollment_code: z.string().regex(/^[a-f0-9]{64}$/),
    password: z.string().min(15).max(256)
  })
  .strict();
const headers = { 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff' };

export async function POST(request: Request) {
  try {
    if (!validMutationOrigin(request)) return new Response(null, { status: 403, headers });
    const encoded = new TextDecoder().decode(await boundedBody(request, 4096));
    const body = input.parse(JSON.parse(encoded));
    const result = await staffFetch('/v1/staff/auth/enrollment', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
    if (!result.ok) return new Response(null, { status: result.status, headers });
    return Response.json(await result.json(), { headers });
  } catch (error) {
    return new Response(null, {
      status:
        error instanceof RequestTooLarge
          ? 413
          : error instanceof SyntaxError || error instanceof z.ZodError
            ? 422
            : 503,
      headers
    });
  }
}

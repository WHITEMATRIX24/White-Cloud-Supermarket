import { staffFetch, validMutationOrigin } from '@/features/operations/api/session';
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
    const reader = request.body?.getReader();
    const decoder = new TextDecoder();
    let encoded = '';
    if (!reader) return new Response(null, { status: 422, headers });
    for (;;) {
      const chunk = await reader.read();
      if (chunk.done) break;
      encoded += decoder.decode(chunk.value, { stream: true });
      if (encoded.length > 4096) {
        await reader.cancel();
        return new Response(null, { status: 413, headers });
      }
    }
    const body = input.parse(JSON.parse(encoded + decoder.decode()));
    const result = await staffFetch('/v1/staff/auth/enrollment', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
    if (!result.ok) return new Response(null, { status: result.status, headers });
    return Response.json(await result.json(), { headers });
  } catch (error) {
    return new Response(null, {
      status: error instanceof SyntaxError || error instanceof z.ZodError ? 422 : 503,
      headers
    });
  }
}

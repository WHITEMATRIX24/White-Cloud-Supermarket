import {
  currentSession,
  login,
  logout,
  validMutationOrigin
} from '@/features/operations/api/session';
import { z } from 'zod';

const credentials = z
  .object({
    login_name: z.string().trim().min(3).max(64),
    password: z.string().min(1).max(256),
    totp_code: z.string().regex(/^\d{6}$/)
  })
  .strict();
const noCache = { 'Cache-Control': 'private, no-store' };

export async function POST(request: Request) {
  try {
    if (!validMutationOrigin(request)) return new Response(null, { status: 403, headers: noCache });
    const input = await request.text();
    if (input.length > 4096) return new Response(null, { status: 413, headers: noCache });
    const parsed = credentials.safeParse(JSON.parse(input));
    if (!parsed.success) return new Response(null, { status: 422, headers: noCache });
    return new Response(null, { status: await login(parsed.data), headers: noCache });
  } catch (error) {
    return new Response(null, {
      status: error instanceof SyntaxError ? 422 : 503,
      headers: noCache
    });
  }
}

export async function DELETE(request: Request) {
  try {
    if (!validMutationOrigin(request)) return new Response(null, { status: 403, headers: noCache });
    await logout();
    return new Response(null, { status: 204, headers: noCache });
  } catch {
    return new Response(null, { status: 503, headers: noCache });
  }
}

export async function GET() {
  try {
    const session = await currentSession();
    if (!session) return new Response(null, { status: 401, headers: noCache });
    return Response.json(session.identity, { headers: noCache });
  } catch {
    return new Response(null, { status: 503, headers: noCache });
  }
}

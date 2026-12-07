import { randomBytes } from 'node:crypto';
import { cookies } from 'next/headers';
import { z } from 'zod';
import {
  createSession,
  deleteSession,
  openSession,
  readSession,
  replaceSession,
  sealSession
} from './session-store';

const storeSchema = z.object({
  id: z.uuid(),
  name: z.string(),
  code: z.string(),
  timezone: z.string(),
  is_active: z.boolean()
});
export type Store = z.infer<typeof storeSchema>;
const identitySchema = z.object({
  user_id: z.uuid(),
  display_name: z.string(),
  mfa_verified: z.boolean(),
  roles: z.array(
    z.object({ role_code: z.string(), store_id: z.uuid().nullable(), store: storeSchema.nullish() })
  )
});
export type Identity = z.infer<typeof identitySchema>;
const tokenSchema = z.object({
  access_token: z.string(),
  refresh_token: z.string(),
  access_expires_at: z.iso.datetime({ offset: true }),
  refresh_expires_at: z.iso.datetime({ offset: true })
});
type Tokens = z.infer<typeof tokenSchema>;
const sessionSchema = z.object({ tokens: tokenSchema, userId: z.uuid(), expires: z.number() });
const maxSessionAge = 8 * 60 * 60;
const cookieName = 'wc-admin-session';
const pendingRefresh = 'refresh:';
const refreshDeadline = 25000;
const validId = /^[\w-]{43}$/;

export function configuredOrigin(key: 'ADMIN_API_ORIGIN' | 'ADMIN_APP_ORIGIN'): string {
  const value = process.env[key];
  const url = value
    ? new URL(value)
    : new URL(key === 'ADMIN_API_ORIGIN' ? 'http://127.0.0.1:8000' : 'http://localhost:3000');
  const loopback = ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname);
  if (
    url.pathname !== '/' ||
    url.search ||
    url.hash ||
    url.username ||
    url.password ||
    !(
      url.protocol === 'https:' ||
      (url.protocol === 'http:' &&
        (loopback || (key === 'ADMIN_API_ORIGIN' && url.hostname === 'api')))
    )
  )
    throw new Error('Invalid Admin origin configuration');
  return url.origin;
}

export function validMutationOrigin(request: Request): boolean {
  return (
    request.headers.get('origin') === configuredOrigin('ADMIN_APP_ORIGIN') &&
    !['cross-site', 'same-site'].includes(request.headers.get('sec-fetch-site') ?? '')
  );
}

export function canUseAdmin(identity: Identity): boolean {
  return (
    identity.mfa_verified &&
    identity.roles.some(
      (role) =>
        (role.role_code === 'SUPER_ADMIN' && !role.store_id) ||
        (role.role_code === 'MANAGER' && !!role.store_id)
    )
  );
}

export function isSuperAdmin(identity: Identity): boolean {
  return (
    identity.mfa_verified &&
    identity.roles.some((role) => role.role_code === 'SUPER_ADMIN' && !role.store_id)
  );
}

export function permittedStore(identity: Identity, store: string): boolean {
  return (
    isSuperAdmin(identity) ||
    identity.roles.some(
      (grant) => identity.mfa_verified && grant.role_code === 'MANAGER' && grant.store_id === store
    )
  );
}

export function staffFetch(path: string, init: RequestInit = {}): Promise<Response> {
  return fetch(configuredOrigin('ADMIN_API_ORIGIN') + path, {
    ...init,
    cache: 'no-store',
    redirect: 'error',
    signal: init.signal
      ? AbortSignal.any([init.signal, AbortSignal.timeout(20000)])
      : AbortSignal.timeout(20000)
  });
}

function authPost(path: string, body: unknown): Promise<Response> {
  return staffFetch('/v1/staff/auth/' + path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body)
  });
}

function identityRequest(token: string): Promise<Response> {
  return staffFetch('/v1/staff/auth/me', { headers: { Authorization: 'Bearer ' + token } });
}

function revoke(token: string): Promise<Response> {
  return staffFetch('/v1/staff/auth/logout', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + token }
  });
}

export async function login(input: {
  login_name: string;
  password: string;
  totp_code: string;
}): Promise<number> {
  const response = await authPost('login', input);
  if (!response.ok) return response.status;
  const tokens = tokenSchema.parse(await response.json());
  const identityResponse = await identityRequest(tokens.access_token);
  if (!identityResponse.ok) return identityResponse.status;
  const identity = identitySchema.parse(await identityResponse.json());
  if (!canUseAdmin(identity)) {
    await revoke(tokens.access_token).catch(() => undefined);
    return 403;
  }
  const cookie = await cookies();
  const previous = cookie.get(cookieName)?.value;
  const now = Date.now();
  const id = randomBytes(32).toString('base64url');
  const expires = Math.min(now + maxSessionAge * 1000, Date.parse(tokens.refresh_expires_at));
  try {
    if (previous && validId.test(previous)) await invalidate(previous);
    await createSession(
      id,
      sealSession(id, { tokens, userId: identity.user_id, expires }),
      expires - now
    );
  } catch (error) {
    await revoke(tokens.access_token).catch(() => undefined);
    throw error;
  }
  cookie.set(cookieName, id, {
    httpOnly: true,
    secure: configuredOrigin('ADMIN_APP_ORIGIN').startsWith('https:'),
    sameSite: 'strict',
    path: '/',
    maxAge: Math.ceil((expires - now) / 1000)
  });
  return 204;
}

async function refresh(id: string, expected: string, session: z.infer<typeof sessionSchema>) {
  const marker = pendingRefresh + Date.now() + ':' + randomBytes(16).toString('hex');
  if (!(await replaceSession(id, expected, marker))) return;
  let tokens: Tokens | undefined;
  try {
    const response = await authPost('refresh', { refresh_token: session.tokens.refresh_token });
    if (response.status === 401) return;
    if (!response.ok) throw new Error('Staff session refresh unavailable');
    tokens = tokenSchema.parse(await response.json());
    if (await replaceSession(id, marker, sealSession(id, { ...session, tokens })))
      tokens = undefined;
  } finally {
    // The marker contains no old refresh token, so an ambiguous rotation cannot be retried.
    if (tokens) await revoke(tokens.access_token).catch(() => undefined);
    await replaceSession(id, marker);
  }
}

export async function currentSession(): Promise<{ identity: Identity; access: string } | null> {
  const id = (await cookies()).get(cookieName)?.value;
  if (!id || !validId.test(id)) return null;
  let attemptedRefresh = false;
  const deadline = Date.now() + refreshDeadline;
  while (Date.now() < deadline) {
    const stored = await readSession(id);
    if (!stored) return null;
    if (stored.startsWith(pendingRefresh)) {
      const started = Number(stored.split(':')[1]);
      if (Date.now() >= started + refreshDeadline) await replaceSession(id, stored);
      else await new Promise((resolve) => setTimeout(resolve, 150));
      continue;
    }
    let session: z.infer<typeof sessionSchema>;
    try {
      session = sessionSchema.parse(openSession(id, stored));
    } catch {
      await replaceSession(id, stored);
      return null;
    }
    if (session.expires <= Date.now()) return null;
    const access = session.tokens.access_token;
    const response = await identityRequest(access);
    if ((await readSession(id)) !== stored) continue;
    if (response.status === 401 && !attemptedRefresh) {
      attemptedRefresh = true;
      await refresh(id, stored, session);
      continue;
    }
    if (response.status === 401) {
      await replaceSession(id, stored);
      return null;
    }
    if (!response.ok) throw new Error('Staff identity temporarily unavailable');
    const identity = identitySchema.parse(await response.json());
    if (!canUseAdmin(identity) || identity.user_id !== session.userId) {
      if (await replaceSession(id, stored)) await revoke(access).catch(() => undefined);
      return null;
    }
    return { identity, access };
  }
  throw new Error('Staff session rotation unavailable');
}

async function invalidate(id: string): Promise<void> {
  const stored = await deleteSession(id);
  if (stored && !stored.startsWith(pendingRefresh)) {
    try {
      const session = sessionSchema.parse(openSession(id, stored));
      await revoke(session.tokens.access_token).catch(() => undefined);
    } catch {
      // Unreadable ciphertext from a rotated key was already removed from Redis.
    }
  }
}

export async function logout(): Promise<void> {
  const cookie = await cookies();
  const id = cookie.get(cookieName)?.value;
  if (id && validId.test(id)) await invalidate(id);
  cookie.delete(cookieName);
}

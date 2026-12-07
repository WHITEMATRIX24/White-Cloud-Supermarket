import { randomBytes } from 'node:crypto';
import { cookies } from 'next/headers';
import { z } from 'zod';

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
interface Session {
  tokens: Tokens;
  userId: string;
  expires: number;
  refresh?: Promise<Tokens | null>;
}

const globals = globalThis as typeof globalThis & {
  whiteCloudAdminSessions?: Map<string, Session>;
};
const sessions = (globals.whiteCloudAdminSessions ??= new Map());
const maxSessionAge = 8 * 60 * 60;
const cookieName = 'wc-admin-session';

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
  const previousSession = previous ? sessions.get(previous) : undefined;
  if (previous && previousSession) {
    sessions.delete(previous);
    const current = (await previousSession.refresh?.catch(() => null)) ?? previousSession.tokens;
    await revoke(current.access_token).catch(() => undefined);
  }
  const now = Date.now();
  for (const [id, session] of sessions) {
    if (session.expires <= now) sessions.delete(id);
  }
  if (sessions.size >= 10000) {
    await revoke(tokens.access_token).catch(() => undefined);
    return 503;
  }
  const id = randomBytes(32).toString('base64url');
  sessions.set(id, {
    tokens,
    userId: identity.user_id,
    expires: Math.min(now + maxSessionAge * 1000, Date.parse(tokens.refresh_expires_at))
  });
  cookie.set(cookieName, id, {
    httpOnly: true,
    secure: configuredOrigin('ADMIN_APP_ORIGIN').startsWith('https:'),
    sameSite: 'strict',
    path: '/',
    maxAge: maxSessionAge
  });
  return 204;
}

async function refresh(id: string, session: Session, access: string): Promise<Tokens | null> {
  if (session.tokens.access_token !== access) return session.tokens;
  session.refresh ??= (async () => {
    try {
      const response = await authPost('refresh', { refresh_token: session.tokens.refresh_token });
      if (!response.ok) {
        if (response.status !== 401) throw new Error('Staff session refresh unavailable');
        sessions.delete(id);
        return null;
      }
      const tokens = tokenSchema.parse(await response.json());
      session.tokens = tokens;
      return tokens;
    } catch (error) {
      // An ambiguous refresh result may have consumed the old token.
      sessions.delete(id);
      throw error;
    } finally {
      session.refresh = undefined;
    }
  })();
  return session.refresh;
}

export async function currentSession(): Promise<{ identity: Identity; access: string } | null> {
  const id = (await cookies()).get(cookieName)?.value;
  if (!id) return null;
  const session = sessions.get(id);
  if (!session || session.expires <= Date.now()) {
    sessions.delete(id);
    return null;
  }
  let tokens = session.tokens;
  let response = await identityRequest(tokens.access_token);
  if (response.status === 401) {
    const updated = await refresh(id, session, tokens.access_token);
    if (!updated) return null;
    tokens = updated;
    response = await identityRequest(tokens.access_token);
  }
  if (response.status === 401) {
    sessions.delete(id);
    return null;
  }
  if (!response.ok) throw new Error('Staff identity temporarily unavailable');
  const identity = identitySchema.parse(await response.json());
  if (
    !canUseAdmin(identity) ||
    identity.user_id !== session.userId ||
    sessions.get(id) !== session
  ) {
    sessions.delete(id);
    return null;
  }
  return { identity, access: tokens.access_token };
}

export async function logout(): Promise<void> {
  const cookie = await cookies();
  const id = cookie.get(cookieName)?.value;
  cookie.delete(cookieName);
  if (!id) return;
  const session = sessions.get(id);
  sessions.delete(id);
  if (session) {
    const tokens = (await session.refresh?.catch(() => null)) ?? session.tokens;
    await revoke(tokens.access_token).catch(() => undefined);
  }
}

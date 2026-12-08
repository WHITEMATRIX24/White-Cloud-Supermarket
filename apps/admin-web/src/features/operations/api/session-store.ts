import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { createClient } from 'redis';

type Redis = ReturnType<typeof createClient>;
const globals = globalThis as typeof globalThis & {
  whiteCloudAdminRedis?: Promise<Redis>;
};

async function connection(): Promise<Redis> {
  const cached = globals.whiteCloudAdminRedis;
  if (cached) {
    const existing = await cached;
    if (existing.isReady) return existing;
    if (globals.whiteCloudAdminRedis === cached) globals.whiteCloudAdminRedis = undefined;
    return connection();
  }

  const address = process.env.ADMIN_SESSION_REDIS_URL;
  if (!address) throw new Error('Admin session Redis is required');
  const url = new URL(address);
  const privateHost = ['localhost', '127.0.0.1', '[::1]', 'redis'].includes(url.hostname);
  const externalApp = process.env.ADMIN_APP_ORIGIN?.startsWith('https:');
  if (externalApp && (url.protocol !== 'rediss:' || !url.password))
    throw new Error('HTTPS Admin origins require authenticated TLS for session Redis');
  if (url.protocol !== 'rediss:' && !(url.protocol === 'redis:' && privateHost))
    throw new Error('Admin session Redis must use TLS outside its local service network');
  const client = createClient({
    url: address,
    disableOfflineQueue: true,
    socket: { connectTimeout: 3000, reconnectStrategy: false }
  });
  let connecting: Promise<Redis> | undefined;
  const reset = () => {
    if (globals.whiteCloudAdminRedis === connecting) globals.whiteCloudAdminRedis = undefined;
  };
  client.on('error', reset);
  client.on('end', reset);
  connecting = client
    .connect()
    .then(() => client)
    .catch(() => {
      reset();
      throw new Error('Admin session storage unavailable');
    });
  globals.whiteCloudAdminRedis = connecting;
  return connecting;
}

function redisKey(id: string): string {
  return 'white-cloud:admin:session:' + createHash('sha256').update(id).digest('hex');
}

function encryptionKey(): Buffer {
  const encoded = process.env.ADMIN_SESSION_KEY ?? '';
  if (!/^[\da-f]{64}$/i.test(encoded)) throw new Error('Admin session encryption key is required');
  return Buffer.from(encoded, 'hex');
}

export function sealSession(id: string, value: unknown): string {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', encryptionKey(), iv);
  cipher.setAAD(Buffer.from(redisKey(id)));
  const ciphertext = Buffer.concat([cipher.update(JSON.stringify(value)), cipher.final()]);
  return Buffer.concat([iv, cipher.getAuthTag(), ciphertext]).toString('base64url');
}

export function openSession(id: string, sealed: string): unknown {
  const bytes = Buffer.from(sealed, 'base64url');
  const decipher = createDecipheriv('aes-256-gcm', encryptionKey(), bytes.subarray(0, 12));
  decipher.setAAD(Buffer.from(redisKey(id)));
  decipher.setAuthTag(bytes.subarray(12, 28));
  return JSON.parse(
    Buffer.concat([decipher.update(bytes.subarray(28)), decipher.final()]).toString('utf8')
  ) as unknown;
}

export async function readSession(id: string): Promise<string | null> {
  return (await connection()).get(redisKey(id));
}

export async function createSession(id: string, record: string, lifetimeMs: number): Promise<void> {
  const created = await (
    await connection()
  ).set(redisKey(id), record, { condition: 'NX', expiration: { type: 'PX', value: lifetimeMs } });
  if (!created) throw new Error('Admin session already exists');
}

export async function deleteSession(id: string): Promise<string | null> {
  return (await connection()).getDel(redisKey(id));
}

export async function replaceSession(
  id: string,
  expected: string,
  replacement?: string
): Promise<boolean> {
  const outcome = await (
    await connection()
  ).eval(
    `if redis.call('GET', KEYS[1]) ~= ARGV[1] then return 0 end
     if #ARGV == 1 then return redis.call('DEL', KEYS[1]) end
     redis.call('SET', KEYS[1], ARGV[2], 'XX', 'KEEPTTL')
     return 1`,
    { keys: [redisKey(id)], arguments: replacement ? [expected, replacement] : [expected] }
  );
  return outcome === 1;
}

import { mock } from 'bun:test';
import assert from 'node:assert/strict';
import { operationUrl } from '../src/features/operations/api/service';

const store = crypto.randomUUID();
let forwards = 0;
mock.module('@/features/operations/api/session', () => ({
  validMutationOrigin: () => true,
  currentSession: async () => ({identity: {},access:'test'}),
  permittedStore: (_,id) => id === store,
  isSuperAdmin: () => false,
  staffFetch: async (url, init) => {
    forwards++;
    const form = init.body;
    assert.equal(url,'/v1/staff/ingestion/evidence');
    assert.equal(form.get('store_id'),store);
    assert.ok(form.get('file') instanceof File);
    return Response.json({category:form.get('category'),evidence_id:crypto.randomUUID()});
  }
}));
const { POST } = await import('../src/app/api/admin/operations/route');
const url = 'http://localhost:3000'+operationUrl('/v1/staff/ingestion/evidence',store);
const photo = Uint8Array.from(atob('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='),c=>c.charCodeAt(0));
async function upload(category,type='image/png',extra=false){
  const body = new FormData();
  body.set('category',category);
  body.set('file',new File(type === 'image/png' ? [photo] : ['unsupported'],type === 'image/png' ? 'sample.png':'sample.txt',{type}));
  if(extra)body.set('store_id',crypto.randomUUID());
  return POST(new Request(url,{method:'POST',body,headers:{'Idempotency-Key':crypto.randomUUID()}}));
}
for(const kind of ['LOT','FRONT','LABEL','PRODUCT','PRODUCT_IMAGE']){
  const result = await upload(kind);
  assert.equal(result.status,200,kind+' upload status '+result.status);
  assert.equal((await result.json()).category,kind);
}
assert.equal((await upload('UNKNOWN')).status,422);
assert.equal((await upload('LOT','text/plain')).status,422);
assert.equal((await upload('LOT','image/png',true)).status,422);
assert.equal(forwards,5);
console.log('PASS: upload categories, file type and store scope');

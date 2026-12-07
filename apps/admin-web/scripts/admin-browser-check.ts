import assert from 'node:assert/strict';
import { createHmac, createHash } from 'node:crypto';
import { test } from 'node:test';
import { createClient } from 'redis';

const exists = process.env.WHITE_CLOUD_ADMIN_E2E === 'true';
const origin = 'http://127.0.0.1:3033';
const peer = 'http://127.0.0.1:3034';
const backend = 'http://127.0.0.1:18043';
const cdp = 'http://127.0.0.1:9333';
const password = 'fixture-password-for-white-cloud';
interface Context {
  manager_code: string; super_code: string; store: string; second_store: string; other_store: string;
  version: string; order_id: string; tax_profile_id: string; count_id: string; lot: string; draft_id: string;
  review_version: string; review_lot: string; evidence: Record<string, string>; invoice_order: string;
  support_case: {id: string; revision: number}; adjustment: Record<string, unknown>;
  failed_task: string; cash_order: string; cash_due: number; rider: string;
  original_content: Record<string, unknown>;
  payment_attempt: string; notification_event: string;
}
interface Message { id?: number; error?: {message: string}; result?: unknown }
interface Evaluation { result?: {value?: unknown}; exceptionDetails?: {text: string; exception?: {description?: string}} }

async function context(): Promise<Context> {
  const response = await fetch(backend + '/__admin_fixture__/context');
  if (!response.ok) throw new Error('Admin fixture unavailable');
  return await response.json() as Context;
}

class Browser {
  private sequence = 0;
  private readonly pending = new Map<number, { resolve: (value: unknown) => void; reject: (error: Error) => void }>();

  constructor(private readonly socket: WebSocket) {
    socket.addEventListener('message', (event) => {
      const data = JSON.parse(String(event.data)) as Message;
      if (!data.id) return;
      const pending = this.pending.get(data.id);
      if (!pending) return;
      this.pending.delete(data.id);
      if (data.error) pending.reject(new Error(data.error.message));
      else pending.resolve(data.result);
    });
  }

  static async open() {
    const response = await fetch(cdp + '/json/new?about:blank', {method: 'PUT'});
    const {webSocketDebuggerUrl} = await response.json() as {webSocketDebuggerUrl: string};
    const socket = new WebSocket(webSocketDebuggerUrl);
    await new Promise<void>((resolve, reject) => {
      socket.addEventListener('open', () => resolve(), {once: true});
      socket.addEventListener('error', () => reject(new Error('Browser debugger connection failed')), {once: true});
    });
    return new Browser(socket);
  }

  call<T>(method: string, params: Record<string, unknown> = {}): Promise<T> {
    return new Promise((resolve, reject) => {
      const id = ++this.sequence;
      this.pending.set(id, {resolve: (value) => resolve(value as T), reject});
      this.socket.send(JSON.stringify({id, method, params}));
    });
  }

  async eval<T>(expression: string): Promise<T> {
    const output = await this.call<Evaluation>('Runtime.evaluate', {
      expression, awaitPromise: true, returnByValue: true, userGesture: true
    });
    if (output.exceptionDetails) throw new Error(output.exceptionDetails.exception?.description ?? output.exceptionDetails.text);
    return output.result?.value as T;
  }

  async until(expression: string, label: string) {
    for (let count = 0; count < 65; count++) {
      try { if (await this.eval(expression)) return; } catch {}
      await new Promise((resolve) => setTimeout(resolve, 180));
    }
    const last = await this.eval<string>("document.body?.innerText.slice(0, 350)").catch(() => '');
    throw new Error('Browser did not show ' + label + ' · ' + last);
  }

  navigate(path: string) { return this.call('Page.navigate', {url: origin + path}); }
  close() { this.socket.close(); }
}

async function gateway<T>(
  browser: Browser, template: string, store: string, parameters = {},
  payload?: unknown, expected = 200
): Promise<T> {
  const response = await browser.eval<{status: number; data: T}>(`(async()=>{
    const response = await fetch('/api/admin/operations?' + new URLSearchParams(${JSON.stringify({operation: template, workspace: store, ...parameters})}), ${payload === undefined ? '{}' :
      JSON.stringify({method: 'POST', headers: {'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},body:JSON.stringify(payload)})});
    return {status:response.status, data:await response.json().catch(()=>null)};
  })()`);
  assert.equal(response.status, expected, template + ' returned ' + JSON.stringify(response.data));
  return response.data;
}

let varianceId = '';
let escalated: { revision: number; invoiceId: string; lineId: string } | undefined;

function totp(uri: string, offset = 0) {
  const secret = new URL(uri).searchParams.get('secret') ?? '';
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const octets = (secret.match(/.{1,8}/g) ?? []).flatMap((group) => {
    const bits = [...group].map((letter) => alphabet.indexOf(letter).toString(2).padStart(5, '0')).join('');
    return (bits.match(/.{8}/g) ?? []).map((bits) => parseInt(bits, 2));
  });
  const clock = Buffer.alloc(8);
  clock.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 30000) + offset));
  const digest = createHmac('sha1', Buffer.from(octets)).update(clock).digest();
  return String((digest.readUInt32BE(digest.at(-1)! & 15) & 0x7fffffff) % 1000000).padStart(6, '0');
}

async function browserCookie(browser: Browser) {
  const value = await browser.call<{cookies:{name:string;value:string;httpOnly:boolean}[]}>(
    'Network.getCookies', {urls:[origin]}
  );
  const cookie = value.cookies.find((entry) => entry.name === 'wc-admin-session');
  assert.ok(cookie?.httpOnly);
  return cookie.name + '=' + cookie.value;
}

test('production Admin desktop and mobile with real MFA, scope switching, refresh, CSRF and logout', {skip: !exists, timeout: 60000}, async () => {
  const browser = await Browser.open();
  try {
    await browser.call('Emulation.setDeviceMetricsOverride', {width: 1320, height: 900, deviceScaleFactor: 1, mobile: false});
    await browser.navigate('/dashboard/overview');
    await browser.until("location.pathname === '/login' && !!document.querySelector('form button[type=submit]:not(:disabled)')", 'interactive login');
    const fixture = await context();
    const values = {login_name: 'manager.admin-test', password, totp_code: fixture.manager_code};
    await browser.eval(`(() => {
      const fields = ${JSON.stringify(values)};
      for (const [name, value] of Object.entries(fields)) document.querySelector('[name=' + name + ']').value = value;
      document.querySelector('button[type=submit]').click();
    })()`);
    await browser.until("location.pathname === '/dashboard/overview' && document.body.innerText.includes('Fixture Manager')", 'Manager overview');
    await browser.navigate('/dashboard/overview?store=' + fixture.store);
    await browser.until("document.body.innerText.includes('Serviceable')", 'authorized store data');
    assert.equal(await browser.eval("document.querySelector('img[src*=horizontal]')?.naturalWidth > 0"), true);
    assert.equal(await browser.eval("document.body.innerText.includes('Platform administration')"), false);
    assert.equal(await browser.eval("document.cookie.includes('wc-admin-session')"), false);
    const headerCookie = await browserCookie(browser);
    const peerSession = () => fetch(peer + '/api/admin/session', {headers:{Cookie:headerCookie}});
    const restored = await peerSession();
    assert.equal(restored.status, 200);
    assert.equal((await restored.json()).display_name, 'Fixture Manager');
    const expired = await fetch(backend + '/__admin_fixture__/expire-manager-access', {method: 'POST'});
    assert.equal(expired.status, 200);
    const [refresh, peerRefresh] = await Promise.all([
      browser.eval<number[]>("Promise.all(Array.from({length: 4}, () => fetch('/api/admin/session').then(r=>r.status)))"),
      Promise.all([peerSession(),peerSession()]).then((values) => values.map((value) => value.status))
    ]);
    assert.deepEqual([...refresh, ...peerRefresh], [200,200,200,200,200,200]);
    const crossStore = new URLSearchParams({operation: '/v1/manager/stores/{store_id}/orders', workspace: fixture.other_store});
    assert.equal(await browser.eval<number>(`fetch('/api/admin/operations?${crossStore}').then(r=>r.status)`), 403);
    await browser.navigate('/dashboard/orders?store=' + fixture.store);
    await browser.until("document.querySelector('tbody button') && document.querySelector('tbody').innerText.includes('Confirmed')", 'confirmed real order');
    await browser.eval("document.querySelector('tbody button').click()");
    await browser.until("document.body.innerText.includes('Server record and related information') && document.body.innerText.includes('Cleaner')", 'order detail and quote snapshot');
    await browser.navigate('/dashboard/overview?store=' + fixture.store);
    await browser.until("!!document.querySelector('[aria-label=\"Active store\"]')", 'store selector');
    await browser.eval(`(() => {
      const control = document.querySelector('[aria-label="Active store"]');
      control.value = ${JSON.stringify(fixture.second_store)}; control.dispatchEvent(new Event('change', {bubbles: true}));
    })()`);
    await browser.until(`location.search.includes(${JSON.stringify(fixture.second_store)}) && document.body.innerText.includes('Second assigned store')`, 'authorized secondary workspace');
    await browser.navigate('/dashboard/platform?store=' + fixture.store);
    await browser.until("document.body.innerText.includes('This workspace requires Super Admin access')", 'Manager direct route denial');
    await browser.call('Emulation.setDeviceMetricsOverride', {width: 390, height: 844, deviceScaleFactor: 1, mobile: true});
    await browser.navigate('/dashboard/orders?store=' + fixture.store);
    await browser.until("document.body.innerText.includes('Order board') && typeof document.querySelector('[data-sidebar=trigger]')?.click === 'function'", 'mobile order board');
    await browser.eval("document.querySelector('[data-sidebar=trigger]').click()");
    await browser.until("document.body.innerText.includes('Account and about') && document.documentElement.scrollWidth <= innerWidth", 'mobile navigation without page overflow');
    const crossSite = await fetch(origin + '/api/admin/session', {method: 'DELETE', headers: {Origin: 'https://untrusted.invalid'}});
    assert.equal(crossSite.status, 403);
    const manager = '/v1/manager/stores/{store_id}';
    const paymentRead = manager + '/payment-reconciliation';
    const errors = await gateway<{items:{id:string}[]}>(browser, paymentRead + '/attempts', fixture.store,
      {reconciliation:'EXCEPTION', order_id:fixture.order_id});
    assert.ok(errors.items.some(({id}) => id === fixture.payment_attempt));
    const pendingCheck = await gateway<{outcome:string}>(browser, paymentRead + '/attempts/{attempt_id}/check',
      fixture.store, {attempt_id:fixture.payment_attempt}, {reason:'Check verified test payment records'});
    assert.equal(pendingCheck.outcome, 'CHECKED');
    const checked = await gateway<{observations:{outcome:string}[];reconciliation:{outcome:string}[]}>(
      browser, paymentRead + '/attempts/{attempt_id}', fixture.store, {attempt_id:fixture.payment_attempt});
    assert.ok(checked.observations.some(({outcome}) => outcome === 'PAYMENT_LINK_MISMATCH'));
    assert.equal(checked.reconciliation[0].outcome, 'CHECKED');
    const lotPath = '/v1/staff/stores/{store_id}/inventory/lots/{lot_id}';
    const review = (operation: string, parameters = {}, payload?: unknown, expected?: number) =>
      gateway(browser, operation, fixture.store, parameters, payload, expected);
    const imageIds = [fixture.evidence.PRODUCT, fixture.evidence.LOT];
    const preview = await browser.eval<{images:number[]; forbidden:number; wrongWorkspace:number}>(`(async()=>{
      const ids = ${JSON.stringify(imageIds)};
      const operation = '/v1/staff/ingestion/evidence/{evidence_id}';
      const url = (evidence_id,workspace) => '/api/admin/operations?' + new URLSearchParams({operation,evidence_id,workspace});
      const local = ${JSON.stringify(fixture.store)};
      const images = await Promise.all(ids.map((id) => new Promise((resolve,reject) => {
        const image = new Image();
        image.onload = () => resolve(image.naturalWidth);
        image.onerror = reject;
        image.src = url(id,local);
      })));
      return {images,
        forbidden:(await fetch(url(ids[0],${JSON.stringify(fixture.other_store)}))).status,
        wrongWorkspace:(await fetch(url(ids[0],${JSON.stringify(fixture.second_store)}))).status};
    })()`);
    assert.deepEqual(preview, {images:[12,12],forbidden:403,wrongWorkspace:404});
    const monitored = await gateway<{
      quote_id:string; status:string; reservations:{state:string; allocations:{lot_id:string; bin_id:string}[]}[];
      capacity_allocations:{state:string}[]; history:{to_status:string}[]
    }>(browser, manager + '/orders/{order_id}', fixture.store, {order_id:fixture.order_id});
    assert.equal(monitored.status, 'CONFIRMED');
    assert.ok(monitored.quote_id);
    assert.equal(monitored.reservations.at(-1)?.state, 'FIRM');
    assert.ok(monitored.reservations.at(-1)?.allocations.every((allocation) => allocation.lot_id && allocation.bin_id));
    assert.equal(monitored.capacity_allocations.at(-1)?.state, 'COMMITTED');
    assert.equal(monitored.history.at(-1)?.to_status, 'CONFIRMED');
    const paid = await gateway<{status:string; captures:{outcome:string}[]}>(browser,
      manager + '/orders/{order_id}/payment', fixture.store, {order_id:fixture.order_id});
    assert.equal(paid.status, 'PAID');
    assert.equal(paid.captures[0].outcome, 'CONFIRMED');
    const queued = await gateway<{order_id:string; state:string}[]>(browser,
      '/v1/fulfilment/stores/{store_id}/pick-tasks', fixture.store);
    assert.ok(queued.some((task) => task.order_id === fixture.order_id && task.state === 'QUEUED'));

    const draftList = await gateway<{items: {id: string}[]}>(browser, '/v1/manager/ingestion/drafts', fixture.store);
    assert.ok(draftList.items.some((draft) => draft.id === fixture.draft_id));
    const approval = '/v1/manager/products/{version_id}/approval/{action}';
    const version = {version_id: fixture.review_version};
    const approved = await gateway<{outcome: string}>(browser, approval, fixture.store,
      {...version, action: 'approve'}, {expected_decision_id:null, evidence_ids:[fixture.evidence.LABEL, fixture.evidence.PRODUCT_IMAGE], reason:'Independent review of fixture label'});
    assert.equal(approved.outcome, 'APPROVED');
    await review('/v1/manager/products/{version_id}/authenticity/{action}', {...version, action:'verify'},
      {expected_decision_id:null, evidence_ids:[fixture.evidence.PRODUCT], reason:'Independent source verification', risk_reasons:[]});
    const lotDecision = '/v1/manager/lots/{lot_id}/{action}';
    const verified = await gateway<{decision_id: string}>(browser, lotDecision, fixture.store,
      {lot_id:fixture.review_lot, action:'verify'}, {expected_decision_id:null, evidence_ids:[fixture.evidence.LOT], reason:'Independent lot verification', risk_reasons:[]});
    await review(lotDecision, {lot_id:fixture.review_lot, action:'release'},
      {expected_decision_id:verified.decision_id, evidence_ids:[fixture.evidence.LOT], reason:'Verified lot release', risk_reasons:[]});
    const now = Date.now();
    await review('/v1/manager/prices/{version_id}', version, {
      expected_revision:0, reason:'Reviewed compliant price', price_paise:4500,
      starts_at:new Date(now-60000).toISOString(), ends_at:new Date(now+86400000).toISOString()
    });
    await review('/v1/manager/listings/{version_id}/{action}', {...version, action:'enable'},
      {expected_revision:1, reason:'Approved store publication'});
    const own = await gateway<{product_version_id:string}>(browser, '/v1/staff/catalogue/versions/{base_id}/revisions',
      fixture.store, {base_id:fixture.version}, {reason:'New immutable fixture version',
        content:{...fixture.original_content, variant:'Manager contribution test'}});
    await review(approval, {version_id:own.product_version_id, action:'approve'},
      {expected_decision_id:null, evidence_ids:[fixture.evidence.LABEL, fixture.evidence.PRODUCT_IMAGE], reason:'Self-approval must be denied'}, 403);

    const count = await gateway<{review_status: string}>(browser, manager + '/inventory/counts/{session_id}/review',
      fixture.store, {session_id:fixture.count_id}, {action:'accept', reason:'Independent count discrepancy review'});
    assert.equal(count.review_status, 'REVIEWED');
    const receiverLogin = await fetch(backend + '/v1/staff/auth/login', {
      method:'POST', headers:{'Content-Type':'application/json'},
      body:JSON.stringify({login_name:'receiver.admin-test', password})
    });
    assert.equal(receiverLogin.status, 200);
    const receiver = await receiverLogin.json() as {access_token:string};
    const request = await fetch(backend + '/v1/staff/stores/' + fixture.store + '/inventory/adjustments', {
      method:'POST', headers:{'Content-Type':'application/json', Authorization:'Bearer ' + receiver.access_token,
        'Idempotency-Key':crypto.randomUUID()}, body:JSON.stringify(fixture.adjustment)
    });
    assert.equal(request.status, 200);
    const adjustment = await request.json() as {id:string; revision:number};
    const before = await gateway<{physical_on_hand:number}>(browser, lotPath, fixture.store, {lot_id:fixture.lot});
    const decision = await gateway<{state:string}>(browser, manager + '/inventory/requests/{request_id}/decision',
      fixture.store, {request_id:adjustment.id}, {expected_revision:adjustment.revision, action:'approve', reason:'Independent adjustment authorization'});
    assert.equal(decision.state, 'APPROVED');
    const after = await gateway<{physical_on_hand:number}>(browser, lotPath, fixture.store, {lot_id:fixture.lot});
    assert.equal(after.physical_on_hand, before.physical_on_hand - 1);
    const reconciled = await gateway<{issue_count:number}>(browser, manager + '/inventory/reconciliation', fixture.store, {}, {});
    assert.equal(reconciled.issue_count, 0);

    const invoice = await gateway<{id:string}>(browser, manager + '/orders/{order_id}/invoice', fixture.store,
      {order_id:fixture.invoice_order}, {}, 201);
    const document = await gateway<{lines:{id:string}[]}>(browser, manager + '/orders/{order_id}/invoice',
      fixture.store, {order_id:fixture.invoice_order});
    const caseId = {case_id:fixture.support_case.id};
    const state = await gateway<{revision:number}>(browser, manager + '/support-cases/{case_id}/state', fixture.store, caseId,
      {expected_revision:fixture.support_case.revision, state:'UNDER_REVIEW', reason:'Reviewed verified delivery'});
    const remedy = {expected_revision:state.revision, amount_paise:300, reason:'Approved customer adjustment'};
    await review(manager + '/support-cases/{case_id}/refund', caseId, {...remedy, amount_paise:500}, 403);
    const refund = await gateway<{reference:string}>(browser, manager + '/support-cases/{case_id}/refund',
      fixture.store, caseId, remedy, 201);
    const worker = await fetch(backend + '/__admin_fixture__/process-refunds', {method:'POST'});
    assert.deepEqual(await worker.json(), {applied:1});
    const credit = await gateway<{id:string;amount_paise:number}>(browser, manager + '/invoices/{invoice_id}/credit-notes',
      fixture.store, {invoice_id:invoice.id}, {
        refund_id:refund.reference, reason:'Reviewed customer adjustment', review_ref:'CA-LOCAL-ADMIN',
        items:[{invoice_line_id:document.lines[0].id, quantity:0, tax:{taxable_paise:300}}]
      }, 201);
    assert.equal(credit.amount_paise, 300);
    const paymentRefund = await gateway<{state:string;processing:{provider_status:string;tries:number}}>(browser,
      paymentRead + '/refunds/{refund_id}', fixture.store, {refund_id:refund.reference});
    assert.equal(paymentRefund.state, 'SETTLED');
    assert.equal(paymentRefund.processing.provider_status, 'processed');
    assert.equal(paymentRefund.processing.tries, 1);
    const printParams = new URLSearchParams({
      operation:manager + '/orders/{order_id}/invoice/print', workspace:fixture.store, order_id:fixture.invoice_order
    });
    const print = await browser.eval<{status:number; branded:boolean; private:boolean}>(`(async()=>{
      const result = await fetch('/api/admin/operations?${printParams}');
      const html = await result.text();
      return {status:result.status,branded:html.includes('White Cloud Supermarket') && html.includes('data:image/png;base64,'),
        private:result.headers.get('Cache-Control')?.includes('no-store') ?? false};
    })()`);
    assert.deepEqual(print, {status:200, branded:true, private:true});
    const creditRecord = await gateway<{
      order_id:string;refund_id:string;lines:{tax:{taxable_paise:number}}[]
    }>(browser, manager + '/credit-notes/{credit_id}', fixture.store, {credit_id:credit.id});
    assert.equal(creditRecord.order_id, fixture.invoice_order);
    assert.equal(creditRecord.refund_id, refund.reference);
    assert.equal(creditRecord.lines[0].tax.taxable_paise, 300);
    const creditPrint = new URLSearchParams({
      operation:manager + '/credit-notes/{credit_id}/print', workspace:fixture.store, credit_id:credit.id
    });
    assert.equal(await browser.eval<boolean>(`(async()=>{
      const result = await fetch('/api/admin/operations?${creditPrint}');
      const html = await result.text();
      return result.ok && html.includes('data:image/png;base64,') && html.includes('Total credit INR 3.00');
    })()`), true);
    const caseDetail = await gateway<{revision:number}>(browser, manager + '/support-cases/{case_id}', fixture.store, caseId);
    const escalation = await gateway<{revision:number;state:string}>(browser, manager + '/support-cases/{case_id}/state',
      fixture.store, caseId, {expected_revision:caseDetail.revision, state:'ESCALATED', reason:'Supervisor approval needed for additional refund'});
    assert.equal(escalation.state, 'ESCALATED');
    escalated = {revision:escalation.revision, invoiceId:invoice.id, lineId:document.lines[0].id};

    const delivery = '/v1/delivery/stores/{store_id}/tasks/{task_id}';
    const failed = await gateway<{state:string; reattempt_available:boolean; order_id:string; outstanding_bags:number}>(browser, delivery,
      fixture.store, {task_id:fixture.failed_task});
    assert.equal(failed.state, 'DELIVERY_FAILED');
    assert.equal(failed.reattempt_available, true);
    await review(delivery + '/reattempt', {task_id:fixture.failed_task},
      {rider_id:fixture.rider, reason:'CUSTOMER_RESCHEDULED'});
    const retry = await gateway<{state:string; order_status:string; outstanding_bags:number; order_id:string}>(browser, delivery, fixture.store, {task_id:fixture.failed_task});
    assert.equal(retry.state, 'ASSIGNED');
    assert.equal(retry.order_status, 'DELIVERY_FAILED');
    assert.equal(retry.outstanding_bags, failed.outstanding_bags);
    assert.equal(retry.order_id, failed.order_id);
    const history = await gateway<{
      assignments:{action:string}[];
      attempts:{failure_reason:string;proof_verified_at:string|null;scans:{bag_id:string}[]}[];
    }>(browser, delivery + '/history', fixture.store, {task_id:fixture.failed_task});
    assert.ok(history.assignments.some(({action}) => action === 'REATTEMPT'));
    assert.equal(history.attempts[0].failure_reason, 'DELIVERY_REFUSED');
    assert.equal(history.attempts[0].proof_verified_at, null);
    assert.ok(history.attempts[0].scans.length > 0);

    const settlement = await gateway<{id:string; state:string}>(browser, manager + '/cash-settlements', fixture.store, {},
      {rider_id:fixture.rider, order_ids:[fixture.cash_order], received_paise:fixture.cash_due-100}, 201);
    assert.equal(settlement.state, 'VARIANCE');
    varianceId = settlement.id;
    const report = new URLSearchParams({operation:manager + '/reports/{kind}/print', workspace:fixture.store, kind:'orders'});
    assert.equal(await browser.eval<boolean>(`(async()=>{
      const result = await fetch('/api/admin/operations?${report}');
      const html = await result.text();
      return result.ok && result.headers.get('cache-control').includes('no-store') &&
        html.includes('White Cloud Supermarket') && html.includes('Order summary') && html.includes('Generated');
    })()`), true);
    const reportChecks = await browser.eval<boolean[]>(`Promise.all(
      ['inventory','stock-exceptions','expiry','cash-settlements','delivery-exceptions','reconciliation','payments'].map(async (kind)=>{
        const query = new URLSearchParams(${JSON.stringify(Object.fromEntries(report))});
        query.set('kind',kind);
        const result = await fetch('/api/admin/operations?' + query);
        return result.ok && (await result.text()).includes('White Cloud Supermarket');
      })
    )`);
    assert.deepEqual(reportChecks, Array(7).fill(true));
    const historyPage = await gateway<{items:{outcome:string;previous_id:string|null;evidence_ids:string[]}[]}>(browser,
      manager + '/history/{kind}', fixture.store, {kind:'lot-authenticity',resource_id:fixture.review_lot});
    assert.ok(historyPage.items.some((entry)=>entry.outcome==='RELEASED' && entry.previous_id && entry.evidence_ids.includes(fixture.evidence.LOT)));
    await review(manager + '/cash-settlements/{settlement_id}/variance-review',
      {settlement_id:varianceId}, {reason:'Cannot review own recorded variance'}, 403);
    const writeStatus = await browser.eval<number>("fetch('/api/admin/session',{method:'DELETE'}).then(r=>r.status)");
    assert.equal(writeStatus, 204);
    assert.equal(await browser.eval<number>("fetch('/api/admin/session').then(r=>r.status)"), 401);
    assert.equal((await peerSession()).status, 401);
  } finally { browser.close(); }
});

test('production Admin Super Admin creates audited records with exact idempotent replay', {skip: !exists, timeout: 60000}, async () => {
  const browser = await Browser.open();
  try {
    await browser.call('Emulation.setDeviceMetricsOverride', {width: 1320, height: 900, deviceScaleFactor: 1, mobile: false});
    await browser.navigate('/login');
    await browser.until("!!document.querySelector('form button[type=submit]:not(:disabled)')", 'Super Admin sign-in');
    const fixture = await context();
    await browser.eval(`(() => {
      const fields = ${JSON.stringify({login_name: 'super.admin-test', password, totp_code: fixture.super_code})};
      for (const [name, value] of Object.entries(fields)) document.querySelector('[name=' + name + ']').value = value;
      document.querySelector('button[type=submit]').click();
    })()`);
    await browser.until("document.body.innerText.includes('Platform administration')", 'Super Admin navigation');
    const created = await browser.eval<{statuses: number[]; identical: boolean; audit: boolean; configuration: number[]; storeId: string}>(`(async()=>{
      const code = 'ADMIN-' + Date.now();
      const scope = ${JSON.stringify(fixture.store)};
      const key = crypto.randomUUID();
      const body = JSON.stringify({code, name: 'Admin QA Entity', reason: 'Verified local browser setup'});
      const query = new URLSearchParams({operation:'/v1/admin/platform/legal-entities',workspace:scope});
      const url = '/api/admin/operations?' + query;
      const write = (payload) => fetch(url,{method:'POST', headers:{'Content-Type':'application/json','Idempotency-Key':key},body:payload});
      const first = await write(body);
      const replay = await write(body);
      const conflict = await write(JSON.stringify({code, name: 'Changed payload', reason: 'Fixture retry mismatch'}));
      const left = await first.json(), right = await replay.json();
      const audit = await fetch('/api/admin/operations?' + new URLSearchParams({operation:'/v1/admin/audit-events',request_id:key}));
      const event = (await audit.json()).items[0];
      const command = async (path, payload, workspace = scope) => {
        const result = await fetch('/api/admin/operations?' + new URLSearchParams({operation:path, workspace}), {
          method:'POST', headers:{'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},body:JSON.stringify(payload)
        });
        const body = await result.json();
        if (!result.ok) throw new Error(path + ' ' + result.status + ' ' + JSON.stringify(body));
        return {status:result.status, body};
      };
      const reason = 'Local Admin workflow verification';
      const store = await command('/v1/admin/platform/stores', {
        code:code+'-S', name:'Admin QA store', legal_entity_id:left.id, timezone:'Asia/Kolkata', reason
      });
      const area = await command('/v1/admin/platform/service-areas', {code:code+'-A', name:'Admin QA coverage', reason});
      const coverage = await command('/v1/admin/platform/stores/{store_id}/coverage', {
        service_area_id:area.body.id, postal_code:'560097', priority:10, reason
      }, store.body.id);
      const start = new Date();
      const end = new Date(start.getTime() + 2 * 86400000);
      const dates = {starts_at:start.toISOString(), ends_at:end.toISOString(), expected_revision:0, reason};
      const schedule = await command('/v1/admin/stores/{store_id}/operating-schedules', {
        effective_from:start.toISOString().slice(0,10), effective_to:end.toISOString().slice(0,10),
        intervals:Array.from({length:7},(_, weekday)=>({weekday,opens_at:'00:00',closes_at:'24:00'})),
        expected_revision:0, reason
      }, store.body.id);
      const fee = await command('/v1/admin/stores/{store_id}/delivery-fee-rules', {
        ...dates, service_area_id:area.body.id, tax_profile_id:${JSON.stringify(fixture.tax_profile_id)}, fee_paise:3000
      }, store.body.id);
      const capacity = await command('/v1/admin/stores/{store_id}/capacity-policies', {
        ...dates, window_minutes:30, max_orders:10, max_item_units:100
      }, store.body.id);
      const activationParams = new URLSearchParams({
        operation:'/v1/admin/platform/stores/{target_store_id}/lifecycle',
        workspace:scope,target_store_id:store.body.id
      });
      const activate = await fetch('/api/admin/operations?' + activationParams, {
        method:'POST',headers:{'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},
        body:JSON.stringify({active:true,expected_active:false,reason:'Configured store is ready for operation'})
      });
      if (!activate.ok) throw new Error('New store activation returned ' + activate.status + ' ' + await activate.text());
      return {statuses:[first.status,replay.status,conflict.status],identical:left.id===right.id,audit:event?.request_id===key,storeId:store.body.id,
        configuration:[store,area,coverage,schedule,fee,capacity].map(x=>x.status)};
    })()`);
    assert.deepEqual(created.statuses, [201, 201, 409]);
    assert.equal(created.identical, true);
    assert.equal(created.audit, true);
    assert.deepEqual(created.configuration, [201, 201, 201, 201, 201, 201]);
    assert.ok(varianceId);
    const variance = await gateway<{state:string; variance_paise:number}>(
      browser, '/v1/manager/stores/{store_id}/cash-settlements/{settlement_id}/variance-review',
      fixture.store, {settlement_id:varianceId}, {reason:'Independent counted cash shortage review'}
    );
    assert.equal(variance.state, 'VARIANCE_RESOLVED');
    assert.equal(variance.variance_paise, -100);
    const settlement = await gateway<{order_ids:string[]; received_by:string; reviewed_by:string}>(
      browser, '/v1/manager/stores/{store_id}/cash-settlements/{settlement_id}', fixture.store,
      {settlement_id:varianceId}
    );
    assert.deepEqual(settlement.order_ids, [fixture.cash_order]);
    assert.notEqual(settlement.received_by, settlement.reviewed_by);

    assert.ok(escalated);
    const manager = '/v1/manager/stores/{store_id}';
    const approved = await gateway<{reference:string}>(browser, manager + '/support-cases/{case_id}/refund',
      fixture.store, {case_id:fixture.support_case.id}, {
        expected_revision:escalated.revision, amount_paise:500, reason:'Independent Super Admin review of escalated adjustment'
      }, 201);
    assert.deepEqual(await (await fetch(backend + '/__admin_fixture__/process-refunds', {method:'POST'})).json(), {applied:1});
    const approvedCredit = await gateway<{amount_paise:number}>(browser, manager + '/invoices/{invoice_id}/credit-notes',
      fixture.store, {invoice_id:escalated.invoiceId}, {
        refund_id:approved.reference, reason:'Escalated provider-confirmed credit', review_ref:'CA-ESCALATION-FIXTURE',
        items:[{invoice_line_id:escalated.lineId,quantity:0,tax:{taxable_paise:500}}]
      }, 201);
    assert.equal(approvedCredit.amount_paise, 500);

    const lifecycle = '/v1/admin/platform/stores/{target_store_id}/lifecycle';
    const active = await gateway<{deactivation_blockers:Record<string,number>}>(browser, lifecycle, fixture.store,
      {target_store_id:fixture.store});
    assert.ok(active.deactivation_blockers.DELIVERY_FAILED > 0);
    await gateway(browser, lifecycle, fixture.store, {target_store_id:fixture.store},
      {expected_active:true,active:false,reason:'Unsafe test change must be blocked'}, 409);
    const operatingStore = {target_store_id:created.storeId};
    const deactivated = await gateway<{is_active:boolean}>(browser, lifecycle, fixture.store,
      operatingStore, {expected_active:true,active:false,reason:'No outstanding work at this test store'});
    assert.equal(deactivated.is_active, false);
    const reactivated = await gateway<{is_active:boolean}>(browser, lifecycle, fixture.store,
      operatingStore, {expected_active:false,active:true,reason:'Configuration verified before activation'});
    assert.equal(reactivated.is_active, true);
    const history = await gateway<{active:boolean}[]>(browser, lifecycle + '/history', fixture.store, operatingStore);
    assert.deepEqual(history.slice(0,2).map(({active}) => active), [true,false]);

    await browser.navigate('/dashboard/platform?store=' + fixture.store);
    await browser.until("[...document.querySelectorAll('tbody tr')].some(r=>r.textContent.includes('Admin QA store'))", 'Admin-created store table row');
    await browser.eval("[...document.querySelectorAll('tbody tr')].find(r=>r.textContent.includes('Admin QA store')).querySelector('button').click()");
    await browser.until("[...document.querySelectorAll('[role=dialog] button')].some(b=>/change store lifecycle/i.test(b.textContent))", 'store lifecycle action');
    await browser.eval("[...document.querySelectorAll('[role=dialog] button')].find(b=>/change store lifecycle/i.test(b.textContent)).click()");
    await browser.until("!!document.querySelector('[role=dialog] [name=expected_active]')", 'lifecycle form loaded');
    assert.equal(await browser.eval("!!document.querySelector('label[for=operation-body-expected_active]')"), true);
    await browser.eval("document.querySelector('[name=expected_active]').focus()");
    await browser.call('Input.dispatchKeyEvent',{type:'keyDown',key:'Tab',code:'Tab',windowsVirtualKeyCode:9});
    await browser.call('Input.dispatchKeyEvent',{type:'keyUp',key:'Tab',code:'Tab',windowsVirtualKeyCode:9});
    assert.notEqual(await browser.eval("document.activeElement?.getAttribute('name')"), 'expected_active');
    assert.equal(await browser.eval("document.querySelector('[name=expected_active]').value"), 'true');
    await gateway(browser, lifecycle, fixture.store, operatingStore,
      {expected_active:true,active:false,reason:'Concurrent authorized store update'});
    await browser.eval("document.querySelector('[role=dialog] [name=reason]').value='Review stale lifecycle on browser';document.querySelector('[role=dialog] button[type=submit]').click()");
    await browser.until("[...document.querySelectorAll('[role=dialog] button')].some(b=>b.textContent==='Confirm operation')", 'confirm stale selection');
    await browser.eval("[...document.querySelectorAll('[role=dialog] button')].find(b=>b.textContent==='Confirm operation').click()");
    await browser.until(`document.querySelector('[aria-label="Updated record"]')?.textContent.includes('false')`, 'updated store state after conflict');
    await browser.eval("[...document.querySelectorAll('[role=dialog] button')].find(b=>b.textContent==='Review updated record').click()");
    assert.equal(await browser.eval("document.querySelector('[name=expected_active]').value"), 'false');
    assert.equal(await browser.eval("document.querySelector('[name=active]').value"), 'true');
    await browser.eval("document.querySelector('[role=dialog] [name=reason]').value='Reconfirm validated current store state';document.querySelector('[role=dialog] button[type=submit]').click()");
    await browser.until("[...document.querySelectorAll('[role=dialog] button')].some(b=>b.textContent==='Confirm operation')", 'new store confirmation');
    await browser.eval("[...document.querySelectorAll('[role=dialog] button')].find(b=>b.textContent==='Confirm operation').click()");
    await browser.until("document.body.innerText.includes('The server accepted the operation.')", 'fresh authorized lifecycle decision');

    await browser.eval("[...document.querySelectorAll('button')].find(b=>b.textContent==='Service areas').click()");
    await browser.until("[...document.querySelectorAll('button')].some(b=>/create area/i.test(b.textContent))", 'area configuration');
    await browser.eval("[...document.querySelectorAll('button')].find(b=>/create area/i.test(b.textContent)).click()");
    await browser.until("!!document.querySelector('[role=dialog] [name=code]')", 'new area form');
    await browser.eval(`(() => {
      for (const [name,value] of Object.entries({code:'NETWORK-RETRY',name:'Network retry coverage',reason:'Verify stable command replay'}))
        document.querySelector('[role=dialog] [name='+name+']').value = value;
      document.querySelector('[role=dialog] button[type=submit]').click();
      const original = window.fetch;
      window.__retryKeys=[];
      window.fetch=async (url, init) => {
        const response = await original(url,init);
        if (String(url).includes('service-areas') && init?.method==='POST') {
          window.__retryKeys.push([init.headers['Idempotency-Key'],init.body,response.status]);
          if (window.__retryKeys.length===1 && response.ok) throw new TypeError('simulated response loss');
        }
        return response;
      };
    })()`);
    await browser.until("[...document.querySelectorAll('[role=dialog] button')].some(b=>b.textContent==='Confirm operation')", 'first network test operation');
    await browser.eval("[...document.querySelectorAll('[role=dialog] button')].find(b=>b.textContent==='Confirm operation').click()");
    await browser.until("document.querySelector('[role=alert]')?.textContent.includes('result is uncertain')", 'uncertain mutation response');
    await browser.eval("[...document.querySelectorAll('[role=dialog] button')].find(b=>b.textContent==='Retry same request').click()");
    await browser.until("window.__retryKeys?.length===2 && document.body.innerText.includes('The server accepted the operation.')", 'confirmed identical retry');
    const retryKeys = await browser.eval<[string,string,number][]>("window.__retryKeys");
    assert.deepEqual(retryKeys[0], retryKeys[1]);
    assert.equal(retryKeys[0][2],201);
    const areas = await gateway<{items:{code:string}[]}>(browser,'/v1/admin/platform/service-areas',fixture.store,{limit:'200'});
    assert.equal(areas.items.filter(({code})=>code==='NETWORK-RETRY').length,1);

    const eventParams = {event_id:fixture.notification_event};
    const notification = manager + '/notification-outbox/{event_id}';
    const dead = await gateway<{state:string;notices:{attempts:{outcome:string}[]}[]}>(browser, notification,
      fixture.store,eventParams);
    assert.equal(dead.state, 'DEAD');
    assert.equal(dead.notices[0].attempts[0].outcome, 'RETRYABLE_FAILURE');
    await gateway(browser, '/v1/admin/stores/{store_id}/notification-outbox/{event_id}/replay', fixture.store, eventParams,
      {verified_unsent:true,reason:'Deterministic provider confirms the failed attempt was unsent'});
    const replayed = await fetch(backend + '/__admin_fixture__/process-notifications',{method:'POST'});
    assert.deepEqual(await replayed.json(), {submitted:1});
    const sent = await gateway<{state:string;notices:{attempts:{outcome:string}[]}[]}>(browser, notification,
      fixture.store,eventParams);
    assert.equal(sent.state,'DONE');
    assert.deepEqual(sent.notices[0].attempts.map(({outcome})=>outcome), ['RETRYABLE_FAILURE','SUBMITTED']);

    const directory = '/v1/admin/staff';
    const asStaff = {login_name:'lifecycle.admin-test', password};
    const account = await gateway<{user_id:string;enrollment_code:string}>(browser, directory, fixture.store, {},
      {...{login_name:asStaff.login_name,employee_code:'ADMIN-FINAL-1',display_name:'Lifecycle Manager'},
        store_id:fixture.store, role:'MANAGER', reason:'Verified store management appointment'}, 201);
    await browser.navigate('/enrollment');
    await browser.until("!!document.querySelector('button[type=submit]:not(:disabled)')", 'interactive enrollment');
    await browser.eval(`(() => {
      const fields = ${JSON.stringify({...asStaff,enrollment_code:account.enrollment_code})};
      for (const [name, value] of Object.entries(fields)) document.querySelector('[name=' + name + ']').value = value;
      document.querySelector('button[type=submit]').click();
    })()`);
    await browser.until("document.querySelector('output')?.textContent.includes('otpauth:')", 'private authenticator enrollment result');
    const enrollmentUri = await browser.eval<string>("document.querySelector('output').textContent");
    const adminLogin = async (offset:number) => {
      const result = await fetch(peer + '/api/admin/session', {
        method:'POST', headers:{Origin:peer,'Content-Type':'application/json'},
        body:JSON.stringify({...asStaff,totp_code:totp(enrollmentUri,offset)})
      });
      assert.equal(result.status, 204);
      return result.headers.get('set-cookie')!.split(';')[0];
    };
    const staffLogin = await fetch(backend + '/v1/staff/auth/login', {
      method:'POST',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({...asStaff,totp_code:totp(enrollmentUri,-1)})
    });
    assert.equal(staffLogin.status, 200);
    const staffToken = (await staffLogin.json()).access_token;
    const adminCookie = await adminLogin(0);
    const adminRead = (cookie: string) => fetch(peer + '/api/admin/session',{headers:{Cookie:cookie}});
    assert.equal((await adminRead(adminCookie)).status, 200);
    const matches = await gateway<{items:{id:string;roles:{id:string}[]}[]}>(browser, directory,
      fixture.store,{q:asStaff.login_name});
    assert.equal(matches.items[0].id,account.user_id);
    const user = {user_id:account.user_id};
    await gateway(browser,directory+'/{user_id}/roles/{assignment_id}/revoke',fixture.store,
      {...user, assignment_id:matches.items[0].roles[0].id},{reason:'End the original store grant'});
    assert.equal((await adminRead(adminCookie)).status,401);
    assert.equal((await fetch(backend+'/v1/staff/auth/me',{headers:{Authorization:'Bearer '+staffToken}})).status,401);
    await gateway(browser,directory+'/{user_id}/roles',fixture.store,user,
      {role:'MANAGER',store_id:fixture.store,reason:'Approved store access restored for deactivation test'},201);
    const newAdminCookie = await adminLogin(1);
    assert.equal((await adminRead(newAdminCookie)).status,200);
    await gateway(browser,directory+'/{user_id}/status',fixture.store,user,
      {expected_status:'ACTIVE',status:'DISABLED',reason:'Deactivate completed test appointment'});
    assert.equal((await adminRead(newAdminCookie)).status,401);
    const adminHistory = await gateway<{action:string;reason:string}[]>(browser,directory+'/{user_id}/history',
      fixture.store,user);
    assert.ok(adminHistory.some(({action})=> action==='staff.admin.revoke_grant'));
    assert.equal(JSON.stringify(adminHistory).includes(account.enrollment_code),false);
    assert.equal((await fetch(backend+'/v1/staff/auth/enrollment',{
      method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({...asStaff,enrollment_code:account.enrollment_code})
    })).status,401);

    const redis = createClient({url:'redis://127.0.0.1:16391/3'});
    await redis.connect();
    try {
      const cookie = await browserCookie(browser);
      const key = 'white-cloud:admin:session:' + createHash('sha256').update(cookie.split('=')[1]).digest('hex');
      assert.ok((await redis.pTTL(key)) > 0);
      assert.ok(!(await redis.get(key))!.includes('refresh_token'));
      await redis.pExpire(key,1);
      await new Promise((resolve)=>setTimeout(resolve,30));
      assert.equal((await adminRead(cookie)).status,401);
      assert.equal((await fetch(origin+'/api/admin/session',{headers:{Cookie:cookie}})).status,401);
    } finally {
      await redis.close();
    }
  } finally {
    browser.close();
    await fetch(backend + '/__admin_fixture__/complete', {method: 'POST'});
  }
});

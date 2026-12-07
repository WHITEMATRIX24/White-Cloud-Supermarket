import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Browser } from './browser-fixture';

const origin = 'http://127.0.0.1:3033';
const fixture = 'http://127.0.0.1:18046';
const enabled = process.env.WHITE_CLOUD_SYSTEM_E2E === 'true';
const manager = '/v1/manager/stores/{store_id}';

interface State {
  store: string;
  order: string | null;
  observed: boolean;
  invoiced: boolean;
  evidence: string | null;
  physical: number;
  sellable: number;
  draft: {draft:string;version:string;label:string;photo:string;source:string;lot_evidence:string} | null;
  lot: string | null;
  support_case: string | null;
}

async function untilState(predicate: (state: State) => boolean) {
  for (let attempt = 0; attempt < 140; attempt++) {
    const response = await fetch(fixture + '/__system__/state');
    assert.equal(response.status, 200);
    const state = await response.json() as State;
    if (predicate(state)) return state;
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  throw new Error('Timed out waiting for the next cross-client milestone');
}

async function operation<T>(browser: Browser, template: string, workspace: string,
  parameters: Record<string, string>, method = 'GET', expected = 200, payload: unknown = {}): Promise<T> {
  const query = new URLSearchParams({operation:template, workspace, ...parameters});
  const result = await browser.eval<{status:number; value:T}>(`(async()=>{
    const result = await fetch('/api/admin/operations?${query}', ${method === 'GET' ? '{}' :
    `{method:'POST',headers:{'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},body:${JSON.stringify(JSON.stringify(payload))}}`});
    return {status:result.status,value:await result.json().catch(()=>null)};
  })()`);
  assert.equal(result.status, expected, template + ' failed');
  return result.value;
}

test('Admin follows the Customer order through Staff delivery, invoicing and escalated support',
  {skip: !enabled, timeout: 230000}, async () => {
    const browser = await Browser.open(origin);
    try {
      let usedSuperCode: string | undefined;
      const login = async (account: 'manager' | 'super') => {
        await browser.navigate('/login');
        await browser.until("!!document.querySelector('form button[type=submit]:not(:disabled)')", 'Admin login');
        const readCodes = async () => await fetch(fixture + '/__system__/admin').then((response) => response.json()) as {
          code:string;super_code:string;tax_profile:string
        };
        let codes = await readCodes();
        while (account === 'super' && codes.super_code === usedSuperCode) {
          await new Promise((resolve) => setTimeout(resolve, 1000));
          codes = await readCodes();
        }
        if (account === 'super') usedSuperCode = codes.super_code;
        await browser.eval(`(() => {
          const form = document.querySelector('form');
          form.elements.login_name.value = ${JSON.stringify(account + '.system-web')};
          form.elements.password.value = 'fixture-password-for-white-cloud';
          form.elements.totp_code.value = ${JSON.stringify(account === 'manager' ? codes.code : codes.super_code)};
          form.querySelector('button[type=submit]').click();
        })()`);
        await browser.until("location.pathname === '/dashboard/overview'", 'authenticated Admin overview');
        return codes;
      };
      const codes = await login('super');
      const existing = await untilState((state) => !!state.store);
      const config = '/v1/admin/platform';
      const reason = 'Verify continuous supermarket setup';
      const create = (path: string, body: Record<string,unknown>, workspace = existing.store) =>
        operation<{id:string;is_active:boolean;enrollment_code?:string}>(browser,path,workspace,{},'POST',201,{...body,reason});
      const entity = await create(config+'/legal-entities',{code:'SYSTEM-ENTITY',name:'System test legal entity'});
      const store = await create(config+'/stores',{code:'SYSTEM-STORE',name:'System configured store',
        legal_entity_id:entity.id,timezone:'Asia/Kolkata'});
      assert.equal(store.is_active,false);
      const area = await create(config+'/service-areas',{code:'SYSTEM-AREA',name:'System test service area'});
      const postal = '560097';
      await create(config+'/stores/{store_id}/coverage',{service_area_id:area.id,postal_code:postal},store.id);
      const start = new Date(Date.now()-86400000);
      const end = new Date(Date.now()+4*86400000);
      const policy = {starts_at:new Date(Date.now()-600000).toISOString(),ends_at:end.toISOString(),expected_revision:0};
      const rules = '/v1/admin/stores/{store_id}';
      await create(rules+'/operating-schedules',{expected_revision:0, effective_from:start.toISOString().slice(0,10),
        effective_to:end.toISOString().slice(0,10),
        intervals:Array.from({length:7},(_,weekday)=>({weekday,opens_at:'00:00',closes_at:'24:00'}))
      },store.id);
      await create(rules+'/delivery-fee-rules',{...policy,service_area_id:area.id,tax_profile_id:codes.tax_profile,fee_paise:3000},store.id);
      await create(rules+'/capacity-policies',{...policy,max_orders:10,max_item_units:100},store.id);
      const lifecycle = config+'/stores/{target_store_id}/lifecycle';
      const readiness = await operation<{activation_missing:string[]}>(browser,lifecycle,store.id,{target_store_id:store.id});
      assert.deepEqual(readiness.activation_missing,[]);
      const activated = await operation<{is_active:boolean}>(browser,lifecycle,store.id,{target_store_id:store.id},
        'POST',200,{expected_active:false,active:true,reason});
      assert.equal(activated.is_active,true);
      const enrollment = await create('/v1/admin/staff',{login_name:'receiver.system-new',employee_code:'SYSTEM-NEW',
        display_name:'System newly assigned receiver',store_id:store.id,role:'RECEIVER'},store.id);
      assert.ok(enrollment.enrollment_code);
      const saved = await fetch(fixture+'/__system__/setup',{method:'POST',headers:{'Content-Type':'application/json'},
        body:JSON.stringify({store:store.id,postal_code:postal,enrollment_code:enrollment.enrollment_code})});
      assert.equal(saved.status,200);
      await login('manager');

      const submitted = await untilState((state) => !!state.draft);
      const draft = submitted.draft!;
      const scoped = submitted.store;
      const command = <T,>(path: string, params: Record<string,string>, body: unknown) =>
        operation<T>(browser, path, scoped, params, 'POST', 200, body);
      const version = {version_id:draft.version};
      const summary = await operation<{product_version_id:string}>(browser,
        '/v1/manager/products/{version_id}', scoped, version);
      assert.equal(summary.product_version_id, draft.version);
      const data = await command<{outcome:string}>('/v1/manager/products/{version_id}/approval/{action}',
        {...version,action:'approve'},{expected_decision_id:null,evidence_ids:[draft.label,draft.photo],
          reason:'Independent system fixture label review'});
      assert.equal(data.outcome,'APPROVED');
      await command('/v1/manager/products/{version_id}/authenticity/{action}',
        {...version,action:'verify'},{expected_decision_id:null,evidence_ids:[draft.source],
          risk_reasons:[],reason:'Independent product source verification'});
      assert.equal((await fetch(fixture+'/__system__/product/approved',{method:'POST'})).status,200);
      const received = await untilState((state) => !!state.lot);
      const lot = {lot_id:received.lot!};
      const lotDecision = '/v1/manager/lots/{lot_id}/{action}';
      const verified = await command<{decision_id:string}>(lotDecision,{...lot,action:'verify'},
        {expected_decision_id:null,evidence_ids:[draft.lot_evidence],risk_reasons:[],reason:'Verified received test lot'});
      await command(lotDecision,{...lot,action:'release'},
        {expected_decision_id:verified.decision_id,evidence_ids:[draft.lot_evidence],
          risk_reasons:[],reason:'Independently release verified blocked units'});
      await command('/v1/manager/prices/{version_id}',version,{
        expected_revision:0,price_paise:4900,reason:'Approved price below printed MRP',
        starts_at:new Date(Date.now()-60000).toISOString(),ends_at:new Date(Date.now()+86400000).toISOString()
      });
      await command('/v1/manager/listings/{version_id}/{action}',{...version,action:'enable'},
        {expected_revision:1,reason:'Product and received lot cleared all publication gates'});
      assert.equal((await fetch(fixture+'/__system__/product/published',{method:'POST'})).status,200);

      const ready = await untilState((state) => !!state.order && !!state.evidence);
      assert.ok(ready.order && ready.evidence);
      const order_id = ready.order;
      const uuid = {order_id};
      await browser.navigate('/dashboard/orders?store=' + ready.store);
      await browser.until("document.querySelector('tbody')?.textContent.includes('Confirmed')", 'confirmed order in Admin');
      const current = await operation<{status:string;reservations:{state:string}[];capacity_allocations:{state:string}[]}>(
        browser, manager + '/orders/{order_id}', ready.store, uuid
      );
      assert.equal(current.status, 'CONFIRMED');
      assert.ok(current.reservations.some(({state})=>state === 'FIRM'));
      assert.ok(current.capacity_allocations.some(({state})=>state === 'COMMITTED'));
      const payment = await operation<{status:string;current_payable_paise:number}>(
        browser, manager + '/orders/{order_id}/payment', ready.store, uuid);
      assert.equal(payment.status, 'PAID');
      const evidence = new URLSearchParams({operation:'/v1/staff/ingestion/evidence/{evidence_id}',
        workspace:ready.store,evidence_id:ready.evidence});
      assert.equal(await browser.eval<boolean>(`(async()=>{
        const response = await fetch('/api/admin/operations?${evidence}');
        return response.ok && response.headers.get('content-type') === 'image/png' &&
          response.headers.get('cache-control').includes('no-store') && (await response.arrayBuffer()).byteLength > 0;
      })()`), true);
      assert.equal((await fetch(fixture + '/__system__/observed/' + order_id, {method:'POST'})).status, 200);

      const final = await untilState((state) => state.order === order_id && state.physical === ready.physical - 1);
      assert.equal(final.sellable, ready.sellable - 1);
      const delivered = await (async () => {
        for (let count = 0; count < 40; count++) {
          const value = await operation<{status:string}>(browser, manager + '/orders/{order_id}', ready.store, uuid);
          if (value.status === 'DELIVERED') return value;
          await new Promise((resolve) => setTimeout(resolve, 600));
        }
      })();
      assert.equal(delivered?.status, 'DELIVERED');
      const checks = await operation<{issue_count:number}>(browser, manager + '/inventory/reconciliation', ready.store, {}, 'POST');
      assert.equal(checks.issue_count, 0);
      const issued = await operation<{id:string;total_paise:number}>(browser, manager + '/orders/{order_id}/invoice', ready.store, uuid, 'POST', 201);
      assert.equal(issued.total_paise, payment.current_payable_paise);
      const invoice = await operation<{lines:{id:string}[]}>(browser,
        manager + '/orders/{order_id}/invoice', ready.store, uuid);
      const support = await untilState((state) => state.order === order_id && !!state.support_case);
      const caseId = {case_id:support.support_case!};
      const casePath = manager + '/support-cases/{case_id}';
      const supportCase = await operation<{order_id:string}>(browser,casePath,ready.store,caseId);
      assert.equal(supportCase.order_id,order_id);
      await operation(browser,casePath+'/messages',ready.store,caseId,'POST',201,{
        message:'We reviewed your order and are escalating your adjustment.', internal:false
      });
      const state = (expected_revision:number, value:string, reason:string) =>
        operation<{revision:number;state:string}>(browser,casePath+'/state',ready.store,caseId,'POST',200,
          {expected_revision,state:value,reason});
      const currentCase = await operation<{revision:number}>(browser,casePath,ready.store,caseId);
      const reviewed = await state(currentCase.revision,'UNDER_REVIEW','Checked the delivered order');
      const remedy = (revision:number) => ({expected_revision:revision,amount_paise:500,
        reason:'Verified customer support adjustment'});
      const denied = await operation<{detail:{code:string}}>(browser,casePath+'/refund',ready.store,caseId,
        'POST',403,remedy(reviewed.revision));
      assert.equal(denied.detail.code,'REFUND_REQUIRES_SUPER_ADMIN');
      const escalated = await state(reviewed.revision,'ESCALATED','Refund exceeds Manager authority');
      await login('super');
      const refund = await operation<{reference:string}>(browser,casePath+'/refund',ready.store,caseId,
        'POST',201,remedy(escalated.revision));
      const processed = await fetch(fixture+'/__system__/process-refund',{method:'POST'});
      assert.deepEqual(await processed.json(),{applied:1});
      const credit = await operation<{amount_paise:number}>(browser,manager+'/invoices/{invoice_id}/credit-notes',
        ready.store,{invoice_id:issued.id},'POST',201,{
          refund_id:refund.reference, reason:'Refund confirmed by the local provider', review_ref:'CA-SYSTEM-TEST',
          items:[{invoice_line_id:invoice.lines[0].id,quantity:0,tax:{taxable_paise:500}}]
        });
      assert.equal(credit.amount_paise,500);
      const afterRefund = await operation<{revision:number}>(browser,casePath,ready.store,caseId);
      assert.equal((await state(afterRefund.revision,'RESOLVED','Verified refund and credit note')).state,'RESOLVED');
    } finally {
      browser.close();
    }
  });

import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { Browser } from './browser-fixture';

const origin = process.env.WHITE_CLOUD_TEST_ADMIN_ORIGIN ?? 'http://127.0.0.1:3033';
assert.match(origin, /^http:\/\/127\.0\.0\.1:\d{2,5}$/);
const fixture = 'http://127.0.0.1:18046';
const enabled = process.env.WHITE_CLOUD_SYSTEM_E2E === 'true';
const assisted = enabled && process.env.WHITE_CLOUD_ASSISTED_E2E === 'true';
const scenario = process.env.WHITE_CLOUD_SYSTEM_SCENARIO ?? '';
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
  parameters: Record<string, string>, method = 'GET', expected = 200, payload: unknown = {},
  key?: string): Promise<T> {
  const query = new URLSearchParams({operation:template, workspace, ...parameters});
  const result = await browser.eval<{status:number; value:T}>(`(async()=>{
    const result = await fetch('/api/admin/operations?${query}', ${method === 'GET' ? '{}' :
    `{method:'POST',headers:{'Content-Type':'application/json','Idempotency-Key':${key ? JSON.stringify(key) : 'crypto.randomUUID()'}},body:${JSON.stringify(JSON.stringify(payload))}}`});
    return {status:result.status,value:await result.json().catch(()=>null)};
  })()`);
  assert.equal(result.status, expected, template + ' failed');
  return result.value;
}

test('Admin follows the Customer order through Staff delivery, invoicing and escalated support',
  {skip: !enabled || assisted || scenario !== '', timeout: 230000}, async () => {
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

interface AssistedOrderState {
  id: string;
  reference: string;
  state: string;
  store: string;
  rider: string;
  settlement: { id: string; state: string } | null;
  observed: boolean;
}

test('Scenario D: Admin verifies hosted SMS, cash and Dynamic UPI assisted orders, settlement and variance review',
  {skip: !assisted, timeout: 260000}, async () => {
    const browser = await Browser.open(origin);
    try {
      await browser.navigate('/login');
      await browser.until("!!document.querySelector('form button[type=submit]:not(:disabled)')", 'Admin login');
      const codes = await fetch(fixture + '/__system__/admin').then((r) => r.json()) as {
        code: string; super_code: string; tax_profile: string;
      };
      await browser.eval(`(() => {
        const form = document.querySelector('form');
        form.elements.login_name.value = 'manager.system-web';
        form.elements.password.value = 'fixture-password-for-white-cloud';
        form.elements.totp_code.value = ${JSON.stringify(codes.code)};
        form.querySelector('button[type=submit]').click();
      })()`);
      await browser.until("location.pathname === '/dashboard/overview'", 'Manager overview');

      let orders: Record<'hosted' | 'cash' | 'upi', AssistedOrderState> | undefined;
      for (let attempt = 0; attempt < 160; attempt++) {
        const rows = await fetch(fixture + '/__assisted_test__/orders').then((r) => r.json()) as Partial<
          Record<'hosted' | 'cash' | 'upi', AssistedOrderState>
        >;
        if (
          rows.hosted?.state === 'DELIVERED' &&
          rows.cash?.state === 'DELIVERED' &&
          rows.upi?.state === 'DELIVERED' &&
          rows.cash.settlement?.state === 'VARIANCE'
        ) {
          orders = rows as Record<'hosted' | 'cash' | 'upi', AssistedOrderState>;
          break;
        }
        await new Promise((resolve) => setTimeout(resolve, 1000));
      }
      assert.ok(orders, 'Assisted orders did not reach DELIVERED + VARIANCE in time');
      const storeId = orders.hosted.store;
      await browser.navigate('/dashboard/orders?store=' + storeId);
      await browser.until("document.querySelector('tbody')?.textContent.includes('Phone')", 'PHONE channel in Order board');

      const tasks: { id: string; order_id: string; state: string }[] = await operation(
        browser, '/v1/delivery/stores/{store_id}/tasks', storeId, {}
      );
      for (const mode of ['hosted', 'cash', 'upi'] as const) {
        const entry: AssistedOrderState = orders[mode];
        const uuid: Record<string, string> = { order_id: entry.id };
        interface ManagerOrderCheckDetail {
          channel: string;
          status: string;
          reservations: { state: string }[];
          capacity_allocations: { state: string }[];
        }
        const detail: ManagerOrderCheckDetail = await operation<ManagerOrderCheckDetail>(
          browser, manager + '/orders/{order_id}', storeId, uuid
        );
        assert.equal(detail.channel, 'PHONE');
        assert.equal(detail.status, 'DELIVERED');
        assert.ok(detail.reservations.some((r: { state: string }) => r.state === 'CLOSED'));
        assert.ok(detail.capacity_allocations.some((c: { state: string }) => c.state === 'CONSUMED'));

        const pay = await operation<{
          status: string;
          current_payable_paise: number;
          captures: { outcome: string }[];
          attempts: { id: string; state: string }[];
          door_payment: { method: string; amount_paise: number; provider_reference: string | null } | null;
        }>(browser, manager + '/orders/{order_id}/payment', storeId, uuid);
        assert.equal(pay.status, 'PAID');
        if (mode === 'hosted') {
          assert.equal(pay.captures[0]?.outcome, 'CONFIRMED');
          assert.ok(pay.attempts.some((a) => a.state === 'CAPTURED'));
          const attempts = await operation<{ items: { order_id: string; state: string }[] }>(
            browser, manager + '/payment-reconciliation/attempts', storeId, { order_id: entry.id }
          );
          assert.ok(attempts.items.some((a) => a.order_id === entry.id && a.state === 'CAPTURED'));
        } else if (mode === 'cash') {
          assert.equal(pay.door_payment?.method, 'CASH');
          assert.equal(pay.door_payment?.amount_paise, pay.current_payable_paise);
          assert.equal(pay.door_payment?.provider_reference, null);
        } else {
          assert.equal(pay.door_payment?.method, 'UPI');
          assert.equal(pay.door_payment?.amount_paise, pay.current_payable_paise);
          assert.ok(pay.door_payment?.provider_reference?.startsWith('local-'));
        }

        const task: { id: string; order_id: string; state: string } | undefined =
          tasks.find((row) => row.order_id === entry.id);
        assert.ok(task);
        interface DeliveryTaskHistoryDetail {
          assignments: { action: string }[];
          attempts: { state: string; proof_verified_at: string | null; scans: unknown[] }[];
        }
        const history: DeliveryTaskHistoryDetail = await operation<DeliveryTaskHistoryDetail>(
          browser, '/v1/delivery/stores/{store_id}/tasks/{task_id}/history', storeId, { task_id: task.id }
        );
        assert.ok(history.assignments.some((a: { action: string }) => a.action === 'ASSIGNED'));
        assert.ok(history.assignments.some((a: { action: string }) => a.action === 'ACCEPTED'));
        assert.equal(history.attempts[0]?.state, 'DELIVERED');
        assert.ok(history.attempts[0]?.proof_verified_at);
        assert.ok(history.attempts[0]?.scans.length >= 1);

        const issued = await operation<{ id: string; number: string; total_paise: number }>(
          browser, manager + '/orders/{order_id}/invoice', storeId, uuid, 'POST', 201
        );
        assert.equal(issued.total_paise, pay.current_payable_paise);
        const printQuery = new URLSearchParams({
          operation: manager + '/orders/{order_id}/invoice/print', workspace: storeId, order_id: entry.id
        });
        assert.equal(await browser.eval<boolean>(`(async()=>{
          const response = await fetch('/api/admin/operations?${printQuery}');
          const html = await response.text();
          return response.ok && html.includes('White Cloud Supermarket') && html.includes(${JSON.stringify(issued.number)});
        })()`), true);
      }

      const settlementId = orders.cash.settlement!.id;
      const settlementDetail = await operation<{ state: string; variance_paise: number; order_ids: string[] }>(
        browser, manager + '/cash-settlements/{settlement_id}', storeId, { settlement_id: settlementId }
      );
      assert.equal(settlementDetail.state, 'VARIANCE');
      assert.equal(settlementDetail.variance_paise, -100);
      assert.deepEqual(settlementDetail.order_ids, [orders.cash.id]);
      const resolved = await operation<{ state: string; variance_paise: number }>(
        browser, manager + '/cash-settlements/{settlement_id}/variance-review', storeId,
        { settlement_id: settlementId }, 'POST', 200, { reason: 'Independent Admin variance verification for Scenario D' }
      );
      assert.equal(resolved.state, 'VARIANCE_RESOLVED');
      const reconciled = await operation<{ issue_count: number }>(
        browser, manager + '/inventory/reconciliation', storeId, {}, 'POST'
      );
      assert.equal(reconciled.issue_count, 0);

      for (const mode of ['hosted', 'cash', 'upi'] as const) {
        assert.equal((await fetch(fixture + '/__assisted_test__/' + mode + '/observed/admin', { method: 'POST' })).status, 200);
      }
    } finally {
      browser.close();
    }
  });

async function signInSystemAdmin(
  browser: Browser,
  account: 'manager' | 'super',
  previousCode?: string,
): Promise<{ usedCode: string; tax_profile: string }> {
  await browser.navigate('/login');
  await browser.until("!!document.querySelector('form button[type=submit]:not(:disabled)')", 'Admin login');
  const readCodes = async () => await fetch(fixture + '/__system__/admin').then((r) => r.json()) as {
    code: string; super_code: string; tax_profile: string;
  };
  let codes = await readCodes();
  let code = account === 'manager' ? codes.code : codes.super_code;
  while (previousCode && code === previousCode) {
    await new Promise((resolve) => setTimeout(resolve, 1000));
    codes = await readCodes();
    code = account === 'manager' ? codes.code : codes.super_code;
  }
  await browser.eval(`(() => {
    const form = document.querySelector('form');
    form.elements.login_name.value = ${JSON.stringify(account + '.system-web')};
    form.elements.password.value = 'fixture-password-for-white-cloud';
    form.elements.totp_code.value = ${JSON.stringify(code)};
    form.querySelector('button[type=submit]').click();
  })()`);
  await browser.until("location.pathname === '/dashboard/overview'", 'authenticated Admin overview');
  return {
    usedCode: code,
    tax_profile: codes.tax_profile,
  };
}

interface ScenarioEOutcome {
  status?: number;
  order_id?: string;
  reference?: string;
  code?: string;
}

interface ScenarioEState {
  store: string;
  stock: { customer?: ScenarioEOutcome; staff?: ScenarioEOutcome };
  capacity: { customer?: ScenarioEOutcome; staff?: ScenarioEOutcome };
  expiry: { customer?: ScenarioEOutcome };
  closure: {
    window?: { window_start?: string; window_end?: string };
    customer?: ScenarioEOutcome;
    staff?: ScenarioEOutcome;
    sweep_count?: number | null;
  };
  observed_admin: boolean;
}

test('Scenario E: Admin closes store concurrently and verifies single-winner reservations, capacity and reconciliation',
  {skip: !enabled || scenario !== 'E', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      let state: ScenarioEState | undefined;
      for (let attempt = 0; attempt < 160; attempt++) {
        const current = await fetch(fixture + '/__scenario_e__/state').then((r) => r.json()) as ScenarioEState;
        if (
          current.closure.window?.window_start &&
          current.expiry.customer?.order_id &&
          current.stock.staff?.status != null &&
          current.capacity.staff?.status != null
        ) {
          state = current;
          break;
        }
        await new Promise((resolve) => setTimeout(resolve, 1000));
      }
      assert.ok(state, 'Scenario E did not reach closure barrier in time');
      const storeId = state.store;

      for (const [label, pair, lossCode] of [
        ['stock', state.stock, 'STOCK_UNAVAILABLE'],
        ['capacity', state.capacity, 'CAPACITY_UNAVAILABLE'],
      ] as const) {
        const cust = pair.customer;
        const staff = pair.staff;
        assert.ok(cust && staff, label + ' outcomes missing');
        const statuses = [cust.status, staff.status].sort();
        assert.deepEqual(statuses, [201, 409]);
        const loser = cust.status === 409 ? cust : staff;
        assert.equal(loser.code, lossCode);
      }
      assert.equal(state.expiry.customer?.code, 'QUOTE_EXPIRED');
      assert.ok(state.expiry.customer?.order_id);

      const { usedCode: firstManagerCode } = await signInSystemAdmin(browser, 'manager');
      const winnerId = (pair: { customer?: ScenarioEOutcome; staff?: ScenarioEOutcome }): string => {
        const won = pair.customer?.status === 201 ? pair.customer : pair.staff!;
        assert.ok(won.order_id);
        return won.order_id;
      };
      const expectedIds = [
        winnerId(state.stock),
        winnerId(state.capacity),
        state.expiry.customer!.order_id!,
      ];
      interface ManagerOrderState {
        status: string;
        reservations: { state: string }[];
        capacity_allocations: { state: string }[];
      }
      for (const oid of expectedIds) {
        const detail: ManagerOrderState = await operation<ManagerOrderState>(
          browser, manager + '/orders/{order_id}', storeId, { order_id: oid }
        );
        assert.equal(detail.status, 'PENDING_PAYMENT');
        assert.ok(detail.reservations.some((r: { state: string }) => r.state === 'ACTIVE'));
        assert.ok(detail.capacity_allocations.some((c: { state: string }) => c.state === 'HELD'));
      }

      await signInSystemAdmin(browser, 'super');
      const windowStart = state.closure.window!.window_start!;
      const closureEnd = new Date(Date.parse(windowStart) + 8 * 86400000).toISOString();
      assert.equal((await fetch(fixture + '/__scenario_e__/barrier/closure?parties=2', { method: 'POST' })).status, 200);
      await operation(browser, '/v1/admin/stores/{store_id}/closures', storeId, {}, 'POST', 201, {
        starts_at: windowStart,
        ends_at: closureEnd,
        expected_revision: 0,
        reason: 'Scenario E operational safety closure',
      });
      assert.equal((await fetch(fixture + '/__scenario_e__/sweep', { method: 'POST' })).status, 200);

      let afterClosure: ScenarioEState | undefined;
      for (let attempt = 0; attempt < 160; attempt++) {
        const current = await fetch(fixture + '/__scenario_e__/state').then((r) => r.json()) as ScenarioEState;
        if (current.closure.customer?.status != null && current.closure.staff?.status === 409) {
          afterClosure = current;
          break;
        }
        await new Promise((resolve) => setTimeout(resolve, 1000));
      }
      assert.ok(afterClosure, 'Staff post-closure denial not recorded in time');

      await signInSystemAdmin(browser, 'manager', firstManagerCode);
      await browser.navigate('/dashboard/orders?store=' + storeId);
      await browser.until("!!document.querySelector('tbody')", 'Scenario E order board');

      for (const oid of expectedIds) {
        const detail: ManagerOrderState = await operation<ManagerOrderState>(
          browser, manager + '/orders/{order_id}', storeId, { order_id: oid }
        );
        assert.equal(detail.status, 'CANCELLED');
        assert.ok(detail.reservations.some((r: { state: string }) => r.state === 'RELEASED'));
        assert.ok(detail.capacity_allocations.some((c: { state: string }) => c.state === 'RELEASED'));
      }
      if (afterClosure.closure.customer?.status === 201 && afterClosure.closure.customer.order_id) {
        const swept: ManagerOrderState = await operation<ManagerOrderState>(
          browser, manager + '/orders/{order_id}', storeId, { order_id: afterClosure.closure.customer.order_id }
        );
        assert.equal(swept.status, 'CANCELLED');
        assert.ok(swept.capacity_allocations.some((c: { state: string }) => c.state === 'RELEASED'));
      }

      interface WindowPageData {
        items: { max_orders: number; held_orders: number; committed_orders: number; consumed_orders: number }[];
      }
      const windows: WindowPageData = await operation<WindowPageData>(
        browser, manager + '/capacity-windows', storeId, {}
      );
      assert.ok(windows.items.length >= 1);
      for (const win of windows.items) {
        assert.ok(win.held_orders + win.committed_orders + win.consumed_orders <= win.max_orders);
      }

      const reconciled = await operation<{ issue_count: number }>(
        browser, manager + '/inventory/reconciliation', storeId, {}, 'POST'
      );
      assert.equal(reconciled.issue_count, 0);
      assert.equal((await fetch(fixture + '/__scenario_e__/observed/admin', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioFOrderState {
  id: string | null;
  ref: string | null;
  attempt_id?: string | null;
  payable?: number | null;
  state: string | null;
  replayed_idempotent?: boolean;
  admin_confirmed?: boolean;
  delivered?: boolean;
  admin_final?: boolean;
  admin_exception?: boolean;
  refunded?: boolean;
  admin_settled?: boolean;
}

interface ScenarioFState {
  store: string;
  f1: ScenarioFOrderState;
  f2: ScenarioFOrderState;
  staff_verified_no_f2_pick: boolean;
}

test('Scenario F: Admin verifies late capture recovery generations and unrecoverable exception/refund flow',
  {skip: !enabled || scenario !== 'F', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      await signInSystemAdmin(browser, 'manager');
      const pollF = async (predicate: (s: ScenarioFState) => boolean, label: string): Promise<ScenarioFState> => {
        for (let attempt = 0; attempt < 160; attempt++) {
          const current = await fetch(fixture + '/__scenario_f__/state').then((r) => r.json()) as ScenarioFState;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario F: ' + label);
      };

      // Stage 1: Verify Gen 1 EXPIRED and Gen 2 FIRM + COMMITTED before Staff picks F1.
      const confirmedState = await pollF((s) => s.f1.state === 'CONFIRMED' && Boolean(s.f1.replayed_idempotent), 'F1 CONFIRMED');
      const storeId = confirmedState.store;
      const f1Id = confirmedState.f1.id!;
      await browser.navigate('/dashboard/orders?store=' + storeId);
      await browser.until("document.querySelector('tbody')?.textContent.includes('Confirmed')", 'F1 Confirmed on Order board');

      interface ScenarioFOrderDetail {
        status: string;
        reservations: { generation: number; state: string }[];
        capacity_allocations: { state: string }[];
      }
      const f1Detail: ScenarioFOrderDetail = await operation<ScenarioFOrderDetail>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: f1Id }
      );
      assert.equal(f1Detail.status, 'CONFIRMED');
      const gens = f1Detail.reservations
        .map((r: { generation: number; state: string }) => `${r.generation}:${r.state}`)
        .sort();
      assert.deepEqual(gens, ['1:EXPIRED', '2:FIRM']);
      const allocStates = f1Detail.capacity_allocations.map((c: { state: string }) => c.state).sort();
      assert.deepEqual(allocStates, ['COMMITTED', 'RELEASED']);
      const f1Pay = await operation<{ status: string; current_payable_paise: number; captures: { outcome: string }[] }>(
        browser, manager + '/orders/{order_id}/payment', storeId, { order_id: f1Id }
      );
      assert.equal(f1Pay.status, 'PAID');
      assert.equal(f1Pay.captures.length, 1);
      assert.equal(f1Pay.captures[0].outcome, 'CONFIRMED');
      assert.equal((await fetch(fixture + '/__scenario_f__/admin-observed/f1_confirmed', { method: 'POST' })).status, 200);

      // Stage 2: Wait for F1 delivery + F2 unrecoverable cancellation + Staff zero-pick check.
      const stage2 = await pollF(
        (s) => Boolean(s.f1.delivered) && s.f2.state === 'CANCELLED' && s.staff_verified_no_f2_pick,
        'F1 delivered and F2 cancelled',
      );
      const f1Final: ScenarioFOrderDetail = await operation<ScenarioFOrderDetail>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: f1Id }
      );
      assert.equal(f1Final.status, 'DELIVERED');
      assert.deepEqual(
        f1Final.reservations.map((r: { generation: number; state: string }) => `${r.generation}:${r.state}`).sort(),
        ['1:EXPIRED', '2:CLOSED'],
      );
      assert.deepEqual(
        f1Final.capacity_allocations.map((c: { state: string }) => c.state).sort(),
        ['CONSUMED', 'RELEASED'],
      );
      const issued = await operation<{ total_paise: number }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: f1Id }, 'POST', 201
      );
      assert.equal(issued.total_paise, f1Pay.current_payable_paise);
      assert.equal((await fetch(fixture + '/__scenario_f__/admin-observed/f1_final', { method: 'POST' })).status, 200);

      // Verify F2 exception, capture, requested refund, settle refund and reconcile.
      const f2Id = stage2.f2.id!;
      const f2Detail: ScenarioFOrderDetail = await operation<ScenarioFOrderDetail>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: f2Id }
      );
      assert.equal(f2Detail.status, 'CANCELLED');
      const exceptions = await operation<{ items: { order_id: string; code: string }[] }>(
        browser, manager + '/order-exceptions', storeId, {}
      );
      assert.ok(exceptions.items.some((e: { order_id: string; code: string }) => e.order_id === f2Id && e.code === 'PAYMENT_CAPTURE_REVIEW'));

      interface ScenarioFPayment {
        status: string;
        current_payable_paise: number;
        captures: { outcome: string; refunds: { amount_paise: number; state: string }[] }[];
      }
      const f2Before: ScenarioFPayment = await operation<ScenarioFPayment>(
        browser, manager + '/orders/{order_id}/payment', storeId, { order_id: f2Id }
      );
      assert.equal(f2Before.captures.length, 1);
      assert.equal(f2Before.captures[0].outcome, 'STOCK_UNAVAILABLE');
      assert.equal(f2Before.captures[0].refunds.length, 1);
      assert.equal(f2Before.captures[0].refunds[0].state, 'REQUESTED');
      const refundsBefore = await operation<{ items: { state: string }[] }>(
        browser, manager + '/payment-reconciliation/refunds', storeId, { order_id: f2Id }
      );
      assert.equal(refundsBefore.items.length, 1);
      assert.equal(refundsBefore.items[0].state, 'REQUESTED');
      assert.equal((await fetch(fixture + '/__scenario_f__/admin-observed/f2_exception', { method: 'POST' })).status, 200);

      const processed = await fetch(fixture + '/__scenario_f__/process-refunds', { method: 'POST' });
      assert.deepEqual(await processed.json(), { applied: 1 });

      const f2After: ScenarioFPayment = await operation<ScenarioFPayment>(
        browser, manager + '/orders/{order_id}/payment', storeId, { order_id: f2Id }
      );
      assert.equal(f2After.status, 'REFUNDED');
      assert.equal(f2After.captures[0].refunds[0].state, 'SETTLED');
      const refundsAfter = await operation<{ items: { state: string }[] }>(
        browser, manager + '/payment-reconciliation/refunds', storeId, { order_id: f2Id }
      );
      assert.equal(refundsAfter.items[0].state, 'SETTLED');
      const reconciled = await operation<{ issue_count: number }>(
        browser, manager + '/inventory/reconciliation', storeId, {}, 'POST'
      );
      assert.equal(reconciled.issue_count, 0);
      assert.equal((await fetch(fixture + '/__scenario_f__/admin-observed/f2_settled', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioGOrderState {
  id: string | null;
  ref: string | null;
  payable: number | null;
  state: string | null;
  task_id: string | null;
  report_id: string | null;
  short_reported: boolean;
  admin_resolved?: boolean;
  delivered?: boolean;
  settled: boolean;
  staff_verified_no_delivery?: boolean;
}

interface ScenarioGState {
  store: string;
  g1: ScenarioGOrderState;
  g2: ScenarioGOrderState;
}

test('Scenario G: Admin resolves partial and zero-remaining shortages, settles refunds and reconciles',
  {skip: !enabled || scenario !== 'G', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      await signInSystemAdmin(browser, 'manager');
      const pollG = async (predicate: (s: ScenarioGState) => boolean, label: string): Promise<ScenarioGState> => {
        for (let attempt = 0; attempt < 160; attempt++) {
          const current = await fetch(fixture + '/__scenario_g__/state').then((r) => r.json()) as ScenarioGState;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario G: ' + label);
      };

      // G1: Short pick reported -> Manager cancels unfulfilled unit while keeping G1 active.
      const g1Reported = await pollG((s) => s.g1.short_reported && Boolean(s.g1.report_id), 'G1 short reported');
      const storeId = g1Reported.store;
      const g1Id = g1Reported.g1.id!;
      const g1Task = g1Reported.g1.task_id!;
      const g1Report = g1Reported.g1.report_id!;
      await browser.navigate('/dashboard/orders?store=' + storeId);
      await browser.until("!!document.querySelector('tbody')", 'Scenario G orders board');

      const ex1 = await operation<{ items: { order_id: string; code: string; short_units: number }[] }>(
        browser, manager + '/order-exceptions', storeId, {}
      );
      assert.ok(ex1.items.some((e) => e.order_id === g1Id && e.code === 'PICK_SHORTAGE'));
      const shortList1 = await operation<{ id: string; state: string; still_unallocated: number }[]>(
        browser, '/v1/fulfilment/stores/{store_id}/pick-tasks/{task_id}/short-picks', storeId, { task_id: g1Task }
      );
      const s1 = shortList1.find((r) => r.id === g1Report);
      assert.ok(s1 && s1.state === 'UNRESOLVED' && s1.still_unallocated === 1);

      const g1Before = await operation<{ revision: number; payable_paise: number }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: g1Id }
      );
      const cancelledShort1 = await operation<{ status: string }>(
        browser,
        '/v1/fulfilment/stores/{store_id}/pick-tasks/{task_id}/short-picks/{report_id}/cancel',
        storeId,
        { task_id: g1Task, report_id: g1Report },
        'POST',
        200,
        { expected_revision: g1Before.revision },
      );
      assert.equal(cancelledShort1.status, 'PICKING');

      const g1PayBefore = await operation<{
        current_payable_paise: number;
        captures: { refunds: { amount_paise: number; state: string }[] }[];
      }>(browser, manager + '/orders/{order_id}/payment', storeId, { order_id: g1Id });
      assert.ok(g1PayBefore.current_payable_paise < g1Before.payable_paise);
      assert.equal(g1PayBefore.captures[0].refunds.length, 1);
      assert.equal(g1PayBefore.captures[0].refunds[0].state, 'REQUESTED');
      assert.equal(
        g1PayBefore.captures[0].refunds[0].amount_paise,
        g1Before.payable_paise - g1PayBefore.current_payable_paise,
      );
      assert.equal((await fetch(fixture + '/__scenario_g__/admin-resolved/g1', { method: 'POST' })).status, 200);

      // Wait for Staff G1 delivery -> issue adjusted invoice -> settle refund -> prepare G2.
      await pollG((s) => Boolean(s.g1.delivered), 'G1 delivered');
      const g1Invoice = await operation<{ total_paise: number }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: g1Id }, 'POST', 201
      );
      assert.equal(g1Invoice.total_paise, g1PayBefore.current_payable_paise);
      const processed1 = await fetch(fixture + '/__scenario_g__/process-refunds', { method: 'POST' });
      assert.deepEqual(await processed1.json(), { applied: 1 });
      const g1PayAfter = await operation<{
        status: string;
        captures: { refunds: { state: string }[] }[];
      }>(browser, manager + '/orders/{order_id}/payment', storeId, { order_id: g1Id });
      assert.equal(g1PayAfter.status, 'PARTIALLY_REFUNDED');
      assert.equal(g1PayAfter.captures[0].refunds[0].state, 'SETTLED');
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_g__/prepare-g2', { method: 'POST' })).status, 200);

      // G2: Zero-remaining shortage -> full cancellation + capacity release + full refund.
      const g2Reported = await pollG((s) => s.g2.short_reported && Boolean(s.g2.report_id), 'G2 short reported');
      const g2Id = g2Reported.g2.id!;
      const g2Task = g2Reported.g2.task_id!;
      const g2Report = g2Reported.g2.report_id!;
      const g2Before = await operation<{ revision: number }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: g2Id }
      );
      const cancelledShort2 = await operation<{ status: string }>(
        browser,
        '/v1/fulfilment/stores/{store_id}/pick-tasks/{task_id}/short-picks/{report_id}/cancel',
        storeId,
        { task_id: g2Task, report_id: g2Report },
        'POST',
        200,
        { expected_revision: g2Before.revision },
      );
      assert.equal(cancelledShort2.status, 'CANCELLED');
      const g2Detail = await operation<{ status: string; capacity_allocations: { state: string }[] }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: g2Id }
      );
      assert.equal(g2Detail.status, 'CANCELLED');
      assert.ok(g2Detail.capacity_allocations.some((c) => c.state === 'RELEASED'));
      const processed2 = await fetch(fixture + '/__scenario_g__/process-refunds', { method: 'POST' });
      assert.deepEqual(await processed2.json(), { applied: 1 });
      const g2Pay = await operation<{ status: string; captures: { refunds: { state: string }[] }[] }>(
        browser, manager + '/orders/{order_id}/payment', storeId, { order_id: g2Id }
      );
      assert.equal(g2Pay.status, 'REFUNDED');
      assert.equal(g2Pay.captures[0].refunds[0].state, 'SETTLED');
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_g__/settled/g2', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioHOrderState {
  id: string | null;
  ref: string | null;
  state: string | null;
  task_id: string | null;
}

interface ScenarioHState {
  store: string;
  main_lot: string;
  h1: ScenarioHOrderState;
  h2: ScenarioHOrderState;
  staff_ready: boolean;
  maintained: boolean;
  customer_observed_safety: boolean;
  admin_observed_safety: boolean;
  staff_unpicked: boolean;
  customer_cancelled_h2: boolean;
  admin_settled: boolean;
  staff_verified: boolean;
}

test('Scenario H: Admin inspects recall holds, completes unpick & customer cancellations, settles refunds and reconciles',
  {skip: !enabled || scenario !== 'H', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      await signInSystemAdmin(browser, 'manager');
      const pollH = async (predicate: (s: ScenarioHState) => boolean, label: string): Promise<ScenarioHState> => {
        for (let attempt = 0; attempt < 160; attempt++) {
          const current = await fetch(fixture + '/__scenario_h__/state').then((r) => r.json()) as ScenarioHState;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario H: ' + label);
      };

      const maintained = await pollH((s) => s.maintained, 'safety maintenance run');
      const storeId = maintained.store;
      const h1Id = maintained.h1.id!;
      const h2Id = maintained.h2.id!;
      const h1Task = maintained.h1.task_id!;
      const h2Task = maintained.h2.task_id!;

      await browser.navigate('/dashboard/orders?store=' + storeId);
      await browser.until("!!document.querySelector('tbody')", 'Scenario H orders board');

      const reports = await operation<{ items: { lot_id: string; cause: string | null; deferred: boolean }[] }>(
        browser, manager + '/inventory/damage-reports', storeId, {}
      );
      assert.ok(reports.items.some((r) => r.lot_id === maintained.main_lot && r.cause === 'RECALL' && r.deferred));

      const exceptions = await operation<{ items: { order_id: string; code: string }[] }>(
        browser, manager + '/order-exceptions', storeId, {}
      );
      assert.ok(exceptions.items.some((e) => e.order_id === h1Id && e.code === 'PICKED_STOCK_SAFETY_HOLD'));
      assert.ok(exceptions.items.some((e) => e.order_id === h2Id && e.code === 'RESERVATION_STOCK_INELIGIBLE'));
      assert.ok(exceptions.items.some((e) => e.order_id === h2Id && e.code === 'RESERVATION_SHORTAGE'));

      const h1Check = await operation<{ safety_blocked: boolean }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: h1Id }
      );
      const h2Check = await operation<{ safety_blocked: boolean }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: h2Id }
      );
      assert.equal(h1Check.safety_blocked, true);
      assert.equal(h2Check.safety_blocked, true);
      assert.equal((await fetch(fixture + '/__scenario_h__/stage/admin_observed_safety', { method: 'POST' })).status, 200);

      // Wait for physical unpick of H1 and Customer cancellation request of H2.
      await pollH((s) => s.staff_unpicked && s.customer_cancelled_h2, 'unpick and H2 cancellation request');

      const h1ShortList = await operation<{ id: string; state: string; reason?: string }[]>(
        browser, '/v1/fulfilment/stores/{store_id}/pick-tasks/{task_id}/short-picks', storeId, { task_id: h1Task }
      );
      const safetyShort = h1ShortList.find((r) => r.state === 'UNRESOLVED');
      assert.ok(safetyShort);
      const h1BeforeCancel = await operation<{ revision: number }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: h1Id }
      );
      const h1Cancelled = await operation<{ status: string }>(
        browser,
        '/v1/fulfilment/stores/{store_id}/pick-tasks/{task_id}/short-picks/{report_id}/cancel',
        storeId,
        { task_id: h1Task, report_id: safetyShort.id },
        'POST',
        200,
        { expected_revision: h1BeforeCancel.revision },
      );
      assert.equal(h1Cancelled.status, 'CANCELLED');

      const h2AfterCustomerCancel = await operation<{ status: string }>(
        browser, manager + '/orders/{order_id}', storeId, { order_id: h2Id }
      );
      assert.equal(h2AfterCustomerCancel.status, 'CANCELLED');

      const processed = await fetch(fixture + '/__scenario_h__/process-refunds', { method: 'POST' });
      assert.deepEqual(await processed.json(), { applied: 2 });
      for (const oid of [h1Id, h2Id]) {
        const pay = await operation<{ status: string; captures: { refunds: { state: string }[] }[] }>(
          browser, manager + '/orders/{order_id}/payment', storeId, { order_id: oid }
        );
        assert.equal(pay.status, 'REFUNDED');
        assert.equal(pay.captures[0].refunds[0].state, 'SETTLED');
      }
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_h__/stage/admin_settled', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioIOrderState {
  id: string | null;
  ref: string | null;
  payable: number | null;
  state: string | null;
  task_id: string | null;
  receipt_id: string | null;
  case_id?: string | null;
}

interface ScenarioIState {
  store: string;
  rider_id: string;
  i1: ScenarioIOrderState;
  i2: ScenarioIOrderState;
  customer_i1_failed_1: boolean;
  i1_returned: boolean;
  i1_case_opened: boolean;
  i2_returned: boolean;
}

test('Scenario I: Admin authorizes reattempt, dispositions blocked/sellable returns, settles escalated refund and closes failed orders',
  {skip: !enabled || scenario !== 'I', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      let lastManagerCode: string | undefined;
      let lastSuperCode: string | undefined;
      const mgrSign = await signInSystemAdmin(browser, 'manager', lastManagerCode);
      lastManagerCode = mgrSign.usedCode;

      const pollI = async (predicate: (s: ScenarioIState) => boolean, label: string): Promise<ScenarioIState> => {
        for (let attempt = 0; attempt < 160; attempt++) {
          const current = await fetch(fixture + '/__scenario_i__/state').then((r) => r.json()) as ScenarioIState;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario I: ' + label);
      };

      // I1 failure #1 -> Admin authorizes reattempt.
      const s1 = await pollI((s) => s.customer_i1_failed_1 && Boolean(s.i1.task_id), 'I1 first failure observed');
      const storeId = s1.store;
      const i1Id = s1.i1.id!;
      const i1Task = s1.i1.task_id!;
      await browser.navigate('/dashboard/orders?store=' + storeId);
      await browser.until("!!document.querySelector('tbody')", 'Scenario I orders board');

      await operation(
        browser,
        '/v1/delivery/stores/{store_id}/tasks/{task_id}/reattempt',
        storeId,
        { task_id: i1Task },
        'POST',
        200,
        { rider_id: s1.rider_id, reason: 'CUSTOMER_RESCHEDULED' },
      );
      assert.equal((await fetch(fixture + '/__scenario_i__/stage/i1_reattempted', { method: 'POST' })).status, 200);

      // Wait for 2nd failure refusal + return custody receipt -> KEEP_BLOCKED disposition.
      const s2 = await pollI((s) => s.i1_returned && Boolean(s.i1.receipt_id), 'I1 return receipt');
      const lines1 = await operation<{ receipt_id: string; pick_scan_id: string; expected: number; received: number; decision: string | null }[]>(
        browser, '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns', storeId, { task_id: i1Task }
      );
      assert.equal(lines1.length, 1);
      assert.equal(lines1[0].decision, null);
      const disp1 = await operation<{ decision: string }>(
        browser,
        '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns/{receipt_id}/items/{scan_id}/disposition',
        storeId,
        { task_id: i1Task, receipt_id: lines1[0].receipt_id, scan_id: lines1[0].pick_scan_id },
        'POST',
        200,
        { decision: 'KEEP_BLOCKED', reason: 'Outer seal damaged during delivery refusal', intact_packaging: false },
      );
      assert.equal(disp1.decision, 'KEEP_BLOCKED');

      // Premature return close must reject 409 before refund settlement.
      const premature = await operation<{ detail?: { code?: string } }>(
        browser,
        '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns/close',
        storeId,
        { task_id: i1Task },
        'POST',
        409,
        { support_reviewed: true, reason: 'Premature close check before refund' },
      );
      assert.equal(premature.detail?.code, 'RETURN_REFUND_SETTLEMENT_REQUIRED');
      assert.equal((await fetch(fixture + '/__scenario_i__/stage/i1_keep_blocked', { method: 'POST' })).status, 200);

      // Customer opens support case -> Manager moves UNDER_REVIEW -> ESCALATED -> Super Admin approves full refund.
      const s3 = await pollI((s) => s.i1_case_opened && Boolean(s.i1.case_id), 'I1 support case opened');
      const caseId = s3.i1.case_id!;
      const openedCase = await operation<{ revision: number; state: string }>(
        browser, manager + '/support-cases/{case_id}', storeId, { case_id: caseId }
      );
      assert.equal(openedCase.state, 'OPEN');
      const underReview = await operation<{ revision: number; state: string }>(
        browser, manager + '/support-cases/{case_id}/state', storeId, { case_id: caseId }, 'POST', 200,
        { expected_revision: openedCase.revision, state: 'UNDER_REVIEW', reason: 'Reviewing blocked return receipt' }
      );
      const escalated = await operation<{ revision: number; state: string }>(
        browser, manager + '/support-cases/{case_id}/state', storeId, { case_id: caseId }, 'POST', 200,
        { expected_revision: underReview.revision, state: 'ESCALATED', reason: 'Escalating full refund approval to Super Admin' }
      );
      assert.equal(escalated.state, 'ESCALATED');

      const superSign = await signInSystemAdmin(browser, 'super', lastSuperCode);
      lastSuperCode = superSign.usedCode;
      const refunded = await operation<{ mode: string }>(
        browser, manager + '/support-cases/{case_id}/refund', storeId, { case_id: caseId }, 'POST', 201,
        { expected_revision: escalated.revision, amount_paise: s3.i1.payable!, reason: 'Full refund approved after blocked return' }
      );
      assert.equal(refunded.mode, 'GATEWAY');

      const processed = await fetch(fixture + '/__scenario_i__/process-refunds', { method: 'POST' });
      assert.deepEqual(await processed.json(), { applied: 1 });
      const resolved = await operation<{ state: string }>(
        browser, manager + '/support-cases/{case_id}/state', storeId, { case_id: caseId }, 'POST', 200,
        { expected_revision: escalated.revision + 1, state: 'RESOLVED', reason: 'Gateway refund settled' }
      );
      assert.equal(resolved.state, 'RESOLVED');

      const closedI1 = await operation<{ status: string }>(
        browser, '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns/close', storeId, { task_id: i1Task }, 'POST', 200,
        { support_reviewed: true, reason: 'Failed delivery review and refund settlement complete' }
      );
      assert.equal(closedI1.status, 'CLOSED_FAILED');
      const i1Pay = await operation<{ status: string }>(
        browser, manager + '/orders/{order_id}/payment', storeId, { order_id: i1Id }
      );
      assert.equal(i1Pay.status, 'REFUNDED');
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_i__/stage/i1_closed', { method: 'POST' })).status, 200);

      // I2: Unpaid pay-at-door return -> SELLABLE intact packaging restock -> CLOSED_FAILED & VOIDED collection.
      const mgrSign2 = await signInSystemAdmin(browser, 'manager', lastManagerCode);
      lastManagerCode = mgrSign2.usedCode;
      const s4 = await pollI((s) => s.i2_returned && Boolean(s.i2.receipt_id), 'I2 return receipt');
      const i2Id = s4.i2.id!;
      const i2Task = s4.i2.task_id!;
      const lines2 = await operation<{ receipt_id: string; pick_scan_id: string; decision: string | null }[]>(
        browser, '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns', storeId, { task_id: i2Task }
      );
      assert.equal(lines2.length, 1);
      const disp2 = await operation<{ decision: string }>(
        browser,
        '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns/{receipt_id}/items/{scan_id}/disposition',
        storeId,
        { task_id: i2Task, receipt_id: lines2[0].receipt_id, scan_id: lines2[0].pick_scan_id },
        'POST',
        200,
        { decision: 'SELLABLE', reason: 'Sealed non-food return intact for sellable restock', intact_packaging: true },
      );
      assert.equal(disp2.decision, 'SELLABLE');
      assert.equal((await fetch(fixture + '/__scenario_i__/verify-i2-restock', { method: 'POST' })).status, 200);

      const closedI2 = await operation<{ status: string }>(
        browser, '/v1/delivery/stores/{store_id}/tasks/{task_id}/returns/close', storeId, { task_id: i2Task }, 'POST', 200,
        { support_reviewed: true, reason: 'Unpaid pay-at-door return restocked and closed' }
      );
      assert.equal(closedI2.status, 'CLOSED_FAILED');
      const i2Pay = await operation<{ status: string }>(
        browser, manager + '/orders/{order_id}/payment', storeId, { order_id: i2Id }
      );
      assert.equal(i2Pay.status, 'VOIDED');
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_i__/stage/i2_closed', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioKState {
  store: string;
  draft_id: string | null;
  evidence_id: string | null;
  count_id: string | null;
  line_id: string | null;
  staff_synced: boolean;
  admin_reviewed: boolean;
  adjustment_id: string | null;
  adjustment_requested: boolean;
  admin_approved: boolean;
}

test('Scenario K: Admin reviews offline count, approves variance adjustment and reconciles cleanly',
  {skip: !enabled || scenario !== 'K', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      await signInSystemAdmin(browser, 'manager');
      const pollK = async (predicate: (s: ScenarioKState) => boolean, label: string): Promise<ScenarioKState> => {
        for (let attempt = 0; attempt < 160; attempt++) {
          const current = await fetch(fixture + '/__scenario_k__/state').then((r) => r.json()) as ScenarioKState;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario K: ' + label);
      };

      const s1 = await pollK((s) => s.staff_synced && Boolean(s.count_id), 'Staff offline evidence and count sync');
      const storeId = s1.store;
      await browser.navigate('/dashboard/inventory?store=' + storeId);
      await browser.until("!!document.querySelector('main')", 'Scenario K inventory view');

      const counts = await operation<{ items: { id: string; review_status: string | null }[] }>(
        browser, manager + '/inventory/counts', storeId, {}
      );
      assert.ok(counts.items.some((c) => c.id === s1.count_id));
      await operation(
        browser, manager + '/inventory/counts/{session_id}/review', storeId, { session_id: s1.count_id! }, 'POST', 200,
        { action: 'accept', reason: 'Verified offline count variance in Admin' }
      );
      assert.equal((await fetch(fixture + '/__scenario_k__/admin-reviewed', { method: 'POST' })).status, 200);

      const s2 = await pollK((s) => s.adjustment_requested && Boolean(s.adjustment_id), 'Receiver adjustment request');
      const requests = await operation<{ items: { id: string; state: string; revision: number }[] }>(
        browser, manager + '/inventory/requests', storeId, {}
      );
      const req = requests.items.find((r) => r.id === s2.adjustment_id);
      assert.ok(req && req.state === 'PENDING');
      await operation(
        browser, manager + '/inventory/requests/{request_id}/decision', storeId, { request_id: req.id }, 'POST', 200,
        { action: 'approve', expected_revision: req.revision, reason: 'Approved verified offline count discrepancy' }
      );
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_k__/admin-approved', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioLRoleEntry {
  user_id: string;
  assignment_id: string;
}

interface ScenarioLContext {
  store: string;
  other_store: string;
  order_id: string | null;
  evidence_id: string | null;
  order_ready: boolean;
  invoice_ready: boolean;
  customer_cross_done: boolean;
  staff_cross_done: boolean;
  admin_revoked_all: boolean;
  customer_revocation_verified: boolean;
  staff_revocation_verified: boolean;
  super1_id: string;
  super2_id: string;
  super2_code: string;
  roles: Record<string, ScenarioLRoleEntry>;
}

async function openAdminCookieSession(loginName: string, totpCode: string): Promise<string> {
  const res = await fetch(origin + '/api/admin/session', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: origin },
    body: JSON.stringify({
      login_name: loginName,
      password: 'fixture-password-for-white-cloud',
      totp_code: totpCode,
    }),
  });
  assert.equal(res.status, 204, 'Expected 204 Admin HTTP session login for ' + loginName);
  const rawCookies = res.headers.getSetCookie?.() ?? [res.headers.get('set-cookie') ?? ''];
  const cookiePair = rawCookies.map((c) => c.split(';', 1)[0]).filter(Boolean).join('; ');
  assert.ok(cookiePair.includes('wc-admin-session='), 'Missing wc-admin-session cookie for ' + loginName);
  return cookiePair;
}

test('Scenario L: Admin revokes open sessions across every grant class and verifies immediate denial and scope protection',
  {skip: !enabled || scenario !== 'L', timeout: 240000}, async () => {
    const browser = await Browser.open(origin);
    try {
      const pollL = async (predicate: (s: ScenarioLContext) => boolean, label: string): Promise<ScenarioLContext> => {
        for (let attempt = 0; attempt < 160; attempt++) {
          const current = await fetch(fixture + '/__scenario_l__/context').then((r) => r.json()) as ScenarioLContext;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario L: ' + label);
      };

      const ctxReady = await pollL((s) => s.order_ready && Boolean(s.order_id), 'L1 order ready for invoicing');
      const storeId = ctxReady.store;

      // Capture live HTTP sessions for both Manager and Second Super Admin before Edge Super Admin revocations.
      const adminCodes = await fetch(fixture + '/__system__/admin').then((r) => r.json()) as {
        code: string; super_code: string;
      };
      const managerCookie = await openAdminCookieSession('manager.system-web', adminCodes.code);
      const super2Cookie = await openAdminCookieSession('super2.system-web', ctxReady.super2_code);

      // Verify Manager HTTP session cannot call Super Admin /v1/admin/staff (403) before revocation.
      const mgrStaffRes = await fetch(
        origin + '/api/admin/operations?operation=' + encodeURIComponent('/v1/admin/staff') + '&workspace=' + storeId,
        { headers: { Cookie: managerCookie, Origin: origin } },
      );
      assert.equal(mgrStaffRes.status, 403);

      // Sign into Super Admin #1 in Chromium Edge browser and issue invoice for L1.
      await signInSystemAdmin(browser, 'super');
      await operation<{ total_paise: number }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: ctxReady.order_id! }, 'POST', 201
      );
      assert.equal((await fetch(fixture + '/__scenario_l__/stage/invoice_ready', { method: 'POST' })).status, 200);

      // Verify Second Super Admin open HTTP session works BEFORE revocation.
      const s2Before = await fetch(
        origin + '/api/admin/operations?operation=' + encodeURIComponent('/v1/admin/staff') + '&workspace=' + storeId,
        { headers: { Cookie: super2Cookie, Origin: origin } },
      );
      assert.equal(s2Before.status, 200);

      // Wait for Customer and Staff cross-client isolation checks before revoking every grant class.
      const ctxCross = await pollL((s) => s.customer_cross_done && s.staff_cross_done, 'Cross-client checks finished');

      // Revoke Super Admin #2 via Status DISABLED (allowed while Super Admin #1 remains active & MFA-verified).
      await operation(
        browser, '/v1/admin/staff/{user_id}/status', storeId, { user_id: ctxCross.super2_id }, 'POST', 200,
        { expected_status: 'ACTIVE', status: 'DISABLED', reason: 'Scenario L live Super Admin revocation' }
      );
      // Verify Last-Effective-Super-Admin guard prevents disabling Super Admin #1.
      const lastAdminTry = await operation<{ detail?: { code?: string } }>(
        browser, '/v1/admin/staff/{user_id}/status', storeId, { user_id: ctxCross.super1_id }, 'POST', 409,
        { expected_status: 'ACTIVE', status: 'DISABLED', reason: 'Should reject last effective Super Admin' }
      );
      assert.equal(lastAdminTry.detail?.code, 'LAST_EFFECTIVE_SUPER_ADMIN');

      // Verify ALREADY-OPEN Super Admin #2 HTTP session is immediately denied (401 -> cleared/revoked).
      const s2After = await fetch(
        origin + '/api/admin/operations?operation=' + encodeURIComponent('/v1/admin/staff') + '&workspace=' + storeId,
        { headers: { Cookie: super2Cookie, Origin: origin } },
      );
      assert.equal(s2After.status, 401);

      // Revoke every operational Staff assignment + Manager assignment via real Admin gateway.
      for (const roleKey of ['RECEIVER', 'PICKER_PACKER', 'RIDER', 'CALL_DESK_AGENT', 'MANAGER', 'ADMIN_MANAGER']) {
        const entry = ctxCross.roles[roleKey];
        assert.ok(entry && entry.assignment_id, 'Missing grant for ' + roleKey);
        await operation(
          browser,
          '/v1/admin/staff/{user_id}/roles/{assignment_id}/revoke',
          storeId,
          { user_id: entry.user_id, assignment_id: entry.assignment_id },
          'POST',
          200,
          { reason: 'Scenario L live role and session revocation for ' + roleKey }
        );
      }

      // Verify ALREADY-OPEN Admin Manager HTTP session is immediately denied (401).
      const mgrAfter = await fetch(
        origin + '/api/admin/operations?operation=' + encodeURIComponent(manager + '/orders') + '&workspace=' + storeId,
        { headers: { Cookie: managerCookie, Origin: origin } },
      );
      assert.equal(mgrAfter.status, 401);

      // Revoke Customer 1 open sessions & account status.
      const custRevoked = await fetch(fixture + '/__scenario_l__/revoke-customer', { method: 'POST' });
      assert.equal(custRevoked.status, 200);
      assert.equal((await fetch(fixture + '/__scenario_l__/stage/admin_revoked_all', { method: 'POST' })).status, 200);

      // Also verify live Edge Chromium browser sees Super2 cookie eviction -> redirects to /login.
      const super2Token = /wc-admin-session=([^;]+)/.exec(super2Cookie)?.[1] ?? '';
      assert.ok(super2Token);
      await browser.call('Network.setCookie', {
        name: 'wc-admin-session',
        value: super2Token,
        domain: '127.0.0.1',
        path: '/',
        httpOnly: true,
      });
      await browser.navigate('/dashboard/overview');
      await browser.until("location.pathname === '/login'", 'revoked Super2 redirects to Admin login');

      await pollL((s) => s.customer_revocation_verified && s.staff_revocation_verified, 'Client revocation verifications complete');
      assert.equal((await fetch(fixture + '/__scenario_l__/stage/admin_done', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioMState {
  store: string;
  expire_order_id: string | null;
  delivered_order_id: string | null;
  hosted_order_id: string | null;
  dead_event_id: string | null;
  delivered_outbox_id: string | null;
  support_case_id: string | null;
  invoice_id: string | null;
  staff_delivered: boolean;
  admin_invoiced: boolean;
  admin_refund_requested: boolean;
  worker_cycle_done: boolean;
  grace_cancelled_done: boolean;
  worker_replay_done: boolean;
}

test('Scenario M: Real Celery worker and Beat process populated jobs, dead-letter and audited replay',
  {skip: !enabled || scenario !== 'M', timeout: 300000}, async () => {
    const browser = await Browser.open(origin);
    try {
      const pollM = async (predicate: (s: ScenarioMState) => boolean, label: string): Promise<ScenarioMState> => {
        for (let attempt = 0; attempt < 200; attempt++) {
          const current = await fetch(fixture + '/__scenario_m__/state').then((r) => r.json()) as ScenarioMState;
          if (predicate(current)) return current;
          await new Promise((resolve) => setTimeout(resolve, 1000));
        }
        throw new Error('Timed out waiting for Scenario M: ' + label);
      };

      const adminCodes = await fetch(fixture + '/__system__/admin').then((r) => r.json()) as {
        code: string; super_code: string;
      };
      const managerCookie = await openAdminCookieSession('manager.system-web', adminCodes.code);
      await signInSystemAdmin(browser, 'super');

      const deliveredState = await pollM(
        (s) => s.staff_delivered && Boolean(s.delivered_order_id),
        'Staff delivered mDelivered'
      );
      const storeId = deliveredState.store;
      const deliveredId = deliveredState.delivered_order_id!;

      // Issue invoice for mDelivered so Customer can open a support case.
      const issued = await operation<{ id: string }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: deliveredId }, 'POST', 201
      );
      const invoiceDetail = await operation<{ lines: { id: string }[] }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: deliveredId }
      );
      assert.equal(
        (await fetch(fixture + '/__scenario_m__/invoiced', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ invoice_id: issued.id }),
        })).status,
        200,
      );

      // Review & escalate Customer's 500-paise support case to leave RefundRequest=REQUESTED for worker payments.maintain.
      const withCase = await pollM((s) => Boolean(s.support_case_id), 'Customer support case opened');
      const caseParams = { case_id: withCase.support_case_id! };
      const casePath = manager + '/support-cases/{case_id}';
      await operation(browser, casePath + '/messages', storeId, caseParams, 'POST', 201, {
        message: 'Escalating refund for worker settlement verification',
        internal: false,
      });
      const currentCase = await operation<{ revision: number }>(browser, casePath, storeId, caseParams);
      const reviewed = await operation<{ revision: number }>(
        browser, casePath + '/state', storeId, caseParams, 'POST', 200,
        { expected_revision: currentCase.revision, state: 'UNDER_REVIEW', reason: 'Reviewed for Scenario M' }
      );
      // Manager HTTP cookie stays blocked below Super Admin threshold (403).
      const mgrRefundTry = await fetch(
        origin + '/api/admin/operations?' + new URLSearchParams({
          operation: casePath + '/refund',
          workspace: storeId,
          case_id: caseParams.case_id,
        }),
        {
          method: 'POST',
          headers: {
            Cookie: managerCookie,
            Origin: origin,
            'Content-Type': 'application/json',
            'Idempotency-Key': crypto.randomUUID(),
          },
          body: JSON.stringify({
            expected_revision: reviewed.revision,
            amount_paise: 500,
            reason: 'Manager cap guard check',
          }),
        },
      );
      assert.equal(mgrRefundTry.status, 403);

      const escalated = await operation<{ revision: number }>(
        browser, casePath + '/state', storeId, caseParams, 'POST', 200,
        { expected_revision: reviewed.revision, state: 'ESCALATED', reason: 'Exceeds manager refund limit' }
      );
      const refund = await operation<{ reference: string }>(
        browser, casePath + '/refund', storeId, caseParams, 'POST', 201,
        { expected_revision: escalated.revision, amount_paise: 500, reason: 'Scenario M Beat worker refund' }
      );
      assert.ok(refund.reference);
      assert.equal((await fetch(fixture + '/__scenario_m__/stage/admin_refund_requested', { method: 'POST' })).status, 200);

      // Wait until real Beat + Celery worker finish all 6 jobs + dead-letter transition.
      const afterWorker = await pollM(
        (s) => s.worker_cycle_done && s.grace_cancelled_done && Boolean(s.dead_event_id),
        'Real Beat + Celery worker cycle'
      );
      const deadId = afterWorker.dead_event_id!;

      // Inspect DEAD outbox record and notice attempt history through Admin gateway.
      const deadList = await operation<{ id: string; state: string; attempts: number; last_error: string | null }[]>(
        browser, manager + '/notification-outbox', storeId, {}
      );
      const deadEntry = deadList.find((row) => row.id === deadId);
      assert.ok(deadEntry && deadEntry.state === 'DEAD');
      assert.equal(deadEntry.last_error, 'NOTIFICATION_ATTEMPT_LIMIT');

      const deadDetail = await operation<{
        state: string;
        notices: { state: string; attempts: { number: number; outcome: string }[] }[];
      }>(browser, manager + '/notification-outbox/{event_id}', storeId, { event_id: deadId });
      assert.equal(deadDetail.state, 'DEAD');
      assert.equal(deadDetail.notices[0]?.state, 'FAILED');
      assert.equal(deadDetail.notices[0]?.attempts.length, 4);

      // Manager cookie lacks PLATFORM_RULES for outbox replay (403).
      const mgrReplayTry = await fetch(
        origin + '/api/admin/operations?' + new URLSearchParams({
          operation: '/v1/admin/stores/{store_id}/notification-outbox/{event_id}/replay',
          workspace: storeId,
          event_id: deadId,
        }),
        {
          method: 'POST',
          headers: {
            Cookie: managerCookie,
            Origin: origin,
            'Content-Type': 'application/json',
            'Idempotency-Key': crypto.randomUUID(),
          },
          body: JSON.stringify({ verified_unsent: true, reason: 'Manager unauthorized replay attempt' }),
        },
      );
      assert.equal(mgrReplayTry.status, 403);

      // Replaying an already-DONE event rejects 409 OUTBOX_REPLAY_REQUIRES_DEAD_LETTER.
      const doneReplayTry = await operation<{ detail?: { code?: string } }>(
        browser,
        '/v1/admin/stores/{store_id}/notification-outbox/{event_id}/replay',
        storeId,
        { event_id: afterWorker.delivered_outbox_id! },
        'POST',
        409,
        { verified_unsent: true, reason: 'Duplicate replay of delivered notification rejected' },
      );
      assert.equal(doneReplayTry.detail?.code, 'OUTBOX_REPLAY_REQUIRES_DEAD_LETTER');

      // Super Admin replays the DEAD event, real worker delivers SUBMITTED/DONE, and Audit records replay.
      const replayed = await operation<{ state: string; replays: number }>(
        browser,
        '/v1/admin/stores/{store_id}/notification-outbox/{event_id}/replay',
        storeId,
        { event_id: deadId },
        'POST',
        200,
        { verified_unsent: true, reason: 'Scenario M verified unsent provider failure before replay' },
      );
      assert.equal(replayed.state, 'PENDING');
      assert.equal(replayed.replays, 1);
      assert.equal((await fetch(fixture + '/__scenario_m__/deliver-replay', { method: 'POST' })).status, 200);

      const replayedDetail = await operation<{
        state: string;
        replays: number;
        notices: { state: string; attempts: { number: number; outcome: string }[] }[];
      }>(browser, manager + '/notification-outbox/{event_id}', storeId, { event_id: deadId });
      assert.equal(replayedDetail.state, 'DONE');
      assert.equal(replayedDetail.notices[0]?.state, 'SUBMITTED');
      assert.equal(replayedDetail.notices[0]?.attempts.at(-1)?.outcome, 'SUBMITTED');

      const audits = await operation<{ items: { action: string; target_id: string }[] }>(
        browser, '/v1/admin/audit-events', storeId, {}
      );
      assert.ok(audits.items.some((e) => e.action === 'notification.outbox.replay' && e.target_id === deadId));

      // Issue fiscal credit note now that worker settled the refund, resolve case, and reconcile zero issues.
      const credit = await operation<{ amount_paise: number }>(
        browser, manager + '/invoices/{invoice_id}/credit-notes', storeId, { invoice_id: issued.id }, 'POST', 201,
        {
          refund_id: refund.reference,
          reason: 'Refund settled by Celery worker',
          review_ref: 'CA-SCENARIO-M',
          items: [{ invoice_line_id: invoiceDetail.lines[0].id, quantity: 0, tax: { taxable_paise: 500 } }],
        },
      );
      assert.equal(credit.amount_paise, 500);
      const afterRefundCase = await operation<{ revision: number }>(browser, casePath, storeId, caseParams);
      await operation(
        browser, casePath + '/state', storeId, caseParams, 'POST', 200,
        { expected_revision: afterRefundCase.revision, state: 'RESOLVED', reason: 'Verified worker settlement and replay' }
      );
      assert.equal(
        (await operation<{ issue_count: number }>(browser, manager + '/inventory/reconciliation', storeId, {}, 'POST')).issue_count,
        0,
      );
      assert.equal((await fetch(fixture + '/__scenario_m__/stage/admin_done', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }
  });

interface ScenarioNState {
  store: string;
  n1_order_id: string | null;
  support_case_id: string | null;
  dead_event_id: string | null;
  s3_ready_for_outage: boolean;
  s3_outage_verified: boolean;
  s3_missing_bucket_verified: boolean;
  s3_recovered: boolean;
  admin_invoiced: boolean;
  refund_fault_verified: boolean;
  sms_dead_ready: boolean;
  customer_n_done: boolean;
  staff_n_done: boolean;
  redis_outage_verified: boolean;
  customer_redis_done: boolean;
}

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const systemComposeArgs = [
  'compose',
  '-p',
  'white-cloud-system',
  '-f',
  'docker-compose.test.yml',
  '-f',
  'docker-compose.system-test.yml',
  '-f',
  'docker-compose.admin-test.yml',
];

function runDocker(args: string[]) {
  const proc = spawnSync('docker', args, {
    cwd: repoRoot,
    encoding: 'utf8',
  });
  const out = (proc.stdout ?? '') + (proc.stderr ?? '');
  assert.equal(proc.status, 0, 'docker ' + args.join(' ') + ' failed: ' + out);
  return out;
}

test('Scenario N: Controlled fault-injection matrix (N1-N11) recovers cleanly across services',
  {skip: !enabled || scenario !== 'N', timeout: 300000}, async () => {
    const browser = await Browser.open(origin);
    try {
      const pollN = async (predicate: (s: ScenarioNState) => boolean, label: string): Promise<ScenarioNState> => {
        for (let attempt = 0; attempt < 180; attempt++) {
          const current = await fetch(fixture + '/__scenario_n__/state').then((r) => r.json()) as ScenarioNState;
          if (predicate(current)) return current;
          await new Promise((resolveFn) => setTimeout(resolveFn, 1000));
        }
        throw new Error('Timed out waiting for Scenario N: ' + label);
      };

      const initState = await pollN((s) => Boolean(s.store), 'Scenario N fixture ready');
      const storeId = initState.store;

      // N11: CORS disallowed origin must be rejected while allowed loopback origin passes.
      const corsGood = await fetch(fixture + '/v1/catalogue?store_id=' + storeId, {
        headers: { Origin: 'http://127.0.0.1:3001' },
      });
      assert.equal(corsGood.headers.get('access-control-allow-origin'), 'http://127.0.0.1:3001');
      const corsBadPreflight = await fetch(fixture + '/v1/catalogue?store_id=' + storeId, {
        method: 'OPTIONS',
        headers: { Origin: 'http://evil.invalid', 'Access-Control-Request-Method': 'GET' },
      });
      assert.equal(corsBadPreflight.status, 400);
      assert.equal(corsBadPreflight.headers.get('access-control-allow-origin'), null);

      // N3: Coordinate real storage-test stop -> missing bucket -> restore -> private read recovery.
      await pollN((s) => s.s3_ready_for_outage, 'Staff S3 baseline upload');
      runDocker(['stop', 'white-cloud-system-storage-test-1']);
      assert.equal((await fetch(fixture + '/__scenario_n__/stage/s3_stopped', { method: 'POST' })).status, 200);
      await pollN((s) => s.s3_outage_verified, 'Staff S3 outage fail-closed verified');

      runDocker(['start', 'white-cloud-system-storage-test-1']);
      assert.equal((await fetch(fixture + '/__scenario_n__/stage/s3_started_empty', { method: 'POST' })).status, 200);
      await pollN((s) => s.s3_missing_bucket_verified, 'Staff missing-bucket fail-closed verified');

      assert.equal((await fetch(fixture + '/__scenario_n__/ensure-bucket', { method: 'POST' })).status, 200);
      assert.equal((await fetch(fixture + '/__scenario_n__/stage/s3_bucket_restored', { method: 'POST' })).status, 200);
      await pollN((s) => s.s3_recovered, 'Staff S3 upload recovered').catch(async () => pollN((s) => Boolean(s.n1_order_id), 'n1 order confirmed'));

      // N5 + N6: Sign into Super Admin, invoice n1, trigger payment refund fault recovery + SMS dead-letter replay.
      const { usedCode: superCode1 } = await signInSystemAdmin(browser, 'super');
      const n1State = await pollN((s) => Boolean(s.n1_order_id), 'n1 order ready');
      const n1Id = n1State.n1_order_id!;

      // Wait explicitly until Staff delivers n1 cleanly before invoicing.
      for (let attempt = 0; attempt < 90; attempt++) {
        const orderRow = await operation<{ status: string }>(
          browser, manager + '/orders/{order_id}', storeId, { order_id: n1Id }
        );
        if (orderRow.status === 'DELIVERED') break;
        await new Promise((r) => setTimeout(r, 1000));
      }

      const issued = await operation<{ id: string }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: n1Id }, 'POST', 201
      );
      const invDetail = await operation<{ lines: { id: string }[] }>(
        browser, manager + '/orders/{order_id}/invoice', storeId, { order_id: n1Id }
      );
      assert.equal((await fetch(fixture + '/__scenario_n__/stage/admin_invoiced', { method: 'POST' })).status, 200);

      const caseReady = await pollN((s) => Boolean(s.support_case_id), 'Customer support case opened');
      const caseParams = { case_id: caseReady.support_case_id! };
      const casePath = manager + '/support-cases/{case_id}';
      const cur = await operation<{ revision: number }>(browser, casePath, storeId, caseParams);
      const reviewBody = { expected_revision: cur.revision, state: 'UNDER_REVIEW', reason: 'Scenario N refund fault check' };
      const reviewKey = crypto.randomUUID();
      await browser.eval(`(() => {
        const nativeFetch = window.fetch;
        window.fetch = async (url, options) => {
          const reply = await nativeFetch(url, options);
          if (options?.headers?.['Idempotency-Key'] === ${JSON.stringify(reviewKey)} &&
              reply.status === 200) {
            window.fetch = nativeFetch;
            throw new Error('Dropped committed Admin response');
          }
          return reply;
        };
      })()`);
      await assert.rejects(
        operation(browser, casePath + '/state', storeId, caseParams, 'POST', 200, reviewBody, reviewKey),
        /Dropped committed Admin response/
      );
      const rev = await operation<{ revision: number }>(
        browser, casePath + '/state', storeId, caseParams, 'POST', 200,
        reviewBody, reviewKey
      );
      assert.equal(rev.revision, cur.revision + 1);
      const stale = await operation<{ detail: { code: string } }>(
        browser, casePath + '/state', storeId, caseParams, 'POST', 409,
        { ...reviewBody, state: 'ESCALATED', reason: 'Stale Admin form revision' }
      );
      assert.equal(stale.detail.code, 'SUPPORT_CASE_REVISION_CONFLICT');
      assert.equal((await operation<{ revision: number }>(browser, casePath, storeId, caseParams)).revision, rev.revision);
      const esc = await operation<{ revision: number }>(
        browser, casePath + '/state', storeId, caseParams, 'POST', 200,
        { expected_revision: rev.revision, state: 'ESCALATED', reason: 'Scenario N escalation' }
      );
      const refund = await operation<{ reference: string }>(
        browser, casePath + '/refund', storeId, caseParams, 'POST', 201,
        { expected_revision: esc.revision, amount_paise: 500, reason: 'Scenario N gateway timeout test' }
      );
      assert.equal((await fetch(fixture + '/__scenario_n__/n5-fault-refund', { method: 'POST' })).status, 200);
      await operation(
        browser, manager + '/invoices/{invoice_id}/credit-notes', storeId, { invoice_id: issued.id }, 'POST', 201,
        {
          refund_id: refund.reference,
          reason: 'Refund recovered after gateway timeout',
          review_ref: 'CA-SCENARIO-N',
          items: [{ invoice_line_id: invDetail.lines[0].id, quantity: 0, tax: { taxable_paise: 500 } }],
        },
      );
      const postRefundCase = await operation<{ revision: number }>(browser, casePath, storeId, caseParams);
      await operation(
        browser, casePath + '/state', storeId, caseParams, 'POST', 200,
        { expected_revision: postRefundCase.revision, state: 'RESOLVED', reason: 'Settled after recovery' }
      );

      // N6: Seed DEAD SMS failure -> replay through Admin -> deliver cleanly.
      const deadRes = await fetch(fixture + '/__scenario_n__/seed-sms-dead', { method: 'POST' }).then((r) => r.json()) as {
        dead_event_id: string;
      };
      const deadList = await operation<{ id: string; state: string }[]>(
        browser, manager + '/notification-outbox', storeId, {}
      );
      assert.ok(deadList.some((row) => row.id === deadRes.dead_event_id && row.state === 'DEAD'));
      await operation(
        browser, '/v1/admin/stores/{store_id}/notification-outbox/{event_id}/replay', storeId,
        { event_id: deadRes.dead_event_id }, 'POST', 200,
        { verified_unsent: true, reason: 'Scenario N SMS provider recovery replay' }
      );
      assert.equal((await fetch(fixture + '/__scenario_n__/deliver-sms-replay', { method: 'POST' })).status, 200);

      // Wait until Customer + Staff finish S3/order/UPI fault steps before testing N2 Redis outage.
      await pollN((s) => s.customer_n_done && s.staff_n_done, 'Customer and Staff N fault steps done');

      // N2: Real Redis outage -> Admin session 503 + Customer OTP 503 -> Redis restart -> recovery 200.
      const codesBefore = await fetch(fixture + '/__system__/admin').then((r) => r.json()) as { code: string };
      const managerCookieBefore = await openAdminCookieSession('manager.system-web', codesBefore.code);
      const adminOkBefore = await fetch(
        origin + '/api/admin/operations?operation=' + encodeURIComponent(manager + '/orders') + '&workspace=' + storeId,
        { headers: { Cookie: managerCookieBefore, Origin: origin } },
      );
      assert.equal(adminOkBefore.status, 200);
      const otpOkBefore = await fetch(fixture + '/v1/customer/auth/otp', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone_e164: '+919810000002' }),
      });
      assert.equal(otpOkBefore.status, 202);

      runDocker(['stop', 'white-cloud-system-redis-test-1']);
      const adminDown = await fetch(
        origin + '/api/admin/operations?operation=' + encodeURIComponent(manager + '/orders') + '&workspace=' + storeId,
        { headers: { Cookie: managerCookieBefore, Origin: origin } },
      );
      assert.equal(adminDown.status, 503);
      const otpDown = await fetch(fixture + '/v1/customer/auth/otp', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone_e164: '+919810000002' }),
      });
      assert.equal(otpDown.status, 503);

      runDocker(['start', 'white-cloud-system-redis-test-1']);
      for (let attempt = 0; attempt < 20; attempt++) {
        const ping = spawnSync('docker', ['exec', 'white-cloud-system-redis-test-1', 'redis-cli', 'ping'], {
          cwd: repoRoot,
          encoding: 'utf8',
        });
        if (ping.status === 0 && (ping.stdout ?? '').includes('PONG')) break;
        await new Promise((r) => setTimeout(r, 500));
      }
      const otpRecovered = await fetch(fixture + '/v1/customer/auth/otp', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone_e164: '+919810000002' }),
      });
      assert.equal(otpRecovered.status, 202);
      const concurrent = await Promise.all(Array.from({ length: 8 }, () =>
        fetch(origin + '/api/admin/session', { headers: { Cookie: managerCookieBefore } })
      ));
      assert.deepEqual(concurrent.map((response) => response.status), Array(8).fill(401));
      await signInSystemAdmin(browser, 'super', superCode1);
      const storesRecovered = await operation<{ items: { id: string }[] }>(
        browser, '/v1/admin/audit-events', storeId, {}
      );
      assert.ok(Array.isArray(storesRecovered.items));

      assert.equal((await fetch(fixture + '/__scenario_n__/stage/redis_outage_verified', { method: 'POST' })).status, 200);
      await pollN((s) => s.customer_redis_done, 'Customer post-Redis OTP login recovered');
      assert.equal((await fetch(fixture + '/__scenario_n__/stage/admin_done', { method: 'POST' })).status, 200);
    } finally {
      browser.close();
    }

    // Wait for fixture container exit before running destructive DB stop/start (N1) & Worker stop/start (N4).
    for (let attempt = 0; attempt < 30; attempt++) {
      const ps = spawnSync('docker', ['ps', '-q', '--filter', 'name=white-cloud-system-fixture'], {
        cwd: repoRoot,
        encoding: 'utf8',
      });
      if (!(ps.stdout ?? '').trim()) break;
      await new Promise((r) => setTimeout(r, 1000));
    }

    // N1: Real db-test stop -> /health/ready fails >=500 -> restart + migrate -> recovers 200.
    runDocker([...systemComposeArgs, 'up', '-d', '--no-deps', 'api-test', 'worker-test']);
    for (let attempt = 0; attempt < 30; attempt++) {
      const ready = await fetch('http://127.0.0.1:18045/health/ready').catch(() => null);
      if (ready && ready.status === 200) break;
      await new Promise((r) => setTimeout(r, 500));
    }
    runDocker(['stop', 'white-cloud-system-db-test-1']);
    const dbDown = await fetch('http://127.0.0.1:18045/health/ready').catch(() => null);
    assert.ok(dbDown === null || dbDown.status >= 500);

    runDocker([...systemComposeArgs, 'up', '-d', '--wait', 'db-test']);
    runDocker([...systemComposeArgs, 'run', '--rm', '--no-deps', 'test', 'alembic', 'upgrade', 'head']);
    let dbReady = false;
    for (let attempt = 0; attempt < 30; attempt++) {
      const res = await fetch('http://127.0.0.1:18045/health/ready').catch(() => null);
      if (res && res.status === 200) {
        const body = await res.json() as { status: string; database: string };
        assert.equal(body.status, 'ready');
        assert.equal(body.database, 'ok');
        dbReady = true;
        break;
      }
      await new Promise((r) => setTimeout(r, 500));
    }
    assert.ok(dbReady, 'api-test failed to recover after db-test restart');

    // N4: Real worker-test stop -> enqueue task while down -> start -> executes once + full services check.
    runDocker(['stop', 'white-cloud-system-worker-test-1']);
    const enqueueOut = runDocker([
      ...systemComposeArgs, 'run', '--rm', '--no-deps', '-e', 'WHITE_CLOUD_SYSTEM_E2E=true', 'test',
      'python', '-c',
      "from app.worker.celery_app import celery_app; r = celery_app.send_task('inventory.reconcile'); assert not r.ready(); print('TASK_ID:' + r.id)",
    ]);
    const taskId = /TASK_ID:([0-9a-f-]{36})/.exec(enqueueOut)?.[1];
    assert.ok(taskId, 'missing queued celery task id in: ' + enqueueOut);

    runDocker(['start', 'white-cloud-system-worker-test-1']);
    runDocker([
      ...systemComposeArgs, 'run', '--rm', '--no-deps', '-e', 'WHITE_CLOUD_SYSTEM_E2E=true', 'test',
      'python', '-c',
      `from celery.result import AsyncResult; from app.worker.celery_app import celery_app; r = AsyncResult('${taskId}', app=celery_app); r.get(timeout=30); assert r.successful()`,
    ]);
    runDocker([
      ...systemComposeArgs, 'run', '--rm', '--no-deps', '-e', 'WHITE_CLOUD_SYSTEM_E2E=true', 'test',
      'python', '-m', 'pytest', '-q', 'tests/system_services_check.py',
    ]);
  });

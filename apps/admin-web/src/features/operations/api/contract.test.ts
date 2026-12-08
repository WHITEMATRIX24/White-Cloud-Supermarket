import assert from 'node:assert/strict';
import { test } from 'node:test';
import { actionForms, targetFor } from './contract';
import { boundedBody, RequestTooLarge } from './request-body';
import { formatValue, rows } from './service';
import { openSession, sealSession } from './session-store';
import { workspaces } from './workspaces';
import {
  canUseAdmin,
  isSuperAdmin,
  permittedStore,
  validMutationOrigin,
  type Identity
} from './session';

const first = '103cc5cd-ffb9-4f2a-a7d9-5ff7ab58b8d1';
const second = 'c092ebe1-03c6-4dda-ae08-7788518fb113';

test('request limits count bytes and preserve an exactly sized body', async () => {
  const request = new Request('http://localhost', { method: 'POST', body: 'é' });
  assert.equal(new TextDecoder().decode(await boundedBody(request.clone(), 2)), 'é');
  await assert.rejects(boundedBody(request, 1), RequestTooLarge);
});
const identity: Identity = {
  user_id: 'd5a43ea9-49ec-472d-94cf-c0b64cfb044b',
  display_name: 'Fixture',
  mfa_verified: true,
  roles: [{ role_code: 'MANAGER', store_id: first }]
};

test('only MFA-verified Managers and Super Admins have Admin access', () => {
  assert.ok(canUseAdmin(identity));
  assert.equal(canUseAdmin({ ...identity, mfa_verified: false }), false);
  assert.equal(
    canUseAdmin({ ...identity, roles: [{ role_code: 'RECEIVER', store_id: first }] }),
    false
  );
  assert.ok(isSuperAdmin({ ...identity, roles: [{ role_code: 'SUPER_ADMIN', store_id: null }] }));
});

test('Manager scope is derived from Manager grants rather than Receiver assignments', () => {
  const mixed = {
    ...identity,
    roles: [...identity.roles, { role_code: 'RECEIVER', store_id: second }]
  };
  assert.ok(permittedStore(mixed, first));
  assert.equal(permittedStore(mixed, second), false);
});

test('server compares browser mutation origin and rejects sibling sites', () => {
  const expected = process.env.ADMIN_APP_ORIGIN ?? 'http://localhost:3000';
  const request = (origin: string, site = 'same-origin') =>
    new Request(expected, { headers: { origin, 'sec-fetch-site': site } });
  assert.equal(validMutationOrigin(request('https://example.invalid')), false);
  assert.equal(validMutationOrigin(request(expected, 'same-site')), false);
  assert.ok(validMutationOrigin(request(expected)));
});

test('gateway only resolves allowlisted exact methods and validated store and record inputs', () => {
  const path = '/v1/manager/stores/{store_id}/orders/{order_id}';
  assert.deepEqual(
    targetFor('GET', path, new URLSearchParams({ workspace: first, order_id: second })),
    {
      path: '/v1/manager/stores/' + first + '/orders/' + second,
      bodyRequiresStore: false
    }
  );
  assert.equal(
    targetFor('POST', path, new URLSearchParams({ workspace: first, order_id: second })),
    null
  );
  assert.equal(targetFor('GET', '/v1/staff/auth/me', new URLSearchParams()), null);
  assert.equal(
    targetFor('GET', path, new URLSearchParams({ workspace: first, order_id: '../payment' })),
    null
  );
  assert.equal(
    targetFor(
      'GET',
      path,
      new URLSearchParams({
        workspace: first,
        store_id: second,
        order_id: second,
        arbitrary: 'value'
      })
    ),
    null
  );
});

test('catalogue review is bound to active store and retains expected prior decision', () => {
  const path = '/v1/manager/products/{version_id}/approval/{action}';
  assert.equal(
    targetFor(
      'POST',
      path,
      new URLSearchParams({ workspace: first, version_id: second, action: 'approve' })
    )?.bodyRequiresStore,
    true
  );
  const platformForm = '/v1/admin/stores/{store_id}/capacity-policies';
  assert.deepEqual(actionForms([platformForm], false), []);
  assert.ok(
    actionForms([platformForm], true)
      .at(0)
      ?.fields.some((field) => field.key === 'expected_revision')
  );
  assert.ok(
    actionForms([path], false)
      .at(0)
      ?.fields.some((field) => field.key === 'expected_decision_id' && field.nullable)
  );
});

test('table formatting retains numeric paise and handles empty and paginated records', () => {
  assert.deepEqual(rows({ items: [] }), []);
  assert.deepEqual(rows({ items: [{ quantity: 0 }] }), [{ quantity: 0 }]);
  assert.equal(formatValue('amount_paise', 7180), '₹71.80');
  assert.equal(formatValue('amount_paise', 0), '₹0.00');
});

test('shared session credentials are confidential and bound to the opaque identifier', () => {
  const before = process.env.ADMIN_SESSION_KEY;
  process.env.ADMIN_SESSION_KEY = 'ab'.repeat(32);
  try {
    const data = { refresh_token: 'test-only-credential' };
    const sealed = sealSession('test-session', data);
    assert.notEqual(sealSession('test-session', data), sealed);
    assert.ok(!sealed.includes(data.refresh_token));
    assert.deepEqual(openSession('test-session', sealed), data);
    assert.throws(() => openSession('other-session', sealed));
    const tampered = Buffer.from(sealed, 'base64url');
    tampered[28] ^= 1;
    assert.throws(() => openSession('test-session', tampered.toString('base64url')));
    process.env.ADMIN_SESSION_KEY = 'cd'.repeat(32);
    assert.throws(() => openSession('test-session', sealed));
  } finally {
    if (before === undefined) delete process.env.ADMIN_SESSION_KEY;
    else process.env.ADMIN_SESSION_KEY = before;
  }
});

test('order board workspace includes channel column for APP and PHONE filtering', () => {
  const board = workspaces.orders.views.find((view) => view.title === 'Order board');
  assert.ok(board?.columns.includes('channel'));
  assert.equal(formatValue('channel', 'PHONE'), 'Phone');
});

test('operating schedule inputs project weekday and times as structured controls', () => {
  const schedule = actionForms(['/v1/admin/stores/{store_id}/operating-schedules'], true)[0];
  const intervals = schedule.fields.find((field) => field.key === 'intervals');
  assert.equal(intervals?.maxItems, 100);
  assert.deepEqual(
    intervals?.item?.children?.map((field) => field.key),
    ['closes_at', 'opens_at', 'weekday']
  );
});

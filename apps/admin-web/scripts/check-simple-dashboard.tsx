import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderToStaticMarkup } from 'react-dom/server';
import assert from 'node:assert/strict';
import { Overview } from '../src/features/operations/components/overview';
import { actionForms } from '../src/features/operations/api/contract';
import { commandFor } from '../src/features/operations/components/action-dialog';
import { actionNote } from '../src/features/operations/components/action-guidance';

const store = '51f0b227-f868-465d-9ad5-6782bea264ef';
const timezone = 'Asia/Kolkata';
const asOf = '2026-12-29T10:00:00Z';
function dashboard(superAdmin: boolean, count = 1) {
  const client = new QueryClient();
  client.setQueryData(['overview', store, '1'], {
    as_of: asOf, timezone, daily: [], recent_orders: [], orders: 10, delivered: 7,
    invoiced_paise: 7100, credit_paise: 100, availability: 'OPEN',
    support_cases: count, cash_variances: count, picking_tasks: 0, delivery_tasks: 0
  });
  client.setQueryData(['supplier-alert', store], { pending: 0 });
  client.setQueryData(['operations', store, 'task-centre', 'support', undefined, 24], [
    { id: store, category: 'DAMAGED_GOODS', state: 'UNDER_REVIEW', created_at: asOf }
  ]);
  return renderToStaticMarkup(
    <QueryClientProvider client={client}>
      <Overview identity='test' store={store} superAdmin={superAdmin} supportForms={[]}
        stores={[{ id: store, name: 'Madiwala', code: 'MD', timezone, is_active: true }]} />
    </QueryClientProvider>
  );
}
const manager = dashboard(false);
assert(manager.includes('Store overview') && manager.includes('Today’s tasks'));
assert(/damaged/i.test(manager));
assert(manager.includes('store=' + store));
assert(!manager.includes('Manage stores'));
assert(manager.includes('Performance &amp; deliveries') && manager.includes('Quick actions'));
const admin = dashboard(true);
assert(admin.includes('Business overview') && admin.includes('Manage stores'));
assert(!/damaged/i.test(admin));
assert(dashboard(false, 0).includes('No alerts in these queues.'));

const price = actionForms(['/v1/manager/prices/{version_id}'], false)[0];
const fields = new FormData();
for (const [key, value] of Object.entries({
  version_id: store, price_paise: '71', currency: 'INR', expected_revision: '2',
  starts_at: asOf, ends_at: '2029-02-02T23:59:59+05:30'
})) fields.set(key, value);
const body = () => JSON.parse(String(commandFor(price, fields, store).body));
assert.equal(body().reason, 'Selling price updated');
assert.equal(body().price_paise, 7100);
fields.set('reason', 'Seasonal promotion');
assert.equal(body().reason, 'Seasonal promotion');
assert.equal(actionNote('/v1/manager/lots/{lot_id}/{action}'), '');
assert.equal(actionNote('/v1/manager/stores/{store_id}/credit-notes'), '');
assert.equal(actionForms(['/v1/manager/stores/{store_id}/combo-recipes'], false).length, 1);

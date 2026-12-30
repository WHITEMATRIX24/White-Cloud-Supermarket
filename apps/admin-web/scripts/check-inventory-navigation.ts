import assert from 'node:assert/strict';
import { inventoryAreas, inventoryViewGuidance } from '../src/features/operations/components/inventory-navigation';
import { workspaces } from '../src/features/operations/api/workspaces';
import { destination } from '../src/features/operations/api/admin-navigation';
import { hasRead } from '../src/features/operations/api/contract';

const originalViews = workspaces.inventory.views;
const groupedViews = inventoryAreas.flatMap((area) => [...area.views]);
assert.equal(inventoryAreas.length, 5);
assert.equal(groupedViews.length, originalViews.length);
assert.equal(new Set(groupedViews).size, originalViews.length);
assert.deepEqual([...groupedViews].sort(), originalViews.map((v) => v.title).sort());
for (const view of originalViews) {
  assert(hasRead(view.path));
  assert(inventoryViewGuidance[view.title]);
  const url = new URL(destination('51f0b227-f868-465d-9ad5-6782bea264ef', 'inventory', { view: view.title, record: '757ffcac-3e8f-47ca-9371-4e2f5bdc9a37' }), 'http://localhost:3000');
  assert.equal(url.pathname, '/dashboard/inventory');
  assert.equal(url.searchParams.get('view'), view.title);
  assert(url.searchParams.get('record'));
  assert(url.searchParams.get('store'));
}
console.log('PASS: five inventory areas cover all configured pages exactly once; guidance, contracts and deep links preserved.');

import assert from 'node:assert/strict';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderToStaticMarkup } from 'react-dom/server';
import { RecoveryPanel } from '../src/features/operations/components/recovery-panel';
import { targetFor } from '../src/features/operations/api/contract';
import { workspaces } from '../src/features/operations/api/workspaces';

const store = '51f0b227-f868-465d-9ad5-6782bea264ef';
const path = '/v1/manager/stores/{store_id}/inventory/requests';
const view = workspaces.inventory.views.find(item => item.title === 'Recovered items');
assert.equal(view?.filters?.recovery_pending, 'true');
const queue = targetFor('GET', path, new URLSearchParams({workspace: store, ...view?.filters}));
assert(queue?.path.includes('recovery_pending=true'));
assert(targetFor('POST', path+'/{request_id}/recovery/{lot_id}', new URLSearchParams({
  workspace: store, request_id: store, lot_id: store
})));

function render(state: string, identity = 'manager') {
  const record = {
    id: 'request', maker_id: 'receiver', evidence_id: 'photo', state,
    recovery: [
      {lot_id:'first',name:'Apple',batch:'A',quantity:2,bin_code:'A1',state:state==='PENDING'?'DISCARD':'WASTED'},
      {lot_id:'second',name:'Orange',batch:'B',quantity:2,bin_code:'B1',state:state==='PENDING'?'RECOVER':'BLOCKED'}
    ]
  };
  return renderToStaticMarkup(
    <QueryClientProvider client={new QueryClient()}>
      <RecoveryPanel store={store} record={record} identity={identity}/>
    </QueryClientProvider>
  );
}
const pending = render('PENDING');
assert(pending.includes('Approve dismantling') && pending.includes('Reject request'));
assert(pending.includes('Discard on approval') && pending.includes('Set aside for inspection'));
assert(!pending.includes('Verify and release'));
assert(!render('PENDING','receiver').includes('Approve dismantling'));
const approved = render('APPROVED');
assert.equal(approved.split('Verify and release').length,2);
assert(approved.includes('Discarded') && approved.includes('View receiver photo'));
assert(!render('APPROVED','receiver').includes('Verify and release'));
console.log('PASS pack review, recovered stock queue, verification controls and maker separation');

import assert from 'node:assert/strict';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import {renderToStaticMarkup} from 'react-dom/server';
import {InventoryHealth} from '../src/features/operations/components/inventory-health';
import {targetFor} from '../src/features/operations/api/contract';

const store='51f0b227-f868-465d-9ad5-6782bea264ef';
const base='/v1/manager/stores/{store_id}/inventory';
const actions=[base+'/reconciliation',base+'/exceptions/{exception_id}/acknowledge'];
const query=new URLSearchParams({workspace:store,section:'open',offset:'0',limit:'20'});
assert(targetFor('GET',base+'/health',query));
assert(!targetFor('GET',base+'/health',new URLSearchParams({workspace:store,section:'other'})));
assert(targetFor('POST',actions[0],new URLSearchParams({workspace:store})));
assert(targetFor('POST',actions[1],new URLSearchParams({workspace:store,exception_id:store})));
const now='2026-12-01T09:00:00Z';
const check={id:'run',issue_count:1,created_at:now,actor_id:null};
const issue={id:'issue',product_name:'Milk',batch_no:'A-12',code:'LOT_BIN_MISMATCH',critical:false,
  last_seen_at:now,details:{actual:{physical_on_hand:24},bins:{physical_on_hand:20}}};
function render(history:boolean,reviewed=false,empty=false){
  const client=new QueryClient();
  const record=history?'run':empty?undefined:'issue';
  client.setQueryData(['operations','manager',store,'health',history?'checks':'open',0,history?undefined:record],{
    attention:empty?0:1,critical:0,unaffected_skus:20,latest:check,reviewed:reviewed?1:0,
    checks:[check],items:empty?[]:[{...issue,acknowledged_at:reviewed?now:null}]
  });
  client.setQueryData(['operations','manager',store,'inventory-check','run'],{...check,findings:[issue]});
  return renderToStaticMarkup(<QueryClientProvider client={client}>
    <InventoryHealth store={store} identity='manager' actions={actions} record={record} history={history}/>
  </QueryClientProvider>);
}
const open=render(false);
for(const label of ['Run stock check','Milk','A-12','Batch 24 / Bins 20','Mark as reviewed','recount this batch','Technical details']) assert(open.includes(label),label);
const reviewed=render(false,true);
assert(reviewed.includes('Reviewed · still open'));
assert(!reviewed.includes('Mark as reviewed'));
assert(render(false,false,true).includes('No open issues recorded'));
const history=render(true);
assert(history.includes('1 problem found') && history.includes('Milk') && history.includes('Automatic'));
console.log('PASS inventory health gateway, open, reviewed, empty and historical reports');

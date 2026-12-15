import assert from 'node:assert/strict';
import { sections,sectionFor,allowedRoute,destination } from '../src/features/operations/api/admin-navigation';
import { workspaces,readings,actions } from '../src/features/operations/api/workspaces';
import { actionForms,targetFor,hasRead } from '../src/features/operations/api/contract';
import { queueSources } from '../src/features/operations/components/task-centre';
const store='51f0b227-f868-465d-9ad5-6782bea264ef';
const record='757ffcac-3e8f-47ca-9371-4e2f5bdc9a37';
for(const [route,workspace] of Object.entries(workspaces)){
 assert(sectionFor(route),route+' is still reachable');
 assert.equal(allowedRoute(route,'Manager'),!workspace.global,route);
 assert(allowedRoute(route,'Super Admin'));
 for(const v of workspace.views){
  assert(hasRead(v.path),v.path);
  for(const f of actionForms(v.actions??[],false))assert(!f.path.startsWith('/v1/admin/'));
  for(const f of actionForms(v.actions??[],true))assert(actions.has(f.path));
 }
}
assert.equal(sections.length,10);
for(const source of queueSources){
 const v=workspaces[source.route].views.find(x=>x.title===source.view);
 assert(v,source.id);
 const params={workspace:store,limit:'25',...('params' in source?source.params:{})};
 assert(targetFor('GET',v.path,new URLSearchParams(params)),source.id+' queue route');
}
for(const path of ['/v1/fulfilment/stores/{store_id}/pick-tasks','/v1/delivery/stores/{store_id}/tasks','/v1/manager/stores/{store_id}/support-cases']){
 assert(targetFor('GET',path,new URLSearchParams({workspace:store,order_id:record,limit:'25'})),path);
}
assert(targetFor('GET','/v1/manager/stores/{store_id}/cash-settlements/unsettled',new URLSearchParams({workspace:store,limit:'25',after:record})));
assert(targetFor('POST','/v1/manager/stores/{store_id}/cash-settlements',new URLSearchParams({workspace:store})));
assert.equal(new URL(destination(store,'delivery',{view:'Delivery tasks',record,order_id:record}),'http://localhost:3000').searchParams.get('record'),record);
console.log('PASS: 10 sidebar sections, all '+Object.keys(workspaces).length+' existing workspaces reachable, '+queueSources.length+' task queues, role filters, linked order and cash routes. '+readings.size+' read templates and '+actions.size+' action templates retained in contract.');

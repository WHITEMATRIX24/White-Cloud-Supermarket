import { targetFor, actionForms, hasRead } from '../src/features/operations/api/contract';
import { workspaces } from '../src/features/operations/api/workspaces';
import assert from 'node:assert/strict';
const store='51f0b227-f868-465d-9ad5-6782bea264ef';
for(const [id,title] of [['catalogue','Product reviews'],['inventory','Stock batches & bins'],['inventory','Counts'],['inventory','Exceptions'],['inventory','Expiry'],['delivery','Delivery tasks'],['delivery','Cash settlements'],['reconciliation','Payment attempts'],['reconciliation','Refund requests'],['platform','Stores'],['planning','Operating schedules']]){
 const v=workspaces[id].views.find(v=>v.title===title);
 assert(v && hasRead(v.path),id+': '+title);
}
assert(targetFor('GET','/v1/staff/stores/{store_id}/inventory/lots',new URLSearchParams({workspace:store,q:'Pomegranate',limit:'25'})));
assert(actionForms(workspaces.staff.views[0].actions!,false).length===0);
assert(actionForms(workspaces.staff.views[0].actions!,true).length>0);
assert(targetFor('GET','/v1/manager/stores/{store_id}/dashboard',new URLSearchParams({workspace:store,days:'1'})));
console.log('PASS: task shortcuts, scoped stock search, dashboard endpoint, Super Admin action permissions');

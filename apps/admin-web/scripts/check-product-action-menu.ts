import assert from 'node:assert/strict';
import { actionForms, targetFor } from '../src/features/operations/api/contract';
import { workspaces } from '../src/features/operations/api/workspaces';
import { productActionGroups } from '../src/features/operations/components/product-action-menu';
const view=workspaces.catalogue.views.find(v=>v.title==='Product reviews')!;
const store='51f0b227-f868-465d-9ad5-6782bea264ef';
const lot='757ffcac-3e8f-47ca-9371-4e2f5bdc9a37';
for (const superAdmin of [false,true]){
  const groups=productActionGroups(actionForms(view.actions!,superAdmin));
  assert.deepEqual(groups.issues.map(f=>f.fixedAction).sort(),['hold','reject','reject','request-correction']);
  assert.equal(groups.advanced.length,3);
  assert(groups.advanced.some(f=>f.fixedAction==='disable'));
  assert(groups.advanced.some(f=>f.path.endsWith('/prices/{version_id}')));
  assert(groups.advanced.some(f=>f.path.endsWith('/revisions')));
  for(const f of [...groups.issues,...groups.advanced]){
    assert(!f.path.includes('/media'));
    if(f.fixedAction)assert.deepEqual(f.fields.find(x=>x.key==='action')?.choices,[f.fixedAction]);
  }
  const final=productActionGroups(actionForms(view.actions!,superAdmin).filter(f=>!f.path.includes('/approval/')));
  assert.deepEqual(final.issues.map(f=>f.fixedAction).sort(),['hold','reject']);
}
for(const action of ['hold','reject'])assert(targetFor('POST','/v1/manager/lots/{lot_id}/{action}',new URLSearchParams({workspace:store,lot_id:lot,action})));
console.log('PASS: both roles, restricted issue choices, final data decisions, advanced controls, lot hold/reject routes');

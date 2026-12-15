import assert from 'node:assert/strict';
import { targetFor } from '../src/features/operations/api/contract';
import { serverSorts } from '../src/features/operations/components/advanced-record-filters';
import { reportsOperation } from '../src/features/operations/api/workspaces';
import { allowedRoute } from '../src/features/operations/api/admin-navigation';
const store='51f0b227-f868-465d-9ad5-6782bea264ef';
const params=(values:Record<string,string>)=>new URLSearchParams({workspace:store,...values});
for(const [route, fields] of Object.entries(serverSorts)){
 for(const sort_by of fields) assert(targetFor('GET',route,params({sort_by,direction:'desc',offset:'24',limit:'24'})),route+' '+sort_by);
 assert.equal(targetFor('GET',route,params({sort_by:'unexpected_column'})),null);
}
assert(targetFor('GET',reportsOperation,params({kind:'wastage',output:'csv'})));
assert.equal(targetFor('GET',reportsOperation,params({kind:'wastage',output:'arbitrary'})),null);
assert(targetFor('GET','/v1/manager/review-queue',params({q:'08909106065949',limit:'5'})));
assert(targetFor('GET','/v1/manager/stores/{store_id}/catalogue/reference/{kind}',params({kind:'suppliers',q:'test',limit:'5'})));
assert(targetFor('GET','/v1/manager/stores/{store_id}/staff-options/{kind}',params({kind:'pickers',q:'test',limit:'5'})));
assert(!allowedRoute('staff','Manager'));
console.log('PASS: seven full-dataset routes, sort allowlists, report and global search contracts, role-aware navigation.');

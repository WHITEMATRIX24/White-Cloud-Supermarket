import assert from 'node:assert/strict';
import {targetFor} from '../src/features/operations/api/contract';
import {hasReceivingPair} from '../src/features/operations/components/product-decision-fields';
const store='51f0b227-f868-465d-9ad5-6782bea264ef';
const version='c5622d84-5b80-4214-80bc-c19c30ce26bd';
const lot='757ffcac-3e8f-47ca-9371-4e2f5bdc9a37';
const media='876ba100-762d-4057-82b4-29dafb838c8f';
const routes = [
 ['GET','/v1/manager/products/{version_id}',{version_id:version}],
 ['GET','/v1/manager/lots/{lot_id}',{lot_id:lot}],
 ['GET','/v1/staff/stores/{store_id}/inventory/lots/{lot_id}',{lot_id:lot}],
 ['GET','/v1/manager/stores/{store_id}/products/{version_id}/media',{version_id:version}],
 ['GET','/v1/manager/stores/{store_id}/media/{media_id}/preview',{media_id:media}],
 ['GET','/v1/manager/ingestion/drafts',{limit:'100'}],
 ['GET','/v1/staff/ingestion/drafts/{draft_id}/comparison',{draft_id:version}],
 ['GET','/v1/staff/ingestion/evidence/{evidence_id}',{evidence_id:media}],
 ['POST','/v1/staff/ingestion/evidence',{}],
 ['POST','/v1/manager/products/{version_id}/approval/{action}',{version_id:version,action:'approve'}],
 ['POST','/v1/manager/products/{version_id}/authenticity/{action}',{version_id:version,action:'verify'}],
 ['POST','/v1/manager/lots/{lot_id}/{action}',{lot_id:lot,action:'verify'}],
 ['POST','/v1/manager/lots/{lot_id}/{action}',{lot_id:lot,action:'release'}],
 ['POST','/v1/manager/prices/{version_id}',{version_id:version}],
 ['POST','/v1/manager/listings/{version_id}/{action}',{version_id:version,action:'enable'}],
 ['POST','/v1/manager/stores/{store_id}/media/{media_id}/state',{media_id:media}]
] as const;
for (const [method,path,params] of routes){
 assert(targetFor(method,path,new URLSearchParams({workspace:store,...params})),path+' '+method);
}
assert(hasReceivingPair([{id:'1',category:'FRONT',draftIds:['draft']},{id:'2',category:'LABEL',draftIds:['draft']}]));
assert(!hasReceivingPair([{id:'1',category:'FRONT',draftIds:['draft']},{id:'2',category:'LABEL',draftIds:['other']}]));
console.log('PASS all 16 guided assistant routes and same-draft evidence rules');

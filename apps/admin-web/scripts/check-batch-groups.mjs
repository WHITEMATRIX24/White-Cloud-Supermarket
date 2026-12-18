import assert from 'node:assert/strict';
import {renderToStaticMarkup} from 'react-dom/server';
import {BatchGroups,groupBatches} from '../src/features/operations/components/batch-groups';
import {targetFor} from '../src/features/operations/api/contract';

const received = {
  store_id:'A', sku_id:'fruit', product_name:'Fruit Gift Hamper', status:'LIVE',
  id:'lot1',batch_no:'DEMO-5',available:34,physical_on_hand:34,reserved:0,
  blocked_on_hand:0,expires_on:'2026-12-31'
};
const assembled = {...received, id:'lot2', batch_no:'ASM-1',assembly_id:'a1',
  available:1,physical_on_hand:1,expires_on:'2026-12-25'};
const records = [received, assembled];
const [item] = groupBatches(records);
assert.equal(item.available,35);
assert.equal(item.physical_on_hand,35);
assert.equal(item.expires_on,'2026-12-25');
assert.equal(groupBatches([...records,{...received,store_id:'B'},{...received,sku_id:'other'}]).length,3);
assert.equal(groupBatches([assembled])[0].available,1);
for (const cards of [true,false]) {
  const opened=[];
  const tree=BatchGroups({records,cards,openBatch:r=>opened.push(r.id),sortKey:'',direction:'asc'});
  const html=renderToStaticMarkup(tree);
  assert.equal(html.split('Fruit Gift Hamper').length,2);
  assert.ok(html.includes('View batches (2)'));
  assert.ok(html.indexOf('ASM-1')<html.indexOf('DEMO-5'));
  function visit(node){
    if(Array.isArray(node))return node.forEach(visit);
    if(node?.type==='button')node.props.onClick();
    if(node?.props)visit(node.props.children);
  }
  visit(tree);
  assert.deepEqual(opened,['lot2','lot1']);
}
const path='/v1/staff/stores/{store_id}/inventory/lots';
const params=new URLSearchParams({operation:path,workspace:crypto.randomUUID(),group_by_sku:'true',limit:'24',offset:'24'});
assert.ok(targetFor('GET',path,params)?.path.includes('group_by_sku=true'));
console.log('PASS: grouping, totals, expiry, store and SKU separation, card/list details and gateway');

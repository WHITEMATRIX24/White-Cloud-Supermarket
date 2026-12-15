import assert from 'node:assert/strict';
import { sortRecords, filterRecords } from '../src/features/operations/components/record-view-controls';

const rows = [
  {id:'a', name:'Batch 10', quantity: 100, price_paise: 25000, state: 'PENDING', created_at: '2026-12-14T08:00:00+05:30'},
  {id:'b', name:'Batch 2', quantity: 2, price_paise: 900, state: 'APPROVED', created_at: '2026-12-14T03:00:00Z'},
  {id:'c', name:'Batch 1', quantity: 10, price_paise: 5000, state: 'PENDING', created_at: null},
];
const ids = (items: typeof rows) => items.map((r) => r.id);
assert.deepEqual(ids(sortRecords(rows, 'quantity', 'asc')), ['b','c','a']);
assert.deepEqual(ids(sortRecords(rows, 'price_paise', 'desc')), ['a','c','b']);
assert.deepEqual(ids(sortRecords(rows, 'name', 'asc')), ['c','b','a']);
assert.deepEqual(ids(sortRecords(rows, 'created_at', 'asc')), ['a','b','c']);
assert.deepEqual(ids(sortRecords(rows, 'created_at', 'desc')), ['b','a','c']);
assert.deepEqual(ids(filterRecords(rows,['name','state'],'state','PENDING','batch 1')), ['a','c']);
assert.deepEqual(ids(filterRecords(rows,['name'],'state','APPROVED','batch 1')), []);
assert.deepEqual(ids(filterRecords(rows,['name','state'],'','','APPROVED')), ['b']);
assert.deepEqual(ids(rows), ['a','b','c']);
console.log('PASS: numeric, monetary, natural text and timezone-aware date sorting; empty values last; combined filtering; source order preserved.');

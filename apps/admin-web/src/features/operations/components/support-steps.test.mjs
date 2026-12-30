import { expect, test } from 'bun:test';
import { supportSteps } from './support-steps';

const steps = (state, extra = {}, admin = false) =>
  supportSteps({ category: 'MISSING_PRODUCT', state, ...extra }, admin);
const states = result => result.actions.map(action => action.state);

test('review, wait, resolve and close use recorded actions', () => {
  expect(states(steps('OPEN'))).toEqual(['UNDER_REVIEW', 'ESCALATED']);
  expect(steps('OPEN').canRefund).toBe(false);
  expect(steps('UNDER_REVIEW').canRefund).toBe(true);
  expect(states(steps('WAITING_CUSTOMER'))).toContain('UNDER_REVIEW');
  expect(states(steps('RESOLVED'))).toEqual(['CLOSED']);
  expect(states(steps('CLOSED'))).toEqual([]);
  for (const state of ['OPEN', 'UNDER_REVIEW', 'WAITING_CUSTOMER', 'RESOLVED']) {
    for (const action of steps(state).actions) {
      expect(action.reason.length).toBeGreaterThanOrEqual(4);
      expect(action.reason.length).toBeLessThanOrEqual(120);
    }
  }
});

test('only Super Admin handles escalations', () => {
  expect(states(steps('OPEN', {}, true))).toEqual(['UNDER_REVIEW']);
  expect(states(steps('UNDER_REVIEW', {}, true))).not.toContain('ESCALATED');
  expect(states(steps('ESCALATED'))).toEqual([]);
  expect(steps('ESCALATED').canRefund).toBe(false);
  expect(steps('ESCALATED', {}, true).canRefund).toBe(true);
});

test('wait for return inspection and refund settlement', () => {
  const item = { category: 'RETURN', order_status: 'DELIVERED', return_status: 'RECEIVED' };
  expect(steps('UNDER_REVIEW', item).canRefund).toBe(false);
  expect(states(steps('UNDER_REVIEW', item))).not.toContain('RESOLVED');
  expect(steps('UNDER_REVIEW', { ...item, return_status: 'REVIEWED' }).canRefund).toBe(true);
  for (const refund_status of ['PAYOUT_REQUIRED', 'PENDING', 'FAILED']) {
    expect(states(steps('RESOLUTION_PROPOSED', { refund_status }))).not.toContain('RESOLVED');
  }
  expect(states(steps('RESOLUTION_PROPOSED', { refund_status: 'SETTLED' }))).toContain('RESOLVED');
});

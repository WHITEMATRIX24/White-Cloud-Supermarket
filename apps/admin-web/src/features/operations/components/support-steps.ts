type CaseStatus = {
  state: string;
  category: string;
  refund_status?: string | null;
  return_status?: string | null;
  order_status?: string;
};

export function supportSteps(item: CaseStatus, superAdmin: boolean) {
  const escalated = item.state === 'ESCALATED';
  const reviewing = item.state === 'UNDER_REVIEW' || (escalated && superAdmin);
  const pendingReturn = !!item.return_status &&
    !['REVIEWED', 'CANCELLED'].includes(item.return_status);
  const pendingRefund = !!item.refund_status && item.refund_status !== 'SETTLED';
  const actions: { state: string; label: string; reason: string }[] = [];
  const topic = item.category.replaceAll('_', ' ').toLowerCase();
  if (['OPEN', 'WAITING_CUSTOMER'].includes(item.state) || (escalated && superAdmin)) {
    actions.push({
      state: 'UNDER_REVIEW',
      label: item.state === 'OPEN' ? 'Start review' : 'Resume review',
      reason: 'Reviewing ' + topic
    });
  }
  if (item.state === 'UNDER_REVIEW') {
    actions.push({ state: 'WAITING_CUSTOMER', label: 'Wait for customer', reason: 'Awaiting customer response' });
  }
  if ((reviewing || item.state === 'RESOLUTION_PROPOSED') && !pendingReturn && !pendingRefund) {
    actions.push({
      state: 'RESOLVED', label: 'Resolve case',
      reason: item.refund_status === 'SETTLED' ? 'Refund settled for ' + topic : 'Review completed for ' + topic
    });
  }
  if (!superAdmin && ['OPEN', 'UNDER_REVIEW', 'WAITING_CUSTOMER', 'RESOLUTION_PROPOSED'].includes(item.state)) {
    actions.push({ state: 'ESCALATED', label: 'Escalate to Super Admin', reason: 'Super Admin review requested for ' + topic });
  }
  if (item.state === 'RESOLVED') {
    actions.push({ state: 'CLOSED', label: 'Close case', reason: 'Closing resolved case' });
  }
  return {
    actions,
    canRefund: reviewing && !item.refund_status &&
      (item.category !== 'RETURN' || item.order_status !== 'DELIVERED' || item.return_status === 'REVIEWED'),
    hint: escalated && !superAdmin ? 'Waiting for Super Admin review.'
      : pendingReturn ? 'Complete the return review before resolving this case.'
      : pendingRefund ? 'The refund must settle before you can resolve this case.'
      : item.state === 'WAITING_CUSTOMER' ? 'A customer reply automatically resumes review.'
      : item.state === 'OPEN' ? 'Start review to handle this case or issue a refund.'
      : item.state === 'UNDER_REVIEW' ? 'Send your response before resolving the case.'
      : ''
  };
}

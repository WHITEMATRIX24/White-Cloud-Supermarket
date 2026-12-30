// Only describe the action itself. Never infer a finding, consent or a safety check.
const routine = new Map([
  ['/combo-recipes', 'New combo draft'],
  ['/combo-recipe', 'Draft recipe updated'],
  ['/manager/prices/{version_id}', 'Selling price updated'],
  ['/manager/listings/{version_id}/{action}', 'Listing availability updated'],
  ['/categories/{category_id}/presentation', 'Category appearance updated'],
  ['/categories/{category_id}', 'Category settings updated'],
  ['/categories', 'Category created'],
  ['/operating-schedules', 'Operating schedule updated'],
  ['/capacity-windows/generate', 'Delivery windows generated'],
  ['/capacity-policies', 'Delivery capacity updated'],
  ['/delivery-fee-rules', 'Delivery fee updated'],
  ['/platform/service-areas', 'Service area updated'],
  ['/payment-reconciliation/attempts/{attempt_id}/check', 'Payment status check requested'],
  ['/inventory/exceptions/{exception_id}/acknowledge', 'Inventory alert acknowledged']
]);

export function actionNote(path: string) {
  for (const [suffix, note] of routine) if (path.endsWith(suffix)) return note;
  return '';
}

export function reasonOptions(path: string) {
  if (path.endsWith('/variance-review')) return ['Counting error', 'Collection mismatch', 'Unexplained difference'];
  if (path.endsWith('/credit-notes')) return ['Returned items', 'Incorrect charge', 'Damaged items'];
  if (path.includes('/staff/')) return ['Staff request', 'Role change', 'Access review', 'Security incident'];
  if (path.endsWith('/closures')) return ['Maintenance', 'Holiday', 'Staff shortage'];
  if (path.endsWith('/reschedule')) return ['Customer request', 'Delivery delayed', 'Rider unavailable'];
  return [];
}

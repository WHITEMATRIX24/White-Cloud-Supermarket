export type Role = 'Manager' | 'Super Admin';
export const sections = [
  { id: 'overview', title: 'Home', routes: ['overview'], icon: 'dashboard' },
  { id: 'tasks', title: 'Task Centre', routes: ['tasks'], icon: 'forms' },
  { id: 'orders', title: 'Orders', routes: ['orders', 'fulfilment', 'delivery'], icon: 'post' },
  { id: 'catalogue', title: 'Products', routes: ['catalogue'], icon: 'product' },
  { id: 'inventory', title: 'Inventory', routes: ['inventory'], icon: 'workspace' },
  { id: 'team', title: 'Team', routes: ['team', 'staff'], icon: 'teams' },
  { id: 'finance', title: 'Finance', routes: ['finance', 'reconciliation'], icon: 'billing' },
  { id: 'support', title: 'Customer support', routes: ['support'], icon: 'chat' },
  { id: 'reports', title: 'Reports', routes: ['reports'], icon: 'post' },
  {
    id: 'settings',
    title: 'Settings',
    routes: ['settings', 'planning', 'notifications', 'history', 'platform', 'tax', 'audit'],
    icon: 'adjustments'
  }
] as const;
export const subRoutes: Record<string, string> = {
  orders: 'Order board',
  fulfilment: 'Picking & packing',
  delivery: 'Delivery & returns',
  finance: 'Payments & documents',
  reconciliation: 'Payment checks & refunds',
  team: 'Daily team',
  staff: 'Employee accounts',
  settings: 'Settings home',
  planning: 'Hours & delivery capacity',
  notifications: 'Notifications',
  history: 'Decision history',
  platform: 'Stores & coverage',
  tax: 'Taxes & invoices',
  audit: 'Audit history'
};
const restricted = new Set(['staff', 'platform', 'tax', 'audit']);
export function allowedRoute(route: string, role: Role) {
  return !restricted.has(route) || role === 'Super Admin';
}
export function sectionFor(route: string) {
  return sections.find((s) => (s.routes as readonly string[]).includes(route));
}
export function destination(
  store: string | undefined,
  route: string,
  params: Record<string, string> = {}
) {
  const q = new URLSearchParams(params);
  if (store) q.set('store', store);
  return '/dashboard/' + route + (q.size ? '?' + q.toString() : '');
}

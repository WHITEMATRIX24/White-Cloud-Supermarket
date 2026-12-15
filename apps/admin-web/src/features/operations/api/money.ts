export function isMoneyField(key: string) {
  return key.endsWith('_paise');
}
export function parseRupees(raw: string): number | null {
  const text = raw.trim();
  if (!/^\d+(?:\.\d{1,2})?$/.test(text)) return null;
  const [whole, fraction = ''] = text.split('.');
  const amount = Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
  return Number.isSafeInteger(amount) ? amount : null;
}
export function rupeeInput(paise: number) {
  return (paise / 100).toFixed(2);
}
export function moneyLabel(key: string) {
  return key.replace(/_paise$/, '').replaceAll('_', ' ') + ' (\u20b9)';
}
export function savingsPercent(mrp: number, price: number) {
  return mrp > 0 ? ((mrp - price) * 100) / mrp : 0;
}

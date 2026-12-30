import assert from 'node:assert/strict';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderToStaticMarkup } from 'react-dom/server';
import { PublicationAssistant } from '../src/features/operations/components/publication-assistant';
import { ComboDraft } from '../src/features/operations/components/combo-draft';

const store = '51f0b227-f868-465d-9ad5-6782bea264ef';
const version = 'c5622d84-5b80-4214-80bc-c19c30ce26bd';
const client = new QueryClient();
const draft = renderToStaticMarkup(
  <QueryClientProvider client={client}>
    <ComboDraft store={store} locked={false} review={() => {}} />
  </QueryClientProvider>
);
assert(draft.includes('Combos &amp; Hampers') && draft.includes('Find products'));
for (const field of ['brand', 'category_id', 'tax_classification_id', 'is_packaged_food',
  'mrp_paise', 'combo_tax_mode', 'combo_tax_review_ref']) {
  assert(!draft.includes('name="' + field + '"'));
}
client.setQueryData(['operations', 'manager', store, 'publication-assistant', version], {
  product_version_id: version, name: 'Triple pack', product_type: 'PROMOTIONAL_COMBO',
  approval: null, authenticity: null, manager_offer: true, offer_available: 4,
  offer_price_paise: 36600, mrp_paise: 59700, offer_products: ['3 × Refill (1 free)'],
  combo_components: [{sku_code: 'REFILL', quantity: 3, free_quantity: 1}],
  ineligibility: ['LISTING_DISABLED', 'PRICE_UNAVAILABLE'], lot_ids: [], listing_revision: 0
});
const html = renderToStaticMarkup(
  <QueryClientProvider client={client}>
    <PublicationAssistant store={store} version={version} identity='manager' />
  </QueryClientProvider>
);
assert(html.includes('3 × Refill (1 free)'));
assert(html.includes('4 combos available'));
assert(html.includes('value="366'));
assert(html.includes('as soon as this price is saved'));
assert(!html.includes('Complete product review') && !html.includes('Release received stock'));
client.setQueryData(['operations', 'manager', store, 'publication-assistant', version], {
  product_version_id: version, name: 'Mixed hamper', product_type: 'CUSTOM_COMBO',
  approval: null, authenticity: null, manager_offer: true, offer_available: 9,
  offer_price_paise: 87500, mrp_paise: 95500, offer_products: ['2 × Spice', '1 × Cleaner'],
  combo_components: [], ineligibility: ['LISTING_DISABLED', 'PRICE_UNAVAILABLE'],
  lot_ids: [], listing_revision: 0
});
const custom = renderToStaticMarkup(
  <QueryClientProvider client={client}>
    <PublicationAssistant store={store} version={version} identity='manager' />
  </QueryClientProvider>
);
assert(custom.includes('Maximum selling price') && custom.includes('875'));
assert(custom.includes('Use regular total') && !custom.includes('Use printed MRP'));
client.clear();
console.log('PASS Manager offer pricing and publication without duplicate product review');

export type Finding = {
  code: string;
  product_name?: string | null;
  batch_no?: string | null;
  details: Record<string, unknown>;
};

const explanations: Record<string, [string, string]> = {
  LOT_BIN_MISMATCH: [
    'Shelf quantities differ from the batch total',
    'Ask the receiver to recount this batch in each bin.'
  ],
  STORE_SKU_MISMATCH: [
    'Product total differs from its batches',
    'Compare the batch quantities with the product total before adjusting stock.'
  ],
  LEDGER_MISMATCH: [
    'Stock movements do not match the batch balance',
    'Compare receipts, transfers and deductions with the batch balance.'
  ],
  BLOCKED_CLASSIFICATION_REQUIRED: [
    'Stock on hold needs a reason or quantity check',
    'Check the reasons and quantities recorded for each bin.'
  ],
  NEGATIVE_STOCK: [
    'A batch or bin has a negative balance',
    'Check recent movements and recount the batch before using it.'
  ],
  NEGATIVE_STORE_STOCK: [
    'A product has a negative balance',
    'Review recent deductions and request a physical count.'
  ],
  SAFETY_HOLD_RECONCILIATION_REQUIRED: [
    'Batch on safety hold',
    'Keep this batch separate. Check affected orders and the reason for the hold before release.'
  ],
  INELIGIBLE_SELLABLE_STOCK: [
    'Stock marked sellable fails a shelf life check',
    'Separate these units and check the expiry label with the receiver.'
  ],
  STORE_SKU_REFERENCE_MISSING: [
    'Batch missing from store stock records',
    'Check the product and store assignment before selling this batch.'
  ],
  CAPACITY_ALLOCATION_MISMATCH: [
    'Delivery capacity differs from bookings',
    'Compare the delivery window with the orders assigned to it.'
  ],
  RESERVATION_ALLOCATION_MISMATCH: [
    'Reserved quantities differ from order allocations',
    'Check the units reserved for open orders in each bin.'
  ],
  PICK_CUSTODY_MISMATCH: [
    'Picked quantities differ from scans',
    'Compare picking scans with the units packed for each order.'
  ]
};

const fields = {
  physical_on_hand: 'Physical',
  sellable_on_hand: 'Sellable',
  blocked_on_hand: 'On hold',
  picked_for_orders: 'Picked',
  reserved: 'Reserved'
};
function numbers(value: unknown) {
  return value && typeof value === 'object' ? (value as Record<string, unknown>) : {};
}
export function explain(issue: Finding) {
  const d = issue.details;
  const [title, step] = explanations[issue.code] ?? [
    'Stock records need review',
    'Ask the inventory lead to check the details below.'
  ];
  const differences: string[] = [];
  const comparison = {
    LOT_BIN_MISMATCH: ['Batch', 'Bins', d.bins],
    STORE_SKU_MISMATCH: ['Store', 'Batches', d.lots],
    LEDGER_MISMATCH: ['Batch', 'Movements', d.ledger]
  }[issue.code];
  if (comparison) {
    const [left, right, other] = comparison;
    for (const [field, name] of Object.entries(fields)) {
      const a = numbers(d.actual)[field],
        b = numbers(other)[field];
      if (typeof a === 'number' && typeof b === 'number' && a !== b)
        differences.push(name + ' · ' + left + ' ' + a + ' / ' + right + ' ' + b);
    }
  }
  if (issue.code === 'RESERVATION_ALLOCATION_MISMATCH' || issue.code === 'PICK_CUSTODY_MISMATCH') {
    for (const value of Object.values(numbers(d.bins))) {
      const bin = numbers(value);
      if (typeof bin.reserved === 'number')
        differences.push('Reserved ' + bin.reserved + ' / Allocated ' + bin.allocations);
      if (typeof bin.picked === 'number')
        differences.push('Picked ' + bin.picked + ' / Scanned ' + bin.scans);
    }
  }
  if (typeof d.sellable === 'number') differences.push('Marked sellable · ' + d.sellable);
  if (typeof d.reserved === 'number' && typeof d.picked === 'number')
    differences.push('Reserved ' + d.reserved + ' / Picked ' + d.picked);
  const causes: Record<string, string> = {
    EXPIRY: 'Expired',
    SHORT_SHELF_LIFE: 'Too little shelf life left',
    MISSING_EXPIRY: 'Missing expiry date',
    ASSEMBLY_SOURCE: 'Component on hold',
    DAMAGE: 'Damage reported',
    RECALL: 'Recall'
  };
  if (typeof d.cause === 'string' && causes[d.cause]) differences.unshift(causes[d.cause]);
  return { title, step, differences };
}

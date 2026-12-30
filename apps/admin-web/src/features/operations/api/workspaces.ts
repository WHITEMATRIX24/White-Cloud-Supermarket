const manager = '/v1/manager/stores/{store_id}';
const inventory = '/v1/staff/stores/{store_id}/inventory';
const delivery = '/v1/delivery/stores/{store_id}/tasks';
const picking = '/v1/fulfilment/stores/{store_id}/pick-tasks';
const platform = '/v1/admin/platform';
const rules = '/v1/admin/stores/{store_id}';
const reconciliation = manager + '/payment-reconciliation';
export const catalogueOptions = manager + '/catalogue/reference/{kind}';
export const staffOptions = manager + '/staff-options/{kind}';

export interface View {
  title: string;
  path: string;
  columns: string[];
  detail?: { path: string; parameter: string; key: string }[];
  actions?: string[];
  filters?: Record<string, string>;
  searchOrders?: boolean;
  searchLabel?: string;
  serverFilters?: { key: string; label: string; choices?: string[]; type?: 'date' }[];
  superOnly?: boolean;
}
interface Workspace {
  title: string;
  description: string;
  global?: boolean;
  views: View[];
}

export const workspaces: Record<string, Workspace> = {
  orders: {
    title: 'Orders',
    description: 'Monitor order commitments, exceptions and payment state.',
    views: [
      {
        title: 'Order board',
        path: manager + '/orders',
        searchOrders: true,
        columns: [
          'public_ref',
          'channel',
          'status',
          'payable_paise',
          'window_start',
          'safety_blocked'
        ],
        detail: [
          { path: manager + '/orders/{order_id}', parameter: 'order_id', key: 'id' },
          { path: manager + '/orders/{order_id}/payment', parameter: 'order_id', key: 'id' }
        ],
        actions: [
          manager + '/orders/{order_id}/invoice',
          manager + '/orders/{order_id}/support-cases'
        ]
      },
      {
        title: 'Order exceptions',
        path: manager + '/order-exceptions',
        columns: ['code', 'order_id', 'short_units', 'created_at']
      },
      {
        title: 'Capacity allocations',
        path: manager + '/capacity-allocations',
        columns: ['order_id', 'state', 'orders', 'item_units']
      }
    ]
  },
  catalogue: {
    title: 'Products & approvals',
    description:
      'Review new products, check packaging evidence, set prices and make eligible items available for sale.',
    views: [
      {
        title: 'Product reviews',
        path: '/v1/manager/review-queue',
        searchLabel: 'Search product name, SKU or barcode',
        columns: ['name', 'product_type', 'review_status', 'authenticity', 'ineligibility'],
        detail: [
          {
            path: '/v1/manager/products/{version_id}',
            parameter: 'version_id',
            key: 'product_version_id'
          },
          {
            path: manager + '/products/{version_id}/media',
            parameter: 'version_id',
            key: 'product_version_id'
          }
        ],
        actions: [
          manager + '/combo-recipes',
          '/v1/manager/products/{version_id}/approval/{action}',
          '/v1/manager/products/{version_id}/authenticity/{action}',
          '/v1/staff/catalogue/versions/{base_id}/revisions',
          '/v1/manager/prices/{version_id}',
          '/v1/manager/listings/{version_id}/{action}',
          manager + '/products/{version_id}/media',
          manager + '/media/{media_id}/state'
        ]
      },
      {
        title: 'Supplier requests',
        path: manager + '/supplier-requests',
        columns: ['name', 'requester_name', 'status'],
        actions: [manager + '/supplier-requests/{request_id}/decision']
      },
      {
        title: 'Receiver submissions',
        path: '/v1/manager/ingestion/drafts',
        columns: ['normalized_barcode', 'state', 'revision', 'updated_at'],
        detail: [
          {
            path: '/v1/staff/ingestion/drafts/{draft_id}/comparison',
            parameter: 'draft_id',
            key: 'id'
          }
        ],
        actions: ['/v1/staff/ingestion/drafts/{draft_id}/workflow/{action}']
      },
      {
        title: 'Products on sale',
        path: '/v1/catalogue',
        searchLabel: 'Search product name or barcode',
        columns: ['name', 'price_paise', 'available']
      },
      {
        title: 'Categories',
        path: manager + '/categories',
        columns: ['name', 'expiry_required', 'revision'],
        actions: [manager + '/categories', manager + '/categories/{category_id}']
      },
      {
        title: 'Category requests',
        path: manager + '/category-requests',
        columns: ['name', 'status', 'reason'],
        actions: [manager + '/category-requests/{request_id}/decision']
      },
      ...[
        ['Category reference', 'categories'],
        ['Suppliers', 'suppliers'],
        ['Tax classifications', 'tax']
      ].map(([title, kind]) => ({
        title,
        path: manager + '/catalogue/reference/{kind}',
        searchLabel: 'Search reference names',
        columns: ['label', 'detail', 'id'],
        filters: { kind },
        actions:
          kind === 'categories' ? ['/v1/admin/categories/{category_id}/publication-policy'] : []
      }))
    ]
  },
  inventory: {
    title: 'Inventory',
    description: 'Check stock levels, review issues and manage batches.',
    views: [
      {
        title: 'Stock summaries',
        path: inventory + '/summaries',
        searchLabel: 'Search product name or SKU code',
        columns: [
          'product_name',
          'sku_code',
          'sku_id',
          'physical_on_hand',
          'sellable_on_hand',
          'reserved',
          'picked_for_orders',
          'blocked_on_hand',
          'available'
        ]
      },
      {
        title: 'Stock batches & bins',
        path: inventory + '/lots',
        searchLabel: 'Search product, batch or shelf',
        columns: [
          'product_name',
          'original_bin_code',
          'batch_no',
          'available',
          'physical_on_hand',
          'blocked_on_hand',
          'expires_on',
          'status'
        ],
        detail: [
          { path: inventory + '/lots/{lot_id}', parameter: 'lot_id', key: 'id' },
          { path: '/v1/manager/lots/{lot_id}', parameter: 'lot_id', key: 'id' }
        ],
        actions: ['/v1/manager/lots/{lot_id}/{action}']
      },
      {
        title: 'Combo assemblies',
        path: manager + '/inventory/assemblies',
        columns: ['product_name', 'batch_no', 'quantity', 'state', 'source_lots'],
        actions: [manager + '/inventory/assemblies', manager + '/inventory/assemblies/{assembly_id}/reverse']
      },
      {
        title: 'Expiry',
        path: inventory + '/expiry',
        columns: [
          'product_name',
          'batch_no',
          'original_bin_code',
          'expires_on',
          'expiry_state',
          'physical_on_hand',
          'blocked_on_hand',
          'status'
        ]
      },
      {
        title: 'Counts',
        path: manager + '/inventory/counts',
        columns: ['id', 'review_status', 'submitted_at'],
        detail: [{ path: inventory + '/counts/{session_id}', parameter: 'session_id', key: 'id' }],
        actions: [manager + '/inventory/counts/{session_id}/review']
      },
      {
        title: 'Adjustment and disposal requests',
        path: manager + '/inventory/requests',
        searchLabel: 'Search product or batch',
        columns: ['product_name', 'batch_no', 'bin_code', 'kind', 'state', 'quantity', 'reason'],
        serverFilters: [
          { key: 'pending_only', label: 'Request scope', choices: ['true', 'false'] }
        ],
        actions: [manager + '/inventory/requests/{request_id}/decision']
      },
      {
        title: 'Damage observations',
        path: manager + '/inventory/damage-reports',
        searchLabel: 'Search product or batch',
        columns: [
          'product_name',
          'batch_no',
          'bin_code',
          'cause',
          'quantity',
          'reason',
          'created_at'
        ]
      },
      {
        title: 'Recovered items',
        path: manager + '/inventory/requests',
        filters: { recovery_pending: 'true' },
        searchLabel: 'Search pack or batch',
        columns: ['product_name', 'batch_no', 'bin_code', 'quantity', 'decided_at']
      },
      {
        title: 'Exceptions',
        path: manager + '/inventory/exceptions',
        columns: ['code', 'lot_id', 'opened_at', 'acknowledged_at'],
        actions: [manager + '/inventory/exceptions/{exception_id}/acknowledge']
      },
      {
        title: 'Reconciliation',
        path: manager + '/inventory/reconciliation',
        columns: ['id', 'issue_count', 'created_at'],
        detail: [
          { path: manager + '/inventory/reconciliation/{run_id}', parameter: 'run_id', key: 'id' }
        ],
        actions: [manager + '/inventory/reconciliation']
      }
    ]
  },
  history: {
    title: 'Operational decisions',
    description: 'Browse the decision records for the active store.',
    views: [
      ['data', 'Product data'],
      ['product-authenticity', 'Product authenticity'],
      ['lot-authenticity', 'Lot authenticity and release'],
      ['publication', 'Store publication'],
      ['prices', 'Price schedule'],
      ['versions', 'Product revisions'],
      ['inventory', 'Inventory decisions']
    ].map(([kind, title]) => ({
      title,
      path: manager + '/history/{kind}',
      columns: [
        'occurred_at',
        'action',
        'outcome',
        'product_version_id',
        'actor_user_id',
        'reason'
      ],
      filters: { kind },
      serverFilters: [
        { key: 'actor_id', label: 'Decision actor' },
        { key: 'resource_id', label: 'Resource identifier' },
        { key: 'since', label: 'On or after (UTC)', type: 'date' },
        ...(kind !== 'inventory' ? [{ key: 'version_id', label: 'Product version' }] : [])
      ]
    }))
  },
  fulfilment: {
    title: 'Fulfilment',
    description: 'Follow pick allocation, accepted scans, bags and shortage outcomes.',
    views: [
      {
        title: 'Pick tasks',
        path: picking,
        columns: ['id', 'order_id', 'state', 'picker_id'],
        detail: [
          { path: picking + '/{task_id}', parameter: 'task_id', key: 'id' },
          { path: picking + '/{task_id}/short-picks', parameter: 'task_id', key: 'id' },
          { path: picking + '/{task_id}/recovery', parameter: 'task_id', key: 'id' }
        ],
        actions: [
          picking + '/{task_id}/assignment',
          picking + '/{task_id}/cancellation',
          picking + '/{task_id}/short-picks/{report_id}/cancel',
          picking + '/{task_id}/short-picks/{report_id}/retry',
          picking + '/{task_id}/reschedule',
          picking + '/{task_id}/revalidate',
          picking + '/{task_id}/cancel-delayed'
        ]
      }
    ]
  },
  delivery: {
    title: 'Delivery',
    description: 'Monitor Rider attempts, dispatch, collections and returns.',
    views: [
      {
        title: 'Delivery tasks',
        path: delivery,
        columns: ['id', 'order_id', 'state', 'rider_id'],
        detail: [
          { path: delivery + '/{task_id}', parameter: 'task_id', key: 'id' },
          { path: delivery + '/{task_id}/history', parameter: 'task_id', key: 'id' },
          { path: delivery + '/{task_id}/returns', parameter: 'task_id', key: 'id' }
        ],
        actions: [
          delivery + '/{task_id}/assignment',
          delivery + '/{task_id}/reattempt',
          delivery + '/{task_id}/returns/{receipt_id}/items/{scan_id}/disposition',
          delivery + '/{task_id}/returns/close'
        ]
      },
      {
        title: 'Cash settlements',
        path: manager + '/cash-settlements',
        columns: ['rider_id', 'expected_paise', 'received_paise', 'variance_paise', 'state'],
        detail: [
          {
            path: manager + '/cash-settlements/{settlement_id}',
            parameter: 'settlement_id',
            key: 'id'
          }
        ],
        actions: [
          manager + '/cash-settlements',
          manager + '/cash-settlements/{settlement_id}/variance-review'
        ]
      }
    ]
  },
  support: {
    title: 'Support',
    description: 'Review customer cases, guarded refunds and escalations.',
    views: [
      {
        title: 'Support cases',
        path: manager + '/support-cases',
        columns: ['id', 'category', 'state', 'created_at'],
        detail: [{ path: manager + '/support-cases/{case_id}', parameter: 'case_id', key: 'id' }],
        actions: [
          manager + '/support-cases/{case_id}/messages',
          manager + '/support-cases/{case_id}/state',
          manager + '/support-cases/{case_id}/refund',
          manager + '/support-cases/{case_id}/offline-refunds/{refund_id}/payout-evidence'
        ]
      }
    ]
  },
  finance: {
    title: 'Payments & documents',
    description: 'Review verified payment activity and issued documents.',
    views: [
      {
        title: 'Order payments',
        path: manager + '/orders',
        searchOrders: true,
        columns: ['public_ref', 'status', 'payable_paise', 'created_at'],
        detail: [
          { path: manager + '/orders/{order_id}/payment', parameter: 'order_id', key: 'id' },
          { path: manager + '/orders/{order_id}/invoice', parameter: 'order_id', key: 'id' },
          { path: manager + '/orders/{order_id}/credit-notes', parameter: 'order_id', key: 'id' }
        ],
        actions: [
          manager + '/payment-captures/{capture_id}/refunds',
          manager + '/invoices/{invoice_id}/credit-notes',
          manager + '/orders/{order_id}/invoice'
        ]
      },
      {
        title: 'Issued invoices',
        path: manager + '/invoices',
        columns: ['number', 'order_id', 'total_paise', 'issued_at'],
        detail: [
          { path: manager + '/orders/{order_id}/invoice', parameter: 'order_id', key: 'order_id' }
        ]
      },
      {
        title: 'Issued credit notes',
        path: manager + '/credit-notes',
        columns: ['number', 'invoice_number', 'order_id', 'amount_paise', 'issued_at'],
        detail: [{ path: manager + '/credit-notes/{credit_id}', parameter: 'credit_id', key: 'id' }]
      }
    ]
  },
  reconciliation: {
    title: 'Payment reconciliation',
    description: 'Review provider observations, captured amounts and refund processing.',
    views: [
      {
        title: 'Payment attempts',
        path: reconciliation + '/attempts',
        columns: ['order_id', 'provider', 'remote_link_id', 'state', 'checked_at', 'expires_at'],
        detail: [
          { path: reconciliation + '/attempts/{attempt_id}', parameter: 'attempt_id', key: 'id' }
        ],
        actions: [reconciliation + '/attempts/{attempt_id}/check'],
        serverFilters: [
          {
            key: 'state',
            label: 'Attempt state',
            choices: ['CREATING', 'OPEN', 'FAILED', 'EXPIRED', 'CAPTURED']
          },
          {
            key: 'reconciliation',
            label: 'Reconciliation status',
            choices: ['UNCHECKED', 'CHECKED', 'EXCEPTION']
          },
          { key: 'since', label: 'Created on or after (UTC)', type: 'date' },
          { key: 'order_id', label: 'Order identifier' }
        ]
      },
      {
        title: 'Refund requests',
        path: reconciliation + '/refunds',
        columns: ['id', 'capture_id', 'amount_paise', 'state', 'created_at'],
        detail: [
          { path: reconciliation + '/refunds/{refund_id}', parameter: 'refund_id', key: 'id' }
        ],
        serverFilters: [
          {
            key: 'state',
            label: 'Refund state',
            choices: ['REQUESTED', 'PROCESSING', 'SETTLED', 'REVIEW']
          },
          { key: 'order_id', label: 'Order identifier' }
        ]
      }
    ]
  },
  planning: {
    title: 'Delivery planning',
    description: 'Review operating hours, effective delivery fees and booked capacity.',
    views: [
      {
        title: 'Availability',
        path: manager + '/operational-availability',
        columns: ['status', 'reason']
      },
      {
        title: 'Operating schedules',
        path: manager + '/operating-schedules',
        columns: ['revision', 'effective_from', 'effective_to', 'intervals'],
        actions: [rules + '/operating-schedules']
      },
      {
        title: 'Exceptional closures',
        path: manager + '/closures',
        columns: ['starts_at', 'ends_at', 'reason', 'cancelled_at'],
        actions: [rules + '/closures', rules + '/closures/{closure_id}/cancel']
      },
      {
        title: 'Delivery fee rules',
        path: manager + '/delivery-fee-rules',
        columns: ['service_area_id', 'fee_paise', 'starts_at', 'ends_at'],
        actions: [rules + '/delivery-fee-rules']
      },
      {
        title: 'Capacity policies',
        path: manager + '/capacity-policies',
        columns: ['status', 'window_minutes', 'max_orders', 'max_item_units'],
        actions: [rules + '/capacity-policies']
      },
      {
        title: 'Capacity windows',
        path: manager + '/capacity-windows',
        columns: [
          'starts_at',
          'status',
          'held_orders',
          'committed_orders',
          'consumed_orders',
          'held_item_units',
          'committed_item_units',
          'consumed_item_units'
        ],
        actions: [rules + '/capacity-windows/generate']
      }
    ]
  },
  notifications: {
    title: 'Notifications',
    description: 'Review outbound events and replay eligible dead letters with authorization.',
    views: [
      {
        title: 'Mobile push deliveries',
        path: manager + '/push-deliveries',
        columns: ['event_type', 'state', 'attempts', 'last_error', 'next_at']
      },
      {
        title: 'Dead letters',
        path: manager + '/notification-outbox',
        columns: ['event_type', 'state', 'attempts', 'last_error'],
        detail: [
          { path: manager + '/notification-outbox/{event_id}', parameter: 'event_id', key: 'id' }
        ],
        actions: [rules + '/notification-outbox/{event_id}/replay']
      },
      ...[
        ['Pending', 'PENDING'],
        ['In progress', 'LEASED'],
        ['Processed', 'DONE']
      ].map(([title, state]) => ({
        title,
        path: manager + '/notification-outbox',
        columns: ['event_type', 'state', 'attempts', 'last_error'],
        detail: [
          { path: manager + '/notification-outbox/{event_id}', parameter: 'event_id', key: 'id' }
        ],
        filters: { state }
      })),
      {
        title: 'Templates',
        path: '/v1/admin/notification-templates',
        columns: ['event_type', 'channel', 'revision'],
        actions: ['/v1/admin/notification-templates'],
        superOnly: true
      }
    ]
  },
  platform: {
    title: 'Platform',
    description: 'Configure stores, legal entities and postcode coverage.',
    global: true,
    views: [
      {
        title: 'Stores',
        path: platform + '/stores',
        columns: ['name', 'code', 'timezone', 'is_active'],
        detail: [
          {
            path: platform + '/stores/{target_store_id}/lifecycle',
            parameter: 'target_store_id',
            key: 'id'
          },
          {
            path: platform + '/stores/{target_store_id}/lifecycle/history',
            parameter: 'target_store_id',
            key: 'id'
          }
        ],
        actions: [platform + '/stores', platform + '/stores/{target_store_id}/lifecycle']
      },
      {
        title: 'Legal entities',
        path: platform + '/legal-entities',
        columns: ['name', 'code', 'is_active'],
        actions: [platform + '/legal-entities']
      },
      {
        title: 'Service areas',
        path: platform + '/service-areas',
        columns: ['name', 'code', 'is_active'],
        actions: [platform + '/service-areas']
      },
      {
        title: 'Postcode coverage',
        path: platform + '/stores/{store_id}/coverage',
        columns: ['postal_code', 'service_area_id', 'priority'],
        actions: [platform + '/stores/{store_id}/coverage']
      }
    ]
  },
  staff: {
    title: 'Staff access',
    description: 'Review staff accounts, MFA enrollment and role assignments.',
    global: true,
    views: [
      {
        title: 'Staff accounts',
        path: '/v1/admin/staff',
        searchLabel: 'Staff name, login or employee code',
        columns: ['display_name', 'login_name', 'status', 'mfa_enrolled', 'roles'],
        detail: [{ path: '/v1/admin/staff/{user_id}/history', parameter: 'user_id', key: 'id' }],
        actions: [
          '/v1/admin/staff',
          '/v1/admin/staff/{user_id}/roles',
          '/v1/admin/staff/{user_id}/roles/{assignment_id}/revoke',
          '/v1/admin/staff/{user_id}/status',
          '/v1/admin/staff/{user_id}/credential-reset',
          '/v1/admin/staff/{user_id}/revoke-sessions'
        ]
      }
    ]
  },
  tax: {
    title: 'Tax configuration',
    description: 'Review effective tax settings and fiscal document policies.',
    global: true,
    views: [
      {
        title: 'Delivery tax profiles',
        path: '/v1/admin/delivery-tax-profiles',
        columns: [
          'classification_id',
          'rate_basis_points',
          'tax_inclusive',
          'starts_at',
          'ends_at'
        ],
        actions: [
          '/v1/admin/delivery-tax-profiles',
          '/v1/admin/product-tax-profiles',
          rules + '/commerce-tax-contexts',
          rules + '/invoice-policies'
        ]
      }
    ]
  },
  audit: {
    title: 'Audit history',
    description: 'Review recorded administrative actions and request references.',
    global: true,
    views: [
      {
        title: 'Audit events',
        path: '/v1/admin/audit-events',
        columns: ['occurred_at', 'action', 'outcome', 'actor_user_id', 'store_id', 'request_id'],
        serverFilters: [
          { key: 'action', label: 'Audit action' },
          { key: 'actor_id', label: 'Actor identifier' },
          { key: 'request_id', label: 'Request identifier' }
        ]
      }
    ]
  }
};

export const readings = new Set(
  Object.values(workspaces).flatMap((workspace) =>
    workspace.views.flatMap((view) => [
      view.path,
      ...(view.detail ?? []).map((detail) => detail.path)
    ])
  )
);
readings.add('/v1/staff/ingestion/evidence/{evidence_id}');
readings.add(staffOptions);
readings.add(manager + '/cash-settlements/unsettled');
readings.add(manager + '/products/{version_id}/smart-consumer');
readings.add(manager + '/products/{version_id}/image-discovery');
readings.add(manager + '/products/{version_id}/image-discovery/preview');
readings.add(manager + '/media/{media_id}/preview');
readings.add(manager + '/combo-images/sources');
export const printableDocuments = new Map([
  [manager + '/orders/{order_id}/invoice', 'invoice'],
  [manager + '/credit-notes/{credit_id}', 'credit note']
]);
for (const path of printableDocuments.keys()) readings.add(path + '/print');
export const reportsOperation = manager + '/reports/{kind}/print';
readings.add(reportsOperation);
readings.add(manager + '/dashboard');
readings.add(manager + '/push-status');

export const actions = new Set(
  Object.values(workspaces).flatMap((workspace) =>
    workspace.views.flatMap((view) => view.actions ?? [])
  )
);
actions.add('/v1/staff/ingestion/evidence');
actions.add(manager + '/products/{version_id}/smart-consumer');
actions.add(manager + '/products/{version_id}/image-discovery/compare');
actions.add(manager + '/products/{version_id}/image-discovery/import');
actions.add(manager + '/combo-images/render');
actions.add('/v1/manager/products/{version_id}/combo-recipe');

readings.add(manager + '/support-cases/{case_id}/return');
actions.add(manager + '/support-cases/{case_id}/return');

actions.add(manager + '/support-cases/{case_id}/return/disposal/{scan_id}');

readings.add(manager + '/inventory/health');
readings.add(manager + '/inventory/damage-reports/{observation_id}/disposal');
actions.add(manager + '/inventory/damage-reports/{observation_id}/disposal/approve');

readings.add(manager + "/categories/{category_id}/image");
actions.add(manager + "/categories/{category_id}/presentation");

readings.add(manager + '/banners');
readings.add(manager + '/banners/{banner_id}/preview');
actions.add(manager + '/products/{version_id}/banners');
actions.add(manager + '/banners/{banner_id}/stop');

actions.add(manager + '/inventory/requests/{request_id}/recovery/{lot_id}');

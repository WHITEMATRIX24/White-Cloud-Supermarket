# assisted orders

The call-desk API uses exact phone lookup with Redis limits and audit records. Lookup returns an opaque session bound to one agent, store and customer. Identity and consent attestations unlock only the customer's saved, serviceable addresses. The session has an isolated phone cart and uses the same pricing, taxes, quote, stock and capacity services as app checkout. Order confirmation records the quoted amount, call reference, consent and placing agent.

Enable `ASSISTED_CHECKOUT_ENABLED` for local or test use. The session defaults to 20 minutes and the hosted-payment stock hold defaults to 30 minutes. `ASSISTED_MAX_ORDER_PAISE` limits the value of each assisted order. `ASSISTED_PAY_AT_DOOR_STORE_IDS` explicitly lists the stores authorized to use collection due.

A phone order queues a payment-link delivery request in its checkout transaction. Local tests can exercise dispatch with `ASSISTED_SMS_LOCAL_ENABLED` and the local payment adapter. The live SMS transport is a launch dependency. Assisted pay-at-door orders commit capacity and firm stock with a collection-due record. The commerce sweeper records an exception when collection passes its operational due time.

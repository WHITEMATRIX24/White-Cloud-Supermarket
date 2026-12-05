# delivery pricing

Delivery Pricing owns immutable store/service-area fee versions and resolves the applicable fixed fee in INR paise. It uses the Taxation service to validate and resolve the configured tax profile. Super Admin configures rules and store-scoped Managers can read them. Future checkout will snapshot the fee rule and tax inputs.

See the [delivery foundation contract](../../../../docs/database/delivery-foundation-implementation.md).

# Fiscal configuration and review

The backend reads effective-dated tax profiles and approved place-of-supply mappings. It preserves each order's classifications, rate inputs, price basis and monetary components. Cess is a configured basis-point rate. Any transaction requiring a different calculation basis needs a reviewed implementation and test cases before activation.

Before approval, the operator and tax adviser review the seller legal entity, GST registration, seller address, store registration mapping, approved postal codes and destination states. Review HSN and service classifications, effective dates, both intra-state and inter-state treatment, applicable cess, inclusive pricing, and fees. Confirm the rounding policy for line components and reconcile representative examples against adviser-provided expected values.

The local workflow issues an invoice after verified delivery under an approved store policy. Review the issuance trigger, number series, fiscal period, invoice fields, document retention and credit-note approach before production. Establish whether e-invoicing, registration or e-way bills apply to the business. Record the review reference in each approved policy and preserve the original issued document for corrections.

A refund records a money movement. A credit note records a separately reviewed tax-document adjustment against an original invoice and a settled refund. Review the affected invoice items and components and verify the credit amounts reconcile to the recorded money movement.

# delivery

Managers assign packed orders to eligible Riders. The assigned Rider accepts a delivery attempt and scans each required bag before dispatch. The dispatch transaction reduces physical and picked custody exactly once. A failed delivery preserves emitted stock movements and the collection record. Managers can authorize another attempt within `DELIVERY_MAX_ATTEMPTS`.

Delivery completion requires a single-use, expiring delivery OTP and verified payment. Delivery OTP uses its own signing secret and an injectable notification sender. Exact cash and verified UPI collection write their own immutable records before OTP verification. UPI validation uses the provider's captured result for the specific fixed-amount QR session. Razorpay QR processing uses test credentials and requires that the merchant has the QR feature. [Razorpay QR Code API](https://razorpay.com/docs/api/qr-codes/create/)

Returned bag and item scans reconcile the dispatched quantities and record returned stock in blocked custody. A separate disposition is required for each return line. Packaged food and safety-held lots remain blocked. Failed delivery closure checks dispositions and settled online refunds and records the Manager's support review. Door payments needing offline refund review remain open for the support workflow.

Rider cash handover records the original collections, the physical cash received and any variance. The original customer payment remains intact. A different Manager or a Super Admin resolves a variance. Super Admins may review their own handovers. UPI collections are excluded from cash settlement.

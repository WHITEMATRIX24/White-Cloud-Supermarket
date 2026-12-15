# Product marketing images

A submitted GTIN triggers a best-effort, post-response image prefetch. The Manager's product review is the fallback if prefetch did not complete. Barcode-linked sources are Open Food Facts and Open Beauty Facts. Free databases do not guarantee professional or current packshots. The optional Brave image search uses product name, brand, variant, pack size and barcode. Its results are unverified suggestions, not guaranteed matches.

## Optional general web search

In local .env, add MARKETING_BRAVE_API_KEY with an image-search-enabled Brave API key. Do not commit or paste the secret in chat. Recreate the API container. No key is required for the barcode-linked sources. Web search can incur usage charges.

## Review workflow

Admin > Products & approvals > Product reviews > Review product > Customer marketing images.
Compare exact packaging, variant and net content. AI label check highlights literal differences and unreadable fields; it cannot prove exact identity. Open the original source and confirm rights. Only import images where permission and all license obligations can be satisfied. Open Food Facts CC BY-SA images can require attribution and share-alike; this UI does not implement public attribution, so do not import those solely on that license. Use own, supplier-authorized, or independently licensed images instead.

Save image, then have a separate authorized Manager/Super Admin approve it. Publish only after the product itself is eligible. This preserves existing maker/checker policy. Images are 1000x1000 white-padded WebP, without invented labels or upscaling. Existing cluttered photo backgrounds are not erased. The published copy is separate from private receiving evidence. Customer already reads published media.

No database migration required. Product media provenance and permission attestation are recorded in the audit event. The source pages are not customer images; only approved stored media is served. Web thumbnails are fetched only from the fixed Brave image proxy; no arbitrary URL fetching. There is no combo order/inventory feature in this change.

## Free-source expansion and combo image studio

Open Products Facts now provides an additional GTIN lookup for non-food and other packaged goods. Wikimedia Commons is searched by registered brand, name and variant; these suggestions are not GTIN-verified. Only Commons images explicitly marked CC0 or public domain with no attribution required are offered. Still verify packaging rights, exact variant and size. All new sources are free of API subscription charges; coverage and service availability vary. No Brave key is required.

Admin > Products & approvals > Product reviews > Create combo image. Search approved/published product images within the selected store. Add two to six items (repeat a product to show multiple units), select automatic, row or grid layout, confirm composition rights, generate and download a 1000x1000 WebP. Source images stay unchanged; the renderer trims near-white margins and preserves aspect ratios. It does not remove cluttered backgrounds or create new packaging.

The combo studio is a marketing asset export tool. It does not create a sellable bundle, price, stock reservation, SKU, or customer listing. Do not attach a combo graphic to an unrelated individual SKU. No additional database migration or APK rebuild is required.

\set ON_ERROR_STOP on
BEGIN;
-- Local demo only. Do not fabricate inventory for virtual SKUs.
UPDATE sku_combo_components c SET component_sku_id = a.id
FROM skus p, skus a, skus old
WHERE c.combo_sku_id=p.id AND p.sku_code='DEMO-COMBO-4'
AND a.sku_code='DEMO-COMBO-1' AND old.sku_code='DEMO-20261211-1'
AND c.component_sku_id=old.id;
CREATE TEMP TABLE virtual_demo AS
SELECT s.id sid,v.id vid,st.id store_id,gen_random_uuid() bundle,gen_random_uuid() listing,
CASE s.sku_code WHEN 'DEMO-COMBO-3' THEN 19900 ELSE 9000 END price
FROM skus s JOIN product_versions v ON v.sku_id=s.id
CROSS JOIN stores st
WHERE s.sku_code IN ('DEMO-COMBO-3','DEMO-COMBO-4')
AND st.id IN ('51f0b227-f868-465d-9ad5-6782bea264ef','7a22325f-1f7e-4687-a7ab-9385b85f7e1f')
AND NOT EXISTS (SELECT 1 FROM store_listings l WHERE l.sku_id=s.id AND l.store_id=st.id);
INSERT INTO evidence_bundles(id,store_id) SELECT bundle,store_id FROM virtual_demo;
INSERT INTO product_data_decisions(id,product_version_id,store_id,outcome,actor_user_id,reason,evidence_bundle_id,request_id)
SELECT gen_random_uuid(),vid,store_id,'APPROVED','79120796-0d1a-4d79-b1c5-479cf53e79b1','LOCAL DEMO ONLY',bundle,gen_random_uuid() FROM virtual_demo;
INSERT INTO product_authenticity_decisions(id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,actor_user_id,request_id)
SELECT gen_random_uuid(),vid,store_id,'VERIFIED','LOCAL DEMO ONLY','[]'::jsonb,bundle,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM virtual_demo;
INSERT INTO store_listings(id,store_id,sku_id,product_version_id,enabled,revision)
SELECT listing,store_id,sid,vid,true,2 FROM virtual_demo;
INSERT INTO store_price_versions(id,listing_id,sku_id,product_version_id,price_paise,currency,starts_at,ends_at,actor_user_id,reason)
SELECT gen_random_uuid(),listing,sid,vid,price,'INR',now()-interval '1 day',now()+interval '90 days','79120796-0d1a-4d79-b1c5-479cf53e79b1','LOCAL DEMO ONLY' FROM virtual_demo;
COMMIT;

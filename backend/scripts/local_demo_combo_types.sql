\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE demo_new AS
SELECT n,name,qty,unit,mrp,price,ptype,description,gen_random_uuid() pid,gen_random_uuid() sid,gen_random_uuid() lid,gen_random_uuid() vid
FROM (VALUES
 (1,'Apple Single',1,'pcs',5000,4500,'STANDARD','Single apple'),
 (2,'Apple Twin Pack',1,'pack',10000,8900,'MANUFACTURER_COMBO','Manufacturer sealed pack - 2 apples'),
 (3,'Seasonal Fruit Trio',1,'pack',23000,19900,'CUSTOM_COMBO','Apple + orange + guava'),
 (4,'Apples Buy 2 Get 1',1,'pack',15000,9000,'PROMOTIONAL_COMBO','3 apples, 1 free'),
 (5,'Fruit Gift Hamper',1,'pack',25000,21900,'PREASSEMBLED_COMBO','Preassembled pack - 2 apples and 2 oranges')
) AS x(n,name,qty,unit,mrp,price,ptype,description)
WHERE NOT EXISTS (SELECT 1 FROM skus WHERE sku_code='DEMO-COMBO-'||n);
INSERT INTO products(id,created_by) SELECT pid,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO skus(id,product_id,product_type,sku_code) SELECT sid,pid,ptype,'DEMO-COMBO-'||n FROM demo_new;
INSERT INTO sku_barcodes(id,sku_id,scheme,normalized_code) SELECT gen_random_uuid(),sid,'INTERNAL','DEMO-COMBO-'||n FROM demo_new;
INSERT INTO product_label_versions(id,sku_id,version,is_packaged_food,declarations,created_by) SELECT lid,sid,1,false,'{"manufacturer":{"state":"CAPTURED","value":"White Cloud demo fixture - not a verified supplier"}}'::jsonb,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO product_versions(id,sku_id,label_version_id,version,name,brand,variant,category_id,tax_classification_id,net_quantity,quantity_unit,mrp_paise,created_by) SELECT vid,sid,lid,1,name,'White Cloud Demo',description,'b0a2e59e-3e31-4d2d-9040-9b2cc34f5e20','00eba3b9-4471-49eb-b3cd-c460828172cc',qty,unit,mrp,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO product_version_origins(product_version_id,sku_id,store_id) SELECT vid,sid,'51f0b227-f868-465d-9ad5-6782bea264ef' FROM demo_new;
INSERT INTO product_version_contributors(product_version_id,user_id) SELECT vid,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
CREATE TEMP TABLE demo_store_all AS SELECT n.*,s.id store_id,b.id bin_id,gen_random_uuid() receipt,gen_random_uuid() lot,gen_random_uuid() listing,gen_random_uuid() bundle,gen_random_uuid() verify, CASE WHEN s.name LIKE '%Koramangala%' THEN 30+n ELSE 20+n END stock FROM demo_new n CROSS JOIN stores s CROSS JOIN LATERAL (SELECT id FROM bins WHERE store_id=s.id AND is_active ORDER BY CASE WHEN code LIKE '%PRODUCE%' THEN 0 ELSE 1 END,code LIMIT 1) b WHERE s.id IN ('51f0b227-f868-465d-9ad5-6782bea264ef','7a22325f-1f7e-4687-a7ab-9385b85f7e1f');
CREATE TEMP TABLE demo_store AS SELECT * FROM demo_store_all WHERE ptype NOT IN ('CUSTOM_COMBO','PROMOTIONAL_COMBO');
INSERT INTO evidence_bundles(id,store_id) SELECT bundle,store_id FROM demo_store;
INSERT INTO product_data_decisions(id,product_version_id,store_id,outcome,actor_user_id,reason,evidence_bundle_id,request_id) SELECT gen_random_uuid(),vid,store_id,'APPROVED','79120796-0d1a-4d79-b1c5-479cf53e79b1','LOCAL DEMO FIXTURE ONLY - synthetic approval, not actual verification',bundle,gen_random_uuid() FROM demo_store;
INSERT INTO product_authenticity_decisions(id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,actor_user_id,request_id) SELECT gen_random_uuid(),vid,store_id,'VERIFIED','LOCAL DEMO FIXTURE ONLY - synthetic verification','[]'::jsonb,bundle,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM demo_store;
INSERT INTO stock_receipts(id,store_id,supplier_id,received_by,supplier_invoice_ref,client_event_id,request_fingerprint) SELECT receipt,store_id,'f3f55eaf-8603-4aaa-947c-cdf9ae417b8c','6df26e90-34a2-4a0c-9a90-edc64bf47fae','LOCAL-DEMO-'||n,gen_random_uuid(),md5(receipt::text)||md5(receipt::text) FROM demo_store;
INSERT INTO store_inventory(store_id,sku_id,version,physical_on_hand,sellable_on_hand) SELECT store_id,sid,2,stock,stock FROM demo_store;
INSERT INTO lots(id,stock_receipt_id,line_number,store_id,sku_id,bin_id,product_version_id,label_version_id,batch_no,expires_on,pack_mrp_paise,status,physical_on_hand,sellable_on_hand,blocked_cause) SELECT lot,receipt,1,store_id,sid,bin_id,vid,lid,'DEMO-'||n,current_date+14,mrp,'LIVE',stock,stock,'NONE' FROM demo_store;
INSERT INTO lot_bin_balances(lot_id,bin_id,store_id,physical_on_hand,sellable_on_hand) SELECT lot,bin_id,store_id,stock,stock FROM demo_store;
INSERT INTO stock_movements(id,lot_id,operation_id,sequence,actor_user_id,kind,reason,physical_delta,blocked_delta) SELECT gen_random_uuid(),lot,receipt,1,'6df26e90-34a2-4a0c-9a90-edc64bf47fae','RECEIPT','LOCAL_DEMO_FIXTURE',stock,stock FROM demo_store;
INSERT INTO stock_movements(id,lot_id,operation_id,sequence,actor_user_id,kind,reason,sellable_delta,blocked_delta) SELECT gen_random_uuid(),lot,gen_random_uuid(),1,'79120796-0d1a-4d79-b1c5-479cf53e79b1','QUARANTINE_RELEASE','LOCAL_DEMO_FIXTURE',stock,-stock FROM demo_store;
INSERT INTO lot_authenticity_decisions(id,lot_id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,actor_user_id,request_id) SELECT verify,lot,vid,store_id,'VERIFIED','LOCAL DEMO FIXTURE ONLY','[]'::jsonb,bundle,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM demo_store;
INSERT INTO lot_authenticity_decisions(id,lot_id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,previous_id,actor_user_id,request_id) SELECT gen_random_uuid(),lot,vid,store_id,'RELEASED','LOCAL DEMO FIXTURE ONLY','[]'::jsonb,bundle,verify,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM demo_store;
INSERT INTO store_listings(id,store_id,sku_id,product_version_id,enabled,revision) SELECT listing,store_id,sid,vid,true,2 FROM demo_store;
INSERT INTO store_price_versions(id,listing_id,sku_id,product_version_id,price_paise,currency,starts_at,ends_at,actor_user_id,reason) SELECT gen_random_uuid(),listing,sid,vid,price,'INR',now()-interval '1 day',now()+interval '90 days','79120796-0d1a-4d79-b1c5-479cf53e79b1','LOCAL DEMO FIXTURE ONLY' FROM demo_store;
INSERT INTO product_version_origins(product_version_id,sku_id,store_id)
SELECT vid,sid,'7a22325f-1f7e-4687-a7ab-9385b85f7e1f' FROM demo_new
ON CONFLICT DO NOTHING;
INSERT INTO sku_combo_components(combo_sku_id,component_sku_id,quantity,free_quantity)
SELECT p.id,c.id,x.qty,x.free FROM (VALUES
 ('DEMO-COMBO-3','DEMO-20261211-1',1,0),
 ('DEMO-COMBO-3','DEMO-20261211-5',1,0),
 ('DEMO-COMBO-3','DEMO-20261211-6',1,0),
 ('DEMO-COMBO-4','DEMO-COMBO-1',3,1),
 ('DEMO-COMBO-5','DEMO-20261211-1',2,0),
 ('DEMO-COMBO-5','DEMO-20261211-5',2,0)
) x(combo,component,qty,free)
JOIN skus p ON p.sku_code=x.combo JOIN skus c ON c.sku_code=x.component
ON CONFLICT DO NOTHING;
SELECT sku_code,product_type FROM skus WHERE sku_code LIKE 'DEMO-COMBO-%' ORDER BY sku_code;
COMMIT;

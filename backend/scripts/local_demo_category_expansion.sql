\set ON_ERROR_STOP on
BEGIN;
INSERT INTO categories(id,code,name,is_active) VALUES (gen_random_uuid(),'CAT_SNACKS','Snacks & Dry Fruits',true),(gen_random_uuid(),'CAT_HOME','Home & Kitchen',true),(gen_random_uuid(),'CAT_PERSONAL','Personal Care',true) ON CONFLICT(code) DO NOTHING;
INSERT INTO category_publication_policies(category_id,min_shelf_life_days,expiry_required,declarations,revision) SELECT id,1,false,'{"manufacturer":["CAPTURED"]}'::jsonb,1 FROM categories WHERE code IN ('CAT_SNACKS','CAT_HOME','CAT_PERSONAL') ON CONFLICT(category_id) DO NOTHING;
CREATE TEMP TABLE demo_new AS SELECT n,name,qty,unit,mrp,price,cat,gen_random_uuid() pid,gen_random_uuid() sid,gen_random_uuid() lid,gen_random_uuid() vid FROM (VALUES (21,'Fresh Milk',1,'L',7500,6200,'CAT_DAIRY'),
(22,'Unsalted Butter',200,'g',15000,12500,'CAT_DAIRY'),
(23,'Cheddar Cheese',200,'g',22000,18900,'CAT_DAIRY'),
(24,'Plain Yogurt',400,'g',9500,7900,'CAT_DAIRY'),
(25,'White Rice',1,'kg',9500,7900,'CAT_STAPLES'),
(26,'Wheat Flour',1,'kg',7500,6200,'CAT_STAPLES'),
(27,'Lentils',500,'g',11000,9500,'CAT_STAPLES'),
(28,'Chickpeas',500,'g',10000,8500,'CAT_STAPLES'),
(29,'Rolled Oats',500,'g',15000,12900,'CAT_STAPLES'),
(30,'Honey',250,'g',18000,15500,'CAT_SPREADS'),
(31,'Peanut Butter',350,'g',23000,19900,'CAT_SPREADS'),
(32,'Coffee',100,'g',22000,18900,'CAT_SPREADS'),
(33,'Orange Juice',1,'L',13000,10900,'CAT_SPREADS'),
(34,'Almonds',200,'g',25000,21900,'CAT_SNACKS'),
(35,'Cashew Nuts',200,'g',28000,24500,'CAT_SNACKS'),
(36,'Raisins',200,'g',13000,10900,'CAT_SNACKS'),
(37,'Tissue Paper Box',1,'pc',11000,8900,'CAT_HOME'),
(38,'Bamboo Spatula',1,'pc',12000,9900,'CAT_HOME'),
(39,'Attitude Super Leaves Hand Soap',1,'pc',35000,29900,'CAT_PERSONAL'),
(40,'Olay Ultra Moisture Shea Butter Body Wash',1,'pc',45000,39900,'CAT_PERSONAL')) AS x(n,name,qty,unit,mrp,price,cat);
INSERT INTO products(id,created_by) SELECT pid,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO skus(id,product_id,sku_code) SELECT sid,pid,'DEMO-20261211-'||n FROM demo_new;
INSERT INTO sku_barcodes(id,sku_id,scheme,normalized_code) SELECT gen_random_uuid(),sid,'INTERNAL','DEMO-20261211-'||n FROM demo_new;
INSERT INTO product_label_versions(id,sku_id,version,is_packaged_food,declarations,created_by) SELECT lid,sid,1,cat NOT IN ('CAT_HOME','CAT_PERSONAL'),'{"manufacturer":{"state":"CAPTURED","value":"White Cloud demo fixture - not a verified supplier"}}'::jsonb || CASE WHEN cat IN ('CAT_HOME','CAT_PERSONAL') THEN '{}'::jsonb ELSE '{"ingredients":{"state":"CAPTURED","value":["DEMO ONLY - not actual ingredients"]},"nutrition":{"state":"CAPTURED","value":[{"name":"Energy (demo)","value":"0","unit":"kcal"}]},"nutrition_basis":{"state":"CAPTURED","value":"DEMO ONLY"},"allergens":{"state":"CAPTURED","value":["DEMO ONLY - check actual label"]},"veg_non_veg":{"state":"CAPTURED","value":"DEMO ONLY"},"fssai":{"state":"CAPTURED","value":"DEMO ONLY - not a licence"}}'::jsonb END,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO product_versions(id,sku_id,label_version_id,version,name,brand,category_id,tax_classification_id,net_quantity,quantity_unit,mrp_paise,created_by) SELECT vid,sid,lid,1,name,CASE WHEN n=39 THEN 'Attitude' WHEN n=40 THEN 'Olay' ELSE 'White Cloud Demo' END,(SELECT id FROM categories WHERE code=cat),CASE WHEN cat IN ('CAT_HOME','CAT_PERSONAL') THEN '1c830d04-77b4-4f61-87e6-db9cbc01dbf9'::uuid ELSE 'a7c89a6d-2f29-4a4f-ba01-a702a275ab1b'::uuid END,qty,unit,mrp,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO product_version_origins(product_version_id,sku_id,store_id) SELECT vid,sid,'51f0b227-f868-465d-9ad5-6782bea264ef' FROM demo_new;
INSERT INTO product_version_contributors(product_version_id,user_id) SELECT vid,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
CREATE TEMP TABLE demo_store AS SELECT n.*,s.id store_id,b.id bin_id,gen_random_uuid() receipt,gen_random_uuid() lot,gen_random_uuid() listing,gen_random_uuid() bundle,gen_random_uuid() verify, CASE WHEN s.name LIKE '%Koramangala%' THEN 30+n ELSE 20+n END stock FROM demo_new n CROSS JOIN stores s CROSS JOIN LATERAL (SELECT id FROM bins WHERE store_id=s.id AND is_active ORDER BY CASE WHEN n.cat='CAT_DAIRY' AND code LIKE '%CHILLED%' THEN 0 WHEN n.cat<>'CAT_DAIRY' AND code LIKE '%AMBIENT%' THEN 0 ELSE 1 END,code LIMIT 1) b WHERE s.id IN ('51f0b227-f868-465d-9ad5-6782bea264ef','7a22325f-1f7e-4687-a7ab-9385b85f7e1f');
INSERT INTO evidence_bundles(id,store_id) SELECT bundle,store_id FROM demo_store;
INSERT INTO product_data_decisions(id,product_version_id,store_id,outcome,actor_user_id,reason,evidence_bundle_id,request_id) SELECT gen_random_uuid(),vid,store_id,'APPROVED','79120796-0d1a-4d79-b1c5-479cf53e79b1','LOCAL DEMO FIXTURE ONLY - synthetic approval, not actual verification',bundle,gen_random_uuid() FROM demo_store;
INSERT INTO product_authenticity_decisions(id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,actor_user_id,request_id) SELECT gen_random_uuid(),vid,store_id,'VERIFIED','LOCAL DEMO FIXTURE ONLY - synthetic verification','[]'::jsonb,bundle,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM demo_store;
INSERT INTO stock_receipts(id,store_id,supplier_id,received_by,supplier_invoice_ref,client_event_id,request_fingerprint) SELECT receipt,store_id,'f3f55eaf-8603-4aaa-947c-cdf9ae417b8c','6df26e90-34a2-4a0c-9a90-edc64bf47fae','LOCAL-DEMO-'||n,gen_random_uuid(),md5(receipt::text)||md5(receipt::text) FROM demo_store;
INSERT INTO store_inventory(store_id,sku_id,version,physical_on_hand,sellable_on_hand) SELECT store_id,sid,2,stock,stock FROM demo_store;
INSERT INTO lots(id,stock_receipt_id,line_number,store_id,sku_id,bin_id,product_version_id,label_version_id,batch_no,expires_on,pack_mrp_paise,status,physical_on_hand,sellable_on_hand,blocked_cause) SELECT lot,receipt,1,store_id,sid,bin_id,vid,lid,'DEMO-'||n,current_date+90,mrp,'LIVE',stock,stock,'NONE' FROM demo_store;
INSERT INTO lot_bin_balances(lot_id,bin_id,store_id,physical_on_hand,sellable_on_hand) SELECT lot,bin_id,store_id,stock,stock FROM demo_store;
INSERT INTO stock_movements(id,lot_id,operation_id,sequence,actor_user_id,kind,reason,physical_delta,blocked_delta) SELECT gen_random_uuid(),lot,receipt,1,'6df26e90-34a2-4a0c-9a90-edc64bf47fae','RECEIPT','LOCAL_DEMO_FIXTURE',stock,stock FROM demo_store;
INSERT INTO stock_movements(id,lot_id,operation_id,sequence,actor_user_id,kind,reason,sellable_delta,blocked_delta) SELECT gen_random_uuid(),lot,gen_random_uuid(),1,'79120796-0d1a-4d79-b1c5-479cf53e79b1','QUARANTINE_RELEASE','LOCAL_DEMO_FIXTURE',stock,-stock FROM demo_store;
INSERT INTO lot_authenticity_decisions(id,lot_id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,actor_user_id,request_id) SELECT verify,lot,vid,store_id,'VERIFIED','LOCAL DEMO FIXTURE ONLY','[]'::jsonb,bundle,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM demo_store;
INSERT INTO lot_authenticity_decisions(id,lot_id,product_version_id,store_id,outcome,reason,risk_reasons,evidence_bundle_id,previous_id,actor_user_id,request_id) SELECT gen_random_uuid(),lot,vid,store_id,'RELEASED','LOCAL DEMO FIXTURE ONLY','[]'::jsonb,bundle,verify,'79120796-0d1a-4d79-b1c5-479cf53e79b1',gen_random_uuid() FROM demo_store;
INSERT INTO store_listings(id,store_id,sku_id,product_version_id,enabled,revision) SELECT listing,store_id,sid,vid,true,2 FROM demo_store;
INSERT INTO store_price_versions(id,listing_id,sku_id,product_version_id,price_paise,currency,starts_at,ends_at,actor_user_id,reason) SELECT gen_random_uuid(),listing,sid,vid,price,'INR',now()-interval '1 day',now()+interval '90 days','79120796-0d1a-4d79-b1c5-479cf53e79b1','LOCAL DEMO FIXTURE ONLY' FROM demo_store;
SELECT store_id,count(*) FROM demo_store GROUP BY store_id;
COMMIT;

\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE demo_new AS SELECT n,name,qty,unit,mrp,price,gen_random_uuid() pid,gen_random_uuid() sid,gen_random_uuid() lid,gen_random_uuid() vid FROM (VALUES (1,'Royal Gala Apples',1,'kg',22000,18900),
(2,'Alphonso Mangoes',1,'kg',30000,24900),
(3,'Green Seedless Grapes',500,'g',10000,8500),
(4,'Pomegranate',1,'kg',25000,21000),
(5,'Nagpur Oranges',1,'kg',14000,11900),
(6,'Guava',500,'g',6500,5500),
(7,'Papaya',1,'kg',8500,6900),
(8,'Watermelon',2,'kg',11000,8900),
(9,'Pineapple',1,'kg',11000,9500),
(10,'Mosambi Sweet Lime',1,'kg',12000,9900),
(11,'Red Tomatoes',500,'g',4500,3500),
(12,'Red Onions',1,'kg',6500,4900),
(13,'Potatoes',1,'kg',5500,4200),
(14,'Carrots',500,'g',5500,4500),
(15,'Green Capsicum',500,'g',7500,5900),
(16,'Cucumber',500,'g',4500,3500),
(17,'Cauliflower',500,'g',6500,4900),
(18,'Green Beans',500,'g',8000,6500),
(19,'Beetroot',500,'g',5000,3900),
(20,'Ginger',250,'g',6000,4900)) AS x(n,name,qty,unit,mrp,price);
CREATE TEMP TABLE demo_old AS SELECT s.id FROM skus s JOIN product_versions v ON v.sku_id=s.id WHERE v.name IN ('Nutella Hazelnut Cocoa Spread','Amul Taaza Toned Milk','Aashirvaad Shudh Chakki Atta','Tata Tea Gold Leaf Tea','Fresh Robusta Bananas');
UPDATE store_listings SET enabled=false,revision=revision+1 WHERE sku_id IN (SELECT id FROM demo_old) AND enabled;
UPDATE skus SET is_active=false WHERE id IN (SELECT id FROM demo_old);
UPDATE products SET is_active=false WHERE id IN (SELECT product_id FROM skus WHERE id IN (SELECT id FROM demo_old));
INSERT INTO products(id,created_by) SELECT pid,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO skus(id,product_id,sku_code) SELECT sid,pid,'DEMO-20261211-'||n FROM demo_new;
INSERT INTO sku_barcodes(id,sku_id,scheme,normalized_code) SELECT gen_random_uuid(),sid,'INTERNAL','DEMO-20261211-'||n FROM demo_new;
INSERT INTO product_label_versions(id,sku_id,version,is_packaged_food,declarations,created_by) SELECT lid,sid,1,false,'{"manufacturer":{"state":"CAPTURED","value":"White Cloud demo fixture - not a verified supplier"}}'::jsonb,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO product_versions(id,sku_id,label_version_id,version,name,brand,category_id,tax_classification_id,net_quantity,quantity_unit,mrp_paise,created_by) SELECT vid,sid,lid,1,name,'White Cloud Demo','b0a2e59e-3e31-4d2d-9040-9b2cc34f5e20','00eba3b9-4471-49eb-b3cd-c460828172cc',qty,unit,mrp,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
INSERT INTO product_version_origins(product_version_id,sku_id,store_id) SELECT vid,sid,'51f0b227-f868-465d-9ad5-6782bea264ef' FROM demo_new;
INSERT INTO product_version_contributors(product_version_id,user_id) SELECT vid,'6df26e90-34a2-4a0c-9a90-edc64bf47fae' FROM demo_new;
CREATE TEMP TABLE demo_store AS SELECT n.*,s.id store_id,b.id bin_id,gen_random_uuid() receipt,gen_random_uuid() lot,gen_random_uuid() listing,gen_random_uuid() bundle,gen_random_uuid() verify, CASE WHEN s.name LIKE '%Koramangala%' THEN 30+n ELSE 20+n END stock FROM demo_new n CROSS JOIN stores s CROSS JOIN LATERAL (SELECT id FROM bins WHERE store_id=s.id AND is_active ORDER BY CASE WHEN code LIKE '%PRODUCE%' THEN 0 ELSE 1 END,code LIMIT 1) b WHERE s.id IN ('51f0b227-f868-465d-9ad5-6782bea264ef','7a22325f-1f7e-4687-a7ab-9385b85f7e1f');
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
SELECT store_id,count(*) FROM demo_store GROUP BY store_id;
COMMIT;

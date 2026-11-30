-- 建模使用订单作为保留侧。商品、支付、评价分别收敛到订单级之后再关联。
-- 所有日期窗口按购买日归属。事件发生时间可能晚于购买窗口。
DROP TABLE IF EXISTS item_analysis;
DROP TABLE IF EXISTS order_analysis;
CREATE TABLE order_analysis AS
WITH item_totals AS (
    SELECT order_id, COUNT(*) AS item_count, COUNT(DISTINCT seller_id) AS seller_count,
           SUM(price) AS merchandise_amount, SUM(freight_value) AS freight_amount
    FROM raw_order_items GROUP BY order_id
), payment_totals AS (
    SELECT order_id, COUNT(*) AS payment_count, SUM(payment_value) AS payment_amount
    FROM raw_order_payments GROUP BY order_id
)
SELECT o.order_id, o.customer_id, c.customer_unique_id, c.customer_state,
       c.customer_city, c.customer_zip_code_prefix, o.order_status,
       o.order_purchase_timestamp, DATE(o.order_purchase_timestamp) AS purchase_date,
       CAST(DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m-01') AS DATE) AS purchase_month,
       o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2018-09-01' AS in_main_window,
       o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2017-02-01' AS purchase_month_partial,
       o.order_status = 'delivered' AS is_delivered,
       o.order_status = 'delivered' AND i.order_id IS NOT NULL AS is_business_order,
       COALESCE(i.item_count, 0) AS item_count, COALESCE(i.seller_count, 0) AS seller_count,
       i.merchandise_amount, i.freight_amount,
       COALESCE(p.payment_count, 0) AS payment_count, p.payment_amount,
       o.order_approved_at, o.order_delivered_carrier_date, o.order_delivered_customer_date,
       o.order_estimated_delivery_date, t.approval_seconds, t.preparation_seconds, t.transit_seconds,
       t.delivery_seconds, t.days_vs_estimate, t.days_vs_estimate > 0 AS is_late,
       t.delivery_seconds IS NOT NULL AS delivery_valid,
       t.days_vs_estimate IS NOT NULL AS promise_valid,
       t.approval_seconds IS NOT NULL AND t.preparation_seconds IS NOT NULL
           AND t.transit_seconds IS NOT NULL AS all_stages_valid,
       t.approval_before_purchase, t.carrier_before_approval, t.delivery_before_carrier,
       t.carrier_before_purchase, t.delivery_before_purchase, t.delivery_before_approval,
       t.estimate_before_purchase_day, t.delivered_missing_customer_date, t.non_delivered_has_customer_date,
       r.review_id, r.source_row AS review_source_row, r.review_score,
       COALESCE(r.review_rows, 0) AS review_rows,
       r.review_creation_date, r.review_answer_timestamp, r.has_comment_message,
       DATE(r.review_creation_date) < DATE(o.order_purchase_timestamp) AS review_created_before_purchase_day,
       r.review_answer_timestamp < o.order_purchase_timestamp AS review_answered_before_purchase,
       r.review_answer_timestamp < r.review_creation_date AS review_answered_before_creation,
       CASE WHEN r.review_id IS NOT NULL THEN
           COALESCE(DATE(r.review_creation_date) < DATE(o.order_purchase_timestamp), 0)
           OR COALESCE(r.review_answer_timestamp < o.order_purchase_timestamp, 0)
           OR COALESCE(r.review_answer_timestamp < r.review_creation_date, 0)
       END AS review_timing_suspect
FROM raw_orders AS o
LEFT JOIN raw_customers AS c USING (customer_id)
LEFT JOIN item_totals AS i USING (order_id)
LEFT JOIN payment_totals AS p USING (order_id)
LEFT JOIN clean_order_reviews AS r USING (order_id)
LEFT JOIN clean_order_timing AS t USING (order_id);

ALTER TABLE order_analysis ADD PRIMARY KEY (order_id),
    ADD INDEX (purchase_month), ADD INDEX (customer_state);

-- 明细级金额独占本表粒度。订单履约、评价字段仅用于去重分组或关联筛选。
CREATE TABLE item_analysis AS
SELECT i.order_id, i.order_item_id, i.product_id, i.seller_id, i.price, i.freight_value, i.shipping_limit_date,
       p.product_category_name, cat.category_label, cat.category_mapping_status,
       p.product_weight_g, p.product_length_cm, p.product_height_cm, p.product_width_cm,
       s.seller_state, s.seller_city, s.seller_zip_code_prefix,
       o.customer_id, o.customer_unique_id, o.customer_state, o.customer_city,
       o.order_status, o.purchase_date, o.purchase_month, o.in_main_window, o.is_business_order,
       s.seller_state <> o.customer_state AS is_cross_state_item,
       o.delivery_valid AS order_delivery_valid, o.promise_valid AS order_promise_valid,
       o.is_late AS order_is_late, o.days_vs_estimate AS order_days_vs_estimate,
       o.review_score AS order_review_score, o.review_timing_suspect AS order_review_timing_suspect
FROM raw_order_items AS i
LEFT JOIN order_analysis AS o USING (order_id)
LEFT JOIN raw_products AS p USING (product_id)
LEFT JOIN clean_product_categories AS cat USING (product_id)
LEFT JOIN raw_sellers AS s USING (seller_id);

ALTER TABLE item_analysis ADD PRIMARY KEY (order_id, order_item_id),
    ADD INDEX (seller_id), ADD INDEX (category_label);

-- 订单级路线只使用州字段。一单混有同州和跨州明细时保留独立分组。
CREATE OR REPLACE VIEW analysis_order_routes AS
SELECT order_id,
       CASE WHEN COUNT(is_cross_state_item) < COUNT(*) THEN 'unknown_state'
            WHEN MIN(is_cross_state_item) = 1 THEN 'all_cross_state'
            WHEN MAX(is_cross_state_item) = 0 THEN 'all_same_state'
            ELSE 'mixed' END AS route_group
FROM item_analysis GROUP BY order_id;

-- 校验源行数、复合键、完整性、金额、空值及有效样本口径。
-- export: 04_model_validation
SELECT 'order_row_count' AS check_name, (SELECT COUNT(*) FROM order_analysis) AS observed,
       (SELECT COUNT(*) FROM raw_orders) AS expected
UNION ALL SELECT 'order_unique_key', COUNT(DISTINCT order_id), COUNT(*) FROM order_analysis
UNION ALL SELECT 'item_row_count', (SELECT COUNT(*) FROM item_analysis), (SELECT COUNT(*) FROM raw_order_items)
UNION ALL SELECT 'item_unique_key', COUNT(DISTINCT order_id, order_item_id), COUNT(*) FROM item_analysis
UNION ALL SELECT 'order_missing_customer', COUNT(*), 0 FROM order_analysis WHERE customer_unique_id IS NULL
UNION ALL SELECT 'item_missing_order_product_or_seller', COUNT(*), 0 FROM item_analysis
WHERE order_status IS NULL OR category_label IS NULL OR seller_state IS NULL
UNION ALL SELECT 'order_item_count_sum', (SELECT SUM(item_count) FROM order_analysis), (SELECT COUNT(*) FROM raw_order_items)
UNION ALL SELECT 'order_payment_count_sum', (SELECT SUM(payment_count) FROM order_analysis), (SELECT COUNT(*) FROM raw_order_payments)
UNION ALL SELECT 'order_merchandise_cents', (SELECT CAST(100 * SUM(merchandise_amount) AS SIGNED) FROM order_analysis),
       (SELECT CAST(100 * SUM(price) AS SIGNED) FROM raw_order_items)
UNION ALL SELECT 'item_merchandise_cents', (SELECT CAST(100 * SUM(price) AS SIGNED) FROM item_analysis),
       (SELECT CAST(100 * SUM(price) AS SIGNED) FROM raw_order_items)
UNION ALL SELECT 'order_freight_cents', (SELECT CAST(100 * SUM(freight_amount) AS SIGNED) FROM order_analysis),
       (SELECT CAST(100 * SUM(freight_value) AS SIGNED) FROM raw_order_items)
UNION ALL SELECT 'item_freight_cents', (SELECT CAST(100 * SUM(freight_value) AS SIGNED) FROM item_analysis),
       (SELECT CAST(100 * SUM(freight_value) AS SIGNED) FROM raw_order_items)
UNION ALL SELECT 'order_payment_cents', (SELECT CAST(100 * SUM(payment_amount) AS SIGNED) FROM order_analysis),
       (SELECT CAST(100 * SUM(payment_value) AS SIGNED) FROM raw_order_payments)
UNION ALL SELECT 'order_item_amount_mismatch', COUNT(*), 0
FROM order_analysis AS o LEFT JOIN (
    SELECT order_id, COUNT(*) AS item_count, SUM(price) AS price, SUM(freight_value) AS freight_value
    FROM item_analysis GROUP BY order_id
) AS i USING (order_id)
WHERE o.item_count <> COALESCE(i.item_count, 0) OR NOT (o.merchandise_amount <=> i.price)
      OR NOT (o.freight_amount <=> i.freight_value)
UNION ALL SELECT 'order_payment_mismatch', COUNT(*), 0
FROM order_analysis AS o LEFT JOIN (
    SELECT order_id, COUNT(*) AS pay_rows, SUM(payment_value) AS pay_amount
    FROM raw_order_payments GROUP BY order_id
) AS p USING (order_id)
WHERE o.payment_count <> COALESCE(p.pay_rows, 0) OR NOT (o.payment_amount <=> p.pay_amount)
UNION ALL SELECT 'missing_review_preserved', SUM(review_score IS NULL),
       (SELECT COUNT(*) FROM raw_orders) - (SELECT COUNT(DISTINCT order_id) FROM raw_order_reviews WHERE review_score BETWEEN 1 AND 5)
FROM order_analysis
UNION ALL SELECT 'business_order_scope', SUM(is_business_order),
       (SELECT COUNT(*) FROM raw_orders AS o WHERE o.order_status = 'delivered'
        AND EXISTS (SELECT 1 FROM raw_order_items AS i WHERE i.order_id = o.order_id))
FROM order_analysis
UNION ALL SELECT 'promise_eligible_orders', SUM(promise_valid),
       (SELECT COUNT(days_vs_estimate) FROM clean_order_timing)
FROM order_analysis
UNION ALL SELECT 'late_orders', COALESCE(SUM(is_late), 0),
       (SELECT COUNT(*) FROM clean_order_timing WHERE days_vs_estimate > 0)
FROM order_analysis
UNION ALL SELECT 'invalid_nulls_or_eligibility', COUNT(*), 0 FROM order_analysis
WHERE (item_count = 0) <> (merchandise_amount IS NULL)
   OR (item_count = 0) <> (freight_amount IS NULL)
   OR (payment_count = 0) <> (payment_amount IS NULL)
   OR (is_late IS NULL) <> (promise_valid = 0)
   OR (is_delivered = 0 AND (delivery_valid OR promise_valid OR all_stages_valid))
UNION ALL SELECT 'common_stage_duration_mismatch', COUNT(*), 0 FROM order_analysis
WHERE all_stages_valid AND NOT (delivery_seconds <=> (approval_seconds + preparation_seconds + transit_seconds));

-- export: 04_model_coverage
SELECT window_scope, COUNT(*) AS orders, SUM(is_business_order) AS business_orders, SUM(item_count) AS item_rows,
       SUM(item_count = 0) AS orders_without_items, SUM(payment_count = 0) AS orders_without_payments,
       SUM(review_score IS NULL) AS orders_without_score, SUM(promise_valid) AS promise_valid_orders,
       SUM(delivery_valid) AS delivery_valid_orders, SUM(all_stages_valid) AS common_stage_orders
FROM (
    SELECT 'full_period' AS window_scope, o.* FROM order_analysis AS o
    UNION ALL SELECT 'main_window', o.* FROM order_analysis AS o WHERE in_main_window
) AS scopes GROUP BY window_scope ORDER BY window_scope;

-- export: 04_model_fields
SELECT table_name, ordinal_position, column_name, column_type, is_nullable, column_key
FROM information_schema.columns WHERE table_schema = DATABASE()
    AND table_name IN ('order_analysis', 'item_analysis')
ORDER BY table_name, ordinal_position;

-- export: order_analysis
SELECT * FROM order_analysis ORDER BY order_id;

-- export: item_analysis
SELECT * FROM item_analysis ORDER BY order_id, order_item_id;

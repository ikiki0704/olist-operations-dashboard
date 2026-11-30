-- 以下视图提供第二阶段的清洗候选数据。源时间、金额和评分留在暂存层。
-- 审核同订单评价时优先采用最后作答，再使用创建时间、评价 ID、原文件记录顺序。
CREATE OR REPLACE VIEW clean_order_reviews AS
WITH ranked AS (
    SELECT r.*,
           COUNT(*) OVER (PARTITION BY order_id) AS review_rows,
           COUNT(*) OVER (PARTITION BY order_id, review_answer_timestamp) AS same_answer_rows,
           ROW_NUMBER() OVER (
               PARTITION BY order_id
               ORDER BY review_answer_timestamp DESC, review_creation_date DESC, review_id DESC, source_row DESC
           ) AS review_rank
    FROM raw_order_reviews AS r
    WHERE EXISTS (SELECT 1 FROM raw_orders AS o WHERE o.order_id = r.order_id)
)
SELECT order_id, review_id, source_row, review_creation_date, review_answer_timestamp,
       review_score AS source_review_score,
       CASE WHEN review_score BETWEEN 1 AND 5 THEN review_score END AS review_score,
       review_rows, same_answer_rows,
       COALESCE(TRIM(review_comment_title) <> '', 0) AS has_comment_title,
       COALESCE(TRIM(review_comment_message) <> '', 0) AS has_comment_message
FROM ranked WHERE review_rank = 1;

-- 未映射与原始缺失分开标记。未映射品类保留葡语原名。
CREATE OR REPLACE VIEW clean_product_categories AS
SELECT p.product_id, p.product_category_name,
       COALESCE(t.product_category_name_english, p.product_category_name, 'Unknown') AS category_label,
       CASE
           WHEN p.product_category_name IS NULL THEN 'missing_category'
           WHEN t.product_category_name_english IS NULL THEN 'missing_translation'
           ELSE 'translated'
       END AS category_mapping_status
FROM raw_products AS p
LEFT JOIN raw_category_translation AS t USING (product_category_name);

-- 时长单位为秒。每段独立判断端点和顺序；仅实际送达且购买到签收有效的订单进入承诺达成。
CREATE OR REPLACE VIEW clean_order_timing AS
SELECT q.*,
       CASE WHEN o.order_approved_at >= o.order_purchase_timestamp
            THEN TIMESTAMPDIFF(SECOND, o.order_purchase_timestamp, o.order_approved_at) END AS approval_seconds,
       CASE WHEN o.order_delivered_carrier_date >= o.order_approved_at
                 AND q.approval_before_purchase = 0 AND q.carrier_before_purchase = 0
            THEN TIMESTAMPDIFF(SECOND, o.order_approved_at, o.order_delivered_carrier_date) END AS preparation_seconds,
       CASE WHEN o.order_status = 'delivered'
                 AND o.order_delivered_customer_date >= o.order_delivered_carrier_date
                 AND q.carrier_before_purchase = 0 AND q.delivery_before_purchase = 0
            THEN TIMESTAMPDIFF(SECOND, o.order_delivered_carrier_date, o.order_delivered_customer_date) END AS transit_seconds,
       CASE WHEN o.order_status = 'delivered'
                 AND o.order_delivered_customer_date >= o.order_purchase_timestamp
            THEN TIMESTAMPDIFF(SECOND, o.order_purchase_timestamp, o.order_delivered_customer_date) END AS delivery_seconds,
       CASE WHEN o.order_status = 'delivered'
                 AND o.order_delivered_customer_date >= o.order_purchase_timestamp
                 AND DATE(o.order_estimated_delivery_date) >= DATE(o.order_purchase_timestamp)
            THEN DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) END AS days_vs_estimate
FROM raw_orders AS o JOIN quality_order_flags AS q USING (source_row);

-- export: 03_review_selection_profile
SELECT review_score, COUNT(*) AS selected_orders,
       SUM(review_rows > 1) AS multiple_review_orders,
       SUM(same_answer_rows > 1) AS selected_answer_tie_orders,
       SUM(has_comment_message = 0) AS orders_without_review_message
FROM clean_order_reviews GROUP BY review_score ORDER BY review_score;

-- export: 03_category_mapping_profile
SELECT category_mapping_status, COUNT(DISTINCT p.product_id) AS products,
       COUNT(i.order_item_id) AS item_rows, COALESCE(SUM(i.price), 0) AS merchandise_amount
FROM clean_product_categories AS p LEFT JOIN raw_order_items AS i USING (product_id)
GROUP BY category_mapping_status ORDER BY category_mapping_status;

-- export: 03_untranslated_categories
SELECT product_category_name, COUNT(DISTINCT p.product_id) AS products,
       COUNT(i.order_item_id) AS item_rows
FROM clean_product_categories AS p LEFT JOIN raw_order_items AS i USING (product_id)
WHERE category_mapping_status = 'missing_translation'
GROUP BY product_category_name ORDER BY product_category_name;

-- export: 03_timing_eligibility
SELECT order_status, COUNT(*) AS orders,
       COUNT(approval_seconds) AS approval_eligible,
       COUNT(preparation_seconds) AS preparation_eligible,
       COUNT(transit_seconds) AS transit_eligible,
       COUNT(delivery_seconds) AS delivery_eligible,
       COUNT(days_vs_estimate) AS estimate_eligible,
       SUM(days_vs_estimate > 0) AS late_by_day,
       SUM(IF(days_vs_estimate IS NOT NULL, after_estimate_timestamp, NULL)) AS late_by_timestamp
FROM clean_order_timing GROUP BY order_status ORDER BY orders DESC, order_status;

-- 每项断言输出实际与预期值，执行脚本仅在全部相等后导出 CSV。
-- export: 03_cleaning_validation
SELECT 'timing_order_rows' AS check_name, (SELECT COUNT(*) FROM clean_order_timing) AS observed,
       (SELECT COUNT(*) FROM raw_orders) AS expected
UNION ALL SELECT 'timing_unique_order_ids', COUNT(DISTINCT order_id), COUNT(*) FROM clean_order_timing
UNION ALL SELECT 'category_product_rows', (SELECT COUNT(*) FROM clean_product_categories), (SELECT COUNT(*) FROM raw_products)
UNION ALL SELECT 'category_unique_product_ids', COUNT(DISTINCT product_id), COUNT(*) FROM clean_product_categories
UNION ALL SELECT 'review_unique_orders', COUNT(DISTINCT order_id), COUNT(*) FROM clean_order_reviews
UNION ALL SELECT 'matched_reviewed_order_count', (SELECT COUNT(*) FROM clean_order_reviews),
       (SELECT COUNT(DISTINCT r.order_id) FROM raw_order_reviews AS r JOIN raw_orders AS o USING (order_id))
UNION ALL SELECT 'review_not_latest_answer', COUNT(*), 0
       FROM clean_order_reviews AS c
       WHERE EXISTS (SELECT 1 FROM raw_order_reviews AS r WHERE r.order_id = c.order_id
                     AND (r.review_answer_timestamp > c.review_answer_timestamp
                       OR (c.review_answer_timestamp IS NULL AND r.review_answer_timestamp IS NOT NULL)))
UNION ALL SELECT 'selected_score_outside_1_to_5', COUNT(*), 0 FROM clean_order_reviews WHERE review_score NOT BETWEEN 1 AND 5
UNION ALL SELECT 'categories_without_label', COUNT(*), 0 FROM clean_product_categories WHERE category_label IS NULL
UNION ALL SELECT 'negative_exported_duration', COUNT(*), 0 FROM clean_order_timing
       WHERE approval_seconds < 0 OR preparation_seconds < 0 OR transit_seconds < 0 OR delivery_seconds < 0
UNION ALL SELECT 'delivered_metrics_for_other_status', COUNT(*), 0 FROM clean_order_timing
       WHERE order_status <> 'delivered' AND (delivery_seconds IS NOT NULL OR transit_seconds IS NOT NULL OR days_vs_estimate IS NOT NULL)
UNION ALL SELECT 'days_vs_estimate_without_delivery', COUNT(*), 0 FROM clean_order_timing
       WHERE days_vs_estimate IS NOT NULL AND delivery_seconds IS NULL
UNION ALL SELECT 'item_count_after_category_join', COUNT(*), (SELECT COUNT(*) FROM raw_order_items)
       FROM raw_order_items LEFT JOIN clean_product_categories USING (product_id)
UNION ALL SELECT 'item_price_cents_after_category_join',
       CAST(100 * SUM(price) AS SIGNED), (SELECT CAST(100 * SUM(price) AS SIGNED) FROM raw_order_items)
       FROM raw_order_items LEFT JOIN clean_product_categories USING (product_id);

-- export: clean_order_reviews
SELECT * FROM clean_order_reviews ORDER BY order_id;

-- export: clean_product_categories
SELECT * FROM clean_product_categories ORDER BY product_id;

-- export: clean_order_timing
SELECT * FROM clean_order_timing ORDER BY order_id;

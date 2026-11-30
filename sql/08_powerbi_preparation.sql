-- 仅依赖阶段 4 导出的订单与明细，保留全期订单和原口径。
-- 路线按一单的全部商品明细判断，未知州优先单列。
CREATE OR REPLACE VIEW bi_order_source AS
WITH routes AS (
    SELECT order_id,
           CASE WHEN COUNT(is_cross_state_item) < COUNT(*) THEN 'unknown_state'
                WHEN MIN(is_cross_state_item) = 1 THEN 'all_cross_state'
                WHEN MAX(is_cross_state_item) = 0 THEN 'all_same_state'
                ELSE 'mixed' END AS route_group
    FROM item_analysis GROUP BY order_id
), derived AS (
SELECT o.*,
       ROUND(CAST(o.delivery_seconds AS DECIMAL(24,10)) / 86400, 10) AS delivery_days,
       CASE WHEN DATE(o.order_estimated_delivery_date) >= o.purchase_date
            THEN DATEDIFF(o.order_estimated_delivery_date, o.purchase_date) END AS promised_calendar_days,
       CASE WHEN o.delivery_valid
            THEN DATEDIFF(o.order_delivered_customer_date, o.purchase_date) END AS actual_calendar_days,
       ROUND(CAST(o.approval_seconds AS DECIMAL(24,10)) / 86400, 10) AS approval_days,
       ROUND(CAST(o.preparation_seconds AS DECIMAL(24,10)) / 86400, 10) AS preparation_days,
       ROUND(CAST(o.transit_seconds AS DECIMAL(24,10)) / 86400, 10) AS transit_days,
       -o.days_vs_estimate AS delivery_buffer_days,
       CASE WHEN o.promise_valid THEN IF(o.is_late, 'late', 'on_time') END AS promise_group,
       CASE WHEN NOT o.promise_valid THEN NULL
            WHEN o.days_vs_estimate <= 0 THEN 0 WHEN o.days_vs_estimate <= 3 THEN 1
            WHEN o.days_vs_estimate <= 7 THEN 2 WHEN o.days_vs_estimate <= 14 THEN 3
            ELSE 4 END AS delay_band,
       CASE WHEN o.review_score BETWEEN 1 AND 5 THEN o.review_score BETWEEN 1 AND 2 END AS is_bad_review,
       CASE WHEN o.review_score BETWEEN 1 AND 5 THEN o.review_score BETWEEN 4 AND 5 END AS is_good_review,
       COALESCE(r.route_group, 'no_items') AS route_group
FROM order_analysis AS o LEFT JOIN routes AS r USING (order_id)
)
SELECT derived.*, ELT(delay_band + 1, 'on_time', 'late_1_to_3', 'late_4_to_7', 'late_8_to_14', 'late_15_plus') AS delay_group
FROM derived;

-- export: 08_powerbi_validation
SELECT 'order_rows_preserved' AS check_name, (SELECT COUNT(*) FROM bi_order_source) AS observed,
       (SELECT COUNT(*) FROM order_analysis) AS expected
UNION ALL SELECT 'unique_order_ids', COUNT(DISTINCT order_id), COUNT(*) FROM bi_order_source
UNION ALL SELECT 'unique_item_keys', COUNT(DISTINCT order_id, order_item_id), COUNT(*) FROM item_analysis
UNION ALL SELECT 'unmatched_item_orders', COUNT(*), 0 FROM item_analysis AS i LEFT JOIN bi_order_source AS o USING (order_id)
WHERE o.order_id IS NULL
UNION ALL SELECT 'main_window_orders', (SELECT SUM(in_main_window) FROM bi_order_source),
       (SELECT SUM(in_main_window) FROM order_analysis)
UNION ALL SELECT 'merchandise_cents_preserved', (SELECT CAST(SUM(100 * merchandise_amount) AS SIGNED) FROM bi_order_source),
       (SELECT CAST(SUM(100 * price) AS SIGNED) FROM item_analysis)
UNION ALL SELECT 'delivery_days_valid_orders', COUNT(delivery_days), SUM(delivery_valid) FROM bi_order_source
UNION ALL SELECT 'actual_calendar_valid_orders', COUNT(actual_calendar_days), SUM(delivery_valid) FROM bi_order_source
UNION ALL SELECT 'duration_null_or_value_mismatch', COUNT(*), 0 FROM bi_order_source
WHERE (delivery_days IS NULL) <> (delivery_seconds IS NULL) OR ABS(delivery_days * 86400 - delivery_seconds) > 0.001
   OR (approval_days IS NULL) <> (approval_seconds IS NULL) OR ABS(approval_days * 86400 - approval_seconds) > 0.001
   OR (preparation_days IS NULL) <> (preparation_seconds IS NULL) OR ABS(preparation_days * 86400 - preparation_seconds) > 0.001
   OR (transit_days IS NULL) <> (transit_seconds IS NULL) OR ABS(transit_days * 86400 - transit_seconds) > 0.001
UNION ALL SELECT 'calendar_buffer_mismatch', COUNT(*), 0 FROM bi_order_source
WHERE (delivery_buffer_days IS NOT NULL) <> promise_valid OR (promise_valid AND
      (NOT (delivery_buffer_days <=> promised_calendar_days - actual_calendar_days)
       OR (delivery_buffer_days < 0) <> is_late))
UNION ALL SELECT 'promise_group_ineligible_rows', COUNT(*), 0 FROM bi_order_source
WHERE NOT promise_valid AND (delay_band IS NOT NULL OR delay_group IS NOT NULL OR promise_group IS NOT NULL)
UNION ALL SELECT 'unknown_delay_or_promise_group', COUNT(*), 0 FROM bi_order_source
WHERE promise_valid AND (delay_band IS NULL OR delay_group IS NULL OR promise_group IS NULL
      OR (delay_band > 0) <> is_late OR (promise_group = 'late') <> is_late)
UNION ALL SELECT 'same_day_is_on_time', COUNT(*), 0 FROM bi_order_source
WHERE days_vs_estimate = 0 AND (is_late <> 0 OR delay_band <> 0 OR delivery_buffer_days <> 0)
UNION ALL SELECT 'review_flags_blank_or_invalid', COUNT(*), 0 FROM bi_order_source
WHERE (is_bad_review IS NULL) <> (review_score IS NULL) OR (is_good_review IS NULL) <> (review_score IS NULL)
   OR (is_bad_review + is_good_review) > 1
UNION ALL SELECT 'route_missing_or_no_items_mismatch', COUNT(*), 0 FROM bi_order_source
WHERE route_group IS NULL OR (route_group = 'no_items') <> (item_count = 0);

-- 问题：明细重算能否复现经营、履约及体验卡片？分别按全期与主窗口统计。
-- export: 08_powerbi_reference
WITH scopes AS (
    SELECT 'full_period' AS period_scope, o.* FROM bi_order_source AS o
    UNION ALL SELECT 'main_window', o.* FROM bi_order_source AS o WHERE in_main_window
), metrics AS (
    SELECT period_scope, COUNT(*) AS orders, SUM(is_business_order) AS business_orders,
           COUNT(DISTINCT IF(is_business_order, customer_unique_id, NULL)) AS buying_customers,
           SUM(IF(is_business_order, merchandise_amount, 0)) AS merchandise_amount,
           SUM(is_delivered) AS delivered_orders, COUNT(delivery_days) AS valid_delivery,
           SUM(promise_valid) AS valid_promise, COUNT(IF(is_late = 1, 1, NULL)) AS late_orders,
           ROUND(AVG(delivery_days), 6) AS mean_delivery_days, SUM(all_stages_valid) AS common_stage_orders,
           SUM(delivery_days >= 30) AS deliveries_at_least_30_days,
           COUNT(is_bad_review) AS rated_orders, SUM(is_bad_review) AS bad_orders, SUM(is_good_review) AS good_orders
    FROM scopes GROUP BY period_scope
), ranked AS (
    SELECT period_scope, delivery_days,
           ROW_NUMBER() OVER (PARTITION BY period_scope ORDER BY delivery_seconds, order_id) AS duration_rank,
           COUNT(*) OVER (PARTITION BY period_scope) AS sample_size
    FROM scopes WHERE delivery_valid
)
SELECT m.*, ROUND(100 * delivered_orders / orders, 4) AS delivered_pct,
       ROUND(100 * late_orders / NULLIF(valid_promise, 0), 4) AS late_pct,
       ROUND(r.delivery_days, 6) AS p90_delivery_days,
       ROUND(100 * bad_orders / NULLIF(rated_orders, 0), 4) AS bad_pct
FROM metrics AS m LEFT JOIN ranked AS r
     ON r.period_scope = m.period_scope AND r.duration_rank = CEIL(0.9 * r.sample_size)
ORDER BY period_scope;

-- export: 08_powerbi_route_check
SELECT route_group, COUNT(*) AS orders, SUM(promise_valid) AS valid_promise,
       COUNT(IF(is_late = 1, 1, NULL)) AS late_orders
FROM bi_order_source WHERE in_main_window GROUP BY route_group ORDER BY route_group;

-- 仅深化已识别的峰值队列，保持客户州和路线组相同，比较相邻月份的承诺与长尾。
-- export: 08_peak_route_diagnostic
WITH comparison AS (
    SELECT purchase_month, customer_state, route_group, is_late, promised_calendar_days,
           actual_calendar_days, delivery_buffer_days, delivery_days,
           ROW_NUMBER() OVER (PARTITION BY purchase_month, customer_state, route_group
                              ORDER BY delivery_seconds, order_id) AS duration_rank,
           COUNT(*) OVER (PARTITION BY purchase_month, customer_state, route_group) AS sample_size
    FROM bi_order_source WHERE in_main_window AND promise_valid
      AND purchase_month >= '2018-02-01' AND purchase_month < '2018-05-01'
      AND customer_state IN ('MG', 'RJ', 'SP') AND route_group IN ('all_same_state', 'all_cross_state')
)
SELECT purchase_month, customer_state, route_group, COUNT(*) AS valid_orders, SUM(is_late) AS late_orders,
       ROUND(100 * AVG(is_late), 4) AS late_pct,
       ROUND(AVG(promised_calendar_days), 3) AS promised_calendar_days_avg,
       ROUND(AVG(actual_calendar_days), 3) AS actual_calendar_days_avg,
       ROUND(AVG(delivery_buffer_days), 3) AS buffer_days_avg,
       MAX(CASE WHEN duration_rank = CEIL(0.9 * sample_size) THEN ROUND(delivery_days, 3) END) AS p90_days
FROM comparison GROUP BY purchase_month, customer_state, route_group
ORDER BY customer_state, route_group, purchase_month;

-- export: order_analysis_bi
SELECT * FROM bi_order_source ORDER BY order_id;

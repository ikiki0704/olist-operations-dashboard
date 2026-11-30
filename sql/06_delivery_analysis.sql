-- 履约按购买队列。送达率使用全部状态；有有效购买到签收时长、有效承诺比较的订单各用其分母。
-- 问题：送达与有效时长覆盖如何？均值、中位数和尾部同时报告。
-- 中位数取中央秩的均值，P75/P90/P95 取向上取整秩，均使用原始秒数排序。
-- export: 06_delivery_summary
WITH scopes AS (
    SELECT 'full_period' AS window_scope, o.* FROM order_analysis AS o
    UNION ALL SELECT 'main_window', o.* FROM order_analysis AS o WHERE in_main_window
), counts AS (
    SELECT window_scope, COUNT(*) AS all_status_orders, SUM(is_delivered) AS delivered_orders,
           SUM(delivery_valid) AS delivery_valid_orders, SUM(promise_valid) AS promise_valid_orders,
           COUNT(CASE WHEN is_late = 1 THEN 1 END) AS late_orders
    FROM scopes GROUP BY window_scope
), ranked AS (
    SELECT window_scope, delivery_seconds,
           ROW_NUMBER() OVER (PARTITION BY window_scope ORDER BY delivery_seconds, order_id) AS duration_rank,
           COUNT(*) OVER (PARTITION BY window_scope) AS valid_orders
    FROM scopes WHERE delivery_valid
), durations AS (
    SELECT window_scope, AVG(delivery_seconds) AS mean_seconds,
           AVG(CASE WHEN duration_rank IN (FLOOR((valid_orders + 1) / 2), CEIL((valid_orders + 1) / 2))
               THEN delivery_seconds END) AS median_seconds,
           MAX(CASE WHEN duration_rank = CEIL(0.75 * valid_orders) THEN delivery_seconds END) AS p75_seconds,
           MAX(CASE WHEN duration_rank = CEIL(0.90 * valid_orders) THEN delivery_seconds END) AS p90_seconds,
           MAX(CASE WHEN duration_rank = CEIL(0.95 * valid_orders) THEN delivery_seconds END) AS p95_seconds
    FROM ranked GROUP BY window_scope
)
SELECT c.*, ROUND(100 * delivered_orders / NULLIF(all_status_orders, 0), 4) AS delivery_pct,
       ROUND(100 * late_orders / NULLIF(promise_valid_orders, 0), 4) AS late_pct,
       ROUND(mean_seconds / 86400, 3) AS mean_days, ROUND(median_seconds / 86400, 3) AS median_days,
       ROUND(p75_seconds / 86400, 3) AS p75_days, ROUND(p90_seconds / 86400, 3) AS p90_days,
       ROUND(p95_seconds / 86400, 3) AS p95_days
FROM counts AS c LEFT JOIN durations USING (window_scope) ORDER BY window_scope;

CREATE OR REPLACE VIEW analysis_delivery_monthly AS
SELECT purchase_month, MAX(purchase_month_partial) AS partial_month, COUNT(*) AS all_status_orders,
       SUM(is_delivered) AS delivered_orders, SUM(delivery_valid) AS delivery_valid_orders,
       SUM(promise_valid) AS promise_valid_orders, COUNT(CASE WHEN is_late = 1 THEN 1 END) AS late_orders,
       AVG(delivery_seconds) / 86400 AS mean_days,
       AVG(IF(promise_valid, DATEDIFF(order_estimated_delivery_date, purchase_date), NULL)) AS mean_promised_calendar_days,
       AVG(IF(promise_valid, DATEDIFF(order_delivered_customer_date, purchase_date), NULL)) AS mean_actual_calendar_days,
       AVG(days_vs_estimate) AS mean_days_vs_estimate
FROM order_analysis WHERE in_main_window GROUP BY purchase_month;

-- 问题：峰值何时出现，实际和承诺用时如何变化？均按购买月展示并保留各分母。
-- export: 06_delivery_monthly
WITH ranked AS (
    SELECT purchase_month, delivery_seconds,
           ROW_NUMBER() OVER (PARTITION BY purchase_month ORDER BY delivery_seconds, order_id) AS duration_rank,
           COUNT(*) OVER (PARTITION BY purchase_month) AS duration_count
    FROM order_analysis WHERE in_main_window AND delivery_valid
), p90 AS (
    SELECT purchase_month, ROUND(delivery_seconds / 86400, 3) AS p90_days
    FROM ranked WHERE duration_rank = CEIL(0.90 * duration_count)
)
SELECT m.*, ROUND(100 * late_orders / NULLIF(promise_valid_orders, 0), 4) AS late_pct,
       ROUND(100 * delivered_orders / NULLIF(all_status_orders, 0), 4) AS delivery_pct,
       ROUND(100 * late_orders / NULLIF(SUM(late_orders) OVER (), 0), 4) AS contribution_pct, p90.p90_days
FROM analysis_delivery_monthly AS m LEFT JOIN p90 USING (purchase_month) ORDER BY purchase_month;

-- 问题：确认、发货准备、运输各占多少？先列独立有效样本，再在共同样本做可加总的耗时构成。
-- export: 06_stage_composition
WITH delivered AS (
    SELECT 'all_delivered' AS delivery_group, o.* FROM order_analysis AS o WHERE in_main_window AND is_delivered
    UNION ALL
    SELECT IF(is_late, 'late', 'on_time'), o.* FROM order_analysis AS o WHERE in_main_window AND promise_valid
), stages AS (
    SELECT delivery_group, 1 AS stage_number, 'approval' AS stage_name, approval_seconds AS stage_seconds,
           all_stages_valid, delivery_seconds FROM delivered
    UNION ALL SELECT delivery_group, 2, 'preparation', preparation_seconds, all_stages_valid, delivery_seconds FROM delivered
    UNION ALL SELECT delivery_group, 3, 'transit', transit_seconds, all_stages_valid, delivery_seconds FROM delivered
)
SELECT delivery_group, stage_number, stage_name, COUNT(*) AS cohort_orders, COUNT(stage_seconds) AS stage_valid_orders,
       ROUND(AVG(stage_seconds) / 86400, 3) AS independent_mean_days,
       SUM(all_stages_valid) AS common_valid_orders,
       ROUND(AVG(IF(all_stages_valid, stage_seconds, NULL)) / 86400, 3) AS common_mean_days,
       ROUND(100 * SUM(IF(all_stages_valid, stage_seconds, 0)) /
           NULLIF(SUM(IF(all_stages_valid, delivery_seconds, 0)), 0), 4) AS common_duration_share_pct
FROM stages GROUP BY delivery_group, stage_number, stage_name ORDER BY delivery_group, stage_number;

-- 问题：客户州的延迟量、率与贡献如何？州互斥，各州贡献分母是主窗整体延迟量。
-- export: 06_delivery_by_state
WITH states AS (
    SELECT customer_state, COUNT(*) AS all_status_orders, SUM(is_delivered) AS delivered_orders,
           SUM(delivery_valid) AS delivery_valid_orders, SUM(promise_valid) AS promise_valid_orders,
           COUNT(CASE WHEN is_late = 1 THEN 1 END) AS late_orders, AVG(delivery_seconds) / 86400 AS mean_days
    FROM order_analysis WHERE in_main_window GROUP BY customer_state
)
SELECT states.*, ROUND(100 * late_orders / NULLIF(promise_valid_orders, 0), 4) AS late_pct,
       ROUND(100 * late_orders / NULLIF(SUM(late_orders) OVER (), 0), 4) AS contribution_pct
FROM states ORDER BY late_orders DESC, customer_state;

-- 问题：商家到客户跨州与履约有何关系？按一单一路线分类，混合单单列。
-- export: 06_delivery_by_route
WITH routes AS (
    SELECT COALESCE(r.route_group, 'no_items') AS route_group, COUNT(*) AS all_status_orders,
           SUM(o.is_delivered) AS delivered_orders, SUM(o.promise_valid) AS promise_valid_orders,
           COUNT(CASE WHEN o.is_late = 1 THEN 1 END) AS late_orders, COUNT(o.delivery_seconds) AS delivery_valid_orders,
           AVG(o.delivery_seconds) / 86400 AS mean_days,
           AVG(IF(o.promise_valid, DATEDIFF(o.order_estimated_delivery_date, o.purchase_date), NULL)) AS mean_promised_calendar_days
    FROM order_analysis AS o LEFT JOIN analysis_order_routes AS r USING (order_id)
    WHERE o.in_main_window GROUP BY COALESCE(r.route_group, 'no_items')
)
SELECT routes.*, ROUND(100 * late_orders / NULLIF(promise_valid_orders, 0), 4) AS late_pct,
       ROUND(100 * late_orders / NULLIF(SUM(late_orders) OVER (), 0), 4) AS contribution_pct
FROM routes ORDER BY late_orders DESC, route_group;

-- 问题：跨州差异是否只由目标州构成驱动？在同一客户州内比较纯同州和纯跨州。
-- export: 06_state_route_comparison
SELECT o.customer_state, r.route_group, COUNT(*) AS promise_valid_orders, SUM(o.is_late) AS late_orders,
       ROUND(100 * AVG(o.is_late), 4) AS late_pct, ROUND(AVG(o.delivery_seconds) / 86400, 3) AS mean_days,
       ROUND(AVG(DATEDIFF(o.order_estimated_delivery_date, o.purchase_date)), 3) AS mean_promised_calendar_days
FROM order_analysis AS o JOIN analysis_order_routes AS r USING (order_id)
WHERE o.in_main_window AND o.promise_valid AND r.route_group IN ('all_same_state', 'all_cross_state')
GROUP BY o.customer_state, r.route_group ORDER BY o.customer_state, r.route_group;

-- 问题：哪些品类或商家覆盖较多延迟订单？先在组内去重，保留规模，贡献分母使用全平台延迟单。
-- 同笔订单可归属多组，组间贡献不可直接相加，商家结果为订单共现。
-- export: 06_delivery_by_category_seller
WITH membership AS (
    SELECT DISTINCT 'category' AS dimension, category_label AS segment, order_id
    FROM item_analysis WHERE in_main_window AND order_promise_valid
    UNION ALL
    SELECT DISTINCT 'seller', seller_id, order_id FROM item_analysis WHERE in_main_window AND order_promise_valid
), segment_counts AS (
    SELECT m.dimension, m.segment, COUNT(*) AS promise_valid_orders, SUM(o.is_late) AS late_orders
    FROM membership AS m JOIN order_analysis AS o USING (order_id)
    GROUP BY m.dimension, m.segment
), total AS (
    SELECT SUM(is_late) AS platform_late_orders FROM order_analysis WHERE in_main_window AND promise_valid
)
SELECT g.*, ROUND(100 * late_orders / NULLIF(promise_valid_orders, 0), 4) AS late_pct,
       ROUND(100 * late_orders / NULLIF(platform_late_orders, 0), 4) AS contribution_pct,
       promise_valid_orders >= 100 AS at_least_100_eligible
FROM segment_counts AS g CROSS JOIN total ORDER BY dimension, late_orders DESC, promise_valid_orders DESC, segment;

-- 根据实测延迟率选主窗中完整且分母至少 100 的峰值月，后续比较相邻月份。
CREATE OR REPLACE VIEW analysis_delivery_peak_month AS
SELECT purchase_month
FROM analysis_delivery_monthly
WHERE partial_month = 0 AND promise_valid_orders >= 100
ORDER BY late_orders / promise_valid_orders DESC, purchase_month LIMIT 1;

-- 问题：峰值月相邻月份的异常体现在哪个阶段？三段构成使用共同有效样本，同时查看承诺日长度。
-- export: 06_peak_month_stage_check
SELECT m.purchase_month, m.promise_valid_orders, m.late_orders,
       ROUND(100 * m.late_orders / m.promise_valid_orders, 4) AS late_pct,
       ROUND(m.mean_promised_calendar_days, 3) AS mean_promised_calendar_days,
       ROUND(m.mean_actual_calendar_days, 3) AS mean_actual_calendar_days,
       COUNT(*) AS common_valid_orders,
       ROUND(AVG(o.approval_seconds) / 86400, 3) AS common_approval_days,
       ROUND(AVG(o.preparation_seconds) / 86400, 3) AS common_preparation_days,
       ROUND(AVG(o.transit_seconds) / 86400, 3) AS common_transit_days
FROM analysis_delivery_peak_month AS p
JOIN analysis_delivery_monthly AS m ON m.purchase_month BETWEEN p.purchase_month - INTERVAL 1 MONTH
    AND p.purchase_month + INTERVAL 1 MONTH
JOIN order_analysis AS o ON o.purchase_month = m.purchase_month AND o.all_stages_valid
GROUP BY m.purchase_month, m.promise_valid_orders, m.late_orders, m.mean_promised_calendar_days, m.mean_actual_calendar_days
ORDER BY m.purchase_month;

-- 问题：增长的延迟量是否集中于高量客户州？在峰值月与上月按州对比率和量。
-- export: 06_peak_month_state_check
WITH state_month AS (
    SELECT o.customer_state, o.purchase_month, COUNT(*) AS promise_valid_orders, SUM(o.is_late) AS late_orders
    FROM analysis_delivery_peak_month AS p
    JOIN order_analysis AS o ON o.purchase_month IN (p.purchase_month, p.purchase_month - INTERVAL 1 MONTH)
    WHERE o.promise_valid GROUP BY o.customer_state, o.purchase_month
)
SELECT c.customer_state, c.purchase_month, b.promise_valid_orders AS prior_promise_valid,
       c.promise_valid_orders AS current_promise_valid, b.late_orders AS prior_late_orders,
       c.late_orders AS current_late_orders, c.late_orders - COALESCE(b.late_orders, 0) AS late_order_delta,
       ROUND(100 * b.late_orders / NULLIF(b.promise_valid_orders, 0), 4) AS prior_late_pct,
       ROUND(100 * c.late_orders / NULLIF(c.promise_valid_orders, 0), 4) AS current_late_pct
FROM analysis_delivery_peak_month AS p
JOIN state_month AS c ON c.purchase_month = p.purchase_month
LEFT JOIN state_month AS b ON b.customer_state = c.customer_state AND b.purchase_month = p.purchase_month - INTERVAL 1 MONTH
ORDER BY late_order_delta DESC, c.customer_state;

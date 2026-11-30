-- 订单代表评分为最后一次作答。评分分组以 1–2 分为差评，4–5 分为好评。
-- 主分析保留合法评分，后续单列剔除时间可疑代表评价的敏感性结果。
-- export: 07_rating_summary
WITH scopes AS (
    SELECT 'full_period' AS window_scope, o.* FROM order_analysis AS o
    UNION ALL SELECT 'main_window', o.* FROM order_analysis AS o WHERE in_main_window
    UNION ALL SELECT 'main_window_delivered', o.* FROM order_analysis AS o WHERE in_main_window AND is_delivered
)
SELECT window_scope, COUNT(*) AS orders, COUNT(review_score) AS rated_orders,
       ROUND(100 * COUNT(review_score) / COUNT(*), 4) AS review_coverage_pct,
       ROUND(AVG(review_score), 4) AS average_score,
       SUM(review_score BETWEEN 4 AND 5) AS good_orders, SUM(review_score BETWEEN 1 AND 2) AS bad_orders,
       ROUND(100 * AVG(review_score BETWEEN 4 AND 5), 4) AS good_pct,
       ROUND(100 * AVG(review_score BETWEEN 1 AND 2), 4) AS bad_pct
FROM scopes GROUP BY window_scope ORDER BY window_scope;

-- 问题：均分是否掩盖评价分布？分布分母为主窗全部有有效评分的订单。
-- export: 07_score_distribution
SELECT review_score, COUNT(*) AS rated_orders, ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 4) AS rated_share_pct
FROM order_analysis WHERE in_main_window AND review_score IS NOT NULL GROUP BY review_score ORDER BY review_score;

-- 问题：评价先于购买是日期精度差异还是实际时间逆序？区分原始评价与代表评价。
-- 创建字段多为午夜，统一比较自然日。实际作答按时间戳比较。标记可能重叠。
-- export: 07_review_time_audit
WITH raw_flags AS (
    SELECT 'raw_review' AS review_grain, o.in_main_window, o.is_delivered, r.order_id,
           DATE(r.review_creation_date) < o.purchase_date AS created_before_purchase_day,
           r.review_answer_timestamp < o.order_purchase_timestamp AS answered_before_purchase,
           r.review_answer_timestamp < r.review_creation_date AS answered_before_creation,
           DATE(r.review_creation_date) = o.purchase_date AND r.review_creation_date < o.order_purchase_timestamp
               AS same_day_creation_precedes_clock,
           TIME(r.review_creation_date) <> '00:00:00' AS creation_non_midnight
    FROM raw_order_reviews AS r JOIN order_analysis AS o USING (order_id)
    UNION ALL
    SELECT 'representative', in_main_window, is_delivered, order_id,
           review_created_before_purchase_day, review_answered_before_purchase, review_answered_before_creation,
           DATE(review_creation_date) = purchase_date AND review_creation_date < order_purchase_timestamp,
           TIME(review_creation_date) <> '00:00:00'
    FROM order_analysis WHERE review_id IS NOT NULL
), scopes AS (
    SELECT 'full_period' AS window_scope, f.* FROM raw_flags AS f
    UNION ALL SELECT 'main_window', f.* FROM raw_flags AS f WHERE in_main_window
    UNION ALL SELECT 'main_window_delivered', f.* FROM raw_flags AS f WHERE in_main_window AND is_delivered
)
SELECT window_scope, review_grain, COUNT(*) AS review_rows, COUNT(DISTINCT order_id) AS reviewed_orders,
       SUM(created_before_purchase_day) AS created_before_purchase_day_rows,
       SUM(answered_before_purchase) AS answered_before_purchase_rows,
       SUM(answered_before_creation) AS answered_before_creation_rows,
       SUM(same_day_creation_precedes_clock) AS same_day_creation_precedes_clock_rows,
       SUM(creation_non_midnight) AS creation_non_midnight_rows,
       COUNT(DISTINCT IF(created_before_purchase_day OR answered_before_purchase OR answered_before_creation, order_id, NULL))
           AS suspect_reviewed_orders
FROM scopes GROUP BY window_scope, review_grain ORDER BY window_scope, review_grain;

-- 问题：剔除时间可疑的代表评价是否改变覆盖与好差评结论？分母中的订单池固定。
-- export: 07_review_time_sensitivity
WITH scopes AS (
    SELECT 'full_period' AS sample_group, o.* FROM order_analysis AS o
    UNION ALL SELECT 'main_window', o.* FROM order_analysis AS o WHERE in_main_window
    UNION ALL SELECT IF(is_late, 'main_late', 'main_on_time'), o.*
    FROM order_analysis AS o WHERE in_main_window AND promise_valid
)
SELECT sample_group, COUNT(*) AS orders, COUNT(review_score) AS rated_orders,
       COUNT(IF(review_timing_suspect = 0, review_score, NULL)) AS clean_rated_orders,
       COUNT(IF(review_timing_suspect = 1, review_score, NULL)) AS suspect_rated_orders,
       ROUND(100 * COUNT(review_score) / COUNT(*), 4) AS coverage_pct,
       ROUND(100 * COUNT(IF(review_timing_suspect = 0, review_score, NULL)) / COUNT(*), 4) AS clean_coverage_pct,
       ROUND(AVG(review_score), 4) AS average_score,
       ROUND(AVG(IF(review_timing_suspect = 0, review_score, NULL)), 4) AS clean_average_score,
       ROUND(100 * AVG(review_score BETWEEN 4 AND 5), 4) AS good_pct,
       ROUND(100 * AVG(IF(review_timing_suspect = 0, review_score BETWEEN 4 AND 5, NULL)), 4) AS clean_good_pct,
       ROUND(100 * AVG(review_score BETWEEN 1 AND 2), 4) AS bad_pct,
       ROUND(100 * AVG(IF(review_timing_suspect = 0, review_score BETWEEN 1 AND 2, NULL)), 4) AS clean_bad_pct
FROM scopes GROUP BY sample_group ORDER BY sample_group;

-- 问题：准时与延迟是否有评价差异？固定有效承诺样本，评分分母另列。
-- export: 07_rating_by_promise
SELECT IF(is_late, 'late', 'on_time') AS promise_group, COUNT(*) AS promise_valid_orders,
       COUNT(review_score) AS rated_orders, ROUND(100 * COUNT(review_score) / COUNT(*), 4) AS review_coverage_pct,
       ROUND(AVG(review_score), 4) AS average_score, SUM(review_score BETWEEN 1 AND 2) AS bad_review_orders,
       ROUND(100 * AVG(review_score BETWEEN 4 AND 5), 4) AS good_pct,
       ROUND(100 * AVG(review_score BETWEEN 1 AND 2), 4) AS bad_pct
FROM order_analysis WHERE in_main_window AND promise_valid
GROUP BY promise_group ORDER BY promise_group;

-- 问题：延迟天数加深时差评是否更集中？自然日差分桶，覆盖和差评各有分母。
-- export: 07_rating_by_delay_days
WITH grouped AS (
    SELECT CASE WHEN days_vs_estimate <= 0 THEN 0 WHEN days_vs_estimate <= 3 THEN 1
                WHEN days_vs_estimate <= 7 THEN 2 WHEN days_vs_estimate <= 14 THEN 3 ELSE 4 END AS delay_band,
           review_score
    FROM order_analysis WHERE in_main_window AND promise_valid
)
SELECT delay_band, ELT(delay_band + 1, 'on_time', 'late_1_to_3', 'late_4_to_7', 'late_8_to_14', 'late_15_plus') AS delay_group,
       COUNT(*) AS promise_valid_orders, COUNT(review_score) AS rated_orders,
       ROUND(100 * COUNT(review_score) / COUNT(*), 4) AS review_coverage_pct,
       ROUND(AVG(review_score), 4) AS average_score, SUM(review_score BETWEEN 1 AND 2) AS bad_review_orders,
       ROUND(100 * AVG(review_score BETWEEN 1 AND 2), 4) AS bad_pct
FROM grouped GROUP BY delay_band ORDER BY delay_band;

-- 问题：哪些州同时有经营规模、超期与差评？展示所有状态评分覆盖及有效承诺样本的对比。
-- export: 07_state_experience
WITH state_totals AS (
    SELECT customer_state, COUNT(*) AS all_status_orders, SUM(is_business_order) AS business_orders,
           SUM(IF(is_business_order, merchandise_amount, NULL)) AS merchandise_amount,
           COUNT(review_score) AS rated_orders, ROUND(AVG(review_score), 4) AS average_score,
           SUM(review_score BETWEEN 1 AND 2) AS bad_review_orders,
           COUNT(CASE WHEN promise_valid THEN 1 END) AS promise_valid_orders,
           COUNT(CASE WHEN is_late = 1 THEN 1 END) AS late_orders,
           COUNT(IF(promise_valid AND is_late = 0, review_score, NULL)) AS on_time_rated,
           COUNT(IF(is_late = 1, review_score, NULL)) AS late_rated,
           ROUND(100 * AVG(IF(promise_valid AND is_late = 0, review_score BETWEEN 1 AND 2, NULL)), 4) AS on_time_bad_pct,
           ROUND(100 * AVG(IF(is_late = 1, review_score BETWEEN 1 AND 2, NULL)), 4) AS late_bad_pct
    FROM order_analysis WHERE in_main_window GROUP BY customer_state
)
SELECT state_totals.*, ROUND(100 * rated_orders / all_status_orders, 4) AS review_coverage_pct,
       ROUND(100 * bad_review_orders / NULLIF(rated_orders, 0), 4) AS overall_bad_pct,
       ROUND(100 * bad_review_orders / NULLIF(SUM(bad_review_orders) OVER (), 0), 4) AS bad_contribution_pct
FROM state_totals ORDER BY bad_review_orders DESC, customer_state;

-- 问题：延迟与差评差异是否集中于单一地区或月份？在同州、同购买月、同路线组内比较。
-- 两侧均至少有 30 条时间可用的代表评分。排除标注覆盖不足的 2017-01。
CREATE OR REPLACE VIEW analysis_feedback_strata AS
WITH strata AS (
    SELECT o.customer_state, o.purchase_month, r.route_group,
           SUM(o.is_late = 1) AS late_rated, SUM(o.is_late = 0) AS on_time_rated,
           SUM(o.is_late = 1 AND o.review_score BETWEEN 1 AND 2) AS late_bad,
           SUM(o.is_late = 0 AND o.review_score BETWEEN 1 AND 2) AS on_time_bad
    FROM order_analysis AS o JOIN analysis_order_routes AS r USING (order_id)
    WHERE o.in_main_window AND NOT o.purchase_month_partial AND o.promise_valid
        AND o.review_score IS NOT NULL AND o.review_timing_suspect = 0
        AND r.route_group IN ('all_cross_state', 'all_same_state')
    GROUP BY o.customer_state, o.purchase_month, r.route_group
)
SELECT * FROM strata WHERE late_rated >= 30 AND on_time_rated >= 30;

-- export: 07_matched_feedback_groups
SELECT s.*, ROUND(100 * late_bad / late_rated, 4) AS late_bad_pct,
       ROUND(100 * on_time_bad / on_time_rated, 4) AS on_time_bad_pct,
       ROUND(100 * (late_bad / late_rated - on_time_bad / on_time_rated), 4) AS bad_gap_pp
FROM analysis_feedback_strata AS s
ORDER BY late_rated DESC, customer_state, purchase_month, route_group;

-- 按保留分组中的延迟评分数对两侧同权重加权，并与全体有效时间评分的覆盖对照。
-- export: 07_matched_feedback_summary
WITH eligible AS (
    SELECT COUNT(IF(is_late = 1, review_score, NULL)) AS eligible_late_rated,
           COUNT(IF(is_late = 0, review_score, NULL)) AS eligible_on_time_rated
    FROM order_analysis
    WHERE in_main_window AND promise_valid AND review_timing_suspect = 0
), matched AS (
    SELECT COUNT(*) AS matched_groups, COUNT(DISTINCT customer_state) AS matched_states,
           SUM(late_rated) AS matched_late_rated, SUM(on_time_rated) AS matched_on_time_rated,
           SUM(late_bad / late_rated > on_time_bad / on_time_rated) AS groups_with_higher_late_bad_pct,
           SUM(late_bad) / NULLIF(SUM(late_rated), 0) AS late_rate,
           SUM(late_rated * on_time_bad / on_time_rated) / NULLIF(SUM(late_rated), 0) AS weighted_on_time_rate
    FROM analysis_feedback_strata
)
SELECT matched_groups, matched_states, groups_with_higher_late_bad_pct,
       eligible_late_rated, matched_late_rated, eligible_on_time_rated, matched_on_time_rated,
       ROUND(100 * late_rate, 4) AS late_bad_pct, ROUND(100 * weighted_on_time_rate, 4) AS standardized_on_time_bad_pct,
       ROUND(100 * (late_rate - weighted_on_time_rate), 4) AS standardized_gap_pp
FROM matched CROSS JOIN eligible;

-- 问题：延迟量最高的三个州里，准时和延迟组的阶段耗时及评分如何共同变化？
-- 三个阶段均有效，阶段比较与评分分别列出样本量。订单评分为整体体验。
-- export: 07_priority_state_stage_experience
WITH priorities AS (
    SELECT customer_state
    FROM order_analysis WHERE in_main_window AND promise_valid
    GROUP BY customer_state ORDER BY SUM(is_late) DESC, customer_state LIMIT 3
)
SELECT o.customer_state, IF(o.is_late, 'late', 'on_time') AS promise_group,
       COUNT(*) AS common_valid_orders, COUNT(o.review_score) AS rated_orders,
       ROUND(AVG(o.approval_seconds) / 86400, 3) AS approval_days,
       ROUND(AVG(o.preparation_seconds) / 86400, 3) AS preparation_days,
       ROUND(AVG(o.transit_seconds) / 86400, 3) AS transit_days,
       ROUND(AVG(o.review_score), 4) AS average_score,
       ROUND(100 * AVG(o.review_score BETWEEN 1 AND 2), 4) AS bad_pct
FROM order_analysis AS o JOIN priorities AS p USING (customer_state)
WHERE o.in_main_window AND o.promise_valid AND o.all_stages_valid
GROUP BY o.customer_state, promise_group ORDER BY o.customer_state, promise_group;

-- 按订单、商品、月份和分层样本交叉验证，报表发布前执行。
-- export: 07_analysis_validation
SELECT 'main_window_months' AS check_name, COUNT(*) AS observed, 20 AS expected FROM analysis_business_monthly
UNION ALL SELECT 'monthly_source_order_count', (SELECT SUM(all_status_orders) FROM analysis_business_monthly),
       (SELECT COUNT(*) FROM order_analysis WHERE in_main_window)
UNION ALL SELECT 'monthly_business_order_count', (SELECT SUM(business_orders) FROM analysis_business_monthly),
       (SELECT SUM(is_business_order) FROM order_analysis WHERE in_main_window)
UNION ALL SELECT 'monthly_item_merchandise_cents',
       (SELECT CAST(100 * SUM(merchandise_amount) AS SIGNED) FROM analysis_business_monthly),
       (SELECT CAST(100 * SUM(price) AS SIGNED) FROM item_analysis WHERE in_main_window AND is_business_order)
UNION ALL SELECT 'monthly_promise_orders', (SELECT SUM(promise_valid_orders) FROM analysis_delivery_monthly),
       (SELECT SUM(promise_valid) FROM order_analysis WHERE in_main_window)
UNION ALL SELECT 'monthly_late_orders', (SELECT SUM(late_orders) FROM analysis_delivery_monthly),
       (SELECT SUM(is_late) FROM order_analysis WHERE in_main_window)
UNION ALL SELECT 'promise_rated_scope', COUNT(review_score),
       (SELECT COUNT(review_score) FROM order_analysis WHERE in_main_window AND is_late IN (0, 1))
FROM order_analysis WHERE in_main_window AND promise_valid
UNION ALL SELECT 'wrong_strata_threshold', COUNT(*), 0 FROM analysis_feedback_strata
WHERE late_rated < 30 OR on_time_rated < 30
UNION ALL SELECT 'route_without_distinct_item_order', COUNT(*), (SELECT COUNT(DISTINCT order_id) FROM item_analysis)
FROM analysis_order_routes
UNION ALL SELECT 'rating_timing_flags_without_review', COUNT(*), 0 FROM order_analysis
WHERE review_id IS NULL AND review_timing_suspect IS NOT NULL;

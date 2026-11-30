-- 经营口径：已送达且有商品明细；按购买时间入窗。金额为商品明细价格之和（BRL）。
SET SESSION div_precision_increment = 12;

-- 问题：主窗口和全期经营规模分别是多少？同一订单池计算金额、人数和两种单价。
-- export: 05_business_summary
WITH scope_orders AS (
    SELECT 'full_period' AS window_scope, o.* FROM order_analysis AS o
    UNION ALL SELECT 'main_window', o.* FROM order_analysis AS o WHERE in_main_window
), totals AS (
    SELECT window_scope, COUNT(*) AS all_status_orders, SUM(is_business_order) AS business_orders,
           COUNT(DISTINCT IF(is_business_order, customer_unique_id, NULL)) AS buying_customers,
           SUM(IF(is_business_order, merchandise_amount, 0)) AS merchandise_amount,
           SUM(IF(is_business_order, freight_amount, NULL)) AS business_freight_amount,
           SUM(IF(is_business_order, payment_amount, NULL)) AS business_payment_amount,
           SUM(is_business_order AND payment_count = 0) AS business_orders_without_payments
    FROM scope_orders GROUP BY window_scope
)
SELECT totals.*, ROUND(merchandise_amount / NULLIF(buying_customers, 0), 2) AS amount_per_customer,
       ROUND(merchandise_amount / NULLIF(business_orders, 0), 2) AS amount_per_order,
       ROUND(business_orders / NULLIF(buying_customers, 0), 4) AS orders_per_customer
FROM totals ORDER BY window_scope;

CREATE OR REPLACE VIEW analysis_business_monthly AS
WITH RECURSIVE months AS (
    SELECT DATE('2017-01-01') AS purchase_month
    UNION ALL SELECT purchase_month + INTERVAL 1 MONTH FROM months WHERE purchase_month < '2018-08-01'
)
SELECT m.purchase_month, m.purchase_month = '2017-01-01' AS partial_month,
       COUNT(o.order_id) AS all_status_orders, COALESCE(SUM(o.is_business_order), 0) AS business_orders,
       COUNT(DISTINCT IF(o.is_business_order, o.customer_unique_id, NULL)) AS buying_customers,
       COALESCE(SUM(IF(o.is_business_order, o.merchandise_amount, 0)), 0) AS merchandise_amount
FROM months AS m LEFT JOIN order_analysis AS o ON o.purchase_month = m.purchase_month
GROUP BY m.purchase_month;

-- 问题：经营指标何时变化？自然月连续环比，首月风险随环比传递到次月。
-- export: 05_business_monthly
WITH monthly AS (
    SELECT m.*, merchandise_amount / NULLIF(business_orders, 0) AS amount_per_order,
           business_orders / NULLIF(buying_customers, 0) AS orders_per_customer
    FROM analysis_business_monthly AS m
)
SELECT monthly.*, LAG(partial_month) OVER month_order AS prior_month_partial,
       merchandise_amount - LAG(merchandise_amount) OVER month_order AS merchandise_delta,
       ROUND(100 * (merchandise_amount / NULLIF(LAG(merchandise_amount) OVER month_order, 0) - 1), 4) AS merchandise_mom_pct,
       ROUND(100 * (business_orders / NULLIF(LAG(business_orders) OVER month_order, 0) - 1), 4) AS orders_mom_pct,
       ROUND(100 * (amount_per_order / NULLIF(LAG(amount_per_order) OVER month_order, 0) - 1), 4) AS amount_per_order_mom_pct
FROM monthly WINDOW month_order AS (ORDER BY purchase_month) ORDER BY purchase_month;

-- 问题：起点月份是否改变增长判断？比较至 2018-08 的端点和 2017/2018 同月累计。
-- export: 05_growth_sensitivity
WITH periods AS (
    SELECT 'jan_start_endpoints' AS comparison, DATE('2017-01-01') AS base_start, DATE('2017-01-01') AS base_end,
           DATE('2018-08-01') AS recent_start, DATE('2018-08-01') AS recent_end
    UNION ALL SELECT 'feb_start_endpoints', '2017-02-01', '2017-02-01', '2018-08-01', '2018-08-01'
    UNION ALL SELECT 'jan_aug_same_months', '2017-01-01', '2017-08-01', '2018-01-01', '2018-08-01'
    UNION ALL SELECT 'feb_aug_same_months', '2017-02-01', '2017-08-01', '2018-02-01', '2018-08-01'
), compared AS (
    SELECT p.comparison,
           SUM(IF(m.purchase_month BETWEEN p.base_start AND p.base_end, m.merchandise_amount, 0)) AS base_amount,
           SUM(IF(m.purchase_month BETWEEN p.recent_start AND p.recent_end, m.merchandise_amount, 0)) AS recent_amount,
           SUM(IF(m.purchase_month BETWEEN p.base_start AND p.base_end, m.business_orders, 0)) AS base_orders,
           SUM(IF(m.purchase_month BETWEEN p.recent_start AND p.recent_end, m.business_orders, 0)) AS recent_orders
    FROM periods AS p CROSS JOIN analysis_business_monthly AS m GROUP BY p.comparison
)
SELECT compared.*, ROUND(100 * (recent_amount / NULLIF(base_amount, 0) - 1), 4) AS amount_change_pct,
       ROUND(100 * (recent_orders / NULLIF(base_orders, 0) - 1), 4) AS order_change_pct
FROM compared ORDER BY comparison;

-- 排除以覆盖不足的 2017-01 为基期，在其余环比中选择金额绝对增量、减量各最大的月份。
CREATE OR REPLACE VIEW analysis_business_anomaly_months AS
WITH ranked AS (
    SELECT c.purchase_month, p.purchase_month AS prior_month,
           c.merchandise_amount - p.merchandise_amount AS merchandise_delta,
           ROW_NUMBER() OVER (
               PARTITION BY c.merchandise_amount > p.merchandise_amount
               ORDER BY ABS(c.merchandise_amount - p.merchandise_amount) DESC, c.purchase_month
           ) AS rank_within_direction
    FROM analysis_business_monthly AS c
    JOIN analysis_business_monthly AS p ON p.purchase_month = c.purchase_month - INTERVAL 1 MONTH
    WHERE p.partial_month = 0 AND p.merchandise_amount > 0 AND c.merchandise_amount <> p.merchandise_amount
)
SELECT purchase_month, prior_month, merchandise_delta
FROM ranked WHERE rank_within_direction = 1;

-- 问题：金额波动由人数、人均订单还是笔单价推动？依次替换三个因素，最后对账。
-- export: 05_anomaly_bridge
WITH monthly AS (
    SELECT m.*, merchandise_amount / NULLIF(business_orders, 0) AS ticket,
           business_orders / NULLIF(buying_customers, 0) AS frequency
    FROM analysis_business_monthly AS m
), bridge AS (
    SELECT a.purchase_month, a.prior_month, a.merchandise_delta,
           p.merchandise_amount AS prior_amount, c.merchandise_amount AS current_amount,
           p.buying_customers AS prior_customers, c.buying_customers AS current_customers,
           p.business_orders AS prior_orders, c.business_orders AS current_orders,
           p.frequency AS prior_frequency, c.frequency AS current_frequency,
           p.ticket AS prior_ticket, c.ticket AS current_ticket,
           ROUND((c.buying_customers - p.buying_customers) * p.frequency * p.ticket, 2) AS customer_effect,
           ROUND(c.buying_customers * (c.frequency - p.frequency) * p.ticket, 2) AS frequency_effect,
           ROUND(c.buying_customers * c.frequency * (c.ticket - p.ticket), 2) AS ticket_effect
    FROM analysis_business_anomaly_months AS a
    JOIN monthly AS c ON a.purchase_month = c.purchase_month
    JOIN monthly AS p ON a.prior_month = p.purchase_month
)
SELECT bridge.*, merchandise_delta - customer_effect - frequency_effect - ticket_effect AS rounding_gap
FROM bridge ORDER BY purchase_month;

-- 问题：异常净变动是否集中在少数品类或州？分别按明细品类与订单客户州拆解增量。
-- export: 05_anomaly_segment_changes
WITH grouped_amounts AS (
    SELECT a.purchase_month, a.prior_month, 'category' AS dimension, i.category_label AS segment,
           SUM(IF(i.purchase_month = a.prior_month, i.price, 0)) AS prior_amount,
           SUM(IF(i.purchase_month = a.purchase_month, i.price, 0)) AS current_amount
    FROM analysis_business_anomaly_months AS a
    JOIN item_analysis AS i ON i.purchase_month IN (a.purchase_month, a.prior_month)
    WHERE i.is_business_order GROUP BY a.purchase_month, a.prior_month, i.category_label
    UNION ALL
    SELECT a.purchase_month, a.prior_month, 'customer_state', o.customer_state,
           SUM(IF(o.purchase_month = a.prior_month, o.merchandise_amount, 0)),
           SUM(IF(o.purchase_month = a.purchase_month, o.merchandise_amount, 0))
    FROM analysis_business_anomaly_months AS a
    JOIN order_analysis AS o ON o.purchase_month IN (a.purchase_month, a.prior_month)
    WHERE o.is_business_order GROUP BY a.purchase_month, a.prior_month, o.customer_state
)
SELECT grouped_amounts.*, current_amount - prior_amount AS merchandise_delta,
       ROUND(100 * (current_amount - prior_amount) / NULLIF(
           SUM(current_amount - prior_amount) OVER (PARTITION BY purchase_month, dimension), 0), 4) AS net_change_share_pct
FROM grouped_amounts ORDER BY purchase_month, dimension, ABS(current_amount - prior_amount) DESC, segment;

-- 问题：品类销售是否集中？金额可加总，组内去重的订单数可以跨组重叠。
-- export: 05_category_pareto
WITH category AS (
    SELECT category_label, COUNT(*) AS item_rows, COUNT(DISTINCT order_id) AS distinct_orders,
           SUM(price) AS merchandise_amount
    FROM item_analysis WHERE in_main_window AND is_business_order GROUP BY category_label
), totals AS (
    SELECT category.*, SUM(merchandise_amount) OVER () AS total_amount,
           ROW_NUMBER() OVER category_order AS amount_rank,
           SUM(merchandise_amount) OVER (category_order ROWS UNBOUNDED PRECEDING) AS cumulative_amount
    FROM category WINDOW category_order AS (ORDER BY merchandise_amount DESC, category_label)
)
SELECT amount_rank, category_label, item_rows, distinct_orders, merchandise_amount,
       ROUND(100 * merchandise_amount / total_amount, 4) AS amount_share_pct,
       ROUND(100 * cumulative_amount / total_amount, 4) AS cumulative_amount_share_pct,
       (cumulative_amount - merchandise_amount) / total_amount < 0.80 AS within_80pct_cutoff
FROM totals ORDER BY amount_rank;

-- 问题：哪些客户州贡献主要经营规模？按订单州汇总，保留区域笔单价。
-- export: 05_state_performance
WITH states AS (
    SELECT customer_state, COUNT(*) AS business_orders, COUNT(DISTINCT customer_unique_id) AS buying_customers,
           SUM(merchandise_amount) AS merchandise_amount
    FROM order_analysis WHERE in_main_window AND is_business_order GROUP BY customer_state
)
SELECT states.*, ROUND(100 * merchandise_amount / SUM(merchandise_amount) OVER (), 4) AS amount_share_pct,
       ROUND(100 * business_orders / SUM(business_orders) OVER (), 4) AS order_share_pct,
       ROUND(merchandise_amount / business_orders, 2) AS amount_per_order
FROM states ORDER BY merchandise_amount DESC, customer_state;

-- 问题：同窗客户中多少人买过两单或以上？按客户合并，不跨出主观察窗口。
-- export: 05_repeat_purchase
WITH customers AS (
    SELECT customer_unique_id, COUNT(*) AS business_orders FROM order_analysis
    WHERE in_main_window AND is_business_order GROUP BY customer_unique_id
)
SELECT 'main_window' AS window_scope, COUNT(*) AS buying_customers,
       SUM(business_orders = 1) AS one_order_customers, SUM(business_orders = 2) AS two_order_customers,
       SUM(business_orders >= 3) AS three_plus_customers, SUM(business_orders >= 2) AS repeat_customers,
       ROUND(100 * AVG(business_orders >= 2), 4) AS repeat_pct,
       MAX(business_orders) AS max_orders_per_customer
FROM customers;

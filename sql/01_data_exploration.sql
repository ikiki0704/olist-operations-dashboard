-- MySQL 8.0，读取原始暂存表，源文件与导入行数由执行脚本独立比对。
-- export: 01_environment
SELECT VERSION() AS mysql_version, DATABASE() AS database_name;

-- export: 01_table_inventory
SELECT 'customers' AS table_name, COUNT(*) AS row_count FROM raw_customers
UNION ALL
SELECT 'geolocation' AS table_name, COUNT(*) AS row_count FROM raw_geolocation
UNION ALL
SELECT 'orders' AS table_name, COUNT(*) AS row_count FROM raw_orders
UNION ALL
SELECT 'order_items' AS table_name, COUNT(*) AS row_count FROM raw_order_items
UNION ALL
SELECT 'order_payments' AS table_name, COUNT(*) AS row_count FROM raw_order_payments
UNION ALL
SELECT 'order_reviews' AS table_name, COUNT(*) AS row_count FROM raw_order_reviews
UNION ALL
SELECT 'products' AS table_name, COUNT(*) AS row_count FROM raw_products
UNION ALL
SELECT 'sellers' AS table_name, COUNT(*) AS row_count FROM raw_sellers
UNION ALL
SELECT 'category_translation' AS table_name, COUNT(*) AS row_count FROM raw_category_translation;

-- export: 01_field_inventory
SELECT SUBSTRING(table_name, 5) AS table_name, ordinal_position - 1 AS field_position,
       column_name AS field_name, column_type AS mysql_type
FROM information_schema.columns
WHERE table_schema = DATABASE() AND LEFT(table_name, 4) = 'raw_' AND column_name <> 'source_row'
ORDER BY table_name, ordinal_position;

-- export: 01_order_status
SELECT order_status, COUNT(*) AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 4) AS order_pct
FROM raw_orders GROUP BY order_status ORDER BY orders DESC, order_status;

-- export: 01_time_ranges
SELECT 'orders' AS table_name, 'order_purchase_timestamp' AS field_name, COUNT(order_purchase_timestamp) AS observed_rows, MIN(order_purchase_timestamp) AS min_value, MAX(order_purchase_timestamp) AS max_value FROM raw_orders
UNION ALL
SELECT 'orders' AS table_name, 'order_approved_at' AS field_name, COUNT(order_approved_at) AS observed_rows, MIN(order_approved_at) AS min_value, MAX(order_approved_at) AS max_value FROM raw_orders
UNION ALL
SELECT 'orders' AS table_name, 'order_delivered_carrier_date' AS field_name, COUNT(order_delivered_carrier_date) AS observed_rows, MIN(order_delivered_carrier_date) AS min_value, MAX(order_delivered_carrier_date) AS max_value FROM raw_orders
UNION ALL
SELECT 'orders' AS table_name, 'order_delivered_customer_date' AS field_name, COUNT(order_delivered_customer_date) AS observed_rows, MIN(order_delivered_customer_date) AS min_value, MAX(order_delivered_customer_date) AS max_value FROM raw_orders
UNION ALL
SELECT 'orders' AS table_name, 'order_estimated_delivery_date' AS field_name, COUNT(order_estimated_delivery_date) AS observed_rows, MIN(order_estimated_delivery_date) AS min_value, MAX(order_estimated_delivery_date) AS max_value FROM raw_orders
UNION ALL
SELECT 'order_items', 'shipping_limit_date', COUNT(shipping_limit_date), MIN(shipping_limit_date), MAX(shipping_limit_date) FROM raw_order_items
UNION ALL
SELECT 'order_reviews', 'review_creation_date', COUNT(review_creation_date), MIN(review_creation_date), MAX(review_creation_date) FROM raw_order_reviews
UNION ALL
SELECT 'order_reviews', 'review_answer_timestamp', COUNT(review_answer_timestamp), MIN(review_answer_timestamp), MAX(review_answer_timestamp) FROM raw_order_reviews;

-- export: 01_monthly_orders
WITH RECURSIVE bounds AS (
    SELECT CAST(DATE_FORMAT(MIN(order_purchase_timestamp), '%Y-%m-01') AS DATE) AS first_month,
           CAST(DATE_FORMAT(MAX(order_purchase_timestamp), '%Y-%m-01') AS DATE) AS last_month
    FROM raw_orders
), months AS (
    SELECT first_month AS month_start FROM bounds
    UNION ALL
    SELECT month_start + INTERVAL 1 MONTH FROM months JOIN bounds ON month_start < last_month
), monthly_counts AS (
    SELECT DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS purchase_month,
           COUNT(*) AS orders, SUM(order_status = 'delivered') AS delivered_orders,
           COUNT(DISTINCT DATE(order_purchase_timestamp)) AS active_days,
           MIN(DATE(order_purchase_timestamp)) AS first_active_day,
           MAX(DATE(order_purchase_timestamp)) AS last_active_day
    FROM raw_orders WHERE order_purchase_timestamp IS NOT NULL GROUP BY purchase_month
)
SELECT DATE_FORMAT(m.month_start, '%Y-%m') AS purchase_month,
       COALESCE(c.orders, 0) AS orders, COALESCE(c.delivered_orders, 0) AS delivered_orders,
       COALESCE(c.active_days, 0) AS active_days, c.first_active_day, c.last_active_day,
       DAY(LAST_DAY(m.month_start)) AS calendar_days,
       m.month_start >= '2017-01-01' AND m.month_start < '2018-09-01' AS proposed_main_window
FROM months AS m LEFT JOIN monthly_counts AS c ON c.purchase_month = DATE_FORMAT(m.month_start, '%Y-%m')
ORDER BY m.month_start;

-- export: 01_monthly_status
SELECT DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS purchase_month,
       order_status, COUNT(*) AS orders
FROM raw_orders
GROUP BY purchase_month, order_status ORDER BY purchase_month, order_status;

-- export: 01_review_distribution
SELECT review_score, COUNT(*) AS review_rows,
       SUM(review_comment_title IS NOT NULL) AS title_rows,
       SUM(review_comment_message IS NOT NULL) AS message_rows
FROM raw_order_reviews GROUP BY review_score ORDER BY review_score;

-- export: 01_numeric_profiles
SELECT 'geolocation' AS table_name, 'geolocation_lat' AS field_name, COUNT(geolocation_lat) AS non_null_rows,
       MIN(geolocation_lat) AS min_value, MAX(geolocation_lat) AS max_value, ROUND(AVG(geolocation_lat), 4) AS mean_value,
       SUM(geolocation_lat < 0) AS negative_rows, SUM(geolocation_lat = 0) AS zero_rows
FROM raw_geolocation
UNION ALL
SELECT 'geolocation' AS table_name, 'geolocation_lng' AS field_name, COUNT(geolocation_lng) AS non_null_rows,
       MIN(geolocation_lng) AS min_value, MAX(geolocation_lng) AS max_value, ROUND(AVG(geolocation_lng), 4) AS mean_value,
       SUM(geolocation_lng < 0) AS negative_rows, SUM(geolocation_lng = 0) AS zero_rows
FROM raw_geolocation
UNION ALL
SELECT 'order_items' AS table_name, 'order_item_id' AS field_name, COUNT(order_item_id) AS non_null_rows,
       MIN(order_item_id) AS min_value, MAX(order_item_id) AS max_value, ROUND(AVG(order_item_id), 4) AS mean_value,
       SUM(order_item_id < 0) AS negative_rows, SUM(order_item_id = 0) AS zero_rows
FROM raw_order_items
UNION ALL
SELECT 'order_items' AS table_name, 'price' AS field_name, COUNT(price) AS non_null_rows,
       MIN(price) AS min_value, MAX(price) AS max_value, ROUND(AVG(price), 4) AS mean_value,
       SUM(price < 0) AS negative_rows, SUM(price = 0) AS zero_rows
FROM raw_order_items
UNION ALL
SELECT 'order_items' AS table_name, 'freight_value' AS field_name, COUNT(freight_value) AS non_null_rows,
       MIN(freight_value) AS min_value, MAX(freight_value) AS max_value, ROUND(AVG(freight_value), 4) AS mean_value,
       SUM(freight_value < 0) AS negative_rows, SUM(freight_value = 0) AS zero_rows
FROM raw_order_items
UNION ALL
SELECT 'order_payments' AS table_name, 'payment_sequential' AS field_name, COUNT(payment_sequential) AS non_null_rows,
       MIN(payment_sequential) AS min_value, MAX(payment_sequential) AS max_value, ROUND(AVG(payment_sequential), 4) AS mean_value,
       SUM(payment_sequential < 0) AS negative_rows, SUM(payment_sequential = 0) AS zero_rows
FROM raw_order_payments
UNION ALL
SELECT 'order_payments' AS table_name, 'payment_installments' AS field_name, COUNT(payment_installments) AS non_null_rows,
       MIN(payment_installments) AS min_value, MAX(payment_installments) AS max_value, ROUND(AVG(payment_installments), 4) AS mean_value,
       SUM(payment_installments < 0) AS negative_rows, SUM(payment_installments = 0) AS zero_rows
FROM raw_order_payments
UNION ALL
SELECT 'order_payments' AS table_name, 'payment_value' AS field_name, COUNT(payment_value) AS non_null_rows,
       MIN(payment_value) AS min_value, MAX(payment_value) AS max_value, ROUND(AVG(payment_value), 4) AS mean_value,
       SUM(payment_value < 0) AS negative_rows, SUM(payment_value = 0) AS zero_rows
FROM raw_order_payments
UNION ALL
SELECT 'order_reviews' AS table_name, 'review_score' AS field_name, COUNT(review_score) AS non_null_rows,
       MIN(review_score) AS min_value, MAX(review_score) AS max_value, ROUND(AVG(review_score), 4) AS mean_value,
       SUM(review_score < 0) AS negative_rows, SUM(review_score = 0) AS zero_rows
FROM raw_order_reviews
UNION ALL
SELECT 'products' AS table_name, 'product_name_lenght' AS field_name, COUNT(product_name_lenght) AS non_null_rows,
       MIN(product_name_lenght) AS min_value, MAX(product_name_lenght) AS max_value, ROUND(AVG(product_name_lenght), 4) AS mean_value,
       SUM(product_name_lenght < 0) AS negative_rows, SUM(product_name_lenght = 0) AS zero_rows
FROM raw_products
UNION ALL
SELECT 'products' AS table_name, 'product_description_lenght' AS field_name, COUNT(product_description_lenght) AS non_null_rows,
       MIN(product_description_lenght) AS min_value, MAX(product_description_lenght) AS max_value, ROUND(AVG(product_description_lenght), 4) AS mean_value,
       SUM(product_description_lenght < 0) AS negative_rows, SUM(product_description_lenght = 0) AS zero_rows
FROM raw_products
UNION ALL
SELECT 'products' AS table_name, 'product_photos_qty' AS field_name, COUNT(product_photos_qty) AS non_null_rows,
       MIN(product_photos_qty) AS min_value, MAX(product_photos_qty) AS max_value, ROUND(AVG(product_photos_qty), 4) AS mean_value,
       SUM(product_photos_qty < 0) AS negative_rows, SUM(product_photos_qty = 0) AS zero_rows
FROM raw_products
UNION ALL
SELECT 'products' AS table_name, 'product_weight_g' AS field_name, COUNT(product_weight_g) AS non_null_rows,
       MIN(product_weight_g) AS min_value, MAX(product_weight_g) AS max_value, ROUND(AVG(product_weight_g), 4) AS mean_value,
       SUM(product_weight_g < 0) AS negative_rows, SUM(product_weight_g = 0) AS zero_rows
FROM raw_products
UNION ALL
SELECT 'products' AS table_name, 'product_length_cm' AS field_name, COUNT(product_length_cm) AS non_null_rows,
       MIN(product_length_cm) AS min_value, MAX(product_length_cm) AS max_value, ROUND(AVG(product_length_cm), 4) AS mean_value,
       SUM(product_length_cm < 0) AS negative_rows, SUM(product_length_cm = 0) AS zero_rows
FROM raw_products
UNION ALL
SELECT 'products' AS table_name, 'product_height_cm' AS field_name, COUNT(product_height_cm) AS non_null_rows,
       MIN(product_height_cm) AS min_value, MAX(product_height_cm) AS max_value, ROUND(AVG(product_height_cm), 4) AS mean_value,
       SUM(product_height_cm < 0) AS negative_rows, SUM(product_height_cm = 0) AS zero_rows
FROM raw_products
UNION ALL
SELECT 'products' AS table_name, 'product_width_cm' AS field_name, COUNT(product_width_cm) AS non_null_rows,
       MIN(product_width_cm) AS min_value, MAX(product_width_cm) AS max_value, ROUND(AVG(product_width_cm), 4) AS mean_value,
       SUM(product_width_cm < 0) AS negative_rows, SUM(product_width_cm = 0) AS zero_rows
FROM raw_products;

-- export: 01_payment_types
SELECT payment_type, COUNT(*) AS payment_rows, COUNT(DISTINCT order_id) AS orders,
       SUM(payment_value) AS payment_amount, SUM(payment_value = 0) AS zero_value_rows,
       SUM(payment_installments = 0) AS zero_installment_rows
FROM raw_order_payments GROUP BY payment_type ORDER BY payment_rows DESC, payment_type;

-- 所有数量均为记录数或键数。重复超额行 = 分组记录数减一后求和。
-- export: 02_missing_values
SELECT 'customers' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'customer_id', SUM(customer_id IS NULL),
        'customer_unique_id', SUM(customer_unique_id IS NULL),
        'customer_zip_code_prefix', SUM(customer_zip_code_prefix IS NULL),
        'customer_city', SUM(customer_city IS NULL),
        'customer_state', SUM(customer_state IS NULL)
    ) AS null_counts FROM raw_customers
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'geolocation' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'geolocation_zip_code_prefix', SUM(geolocation_zip_code_prefix IS NULL),
        'geolocation_lat', SUM(geolocation_lat IS NULL),
        'geolocation_lng', SUM(geolocation_lng IS NULL),
        'geolocation_city', SUM(geolocation_city IS NULL),
        'geolocation_state', SUM(geolocation_state IS NULL)
    ) AS null_counts FROM raw_geolocation
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'orders' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'order_id', SUM(order_id IS NULL),
        'customer_id', SUM(customer_id IS NULL),
        'order_status', SUM(order_status IS NULL),
        'order_purchase_timestamp', SUM(order_purchase_timestamp IS NULL),
        'order_approved_at', SUM(order_approved_at IS NULL),
        'order_delivered_carrier_date', SUM(order_delivered_carrier_date IS NULL),
        'order_delivered_customer_date', SUM(order_delivered_customer_date IS NULL),
        'order_estimated_delivery_date', SUM(order_estimated_delivery_date IS NULL)
    ) AS null_counts FROM raw_orders
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'order_items' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'order_id', SUM(order_id IS NULL),
        'order_item_id', SUM(order_item_id IS NULL),
        'product_id', SUM(product_id IS NULL),
        'seller_id', SUM(seller_id IS NULL),
        'shipping_limit_date', SUM(shipping_limit_date IS NULL),
        'price', SUM(price IS NULL),
        'freight_value', SUM(freight_value IS NULL)
    ) AS null_counts FROM raw_order_items
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'order_payments' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'order_id', SUM(order_id IS NULL),
        'payment_sequential', SUM(payment_sequential IS NULL),
        'payment_type', SUM(payment_type IS NULL),
        'payment_installments', SUM(payment_installments IS NULL),
        'payment_value', SUM(payment_value IS NULL)
    ) AS null_counts FROM raw_order_payments
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'order_reviews' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'review_id', SUM(review_id IS NULL),
        'order_id', SUM(order_id IS NULL),
        'review_score', SUM(review_score IS NULL),
        'review_comment_title', SUM(review_comment_title IS NULL),
        'review_comment_message', SUM(review_comment_message IS NULL),
        'review_creation_date', SUM(review_creation_date IS NULL),
        'review_answer_timestamp', SUM(review_answer_timestamp IS NULL)
    ) AS null_counts FROM raw_order_reviews
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'products' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'product_id', SUM(product_id IS NULL),
        'product_category_name', SUM(product_category_name IS NULL),
        'product_name_lenght', SUM(product_name_lenght IS NULL),
        'product_description_lenght', SUM(product_description_lenght IS NULL),
        'product_photos_qty', SUM(product_photos_qty IS NULL),
        'product_weight_g', SUM(product_weight_g IS NULL),
        'product_length_cm', SUM(product_length_cm IS NULL),
        'product_height_cm', SUM(product_height_cm IS NULL),
        'product_width_cm', SUM(product_width_cm IS NULL)
    ) AS null_counts FROM raw_products
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'sellers' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'seller_id', SUM(seller_id IS NULL),
        'seller_zip_code_prefix', SUM(seller_zip_code_prefix IS NULL),
        'seller_city', SUM(seller_city IS NULL),
        'seller_state', SUM(seller_state IS NULL)
    ) AS null_counts FROM raw_sellers
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
UNION ALL
SELECT 'category_translation' AS table_name, f.field_name, total_rows,
       CAST(JSON_EXTRACT(null_counts, CONCAT('$.', f.field_name)) AS UNSIGNED) AS missing_rows
FROM (
    SELECT COUNT(*) AS total_rows, JSON_OBJECT(
        'product_category_name', SUM(product_category_name IS NULL),
        'product_category_name_english', SUM(product_category_name_english IS NULL)
    ) AS null_counts FROM raw_category_translation
) AS counts
CROSS JOIN JSON_TABLE(JSON_KEYS(counts.null_counts), '$[*]' COLUMNS (field_name VARCHAR(64) PATH '$')) AS f
ORDER BY table_name, field_name;

-- 完全重复覆盖全部源字段，忽略导入用的源记录序号。
-- 评价正文采用 SHA-256 比较完整 JSON 元组，避免长文本排序前缀截断。
-- export: 02_exact_duplicates
SELECT 'customers' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_customers
    GROUP BY customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'geolocation' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_geolocation
    GROUP BY geolocation_zip_code_prefix, geolocation_lat, geolocation_lng, geolocation_city, geolocation_state
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'orders' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_orders
    GROUP BY order_id, customer_id, order_status, order_purchase_timestamp, order_approved_at, order_delivered_carrier_date, order_delivered_customer_date, order_estimated_delivery_date
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'order_items' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_order_items
    GROUP BY order_id, order_item_id, product_id, seller_id, shipping_limit_date, price, freight_value
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'order_payments' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_order_payments
    GROUP BY order_id, payment_sequential, payment_type, payment_installments, payment_value
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'order_reviews' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_order_reviews
    GROUP BY SHA2(JSON_ARRAY(review_id, order_id, review_score, review_comment_title, review_comment_message, review_creation_date, review_answer_timestamp), 256)
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'products' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_products
    GROUP BY product_id, product_category_name, product_name_lenght, product_description_lenght, product_photos_qty, product_weight_g, product_length_cm, product_height_cm, product_width_cm
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'sellers' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_sellers
    GROUP BY seller_id, seller_zip_code_prefix, seller_city, seller_state
    HAVING COUNT(*) > 1
) AS d
UNION ALL
SELECT 'category_translation' AS table_name, COUNT(*) AS duplicate_groups,
       COALESCE(SUM(row_count), 0) AS rows_in_duplicate_groups,
       COALESCE(SUM(row_count - 1), 0) AS excess_rows
FROM (
    SELECT COUNT(*) AS row_count FROM raw_category_translation
    GROUP BY product_category_name, product_category_name_english
    HAVING COUNT(*) > 1
) AS d;

-- customer_unique_id、地理邮编及评价 order_id 的重复是粒度检查，不自动删除。
-- export: 02_key_duplicates
SELECT 'customers' AS table_name, 'customer_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, customer_id IS NULL AS key_is_null
    FROM raw_customers GROUP BY customer_id
) AS k
UNION ALL
SELECT 'customers' AS table_name, 'customer_unique_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, customer_unique_id IS NULL AS key_is_null
    FROM raw_customers GROUP BY customer_unique_id
) AS k
UNION ALL
SELECT 'geolocation' AS table_name, 'geolocation_zip_code_prefix' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, geolocation_zip_code_prefix IS NULL AS key_is_null
    FROM raw_geolocation GROUP BY geolocation_zip_code_prefix
) AS k
UNION ALL
SELECT 'orders' AS table_name, 'order_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, order_id IS NULL AS key_is_null
    FROM raw_orders GROUP BY order_id
) AS k
UNION ALL
SELECT 'orders' AS table_name, 'customer_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, customer_id IS NULL AS key_is_null
    FROM raw_orders GROUP BY customer_id
) AS k
UNION ALL
SELECT 'order_items' AS table_name, 'order_id, order_item_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, order_id IS NULL OR order_item_id IS NULL AS key_is_null
    FROM raw_order_items GROUP BY order_id, order_item_id
) AS k
UNION ALL
SELECT 'order_payments' AS table_name, 'order_id, payment_sequential' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, order_id IS NULL OR payment_sequential IS NULL AS key_is_null
    FROM raw_order_payments GROUP BY order_id, payment_sequential
) AS k
UNION ALL
SELECT 'order_reviews' AS table_name, 'review_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, review_id IS NULL AS key_is_null
    FROM raw_order_reviews GROUP BY review_id
) AS k
UNION ALL
SELECT 'order_reviews' AS table_name, 'order_id, review_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, order_id IS NULL OR review_id IS NULL AS key_is_null
    FROM raw_order_reviews GROUP BY order_id, review_id
) AS k
UNION ALL
SELECT 'order_reviews' AS table_name, 'order_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, order_id IS NULL AS key_is_null
    FROM raw_order_reviews GROUP BY order_id
) AS k
UNION ALL
SELECT 'products' AS table_name, 'product_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, product_id IS NULL AS key_is_null
    FROM raw_products GROUP BY product_id
) AS k
UNION ALL
SELECT 'sellers' AS table_name, 'seller_id' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, seller_id IS NULL AS key_is_null
    FROM raw_sellers GROUP BY seller_id
) AS k
UNION ALL
SELECT 'category_translation' AS table_name, 'product_category_name' AS key_fields, COUNT(*) AS distinct_keys,
       SUM(row_count > 1) AS duplicate_groups, SUM(IF(row_count > 1, row_count, 0)) AS rows_in_duplicate_groups,
       SUM(row_count - 1) AS excess_rows, MAX(row_count) AS max_rows_per_key,
       SUM(IF(key_is_null, row_count, 0)) AS null_key_rows
FROM (
    SELECT COUNT(*) AS row_count, product_category_name IS NULL AS key_is_null
    FROM raw_category_translation GROUP BY product_category_name
) AS k;

-- 按关联键先聚合，避免地理表重复邮编产生实际扇出。
-- 双侧均输出。missing_key_rows 与 non_null_unmatched_rows 互斥。
-- export: 02_relationships
SELECT 'orders.customer_id' AS source_field, 'customers.customer_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT customer_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY customer_id) AS a
LEFT JOIN (SELECT customer_id AS link_key, COUNT(*) AS row_count FROM raw_customers GROUP BY customer_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'customers.customer_id' AS source_field, 'orders.customer_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT customer_id AS link_key, COUNT(*) AS row_count FROM raw_customers GROUP BY customer_id) AS a
LEFT JOIN (SELECT customer_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY customer_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'order_items.order_id' AS source_field, 'orders.order_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_order_items GROUP BY order_id) AS a
LEFT JOIN (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY order_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'orders.order_id' AS source_field, 'order_items.order_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY order_id) AS a
LEFT JOIN (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_order_items GROUP BY order_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'order_payments.order_id' AS source_field, 'orders.order_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_order_payments GROUP BY order_id) AS a
LEFT JOIN (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY order_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'orders.order_id' AS source_field, 'order_payments.order_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY order_id) AS a
LEFT JOIN (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_order_payments GROUP BY order_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'order_reviews.order_id' AS source_field, 'orders.order_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_order_reviews GROUP BY order_id) AS a
LEFT JOIN (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY order_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'orders.order_id' AS source_field, 'order_reviews.order_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_orders GROUP BY order_id) AS a
LEFT JOIN (SELECT order_id AS link_key, COUNT(*) AS row_count FROM raw_order_reviews GROUP BY order_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'order_items.product_id' AS source_field, 'products.product_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT product_id AS link_key, COUNT(*) AS row_count FROM raw_order_items GROUP BY product_id) AS a
LEFT JOIN (SELECT product_id AS link_key, COUNT(*) AS row_count FROM raw_products GROUP BY product_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'products.product_id' AS source_field, 'order_items.product_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT product_id AS link_key, COUNT(*) AS row_count FROM raw_products GROUP BY product_id) AS a
LEFT JOIN (SELECT product_id AS link_key, COUNT(*) AS row_count FROM raw_order_items GROUP BY product_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'order_items.seller_id' AS source_field, 'sellers.seller_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT seller_id AS link_key, COUNT(*) AS row_count FROM raw_order_items GROUP BY seller_id) AS a
LEFT JOIN (SELECT seller_id AS link_key, COUNT(*) AS row_count FROM raw_sellers GROUP BY seller_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'sellers.seller_id' AS source_field, 'order_items.seller_id' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT seller_id AS link_key, COUNT(*) AS row_count FROM raw_sellers GROUP BY seller_id) AS a
LEFT JOIN (SELECT seller_id AS link_key, COUNT(*) AS row_count FROM raw_order_items GROUP BY seller_id) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'products.product_category_name' AS source_field, 'category_translation.product_category_name' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT product_category_name AS link_key, COUNT(*) AS row_count FROM raw_products GROUP BY product_category_name) AS a
LEFT JOIN (SELECT product_category_name AS link_key, COUNT(*) AS row_count FROM raw_category_translation GROUP BY product_category_name) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'category_translation.product_category_name' AS source_field, 'products.product_category_name' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT product_category_name AS link_key, COUNT(*) AS row_count FROM raw_category_translation GROUP BY product_category_name) AS a
LEFT JOIN (SELECT product_category_name AS link_key, COUNT(*) AS row_count FROM raw_products GROUP BY product_category_name) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'customers.customer_zip_code_prefix' AS source_field, 'geolocation.geolocation_zip_code_prefix' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT customer_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_customers GROUP BY customer_zip_code_prefix) AS a
LEFT JOIN (SELECT geolocation_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_geolocation GROUP BY geolocation_zip_code_prefix) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'geolocation.geolocation_zip_code_prefix' AS source_field, 'customers.customer_zip_code_prefix' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT geolocation_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_geolocation GROUP BY geolocation_zip_code_prefix) AS a
LEFT JOIN (SELECT customer_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_customers GROUP BY customer_zip_code_prefix) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'sellers.seller_zip_code_prefix' AS source_field, 'geolocation.geolocation_zip_code_prefix' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT seller_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_sellers GROUP BY seller_zip_code_prefix) AS a
LEFT JOIN (SELECT geolocation_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_geolocation GROUP BY geolocation_zip_code_prefix) AS b
    ON a.link_key = b.link_key
UNION ALL
SELECT 'geolocation.geolocation_zip_code_prefix' AS source_field, 'sellers.seller_zip_code_prefix' AS target_field,
       COALESCE(SUM(a.row_count), 0) AS source_rows,
       COALESCE(SUM(IF(a.link_key IS NULL, a.row_count, 0)), 0) AS missing_key_rows,
       COALESCE(SUM(IF(a.link_key IS NOT NULL AND b.row_count IS NULL, a.row_count, 0)), 0) AS non_null_unmatched_rows,
       COALESCE(SUM(IF(b.row_count IS NOT NULL, a.row_count, 0)), 0) AS matched_source_rows,
       COALESCE(SUM(a.row_count * b.row_count), 0) AS inner_join_pair_rows,
       COALESCE(MAX(b.row_count), 0) AS max_target_rows_per_source
FROM (SELECT geolocation_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_geolocation GROUP BY geolocation_zip_code_prefix) AS a
LEFT JOIN (SELECT seller_zip_code_prefix AS link_key, COUNT(*) AS row_count FROM raw_sellers GROUP BY seller_zip_code_prefix) AS b
    ON a.link_key = b.link_key;

CREATE OR REPLACE VIEW quality_order_flags AS
SELECT source_row, order_id, order_status,
       COALESCE(order_approved_at < order_purchase_timestamp, 0) AS approval_before_purchase,
       COALESCE(order_delivered_carrier_date < order_approved_at, 0) AS carrier_before_approval,
       COALESCE(order_delivered_customer_date < order_delivered_carrier_date, 0) AS delivery_before_carrier,
       COALESCE(order_delivered_carrier_date < order_purchase_timestamp, 0) AS carrier_before_purchase,
       COALESCE(order_delivered_customer_date < order_purchase_timestamp, 0) AS delivery_before_purchase,
       COALESCE(order_delivered_customer_date < order_approved_at, 0) AS delivery_before_approval,
       COALESCE(DATE(order_estimated_delivery_date) < DATE(order_purchase_timestamp), 0) AS estimate_before_purchase_day,
       COALESCE(order_status = 'delivered' AND order_delivered_customer_date IS NULL, 0) AS delivered_missing_customer_date,
       COALESCE(order_status <> 'delivered' AND order_delivered_customer_date IS NOT NULL, 0) AS non_delivered_has_customer_date,
       COALESCE(order_delivered_customer_date > order_estimated_delivery_date, 0) AS after_estimate_timestamp,
       COALESCE(DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date), 0) AS after_estimate_day
FROM raw_orders;

-- 分状态核查时间缺失和逆序，旗标可重叠。预计送达字段同时检查日期与时间戳口径。
-- export: 02_order_timing_by_status
SELECT o.order_status, COUNT(*) AS orders,
       SUM(o.order_approved_at IS NULL) AS missing_approval,
       SUM(o.order_delivered_carrier_date IS NULL) AS missing_carrier,
       SUM(o.order_delivered_customer_date IS NULL) AS missing_delivery,
       SUM(o.order_estimated_delivery_date IS NULL) AS missing_estimate,
       SUM(q.approval_before_purchase) AS approval_before_purchase,
       SUM(q.carrier_before_approval) AS carrier_before_approval,
       SUM(q.delivery_before_carrier) AS delivery_before_carrier,
       SUM(q.carrier_before_purchase) AS carrier_before_purchase,
       SUM(q.delivery_before_purchase) AS delivery_before_purchase,
       SUM(q.delivery_before_approval) AS delivery_before_approval,
       SUM(q.estimate_before_purchase_day) AS estimate_before_purchase_day,
       SUM(q.delivered_missing_customer_date) AS delivered_missing_customer_date,
       SUM(q.non_delivered_has_customer_date) AS non_delivered_has_customer_date,
       SUM(q.after_estimate_timestamp) AS after_estimate_timestamp,
       SUM(q.after_estimate_day) AS after_estimate_day
FROM raw_orders AS o JOIN quality_order_flags AS q USING (source_row)
GROUP BY o.order_status ORDER BY orders DESC, o.order_status;

-- export: 02_date_and_value_checks
SELECT 'estimated_non_midnight' AS check_name, COUNT(*) AS affected_rows FROM raw_orders WHERE TIME(order_estimated_delivery_date) <> '00:00:00'
UNION ALL SELECT 'review_score_outside_1_to_5', COUNT(*) FROM raw_order_reviews WHERE review_score NOT BETWEEN 1 AND 5
UNION ALL SELECT 'review_answer_before_creation', COUNT(*) FROM raw_order_reviews WHERE review_answer_timestamp < review_creation_date
UNION ALL SELECT 'review_blank_message_with_valid_score', COUNT(*) FROM raw_order_reviews WHERE (review_comment_message IS NULL OR TRIM(review_comment_message) = '') AND review_score BETWEEN 1 AND 5
UNION ALL SELECT 'product_weight_zero', COUNT(*) FROM raw_products WHERE product_weight_g = 0
UNION ALL SELECT 'geo_lat_outside_range', COUNT(*) FROM raw_geolocation WHERE geolocation_lat NOT BETWEEN -90 AND 90
UNION ALL SELECT 'geo_lng_outside_range', COUNT(*) FROM raw_geolocation WHERE geolocation_lng NOT BETWEEN -180 AND 180
UNION ALL SELECT 'customer_zip_leading_zero', COUNT(*) FROM raw_customers WHERE LEFT(customer_zip_code_prefix, 1) = '0'
UNION ALL SELECT 'geo_zip_leading_zero', COUNT(*) FROM raw_geolocation WHERE LEFT(geolocation_zip_code_prefix, 1) = '0'
UNION ALL SELECT 'seller_ship_deadline_before_purchase', COUNT(*) FROM raw_order_items AS i JOIN raw_orders AS o USING (order_id) WHERE i.shipping_limit_date < o.order_purchase_timestamp;

-- 仅标识跨度异常的长尾；365 天是审阅阈值，暂不自动改写日期。
-- export: 02_shipping_deadline_tail
SELECT i.order_id, i.order_item_id, o.order_status, o.order_purchase_timestamp, i.shipping_limit_date,
       DATEDIFF(i.shipping_limit_date, o.order_purchase_timestamp) AS deadline_days_after_purchase
FROM raw_order_items AS i JOIN raw_orders AS o USING (order_id)
WHERE DATEDIFF(i.shipping_limit_date, o.order_purchase_timestamp) > 365
ORDER BY deadline_days_after_purchase DESC, i.order_id, i.order_item_id;

-- export: 02_monthly_review_coverage
WITH reviewed AS (SELECT DISTINCT order_id FROM raw_order_reviews)
SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS purchase_month,
       COUNT(*) AS orders, COUNT(r.order_id) AS reviewed_orders,
       SUM(o.order_status = 'delivered') AS delivered_orders,
       SUM(o.order_status = 'delivered' AND r.order_id IS NOT NULL) AS reviewed_delivered_orders
FROM raw_orders AS o LEFT JOIN reviewed AS r USING (order_id)
GROUP BY purchase_month ORDER BY purchase_month;

-- export: 02_review_conflicts
WITH review_orders AS (
    SELECT order_id, COUNT(*) AS review_rows, COUNT(DISTINCT review_score) AS score_count,
           MAX(review_answer_timestamp) AS latest_answer
    FROM raw_order_reviews GROUP BY order_id
), latest_rows AS (
    SELECT r.order_id, COUNT(*) AS tied_rows, COUNT(DISTINCT r.review_score) AS tied_scores
    FROM raw_order_reviews AS r JOIN review_orders AS o
      ON r.order_id = o.order_id AND r.review_answer_timestamp <=> o.latest_answer
    GROUP BY r.order_id
), answer_groups AS (
    SELECT order_id, review_answer_timestamp, COUNT(*) AS answer_rows,
           COUNT(DISTINCT review_score) AS answer_scores
    FROM raw_order_reviews GROUP BY order_id, review_answer_timestamp
)
SELECT 'reviewed_orders' AS check_name, COUNT(*) AS affected_count FROM review_orders
UNION ALL SELECT 'multiple_review_orders', SUM(review_rows > 1) FROM review_orders
UNION ALL SELECT 'multiple_review_rows', SUM(IF(review_rows > 1, review_rows, 0)) FROM review_orders
UNION ALL SELECT 'multiple_reviews_different_scores', SUM(score_count > 1) FROM review_orders
UNION ALL SELECT 'any_same_answer_orders', COUNT(DISTINCT order_id) FROM answer_groups WHERE answer_rows > 1
UNION ALL SELECT 'any_same_answer_different_score_orders', COUNT(DISTINCT order_id) FROM answer_groups WHERE answer_rows > 1 AND answer_scores > 1
UNION ALL SELECT 'latest_answer_tie_orders', SUM(tied_rows > 1) FROM latest_rows
UNION ALL SELECT 'latest_answer_different_scores', SUM(tied_scores > 1) FROM latest_rows;

-- 商品、支付、评价分别预聚合后仅在此处用于对账。商品金额与支付金额分别保留。
-- export: 02_order_coverage_and_reconciliation
WITH item_totals AS (
    SELECT order_id, COUNT(*) AS item_rows, SUM(price) AS merchandise_amount,
           SUM(freight_value) AS freight_amount FROM raw_order_items GROUP BY order_id
), payment_totals AS (
    SELECT order_id, COUNT(*) AS payment_rows, SUM(payment_value) AS payment_amount
    FROM raw_order_payments GROUP BY order_id
), reviewed AS (
    SELECT DISTINCT order_id FROM raw_order_reviews
)
SELECT o.order_status, COUNT(*) AS orders,
       SUM(i.order_id IS NULL) AS orders_without_items,
       SUM(p.order_id IS NULL) AS orders_without_payments,
       SUM(r.order_id IS NULL) AS orders_without_reviews,
       SUM(COALESCE(i.item_rows, 0)) AS item_rows,
       SUM(COALESCE(p.payment_rows, 0)) AS payment_rows,
       SUM(COALESCE(i.merchandise_amount, 0)) AS merchandise_amount,
       SUM(COALESCE(i.freight_amount, 0)) AS freight_amount,
       SUM(COALESCE(p.payment_amount, 0)) AS payment_amount,
       SUM(i.merchandise_amount IS NOT NULL AND i.freight_amount IS NOT NULL AND p.payment_amount IS NOT NULL) AS orders_comparable,
       SUM(CASE WHEN p.payment_amount <> i.merchandise_amount + i.freight_amount THEN 1 ELSE 0 END) AS orders_value_mismatch,
       SUM(CASE WHEN ABS(p.payment_amount - i.merchandise_amount - i.freight_amount) > 0.01 THEN 1 ELSE 0 END) AS orders_mismatch_over_cent,
       MAX(ABS(p.payment_amount - i.merchandise_amount - i.freight_amount)) AS max_abs_gap
FROM raw_orders AS o
LEFT JOIN item_totals AS i USING (order_id)
LEFT JOIN payment_totals AS p USING (order_id)
LEFT JOIN reviewed AS r USING (order_id)
GROUP BY o.order_status ORDER BY orders DESC, o.order_status;

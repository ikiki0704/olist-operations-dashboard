# 数据字典

源 CSV 的表头保留原样，包括产品字段名中的 `lenght`。CSV 本身无数据库类型。下表类型为本项目经严格导入后的 MySQL 类型，逐字段核验以 [01_field_inventory.csv](../outputs/tables/01_field_inventory.csv) 为准。ID 为 CHAR(32)，邮编前缀为 CHAR(5)，州为 CHAR(2)，金额为 DECIMAL(14,2)，时间均为 DATETIME，整数为 INT。邮编前缀存文本以保留前导零。数据库内 `source_row` 是 CSV 表头后从 1 开始的逻辑记录号，含换行的评价正文仍是一条记录。

| CSV / 暂存表 | 业务粒度与键 | 字段 |
| --- | --- | --- |
| olist_customers_dataset.csv / raw_customers | 一条下单客户记录，`customer_id` 为键，`customer_unique_id` 为跨订单客户标识 | `customer_id`、`customer_unique_id`；`customer_zip_code_prefix` 客户邮编前缀、`customer_city` 城市（VARCHAR(120)）、`customer_state` 州 |
| olist_geolocation_dataset.csv / raw_geolocation | 一条邮编前缀地理观测，原始字段无唯一键 | `geolocation_zip_code_prefix`；`geolocation_lat` 纬度、`geolocation_lng` 经度（均为 DECIMAL(30,20)）；`geolocation_city` 城市（VARCHAR(120)）、`geolocation_state` 州 |
| olist_orders_dataset.csv / raw_orders | 一笔订单，`order_id` 为键，`customer_id` 关联客户 | `order_id`、`customer_id`、`order_status` 状态（VARCHAR(32)）；`order_purchase_timestamp` 购买、`order_approved_at` 确认、`order_delivered_carrier_date` 交给承运商、`order_delivered_customer_date` 签收、`order_estimated_delivery_date` 预计送达 |
| olist_order_items_dataset.csv / raw_order_items | 一条订单商品明细，键为 `(order_id, order_item_id)` | `order_id`、`order_item_id` 订单内明细序号、`product_id`、`seller_id`；`shipping_limit_date` 交付承运商期限、`price` 商品金额、`freight_value` 明细运费 |
| olist_order_payments_dataset.csv / raw_order_payments | 一条支付记录，键为 `(order_id, payment_sequential)` | `order_id`、`payment_sequential` 支付序号、`payment_type` 支付方式（VARCHAR(32)）、`payment_installments` 分期数、`payment_value` 支付金额 |
| olist_order_reviews_dataset.csv / raw_order_reviews | 一条评价记录，`review_id` 和 `order_id` 都可能重复，源序号用于追溯 | `review_id`、`order_id`、`review_score` 评分；`review_comment_title` 标题、`review_comment_message` 正文（均为 TEXT）；`review_creation_date` 创建、`review_answer_timestamp` 作答 |
| olist_products_dataset.csv / raw_products | 一个商品，`product_id` 为键 | `product_id`、`product_category_name` 葡语品类（VARCHAR(120)）；`product_name_lenght` 名称长度、`product_description_lenght` 描述长度、`product_photos_qty` 图片数、`product_weight_g` 克重、`product_length_cm` 长、`product_height_cm` 高、`product_width_cm` 宽 |
| olist_sellers_dataset.csv / raw_sellers | 一个商家，`seller_id` 为键 | `seller_id`、`seller_zip_code_prefix` 商家邮编前缀、`seller_city` 城市（VARCHAR(120)）、`seller_state` 州 |
| product_category_name_translation.csv / raw_category_translation | 一个葡语品类的英文映射，`product_category_name` 为键 | `product_category_name` 葡语品类、`product_category_name_english` 英语品类（均为 VARCHAR(120)） |

## 实际关联基数

| 关系 | 本地样本验证 |
| --- | --- |
| 订单 ↔ 客户 | 以 `customer_id` 双向全匹配，1 对 1。`customer_unique_id` 可以跨多个订单客户记录出现 |
| 订单 → 商品明细 | 1 对 0–21，775 笔订单没有明细。全部明细回连到订单 |
| 订单 → 支付 | 1 对 0–29，1 笔订单没有支付记录。全部支付回连到订单 |
| 订单 → 评价 | 1 对 0–3，768 笔订单没有评价。全部评价回连到订单，原始组合键 `(order_id, review_id)` 唯一 |
| 商品 → 商品明细、商家 → 商品明细 | 1 对多，单商品最多 527 条明细，单商家最多 2,033 条明细。明细侧两个键均全匹配 |
| 商品 → 品类翻译 | 多对 0–1，610 个商品缺品类，13 个有品类但匹配不到翻译 |
| 客户或商家 ↔ 地理邮编 | 多对多，存在重复地理观测和未匹配邮编，本轮只核查其关联情况 |

双向匹配行数、未匹配原因和最大基数见[关联结果](../outputs/tables/02_relationships.csv)。

## 城市、订单和交易金额的使用约定

- 下单地区取客户表所在州或城市。城市名称需要跨州时，以州与城市组成地理键。
- 订单状态、签收时间与各阶段事件时间分别记录。评价按作答时间选代表值，再按订单关联。
- 金额以 BRL 计。商品金额、运费与支付金额分别保留。`shipping_limit_date` 是商品明细字段，不能直接与订单级承运事件作商家准时率。

## 分析表字段

MySQL 的逐字段类型、列序、可空性与索引见 [模型字段清单](../outputs/tables/04_model_fields.csv)。导出使用 UTF-8 BOM。以下空值约定在 Power BI 中保留为空。

| 订单级 `order_analysis` 字段 | 定义与使用 |
| --- | --- |
| `order_id`、`customer_id`、`customer_unique_id` | 订单主键、下单客户记录键、跨订单客户标识 |
| `customer_state`、`customer_city`、`customer_zip_code_prefix` | 下单客户地区。州为主要区域分组维度，邮编前缀保留前导零 |
| `order_status`、`is_delivered`、`is_business_order` | 源订单状态、已送达标记、已送达且具有商品明细的经营标记 |
| `order_purchase_timestamp`、`purchase_date`、`purchase_month` | 购买时间、购买日、购买月首日 |
| `in_main_window`、`purchase_month_partial` | 2017-01 至 2018-08 的购买队列标记、2017-01 覆盖风险标记 |
| `item_count`、`seller_count`、`payment_count` | 明细行数、订单内不同商家数、支付行数。来源无记录时为 0 |
| `merchandise_amount`、`freight_amount`、`payment_amount` | 各来源按订单聚合的商品、运费、支付额，单位 BRL。来源无记录时留空 |
| `order_approved_at`、`order_delivered_carrier_date`、`order_delivered_customer_date`、`order_estimated_delivery_date` | 确认、交承运商、签收、预计送达的源时间 |
| `approval_seconds`、`preparation_seconds`、`transit_seconds`、`delivery_seconds` | 确认、发货准备、运输、购买至签收时长，单位秒。该项无效时留空 |
| `days_vs_estimate`、`is_late` | 签收日减预计日的日历天数、是否严格晚于预计日。承诺比较无效时留空 |
| `delivery_valid`、`promise_valid`、`all_stages_valid` | 有效配送时长、有效承诺比较、三阶段共同有效样本标记 |
| `approval_before_purchase`、`carrier_before_approval`、`delivery_before_carrier`、`carrier_before_purchase`、`delivery_before_purchase`、`delivery_before_approval`、`estimate_before_purchase_day` | 对应源时间逆序标记。时间缺失另看原字段 |
| `delivered_missing_customer_date`、`non_delivered_has_customer_date` | 送达状态与签收时间存在性不一致的两类标记 |
| `review_id`、`review_source_row`、`review_rows` | 代表评价 ID、原 CSV 记录号、该订单全部评价记录数 |
| `review_score`、`review_creation_date`、`review_answer_timestamp`、`has_comment_message` | 代表评分、创建日、作答时间、是否有正文。无代表评价时留空 |
| `review_created_before_purchase_day`、`review_answered_before_purchase`、`review_answered_before_creation`、`review_timing_suspect` | 三种评价时间可疑标记及其并集。创建时间按日期判断，作答按时间戳判断 |

| 明细级 `item_analysis` 字段 | 定义与使用 |
| --- | --- |
| `order_id`、`order_item_id`、`product_id`、`seller_id` | 前两字段构成明细键，后两字段为商品与商家键 |
| `price`、`freight_value`、`shipping_limit_date` | 明细商品金额、运费，单位 BRL，以及源发货期限 |
| `product_category_name`、`category_label`、`category_mapping_status` | 原葡语品类、分析用标签、映射状态 |
| `product_weight_g`、`product_length_cm`、`product_height_cm`、`product_width_cm` | 商品重量及尺寸，原值保留 |
| `seller_state`、`seller_city`、`seller_zip_code_prefix` | 商家地区和邮编前缀 |
| `customer_id`、`customer_unique_id`、`customer_state`、`customer_city`、`order_status`、`purchase_date`、`purchase_month`、`in_main_window`、`is_business_order` | 从订单层下传的筛选字段 |
| `is_cross_state_item` | 当前明细商家州与下单客户州不同，两侧任一缺失时留空 |
| `order_delivery_valid`、`order_promise_valid`、`order_is_late`、`order_days_vs_estimate`、`order_review_score`、`order_review_timing_suspect` | 从订单层下传的履约与评价。做分组分析时先按组和 `order_id` 去重 |

模型导入时，ID、州及邮编使用文本，月、日使用日期，原事件时间使用日期/时间，金额使用固定小数，数量、时长与标记使用整数。订单到明细按 `order_id` 是 1 对多。需要按品类或商家过滤订单指标时，用命中的不同订单 ID 建立筛选，避免在明细表直接平均订单评分或累加订单级时长。主窗口按 `in_main_window = 1` 筛选，两份 CSV 均覆盖全期。

Power BI 导入独立的`order_analysis_bi.csv`（本地生成，见[复现说明](../data/README.md)）。它保留 53 个原字段并追加 13 个字段。新增的实际与阶段天数使用小数类型，日历天、余量及分组编号用整数。明细继续使用原商品明细分析表。[指标定义](metrics_definition.md)

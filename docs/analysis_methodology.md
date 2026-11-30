# 分析方法与执行计划

1. 读取并核对九张 CSV 的表头、源行数和 SHA-256。在 MySQL 导入带源记录序号的暂存表，以型别校验和表级行数核对保护入口。
2. 从订单状态、购买月、活跃天数、评价及主要数值理解覆盖范围。以分组后的双向关联检查记录缺失、未匹配键及最大匹配数，避免为检验地理关系产生大量连接结果。
3. 将数据问题转成可追溯的清洗候选。履约保留异常标记并按阶段选有效样本，评价保留源记录号并选订单代表值，品类保留缺失原因和原名。验证候选行数、唯一性、有效性及品类连接的金额守恒。
4. 口径确认后构建订单级、商品明细级事实表。订单金额、运费与支付分别聚合，评价派生表一单一行。对照原始等值条件验证行数、唯一性、金额及分母，导出两张建模 CSV。
5. 先经营趋势与结构，再履约及异常群体，最后检验评价关联。交易额变化拆为购买人数、人均订单数、笔单价。优先检查贡献量高且异常率高的群体，保留样本量、时间与分组范围，再通过同期、同类订单与阶段指标检视可能解释。跨组评价比例比较需给出有效评分数和覆盖率。
6. 保留 Power BI 三页搭建说明与自主探索练习。最终作品使用同源订单与商品明细在网页计算，已通过实际 Edge 对账。两种展示均使用独立的度量粒度和去重订单集合。[指标定义](metrics_definition.md)、[网页测试](web_dashboard_test_log.md)

## 首轮查询索引

各业务查询的假设与结果解释见 [首轮业务报告](../reports/business_analysis_report.md)。下面链接指向实际 MySQL 输出。

### 经营表现

| 业务问题 | 方法与分母 | 查询结果 |
| --- | --- | --- |
| 经营规模 | 按全期和主窗对照订单、客户、金额和单价 | [CSV](../outputs/tables/05_business_summary.csv) |
| 月度变化 | 以连续月份计算当月金额、笔单价和环比 | [CSV](../outputs/tables/05_business_monthly.csv) |
| 首月风险 | 比较端点及同月累计，重算 2017-02 起点 | [CSV](../outputs/tables/05_growth_sensitivity.csv) |
| 异常变动来源 | 按同向金额极值抽取月份，依次替换人数、频次和笔单价 | [CSV](../outputs/tables/05_anomaly_bridge.csv) |
| 异常是否集中 | 分别按明细品类和订单州对账金额净变化 | [CSV](../outputs/tables/05_anomaly_segment_changes.csv) |
| 品类集中度 | 按商品金额降序累计至 80% 边界 | [CSV](../outputs/tables/05_category_pareto.csv) |
| 地区结构 | 聚合客户州交易额、订单量、购买人数和笔单价 | [CSV](../outputs/tables/05_state_performance.csv) |
| 窗口内复购 | 以跨订单客户 ID 聚合 1 单、2 单、3 单以上 | [CSV](../outputs/tables/05_repeat_purchase.csv) |

### 履约效率

| 业务问题 | 方法与分母 | 查询结果 |
| --- | --- | --- |
| 总体配送与送达 | 全期、主窗分别计算送达率、有效时长及分位数 | [CSV](../outputs/tables/06_delivery_summary.csv) |
| 履约高峰 | 订单购买月计算尾部时长、承诺时长、延迟率和延迟贡献 | [CSV](../outputs/tables/06_delivery_monthly.csv) |
| 阶段耗时构成 | 同时给各阶段有效量和三阶段交集上的用时份额 | [CSV](../outputs/tables/06_stage_composition.csv) |
| 地区优先级 | 按客户州比较延迟量、率、贡献 | [CSV](../outputs/tables/06_delivery_by_state.csv) |
| 跨州路线表现 | 订单依全同州、全跨州、混合、缺州或无明细分组 | [CSV](../outputs/tables/06_delivery_by_route.csv) |
| 同州内路线差异 | 固定客户州，比较纯同州与纯跨州，分别给承诺时长 | [CSV](../outputs/tables/06_state_route_comparison.csv) |
| 品类与商家共现 | 先按组和订单去重，用主窗全体延迟单作贡献分母 | `06_delivery_by_category_seller.csv`（本地生成，见[复现说明](../data/README.md)） |
| 峰值环节 | 使用峰值及相邻月份的共同样本比较三段与承诺时长 | [CSV](../outputs/tables/06_peak_month_stage_check.csv) |
| 峰值地区变化 | 按客户州比较延迟峰值月与上月的量及率 | [CSV](../outputs/tables/06_peak_month_state_check.csv) |

### 客户体验

| 业务问题 | 方法与分母 | 查询结果 |
| --- | --- | --- |
| 评分整体表现 | 比较全期、主窗与主窗送达队列的均分、覆盖及好差评率 | [CSV](../outputs/tables/07_rating_summary.csv) |
| 评分分布 | 对主窗有评分订单按 1–5 分计数 | [CSV](../outputs/tables/07_score_distribution.csv) |
| 评价时间异常 | 原始与代表评价分开审计，创建按日期，作答按时刻 | [CSV](../outputs/tables/07_review_time_audit.csv) |
| 异常是否影响结论 | 订单池固定，剔除时间可疑评分后重算 | [CSV](../outputs/tables/07_review_time_sensitivity.csv) |
| 准时与超期体验 | 按有效承诺分组，对照有评量、覆盖及评分 | [CSV](../outputs/tables/07_rating_by_promise.csv) |
| 严重程度与差评 | 按超期天数分桶，展示有评分母与差评率 | [CSV](../outputs/tables/07_rating_by_delay_days.csv) |
| 地区体验优先级 | 结合州的经营规模、差评量与延迟表现 | [CSV](../outputs/tables/07_state_experience.csv) |
| 同类同期差异 | 客户州、购买月、路线相同且两侧各有 30 条时间合格评分时对比 | [CSV](../outputs/tables/07_matched_feedback_groups.csv) |
| 分层结果是否一致 | 按保留组的延迟有评数加权两侧差评率并报告覆盖 | [CSV](../outputs/tables/07_matched_feedback_summary.csv) |
| 重点州环节 | 在前三延迟量州内对照准时和延迟订单的共同样本阶段耗时与差评 | [CSV](../outputs/tables/07_priority_state_stage_experience.csv) |

发布前用 [建模校验](../outputs/tables/04_model_validation.csv) 与 [分析校验](../outputs/tables/07_analysis_validation.csv) 校对行数、金额、样本分母和分层条件。Python 另以十进制检查月度、州与品类的金额合计，核对异动桥及评价分桶。

## BI 扩展与峰值跟进

阶段 08 复用两张已验证的分析 CSV。按主窗和全期核对经营、履约和评价指标，按主窗订单路线复核各组计数。附加核查仅对 2018 年 2–4 月的 SP、MG、RJ 纯同州与纯跨州订单，比较有效承诺样本量、实际与承诺日历天、余量、P90 和延迟率。[BI 参考值](../outputs/tables/08_powerbi_reference.csv)、[峰值核查](../outputs/tables/08_peak_route_diagnostic.csv)

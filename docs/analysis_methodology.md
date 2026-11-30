# 分析方法与执行记录

1. 导入验证核对了九张 CSV 的表头、源行数和 SHA-256。MySQL 暂存表保留源记录序号，并核对字段类型和表级行数。
2. 探索阶段按订单状态、购买月、活跃天数、评价和主要数值检查覆盖范围，并在分组后的双向关联中确认记录缺失、未匹配键和最大匹配数。
3. 清洗保留履约异常标记、评价源记录号及品类缺失原因。各阶段使用独立的有效样本，评价按订单选取代表值。清洗断言核对了行数、唯一性、有效性及品类连接前后的金额。
4. 建模阶段分别构建了订单级和商品明细级事实表。订单金额、运费与支付分别聚合，代表评价每单一行。模型通过行数、唯一性、金额和分母校验后导出两张 CSV。
5. 业务分析依次核对经营趋势、异常履约群体及评分差异。归因按购买人数、人均订单数和笔单价拆解交易额。履约分析结合延迟量、延迟率、路线和阶段指标，对比评分时报告了各组有效评分数和覆盖率。
6. 本地 V2 工作台使用同源订单和商品明细完成 Edge 对账，按指标粒度汇总并在相应粒度去重。已发布的网页使用独立模拟数据验证同一套交互。[指标定义](metrics_definition.md)、[网页测试](web_dashboard_test_log.md)

## 业务查询索引

下表链接指向实际 MySQL 输出，业务问题、方法与结论见[业务数据分析报告](../reports/business_analysis_report.md)。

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

建模与分析校验核对了行数、金额、样本分母和分层条件。Python 另用十进制核对月度、州与品类的金额合计、逐项替换结果及评价分桶。[建模校验](../outputs/tables/04_model_validation.csv)、[分析校验](../outputs/tables/07_analysis_validation.csv)

## BI 扩展与峰值跟进

阶段 08 复用两张已验证的分析 CSV。按主窗和全期核对经营、履约和评价指标，按主窗订单路线复核各组计数。附加核查仅对 2018 年 2–4 月的 SP、MG、RJ 纯同州与纯跨州订单，比较有效承诺样本量、实际与承诺日历天、余量、P90 和延迟率。[BI 参考值](../outputs/tables/08_powerbi_reference.csv)、[峰值核查](../outputs/tables/08_peak_route_diagnostic.csv)

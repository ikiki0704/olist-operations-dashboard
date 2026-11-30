# 技术实现｜MySQL 分析与浏览器工作台

这份文档说明两份核心作品背后的数据链路、代表查询和验证方式。完整 SQL 供复现，业务判断和产品交互分别见[业务报告](../reports/business_analysis_report.md)与[产品报告](../reports/product_design_report.md)。

## 数据链路与职责

```mermaid
flowchart LR
    A["Olist 九张源 CSV"] --> B["Python 校验与加载"]
    B --> C["MySQL 质检、清洗与建模"]
    C --> D["订单表 / 商品明细表"]
    D --> E["经营、履约、评价 SQL"]
    E --> F["聚合 CSV、图表与业务报告"]
    D --> G["BI 字段 + 明细 JSON"]
    G --> H["本地 Web Worker 内重算"]
    I["本地双 CSV 校验"] --> H
    H --> J["HTML、CSS、SVG 实时展示"]
    K["独立生成的模拟 JSON"] --> L["GitHub Pages 静态站点"]
    L --> M["同一套 Worker 与页面逻辑"]
    I --> M
```

Python 负责读取文件、保护类型、调用 MySQL CLI 和发布导出结果。MySQL 负责按粒度聚合、窗口计算、时间规则与校验。浏览器在已建模快照内按选择重新计算。工作台无需直接连接数据库。Power BI 衍生表是网页导出的上游之一，分析口径来自相同模型。[执行入口](../scripts/run_analysis.py)、[BI 导出](../scripts/build_powerbi_data.py)、[网页打包](../dashboard/web/prepare_data.py)

一对多关联前，先分别聚合商品与支付，再从订单左连客户、代表评价和有效履约。商品分析单独保留明细，避免品类筛选时重复分摊订单总额。客户用下单记录键连接，用跨单客户键计人数。商品和支付金额各自与来源比对，空值留空。[字典](data_dictionary.md)、[清洗记录](cleaning_log.md)、[模型校验](../outputs/tables/04_model_validation.csv)

## 如何沿源码复核业务结论

| 业务问题 | 实际实现位置 | 核验方式 |
| --- | --- | --- |
| 哪些月份可能覆盖不足 | [01 连续月份](../sql/01_data_exploration.sql#L54) | 递归 CTE 构造自然月，左连订单并核对活跃日 |
| 时间缺失和逆序怎样识别 | [02 时间标记](../sql/02_data_quality.sql#L532) | 订单保留，分别标记延迟、状态冲突和时序异常 |
| 多次评价如何选一个代表值 | [03 评价窗口](../sql/03_data_cleaning.sql#L3) | 按订单和作答时间排序，保留源记录号 |
| 时长与延迟为何用不同单位 | [03 履约清洗](../sql/03_data_cleaning.sql#L36) | 有效实耗算秒，预计兑现按自然日 |
| 怎样避免 JOIN 放大金额 | [04 预聚合再连接](../sql/04_data_modeling.sql#L5) | 用订单键核对单量和逐单金额，再核总额 |
| 环比如何保证自然上月 | [05 环比](../sql/05_business_performance.sql#L37) | 连续月上用 LAG，同时标记不足覆盖 |
| 异动因子如何对齐净变动 | [05 逐项替换](../sql/05_business_performance.sql#L86) | 比对人数、频次、笔单价三项与金额净差 |
| 怎样算品类累计贡献 | [05 品类](../sql/05_business_performance.sql#L132) | 明细品价加总，按金额排名与累计 |
| P90 是怎样得到的 | [06 履约汇总](../sql/06_delivery_analysis.sql#L4) | 排序有效秒数，取 ceil(0.90×n) 并换算日 |
| 同类路线如何排查峰值 | [08 路线诊断](../sql/08_powerbi_preparation.sql#L105) | 按购买月、客户州和路线比较承诺、实际与尾部 |
| 评价如何减少部分构成差异 | [07 分层及标准化](../sql/07_customer_experience.sql#L123) | 固定州、月、路线，过滤时点异常和小样本，两侧用同一组权重 |

例如逐项替换按 C×F×P 计算。把 10 月的 C 换成 11 月人数后，再更新 F、P。SQL 输出金额差，校验三项加总。网页 V2 读取用户选择月份，以相同顺序重算。[金额对账](../outputs/tables/05_anomaly_bridge.csv)、[指标定义](metrics_definition.md)

## 网页运行、筛选与导入

| 部件 | 作用 |
| --- | --- |
| [HTML](../dashboard/web/dist/index.html) 与 [CSS](../dashboard/web/dist/styles.css) | 提供导航、表单、焦点提示和布局 |
| [页面控制器](../dashboard/web/dist/app.js) | 保存当前页和条件，发出重算请求，只采用最新请求的答复 |
| [Worker](../dashboard/web/dist/worker.js) 与 [指标计算](../dashboard/web/dist/metrics.js) | 加载紧凑 JSON 并常驻内存，对订单与明细分别聚合。金额用整数分，日期使用购买月 |
| [页面模板](../dashboard/web/dist/views.js) 与 [SVG 图表](../dashboard/web/dist/charts.js) | 将聚合值显示为表格、趋势、瀑布及气泡图 |
| [导入](../dashboard/web/dist/import-data.js) 与 [诊断规则](../dashboard/web/dist/diagnostics.js) | 校验两表后原子切换，按有效分母和最小样本量触发提示 |

**真实 Olist 对账｜2018 年 2 至 3 月、RJ 州。** Worker 用 RJ 子集生成州内指标和路线表，另用同月份、同路线的全州订单算参照。选择 RJ 后，2,254 笔平台延迟和 13,558 笔有效承诺仍用于动态基准 16.6249%，RJ 的 597 笔延迟作为分子计算州贡献。风险与评分各用其有效分母。零分母留空，相邻期间不足或分组样本不足时提示，不自动升入优先级。[实测记录](web_dashboard_test_log.md)

**浏览器导入｜双 CSV 校验与切换。** Worker 解析 UTF-8，检查列、类型、订单键、明细键和关联，再对账逐单金额、路线和标记。通过后以新模型重建月份、州、路线与品类，清空旧缓存。若任一项失败保留前一模型。文件只在标签页内存处理。浏览器验证以独立 10 笔订单、9 条明细测试源覆盖失败、恢复与刷新，全量原分析 CSV 使用同一解析器在 Node.js 核验。[CSV 契约](../dashboard/web/README.md)

## 验证与交付边界

| 验证层 | 证据 |
| --- | --- |
| 数据质量 | 哈希、字段、空值、重复、关系和时序。14 项清洗断言 |
| 模型 | 主键、关联行数、逐单金额及有效标记。21 项模型断言 |
| SQL 业务与 BI | 业务 10 项、BI 15 项，包含聚合、分母与衍生字段对账 |
| 真实本地网页 | Edge 15 组检查，覆盖业务数值和操作路径，记录 0 条浏览器错误 |
| 线上 GitHub Pages | 使用 `dist` 内的静态文件与独立模拟快照。Edge 完成线上交互和仓库展示共 5 组检查，记录 0 条浏览器错误 |

证据见[清洗](../outputs/tables/03_cleaning_validation.csv)、[模型](../outputs/tables/04_model_validation.csv)、[业务](../outputs/tables/07_analysis_validation.csv)、[BI](../outputs/tables/08_powerbi_validation.csv)与[浏览器测试](web_dashboard_test_log.md)。

已上线的工作流在构建时生成模拟 JSON，通过目录白名单检查后发布 `dashboard/web/dist`。真实订单分析和 SQL 对账使用本地快照，业务口径见指标字典。州级路线表示客户州与商家州的关系，阈值用于运营排查提示。[在线工作台](https://ikiki0704.github.io/olist-operations-dashboard/)、[部署记录](https://github.com/ikiki0704/olist-operations-dashboard/actions/runs/46345696946)

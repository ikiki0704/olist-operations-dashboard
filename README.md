# Olist 电商运营分析工作台｜履约异常与客户体验

项目分析了 Olist 巴西电商历史订单中的经营波动、承诺送达偏差与客户评价，识别出值得优先排查的州和配送路线。已发布的 V2 工作台将 SQL 分析方法转化为可交互的月度复盘、履约下钻和双 CSV 导入。

## 在线体验

**[打开已发布的 V2 工作台](https://ikiki0704.github.io/olist-operations-dashboard/)**

在线工作台默认使用独立模拟数据，支持月度归因、履约监控、体验诊断和本地 CSV 导入。两份报告中的业务结论、分析图表和界面截图使用真实 Olist 历史数据。

## 两份核心报告

| 作品 | 阅读重点 |
| --- | --- |
| [业务数据分析报告](reports/business_analysis_report.md) | 梳理分析口径、异常下钻、重点路线和待验证的运营策略 |
| [产品设计与实现报告](reports/product_design_report.md) | 记录四页界面、三个核心功能、V1 到 V2 的迭代及上线验收 |

## 数据规模与三项发现

九张 CSV 共 **1,550,922 条记录**。模型覆盖 **99,441 笔订单、112,650 条商品明细**。主窗为 **2017-01 至 2018-08**，包含 99,092 笔下单、96,211 笔经营订单，商品交易额 **13,181,027.13 BRL**。[来源与规模](outputs/tables/01_source_manifest.csv)、[经营汇总](outputs/tables/05_business_summary.csv)

1. **2017 年 11 月交易额环比增长 52.37%。** 购买人数是最大正贡献，当月延迟率从 4.18% 升至 12.40%，可沿订单增量发生的队列核查备货和运力。[金额拆解](outputs/tables/05_anomaly_bridge.csv)、[月度履约](outputs/tables/06_delivery_monthly.csv)
2. **2018 年 3 月延迟率升到 18.96%，平均配送时长同期下降。** 相比 2 月，承诺平均缩短约 2.50 天，余量收窄，P90 从 31.018 天增至 32.185 天。分路线后，MG 全跨州和 SP 全同州的实际时长变化方向不同。[月度履约](outputs/tables/06_delivery_monthly.csv)、[路线诊断](outputs/tables/08_peak_route_diagnostic.csv)
3. **延迟组差评率 62.42%，准时组 9.25%。** 49 个满足双侧样本门槛的同类分组方向一致。RJ 跨州适合优先排查，SP 可关注规模化履约流程。[评价对照](outputs/tables/07_rating_by_promise.csv)、[分层结果](outputs/tables/07_matched_feedback_summary.csv)、[州结果](outputs/tables/06_delivery_by_state.csv)

## 四个网页模块

以下均为真实 Olist 数据在本地 V2 界面的截图。

<table>
<tr>
<td width="50%"><strong>经营表现</strong><br>规模、月度环比、品类结构和两期归因。<br><img src="assets/screenshots/olist-business.png" alt="经营表现" width="100%"></td>
<td width="50%"><strong>履约监控</strong><br>点击异常月份，联动地区、配送尾部与阶段。<br><img src="assets/screenshots/olist-delivery.png" alt="履约监控" width="100%"></td>
</tr>
<tr>
<td width="50%"><strong>体验诊断</strong><br>比较承诺余量、评价与路线，查看风险优先级。<br><img src="assets/screenshots/olist-diagnosis.png" alt="体验诊断" width="100%"></td>
<td width="50%"><strong>数据管理</strong><br>查看覆盖范围、下载模板、校验双表及恢复示例。<br><img src="assets/screenshots/olist-data.png" alt="数据管理" width="100%"></td>
</tr>
</table>

## V1 到 V2

V1 用三个页面验证筛选与 SQL 对账。体验后将固定的经营拆解扩展到任意可比月份，增加双 CSV 导入，风险页提供历史、动态和自定义基准及最小样本提示。当前诊断随顶部条件变化，历史案例单独呈现。本地真实数据版本通过 **15 组 Edge 检查**，线上演示及仓库展示通过 **5 组 Edge 检查**，两次均记录 0 条浏览器错误。[测试日志](docs/web_dashboard_test_log.md)

## 项目结构与技术流程

```text
.
├── README.md
├── reports/                    # 两份核心作品
├── docs/                       # 指标、数据字典、方法、实现与测试
├── sql/                        # 01–08 MySQL
├── scripts/                    # 分析执行、图表与模拟快照
├── dashboard/web/               # 网页源码及 dist 静态站点
├── outputs/{tables,charts}/    # 审核后的聚合结果与图表
├── assets/screenshots/         # V1 与 V2 真实截图
├── data/README.md              # 来源、许可与复现
└── .github/workflows/pages.yml # 手动发布静态站点
```

MySQL 完成探索、质量检查、双粒度建模和分析。Python 负责导入、导出及 JSON 准备。浏览器 Worker 按条件聚合，JavaScript 与 SVG 渲染结果。订单层保留计人、承诺和评价，明细层用于品类和商家。[技术实现](docs/technical_implementation.md)、[指标定义](docs/metrics_definition.md)

## 本地运行及复现

从根目录生成模拟快照并启动静态服务，随后打开[本地页面](http://127.0.0.1:8000/)。生成命令会替换发布副本中的启动快照。

```powershell
python -X utf8 scripts/generate_pages_demo.py
python -m http.server 8000 --bind 127.0.0.1 --directory dashboard/web/dist
```

在本地重现真实 Olist 分析时，将九张 CSV 放入 `data/raw/`，再生成模型、BI 数据与真实网页快照。示例使用 Windows 本机 MySQL 8.0，路径按实际安装调整。

```powershell
$mysqlExe = 'C:/Program Files/MySQL/MySQL Server 8.0/bin/mysql.exe'
python -X utf8 scripts/run_analysis.py --mysql $mysqlExe --isolated
python -X utf8 scripts/build_powerbi_data.py --mysql $mysqlExe --isolated
python -X utf8 dashboard/web/prepare_data.py
```

连接已配置的项目分析库时，可用 `--mysql-arg=--login-path=olist` 替换 `--isolated`。这两步使用专用库 `olist_portfolio`、`olist_portfolio_bi`，会重建其项目暂存表。[网页运行及 CSV 契约](dashboard/web/README.md)

已发布的 GitHub Pages 版本由手动工作流构建。部署时独立生成模拟快照，发布目录为 `dashboard/web/dist`。[工作流](.github/workflows/pages.yml)、[成功部署记录](https://github.com/ikiki0704/olist-operations-dashboard/actions/runs/46345696946)

## 数据来源、许可与项目边界

来源为 **Brazilian E-Commerce Public Dataset by Olist**。数据卡标注 **CC BY-NC-SA 4.0**。本项目清洗、建模并聚合了源数据，公开仓库展示聚合结果、图表和截图。完整记录和真实网页快照保留在本地。复用材料时适用的署名、非商业使用和相同方式共享要求见许可文本，项目代码的授权范围单独确定。[Olist 数据卡](https://www.kaggle.com/olistbr/brazilian-ecommerce)、[许可](https://creativecommons.org/licenses/by-nc-sa/4.0/)

这是个人实践。本人参与问题定义、口径讨论、分析审核、产品需求和体验反馈，Codex 辅助实现、运行与测试。数据是历史快照，缺少营销和逐站物流信息，评分对应整笔订单。结果用于提出排查和验证方向，项目未实施业务策略或测量提升。

[数据来源及发布许可](data/README.md)

# 数据来源、许可与复现

[Olist 数据卡](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)由 Olist 发布，标注 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)。本项目使用该历史快照进行质量检查、清洗、建模、聚合与可视化。报告、图表、截图和保留的聚合证据来自真实 Olist 分析。

公开仓库保留来源署名、许可链接和聚合证据。完整订单、商品、客户、支付、评价记录以及真实 JSON 快照留在本地。引用或再分发聚合表、图表、截图及其他 Olist 衍生材料时，适用的署名、非商业使用与相同方式共享要求见原许可。项目代码授权范围单独确定。若考虑开放真实网页快照，还需复核许可与字段范围，因为浏览器可以下载完整的启动文件。

## 本地复现真实数据

1. 从数据卡获取九张 CSV，在项目根目录创建 `data/raw/` 并保存源文件。文件名、行数及哈希见[原始来源清单](../outputs/tables/01_source_manifest.csv)。
2. 按[根目录 README](../README.md#本地运行及复现)执行 MySQL 与 Python。会在本地生成 `data/cleaned/item_analysis.csv`、`dashboard/powerbi/data/order_analysis_bi.csv` 和 `dashboard/web/dist/data/analysis.json`。可选绘图需安装 Matplotlib，再运行 `python scripts/build_portfolio_charts.py`。
3. 两份完整含标识的结果表可通过同一流程复现。`02_shipping_deadline_tail.csv` 含订单键，`06_delivery_by_category_seller.csv` 的商家维度含商家键。公开仓库保留相应 SQL 及已审核的汇总表。

## 默认模拟示例与 Pages

已发布的工作台默认显示 2025-01 至 2025-06 的独立模拟源，包含 600 笔虚构订单及 686 条虚构明细。生成脚本的输入只有内置的模拟规则。页面标记模拟来源，并隐藏 Olist 历史案例。[在线工作台](https://ikiki0704.github.io/olist-operations-dashboard/)、[模拟数据生成脚本](../scripts/generate_pages_demo.py)

`dashboard/web/dist/data/analysis.json` 是生成文件，已加入 Git 忽略。仓库已通过 GitHub Actions 手动部署。构建独立生成模拟快照，核对静态文件范围，再将 `dashboard/web/dist` 上传为 Pages 发布产物。子路径、来源标记、导航和筛选已在线核验。[工作流](../.github/workflows/pages.yml)、[实测记录](../docs/web_dashboard_test_log.md#github-pages-上线后的复核)

# 数据来源、许可与复现

[Olist 数据卡](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)由 Olist 发布，标注 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)。本项目使用该历史快照进行质量检查、清洗、建模、聚合与可视化。报告、图表、截图和保留的聚合证据来自真实 Olist 分析。

上传前应确认求职作品集这一公开使用场景与许可兼容，核对数据归属与署名、非商业使用及相同方式共享要求是否适用于保留的聚合表、图表和截图。项目代码授权单独决定。完整订单、商品、客户、支付、评价记录以及网页真实 JSON 快照留在本地。浏览器能下载完整的网页启动快照，公开真实版本前需另行确认数据许可和字段范围。

## 本地复现真实数据

1. 从数据卡获取九张 CSV，在项目根目录创建 `data/raw/` 并保存源文件。文件名、行数及哈希见[原始来源清单](../outputs/tables/01_source_manifest.csv)。
2. 按[根目录 README](../README.md#本地运行及复现)执行 MySQL 与 Python。会在本地生成 `data/cleaned/item_analysis.csv`、`dashboard/powerbi/data/order_analysis_bi.csv` 和 `dashboard/web/dist/data/analysis.json`。可选绘图需安装 Matplotlib，再运行 `python scripts/build_portfolio_charts.py`。
3. 两份完整含标识的结果表可通过同一流程复现。`02_shipping_deadline_tail.csv` 含订单键，`06_delivery_by_category_seller.csv` 的商家维度含商家键。发布包保留相应 SQL 及可公开候选的汇总表。

## 默认模拟示例与 Pages

[模拟数据生成脚本](../scripts/generate_pages_demo.py)独立生成虚构月份、地区、订单及明细，不读取任何真实数据。默认网页明确标记模拟来源，并隐藏真实历史案例。真实报告可继续独立阅读。

`dashboard/web/dist/data/analysis.json` 由各自的数据准备脚本生成，已加入 Git 忽略。准备发布时，核对实际 Git 暂存范围与历史记录，避免提交本地记录级数据、环境文件或凭据。启用仓库 Settings → Pages → GitHub Actions 后，可在 Actions 手动运行[工作流](../.github/workflows/pages.yml)。构建重新生成模拟快照，校验文件范围后仅把 `dashboard/web/dist` 上传为 Pages artifact。部署后检查项目子路径、来源标记、四页导航和筛选，再更新 README 的体验入口。[GitHub Pages 工作流说明](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)

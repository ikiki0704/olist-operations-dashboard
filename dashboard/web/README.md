# Olist 电商运营分析工作台 V2

已发布版本默认加载独立模拟数据。本地版本可生成同一份模拟快照，也可使用本地真实 Olist 分析表进行 SQL 对账。[在线工作台](https://ikiki0704.github.io/olist-operations-dashboard/)、[测试记录](../../docs/web_dashboard_test_log.md)

## 本地运行

从仓库根目录生成独立模拟数据并启动静态文件服务。生成命令会替换当前启动快照。

```powershell
python -X utf8 scripts/generate_pages_demo.py
python -m http.server 8000 --bind 127.0.0.1 --directory dashboard/web/dist
```

在浏览器打开[本地工作台](http://127.0.0.1:8000/)。通过 HTTP 加载 JavaScript 模块、Web Worker 和明细数据。服务只发送静态文件。

如已在本地按根目录 README 生成或更新真实分析表，用以下命令切换至真实 Olist 数据。

```powershell
python -X utf8 dashboard/web/prepare_data.py
```

脚本读取订单 BI CSV 和原商品明细分析 CSV，检查唯一键、关联与逐单金额，写出独立 JSON。根目录 README 提供来源模型表的复现命令。

## 在页面里操作

- 用左侧导航切换经营表现、履约监控、体验诊断和数据管理。月份和客户州跨业务页共用，路线只作用于体验诊断。
- 用开始月和结束月选择购买队列。默认主窗由当前默认源决定。真实 Olist 数据使用 2017-01 至 2018-08。查看其他月份时切换全期。
- 经营趋势点击月份可查看逐项替换的金额贡献。也可在归因区选两个月。默认结束月对上一自然月，比较月可选当前主窗或全期中所覆盖的月份。增长和下降环比阈值分别默认为 30% 和 20%，点按控件可修改。
- 在履约页点击趋势月份可刷新其它指标与图表，趋势仍保留月间上下文。再次点击或选择「清除月份聚焦」可回到原范围。
- 在诊断页点击矩阵州气泡，可看该州的路线与评分。贡献分母仍为当前时间及路线下的全州延迟订单。切换历史、动态或自定义延迟率基准，调整贡献率或最小样本，查看分类及当前诊断如何联动。
- 「重置筛选」恢复主窗、全部州、全部路线和初始阈值，保留当前页面。

## 数据管理与 CSV 契约

数据管理页提供两份表头模板。本地生成的 `order_analysis_bi.csv` 和 `item_analysis.csv` 符合导入契约。两张表分别选择或拖拽，随后点击「校验并切换数据」。文件按 UTF-8 与逗号分隔解析，允许 BOM、带引号的逗号字段、附加列和任意表头顺序。金额为 BRL，最多两位小数。[数据复现说明](../../data/README.md)

| 表与字段 | 约束 |
| --- | --- |
| 订单键 `order_id`、`customer_unique_id` | 订单 ID 非空且唯一，客户 ID 非空用于购买客户去重 |
| `purchase_month`、`customer_state`、`order_status` | 月份为 `YYYY-MM` 或 `YYYY-MM-01`。客户州可留空并归入地区未知。状态使用 `delivered` 表示已送达 |
| `is_delivered`、`is_business_order`、`item_count`、`merchandise_amount` | 状态和 0/1 标记一致，已送达且有明细才是经营订单。无明细时行数为 0、金额留空。明细价格汇总须按订单精确匹配 |
| `delivery_seconds`、`delivery_valid`、`actual_calendar_days` | 仅有效送达保留时间，秒数与实际日历天须可相容。无效实际值留空 |
| `promised_calendar_days`、`promise_valid`、`is_late`、`delivery_buffer_days`、`delay_band` | 日期承诺与实际时长使用自然日。余量为承诺减实际。负余量等价于延迟。档位依次为 0（准时）、1（迟 1–3 天）、2（4–7 天）、3（8–14 天）、4（15 天或以上）。承诺无效时延迟、余量与档位留空 |
| `approval_seconds`、`preparation_seconds`、`transit_seconds`、`all_stages_valid` | 时间以非负整数秒计，无效留空。三段同时有效时标记为 1，三段秒数和等于总有效配送秒数 |
| `review_score`、`route_group` | 代表评分为 1–5 或空。路线随明细归属，只能是 `all_same_state`、`all_cross_state`、`mixed`、`unknown_state` 或 `no_items` |
| 明细 `order_id`、`order_item_id` | 两者联合唯一，且订单必须存在。序号为正整数 |
| `category_label`、`price`、`seller_state`、`is_cross_state_item` | 品类非空，价格为非负金额。跨州标记须与买卖双方州对应，任一方未知时留空 |
| 可选 `purchase_month_partial` | 0/1 或留空。可标记覆盖不足，同月已填标记须一致。导入日期窗按实际月份确定 |

两表通过校验后一起切换。输入有错时，页面报告字段、记录或订单键，当前数据继续可用。导入文件只保留在当前浏览器标签页内存中，恢复示例或刷新会清除。当前功能处理已清洗建模的表，覆盖率未知时需自行确认部分月份。超大文件的导入速度取决于浏览器可用内存。

## 复核及静态发布

复跑以下真实 Olist SQL 对账前，先准备真实 Olist 快照。实际浏览器检查需要 Node.js 22+ 和已安装的 Edge 或 Chrome。传入浏览器可执行文件路径。

```powershell
node dashboard/web/test_browser.mjs 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'
```

测试启动只监听本机的临时静态服务和无界面浏览器，核对 SQL 结果、筛选和图表联动。浏览器需要能访问本机端口。

已上线的 GitHub Pages 工作流在构建时生成模拟快照，发布范围为 `dashboard/web/dist/`。资源使用相对路径，首页和 Worker 已在 GitHub Pages 仓库子路径实测。[成功部署记录](https://github.com/ikiki0704/olist-operations-dashboard/actions/runs/46345696946)、[实际测试记录](../../docs/web_dashboard_test_log.md#github-pages-上线后的复核)

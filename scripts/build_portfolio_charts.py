"""用已执行的 SQL 结果和已核对的配送分箱生成作品集图表。"""

import argparse
import csv
from decimal import Decimal
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties
from matplotlib.text import Text


ROOT = Path(__file__).resolve().parents[1]
TABLES = ROOT / "outputs/tables"
OUT = ROOT / "outputs/charts"
GREEN, TEAL, ORANGE, SLATE = "#227d68", "#8dc8b4", "#bb533a", "#42566c"


def read(name):
    with (TABLES / (name + ".csv")).open(encoding="utf-8-sig", newline="") as source:
        return list(csv.DictReader(source))


def numeric(rows, field):
    return [float(row[field]) for row in rows]


def axis(ax, title, unit=""):
    ax.set_title(title, loc="left", fontweight="bold", pad=10)
    if unit:
        ax.set_ylabel(unit)
    for name in ("top", "right"):
        ax.spines[name].set_visible(False)
    ax.grid(axis="y", color="#dfebe6", linewidth=.7)
    ax.set_axisbelow(True)


def months(ax, rows):
    ticks = list(range(0, len(rows), 2))
    if ticks[-1] != len(rows) - 1:
        ticks.append(len(rows) - 1)
    ax.set_xticks(ticks)
    ax.set_xticklabels([rows[i]["purchase_month"][2:7] for i in ticks])


def save(fig, name, caption, font):
    fig.text(.02, .025, caption, fontsize=9, color=SLATE)
    for element in fig.findobj(match=Text):
        settings = font.copy()
        settings.set_size(element.get_fontsize())
        settings.set_weight(element.get_fontweight())
        element.set_fontproperties(settings)
    fig.tight_layout(rect=(0, .065, 1, 1), pad=1.4)
    fig.savefig(str(OUT / (name + ".png")), dpi=145, facecolor="white")
    plt.close(fig)


def business_overview(font):
    monthly = read("05_business_monthly")
    categories = read("05_category_pareto")
    states = read("05_state_performance")
    fig = plt.figure(figsize=(11, 6.6))
    trend, pareto, regions = fig.add_subplot(211), fig.add_subplot(223), fig.add_subplot(224)
    amounts = [float(row["merchandise_amount"]) / 10000 for row in monthly]
    trend.plot(range(len(monthly)), amounts, "-o", color=GREEN, markersize=3)
    trend.axvspan(-.3, .3, color="#f7e4d7")
    trend.scatter([10], [amounts[10]], color=ORANGE, zorder=4)
    months(trend, monthly)
    axis(trend, "商品交易额趋势", "万 BRL")
    pareto.plot(range(1, len(categories)+1), numeric(categories,"cumulative_amount_share_pct"), color=GREEN)
    pareto.axhline(y=80, color=ORANGE, linestyle="--", linewidth=1)
    pareto.scatter([18], [float(categories[17]["cumulative_amount_share_pct"])], color=ORANGE, zorder=3)
    pareto.set_xlabel("按商品金额排名的品类累计数")
    axis(pareto, "前 18 个品类贡献超过 80%", "%")
    subset = states[:5][::-1]
    regions.barh(range(len(subset)), numeric(subset,"amount_share_pct"), color=TEAL)
    regions.set_yticks(range(len(subset)))
    regions.set_yticklabels([row["customer_state"] for row in subset])
    regions.set_xlabel("商品交易额占比（%）")
    axis(regions, "按客户州排名前五")
    save(fig,"business-overview","主窗 2017-01 至 2018-08。淡色标记为 2017-01 覆盖不足。来源：05_business_monthly / 05_category_pareto / 05_state_performance",font)


def delivery_overview(font):
    rows = read("06_delivery_monthly")
    fig, axes = plt.subplots(2, 1, sharex=True, figsize=(11, 5.4))
    x = range(len(rows))
    for ax in axes:
        ax.axvspan(13.5, 14.5, color="#f7e4d7")
    axes[0].plot(x,numeric(rows,"late_pct"),"-o",color=ORANGE,markersize=3)
    axis(axes[0],"延迟率在 2018-03 达到主窗峰值","%")
    axes[1].plot(x,numeric(rows,"mean_days"),"-o",color=GREEN,markersize=3,label="均值")
    axes[1].plot(x,numeric(rows,"p90_days"),"-o",color=SLATE,markersize=3,label="P90")
    axes[1].legend(loc="upper left", frameon=False)
    axis(axes[1],"配送时长均值与尾部走势","天")
    months(axes[1], rows)
    save(fig,"delivery-trend","主窗按购买月。延迟率分母为有效承诺订单，时长只使用有效配送订单。来源：06_delivery_monthly",font)


def delivery_distribution(font):
    counts = [0]*5
    with (ROOT / "dashboard/powerbi/data/order_analysis_bi.csv").open(encoding="utf-8-sig", newline="") as source:
        for row in csv.DictReader(source):
            if row["in_main_window"] == "1" and row["delivery_valid"] == "1":
                seconds = int(row["delivery_seconds"])
                counts[sum(seconds >= day*86400 for day in (7,14,21,30))] += 1
    expected = next(row for row in read("08_powerbi_reference") if row["period_scope"] == "main_window")
    assert sum(counts) == int(expected["valid_delivery"])
    assert counts[-1] == int(expected["deliveries_at_least_30_days"])
    stages = [row for row in read("06_stage_composition") if row["delivery_group"] == "all_delivered"]
    fig, (hist, stacked) = plt.subplots(1, 2, figsize=(11, 3.5))
    hist.bar(range(5), counts, color=[TEAL]*4+[ORANGE])
    hist.set_xticks(range(5))
    hist.set_xticklabels(["0–<7","7–<14","14–<21","21–<30","30 及以上"])
    hist.set_xlabel("配送实际天数")
    axis(hist,"配送时长分布","订单数")
    left = 0
    for i,(name,row) in enumerate(zip(("确认","备货","运输"),stages)):
        value = float(row["common_duration_share_pct"])
        stacked.barh([0],[value],left=left,color=[TEAL,GREEN,SLATE][i],height=.35,label=name)
        left += value
    stacked.set_xlim(0,100)
    stacked.set_ylim(-.6,.65)
    stacked.set_yticks([])
    stacked.set_xlabel("共同样本总时长占比（%）")
    stacked.legend(loc="lower center", ncol=3, frameon=False)
    axis(stacked,"共同样本耗时构成")
    save(fig,"delivery-distribution","主窗配送有效 96,203 单，30 天及以上 4,502 单。阶段共同有效 94,819 单。来源：订单 BI 明细 / 08_powerbi_reference / 06_stage_composition",font)


def waterfall(font):
    nov = next(row for row in read("05_anomaly_bridge") if row["purchase_month"] == "2017-11-01")
    fields = ["prior_amount","customer_effect","frequency_effect","ticket_effect","current_amount"]
    exact = [Decimal(nov[key]) for key in fields]
    assert sum(exact[:4]) == exact[-1]
    totals = [float(n)/10000 for n in exact]
    end = [totals[0],totals[0]+totals[1],sum(totals[:3]),sum(totals[:4]),totals[4]]
    start = [0]+end[:3]+[0]
    fig, ax = plt.subplots(figsize=(10,4))
    for i,(low,high) in enumerate(zip(start,end)):
        ax.bar(i, max(abs(high-low),.07), bottom=min(low,high), width=.6, color=[SLATE,GREEN,GREEN,ORANGE,SLATE][i])
        if i<4:
            ax.plot([i+.3,i+.7],[high,high],color="#a6b4b0",linewidth=1)
        label = ("{:+,.2f}" if 0<i<4 else "{:,.2f}").format(exact[i])
        ax.text(i,max(low,high)+2,label,ha="center",fontsize=10)
    ax.set_ylim(0,max(end)*1.15)
    ax.set_xticks(range(5))
    ax.set_xticklabels(["2017-10","购买人数","人均订单数","笔单价","2017-11"])
    axis(ax,"2017 年 11 月商品交易额拆解","万 BRL")
    save(fig,"nov-waterfall","标注为 BRL 原值。按购买人数 → 人均订单数 → 笔单价逐项替换。来源：05_anomaly_bridge",font)


def peak(font):
    data = read("06_peak_month_stage_check")
    x = range(len(data))
    fig, (timing, late) = plt.subplots(1,2,figsize=(11,3.8))
    actual = numeric(data,"mean_actual_calendar_days")
    promised = numeric(data,"mean_promised_calendar_days")
    timing.plot(x,promised,"-o",color=GREEN,label="平均承诺")
    timing.plot(x,actual,"-o",color=SLATE,label="平均实际")
    monthly = {row["purchase_month"]:row for row in read("06_delivery_monthly")}
    timing.bar(x,[-float(monthly[row["purchase_month"]]["mean_days_vs_estimate"]) for row in data],color=TEAL,label="平均余量")
    timing.set_ylim(0,32)
    timing.legend(loc="upper center", ncol=3, frameon=False)
    axis(timing,"承诺、实际及余量","日历天")
    late.plot(x,numeric(data,"late_pct"),"-o",color=ORANGE)
    axis(late,"同一有效承诺样本的延迟率","%")
    for ax in (timing,late):
        ax.set_xticks(list(x))
        ax.set_xticklabels([row["purchase_month"][:7] for row in data])
    save(fig,"peak-diagnosis","2018-02 至 2018-04，按购买月。余量为承诺日历天减去实际日历天。来源：06_peak_month_stage_check / 06_delivery_monthly",font)


def reviews(font):
    scores,bands = read("07_score_distribution"),read("07_rating_by_delay_days")
    fig,(overall,by_delay) = plt.subplots(1,2,figsize=(11,3.7))
    overall.bar(range(5),numeric(scores,"rated_orders"),color=TEAL)
    overall.set_xticks(range(5))
    overall.set_xticklabels([row["review_score"]+" 分" for row in scores])
    axis(overall,"主窗订单代表评分分布","有评订单数")
    rates = numeric(bands,"bad_pct")
    by_delay.bar(range(5),rates,color=[GREEN]+[ORANGE]*4)
    for i,value in enumerate(rates):
        by_delay.text(i,value+2,"{:.1f}%".format(value),ha="center",fontsize=9)
    by_delay.set_ylim(0,100)
    by_delay.set_xticks(range(5))
    by_delay.set_xticklabels(["准时","迟 1–3 天","迟 4–7 天","迟 8–14 天","迟 15 天+"])
    axis(by_delay,"延迟程度与差评率","有评订单中 1–2 分占比（%）")
    save(fig,"ratings","主窗 2017-01 至 2018-08。右图限定有效承诺且有评分，每组以各自有评数为分母。来源：07_score_distribution / 07_rating_by_delay_days",font)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--font", default="C:/Windows/Fonts/simhei.ttf", help="支持中文的字体文件路径")
    args = parser.parse_args()
    plt.rcParams.update({"axes.unicode_minus": False, "font.size": 11})
    OUT.mkdir(parents=True,exist_ok=True)
    font = FontProperties(fname=args.font)
    for figure in (business_overview,delivery_overview,delivery_distribution,waterfall,peak,reviews):
        figure(font)

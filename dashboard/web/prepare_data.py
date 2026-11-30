"""从现有分析 CSV 生成网页明细，保留订单与商品明细的粒度。"""

import csv
from datetime import date
from decimal import Decimal
import json
from pathlib import Path

WEB = Path(__file__).resolve().parent
ROOT = WEB.parents[1]
ORDER_CSV = ROOT / "dashboard/powerbi/data/order_analysis_bi.csv"
ITEM_CSV = ROOT / "data/cleaned/item_analysis.csv"
TARGET = WEB / "dist/data/analysis.json"

ORDER_COLUMNS = ["month", "state", "status", "buyer", "business", "amount", "delivered",
                 "delivery", "late", "promised", "actual", "buffer", "approval",
                 "preparation", "transit", "common", "score", "route", "band"]
ITEM_COLUMNS = ["order", "category", "price"]


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as source:
        yield from csv.DictReader(source)


def integer(value):
    return int(value) if value else None


def cents(value):
    if not value:
        return None
    amount = Decimal(value) * 100
    if amount != amount.to_integral_value():
        raise ValueError("金额含不足一分的值")
    return int(amount)


def encode(value, dictionary):
    return dictionary.setdefault(value, len(dictionary))


def month_sequence(start, end):
    current = date.fromisoformat(start + "-01")
    while current.isoformat()[:7] <= end:
        yield current.isoformat()[:7]
        month = current.month % 12 + 1
        current = date(current.year + int(month == 1), month, 1)


def build():
    states, statuses, buyers, routes, categories = {}, {}, {}, {}, {}
    order_ids, orders, months, main_months = {}, [], set(), set()
    expected_amounts = {}
    for row in rows(ORDER_CSV):
        order_id = row["order_id"]
        if not order_id or order_id in order_ids:
            raise ValueError("订单键为空或重复")
        order_ids[order_id] = len(orders)
        month = row["purchase_month"][:7]
        months.add(month)
        if row["in_main_window"] == "1":
            main_months.add(month)
        promise_valid = row["promise_valid"] == "1"
        delivery_valid = row["delivery_valid"] == "1"
        amount = cents(row["merchandise_amount"])
        if amount is not None:
            expected_amounts[len(orders)] = amount
        orders.append([
            month, encode(row["customer_state"], states), encode(row["order_status"], statuses),
            encode(row["customer_unique_id"], buyers) if row["customer_unique_id"] else None,
            int(row["is_business_order"]), amount, int(row["is_delivered"]),
            integer(row["delivery_seconds"]) if delivery_valid else None,
            integer(row["is_late"]) if promise_valid else None,
            integer(row["promised_calendar_days"]) if promise_valid else None,
            integer(row["actual_calendar_days"]) if promise_valid else None,
            integer(row["delivery_buffer_days"]) if promise_valid else None,
            integer(row["approval_seconds"]), integer(row["preparation_seconds"]),
            integer(row["transit_seconds"]), int(row["all_stages_valid"]),
            integer(row["review_score"]), encode(row["route_group"], routes),
            integer(row["delay_band"]) if promise_valid else None,
        ])

    items, item_ids, item_amounts = [], set(), {}
    for row in rows(ITEM_CSV):
        order = order_ids[row["order_id"]]
        item_key = (order, row["order_item_id"])
        if not row["order_item_id"] or item_key in item_ids:
            raise ValueError("明细键为空或重复")
        item_ids.add(item_key)
        price = cents(row["price"])
        item_amounts[order] = item_amounts.get(order, 0) + price
        items.append([order, encode(row["category_label"], categories), price])
    if item_amounts != expected_amounts:
        raise ValueError("商品明细与订单表逐单金额不一致")
    all_months = list(month_sequence(min(months), max(months)))
    main = [min(main_months), max(main_months)]
    if set(month_sequence(*main)) != main_months:
        raise ValueError("主窗口日期标记不连续")
    month_indices = {month: i for i, month in enumerate(all_months)}
    for row in orders:
        row[0] = month_indices[row[0]]
    payload = {
        "version": 1, "orderColumns": ORDER_COLUMNS, "itemColumns": ITEM_COLUMNS,
        "months": all_months, "main": main, "states": list(states), "statuses": list(statuses),
        "routes": list(routes), "categories": list(categories), "orders": orders, "items": items,
    }
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    temporary = TARGET.with_suffix(".tmp")
    with temporary.open("w", encoding="utf-8", newline="\n") as output:
        json.dump(payload, output, ensure_ascii=False, separators=(",", ":"))
    temporary.replace(TARGET)
    print("已保存 {:,} 笔订单、{:,} 条明细，{:.2f} MB".format(
        len(orders), len(items), TARGET.stat().st_size / 1e6))


if __name__ == "__main__":
    build()

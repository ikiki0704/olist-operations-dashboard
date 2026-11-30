"""独立生成确定性的 Pages 模拟数据。脚本不读取 Olist 文件。"""

from collections import defaultdict
import json
from pathlib import Path
from random import Random

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "dashboard/web/dist/data/analysis.json"
DAY = 86400


def build():
    rng = Random(145)
    months = [f"2025-{month:02}" for month in range(1, 7)]
    states = ["演示北区", "演示东区", "演示西区"]
    categories = ["演示家居", "演示办公", "演示户外", "演示文具"]
    statuses = ["delivered", "canceled"]
    routes = ["all_same_state", "all_cross_state", "no_items"]
    orders, items = [], []

    for month_index in range(len(months)):
        for offset in range(80 + month_index * 8):
            state = offset % len(states)
            buyer = month_index * 75 + offset % 75
            index = len(orders)
            route = int((offset // 3 + month_index) % 3 != 0)
            if offset % 23 == 0:
                orders.append([month_index, state, 1, buyer, 0, None, 0, None, None, None,
                               None, None, None, None, None, 0, None, 2, None])
                continue
            amount = 0
            for _ in range(1 + int(offset % 5 == 0)):
                price = rng.randrange(1500, 17500)
                items.append([index, rng.randrange(len(categories)), price])
                amount += price

            approval, preparation = rng.randrange(1800, DAY), rng.randrange(DAY, 4 * DAY)
            transit = rng.randrange(3 * DAY, 16 * DAY) + route * DAY
            if month_index == 3 and offset % 9 == 0:
                transit += 20 * DAY
            duration = approval + preparation + transit
            actual = duration // DAY
            promised = [15, 16, 16, 11, 17, 16][month_index] - int(state == 0) + rng.randrange(-2, 3)
            buffer = promised - actual
            late = int(buffer < 0)
            band = sum(-buffer >= bound for bound in (1, 4, 8, 15))
            score = None if offset % 13 == 0 else rng.choice([1, 2, 3, 4, 5] if late else [3, 4, 4, 5, 5])
            orders.append([month_index, state, 0, buyer, 1, amount, 1, duration, late, promised,
                           actual, buffer, approval, preparation, transit, 1, score, route, band])

    detail_amounts = defaultdict(int)
    for order_index, category_index, price in items:
        detail_amounts[order_index] += price
    assert dict(detail_amounts) == {i: row[5] for i, row in enumerate(orders) if row[4]}
    payload = {
        "version": 1, "source": "demo",
        "orderColumns": ["month", "state", "status", "buyer", "business", "amount", "delivered",
                         "delivery", "late", "promised", "actual", "buffer", "approval",
                         "preparation", "transit", "common", "score", "route", "band"],
        "itemColumns": ["order", "category", "price"],
        "months": months, "main": [months[0], months[-1]],
        "states": states, "statuses": statuses, "routes": routes, "categories": categories,
        "orders": orders, "items": items,
    }
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n",
                      encoding="utf-8")
    print(f"模拟演示数据：{len(orders)} 笔订单，{len(items)} 条商品明细")


if __name__ == "__main__":
    build()

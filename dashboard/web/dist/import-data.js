export const ORDER_FIELDS = [
  "order_id", "customer_unique_id", "customer_state", "order_status", "purchase_month", "is_delivered",
  "is_business_order", "item_count", "merchandise_amount", "delivery_seconds", "delivery_valid",
  "promise_valid", "is_late", "promised_calendar_days", "actual_calendar_days", "delivery_buffer_days",
  "approval_seconds", "preparation_seconds", "transit_seconds", "all_stages_valid", "review_score", "route_group", "delay_band"
];
export const ITEM_FIELDS = ["order_id", "order_item_id", "category_label", "price", "seller_state", "is_cross_state_item"];
const ORDER_COLUMNS = ["month", "state", "status", "buyer", "business", "amount", "delivered", "delivery",
  "late", "promised", "actual", "buffer", "approval", "preparation", "transit", "common", "score", "route", "band"];
const ITEM_COLUMNS = ["order", "category", "price"];

function* csvRows(text) {
  let offset = text.charCodeAt(0) === 0xfeff ? 1 : 0;
  let record = 0;
  while (offset < text.length) {
    const values = [];
    for (;;) {
      let value = "";
      if (text[offset] === '"') {
        offset++;
        for (;;) {
          const closing = text.indexOf('"', offset);
          if (closing < 0) throw new Error(`第 ${record + 1} 条 CSV 记录的引号未闭合`);
          value += text.slice(offset, closing);
          offset = closing + 1;
          if (text[offset] !== '"') break;
          value += '"';
          offset++;
        }
        if (offset < text.length && !",\r\n".includes(text[offset])) {
          throw new Error(`第 ${record + 1} 条 CSV 记录的引号后有非法字符`);
        }
      } else {
        const start = offset;
        while (offset < text.length && !",\r\n".includes(text[offset])) {
          if (text[offset] === '"') throw new Error(`第 ${record + 1} 条 CSV 记录的字段包含未转义引号`);
          offset++;
        }
        value = text.slice(start, offset);
      }
      values.push(value);
      const separator = text[offset++];
      if (separator === ",") continue;
      if (separator === "\r" && text[offset] === "\n") offset++;
      break;
    }
    record++;
    if (values.length > 1 || values[0] !== "") yield {record, values};
  }
}

function readTable(text, required, visit) {
  const rows = csvRows(text);
  const header = rows.next().value?.values.map(value => value.trim()) ?? [];
  if (new Set(header).size !== header.length || header.includes("")) throw new Error("表头有空列名或重复列名");
  const index = new Map(header.map((name, i) => [name, i]));
  const missing = required.filter(name => !index.has(name));
  if (missing.length) throw new Error("缺少必需字段：" + missing.join("、"));
  for (const {record, values} of rows) {
    try {
      if (values.length !== header.length) throw new Error(`字段数 ${values.length} 与表头 ${header.length} 不一致`);
      visit(name => values[index.get(name)]?.trim(), name => index.has(name));
    } catch (error) {
      throw new Error(`第 ${record} 条 CSV 记录：${error.message}`);
    }
  }
}

function expect(condition, message) {
  if (!condition) throw new Error(message);
}

function key(value, name) {
  expect(Boolean(value), name + " 不能为空");
  return value;
}

function integer(value, name, {min = 0, max = Number.MAX_SAFE_INTEGER, nullable = true} = {}) {
  if (!value && nullable) return null;
  const result = Number(value);
  expect(/^-?\d+$/.test(value ?? "") && Number.isSafeInteger(result) && result >= min && result <= max,
    name + " 必须是有效整数" + (min === 0 ? "且不能为负" : ""));
  return result;
}

const flag = (value, name, nullable = false) => integer(value, name, {max: 1, nullable});

function cents(value, name, nullable = false) {
  if (!value && nullable) return null;
  const match = /^(\d+)(?:\.(\d{1,2}))?$/.exec(value ?? "");
  expect(match, name + " 必须是非负 BRL 金额且最多两位小数");
  const amount = Number(match[1]) * 100 + Number((match[2] ?? "").padEnd(2, "0"));
  expect(Number.isSafeInteger(amount), name + " 超出可安全计算的范围");
  return amount;
}

function monthKey(value) {
  expect(/^\d{4}-(0[1-9]|1[0-2])(?:-01)?$/.test(value ?? "") && value.slice(0, 4) !== "0000",
    "purchase_month 必须是 YYYY-MM 或 YYYY-MM-01");
  return value.slice(0, 7);
}

function delayBand(delayDays) {
  return delayDays <= 0 ? 0 : delayDays <= 3 ? 1 : delayDays <= 7 ? 2 : delayDays <= 14 ? 3 : 4;
}

function readOrder(get, has) {
  const id = key(get("order_id"), "order_id");
  const month = monthKey(get("purchase_month"));
  const status = key(get("order_status"), "order_status");
  const state = get("customer_state");
  const buyer = key(get("customer_unique_id"), "customer_unique_id");
  const items = integer(get("item_count"), "item_count", {nullable: false});
  const amount = cents(get("merchandise_amount"), "merchandise_amount", true);
  const delivered = flag(get("is_delivered"), "is_delivered");
  const business = flag(get("is_business_order"), "is_business_order");
  expect(delivered === Number(status === "delivered") && business === Number(Boolean(delivered && items)),
    "is_delivered / is_business_order 与订单状态或明细数不一致");
  expect((amount !== null) === Boolean(items), "merchandise_amount 与 item_count 的空值规则不一致");

  const duration = integer(get("delivery_seconds"), "delivery_seconds");
  const delivery = flag(get("delivery_valid"), "delivery_valid");
  expect(delivery === Number(duration !== null) && (!delivery || delivered),
    "delivery_valid、delivery_seconds 或订单状态不一致");
  const promised = integer(get("promised_calendar_days"), "promised_calendar_days");
  const actual = integer(get("actual_calendar_days"), "actual_calendar_days");
  expect((actual !== null) === Boolean(delivery), "actual_calendar_days 与配送有效标记不一致");
  if (delivery) expect(actual === Math.floor(duration / 86400) || actual === Math.ceil(duration / 86400),
    "actual_calendar_days 与配送秒数不相符");
  const promise = flag(get("promise_valid"), "promise_valid");
  const late = flag(get("is_late"), "is_late", true);
  const buffer = integer(get("delivery_buffer_days"), "delivery_buffer_days", {min: Number.MIN_SAFE_INTEGER});
  const band = integer(get("delay_band"), "delay_band", {max: 4});
  if (promise) {
    expect(delivery && promised !== null && buffer === promised - actual && late === Number(buffer < 0) &&
      band === delayBand(-buffer), "promise_valid、实际/承诺日历天、余量、延迟或分档不一致");
  } else {
    expect([late, buffer, band].every(value => value === null), "承诺无效时延迟、余量和分档须留空");
  }
  if (has("days_vs_estimate")) {
    expect(integer(get("days_vs_estimate"), "days_vs_estimate", {min: Number.MIN_SAFE_INTEGER}) === (promise ? -buffer : null),
      "days_vs_estimate 与承诺有效性或履约余量不一致");
  }

  const stages = ["approval_seconds", "preparation_seconds", "transit_seconds"].map(name => integer(get(name), name));
  const common = flag(get("all_stages_valid"), "all_stages_valid");
  expect(common === Number(stages.every(value => value !== null)) &&
    (!common || (delivery && stages.reduce((sum, value) => sum + value, 0) === duration)),
    "all_stages_valid 或三阶段秒数与有效总配送秒数不一致");
  expect(stages[2] === null || delivered, "非已送达订单的 transit_seconds 须留空");
  const score = integer(get("review_score"), "review_score", {min: 1, max: 5});
  for (const [name, condition] of [["is_good_review", score >= 4], ["is_bad_review", score <= 2]]) {
    if (has(name)) expect(flag(get(name), name, true) === (score === null ? null : Number(condition)),
      name + " 与代表评分不一致");
  }
  const partial = has("purchase_month_partial") ? flag(get("purchase_month_partial"), "purchase_month_partial", true) : null;
  if (has("in_main_window")) flag(get("in_main_window"), "in_main_window", true);
  return {id, month, status, state, buyer, items, amount, delivered, business, duration, delivery, promise, late, promised,
    actual, buffer, band, stages, common, score, route: key(get("route_group"), "route_group"), partial,
    matchCount: 0, matchAmount: 0, lane: new Set()};
}

const codes = new Map([[0, "all_same_state"], [1, "all_cross_state"]]);
function routeFor(order) {
  if (order.lane.size === 0) return "no_items";
  if (order.lane.has(null)) return "unknown_state";
  if (order.lane.size === 2) return "mixed";
  return codes.get(order.lane.values().next().value);
}

function calendar(from, to) {
  const months = [];
  let month = from;
  while (month <= to) {
    months.push(month);
    const number = Number(month.slice(5));
    month = number === 12 ? String(Number(month.slice(0, 4)) + 1).padStart(4, "0") + "-01"
      : month.slice(0, 5) + String(number + 1).padStart(2, "0");
    if (months.at(-1) === to) break;
  }
  return months;
}

function dictionary() {
  const values = new Map();
  return {code(value) {
    if (!values.has(value)) values.set(value, values.size);
    return values.get(value);
  }, keys: () => [...values.keys()]};
}

export function importTables(orderCsv, itemCsv) {
  const orders = [], items = [];
  const orderKeys = new Map(), monthFlags = new Map();
  try {
    readTable(orderCsv, ORDER_FIELDS, (get, has) => {
      const row = readOrder(get, has);
      expect(!orderKeys.has(row.id), "重复的 order_id：" + row.id);
      if (row.partial !== null) {
        expect(!monthFlags.has(row.month) || monthFlags.get(row.month) === row.partial,
          "同月 purchase_month_partial 标记不一致");
        monthFlags.set(row.month, row.partial);
      }
      orderKeys.set(row.id, orders.length);
      orders.push(row);
    });
    expect(orders.length, "至少需要一笔订单");
  } catch (error) {
    throw new Error("订单级 CSV：" + error.message);
  }

  const category = dictionary(), itemIds = new Set();
  let totalCents = 0;
  try {
    readTable(itemCsv, ITEM_FIELDS, (get, has) => {
      const id = key(get("order_id"), "order_id");
      const itemId = integer(get("order_item_id"), "order_item_id", {min: 1, nullable: false});
      const index = orderKeys.get(id);
      expect(index !== undefined, "找不到明细所属订单：" + id);
      const unique = index + "/" + itemId;
      expect(!itemIds.has(unique), "重复的订单商品明细键：" + id + " / " + itemId);
      itemIds.add(unique);
      const row = orders[index];
      if (has("customer_state")) expect(get("customer_state") === row.state, "customer_state 与所属订单不一致");
      if (has("purchase_month")) expect(monthKey(get("purchase_month")) === row.month, "purchase_month 与所属订单不一致");
      const code = flag(get("is_cross_state_item"), "is_cross_state_item", true);
      const seller = get("seller_state");
      expect(code === (seller && row.state ? Number(seller !== row.state) : null), "is_cross_state_item 与买卖双方州值不一致");
      for (const [field, value, nullable] of [["is_business_order", row.business, false], ["order_delivery_valid", row.delivery, false],
        ["order_promise_valid", row.promise, false], ["order_is_late", row.late, true]]) {
        if (has(field)) expect(flag(get(field), field, nullable) === value, field + " 与所属订单不一致");
      }
      const price = cents(get("price"), "price");
      row.matchCount++;
      row.matchAmount += price;
      totalCents += price;
      expect(Number.isSafeInteger(totalCents), "明细合计超出可安全计算的金额范围");
      row.lane.add(code);
      items.push([index, category.code(key(get("category_label"), "category_label")), price]);
    });
  } catch (error) {
    throw new Error("商品明细 CSV：" + error.message);
  }

  const state = dictionary(), status = dictionary(), buyer = dictionary(), route = dictionary();
  const observed = [...new Set(orders.map(row => row.month))].sort();
  const main = [observed[0], observed.at(-1)];
  const months = calendar(...main);
  const monthIndex = new Map(months.map((month, i) => [month, i]));
  const encoded = orders.map(row => {
    expect(row.matchCount === row.items, "两表明细行数不一致，订单：" + row.id);
    expect(row.matchAmount === (row.amount ?? 0), "两表商品金额不一致，订单：" + row.id);
    expect(routeFor(row) === row.route, "route_group 与实际商品明细路线不一致，订单：" + row.id);
    return [monthIndex.get(row.month), state.code(row.state || "（地区未知）"), status.code(row.status), buyer.code(row.buyer),
      row.business, row.amount, row.delivered, row.duration, row.late, row.promised, row.actual, row.buffer,
      ...row.stages, row.common, row.score, route.code(row.route), row.band];
  });
  return {version: 1, orderColumns: ORDER_COLUMNS, itemColumns: ITEM_COLUMNS, months, main,
    states: state.keys(), statuses: status.keys(), routes: route.keys(), categories: category.keys(), orders: encoded, items,
    partialMonths: [...monthFlags].filter(([, flag]) => flag).map(([month]) => month).sort(), source: "custom"};
}

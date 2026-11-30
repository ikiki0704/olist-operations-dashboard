const DAY = 86400;
const index = columns => Object.fromEntries(columns.map((name, i) => [name, i]));
const divide = (numerator, denominator) => denominator > 0 ? numerator / denominator : null;

function group(rows, key) {
  const groups = new Map();
  for (const row of rows) {
    const value = key(row);
    if (!groups.has(value)) groups.set(value, []);
    groups.get(value).push(row);
  }
  return groups;
}

export function createModel(data) {
  if (data.version !== 1 || !data.orders?.length || !Array.isArray(data.items)) {
    throw new Error("分析数据版本不匹配或明细为空");
  }
  const model = {...data, O: index(data.orderColumns), I: index(data.itemColumns)};
  const [start, end] = model.main;
  model.history = promiseTotals(model.orders.filter(predicate(model, {start, end})), model.O);
  return model;
}

function predicate(model, {start, end, state, route}) {
  const {O, months, states, routes} = model;
  const from = months.indexOf(start);
  const to = months.indexOf(end);
  const stateIndex = state ? states.indexOf(state) : -1;
  const routeIndex = route ? routes.indexOf(route) : -1;
  return row => from >= 0 && to >= from && row[O.month] >= from && row[O.month] <= to &&
    (!state || row[O.state] === stateIndex) && (!route || row[O.route] === routeIndex);
}

export function business(rows, O) {
  let orders = 0, amount = 0;
  const buyers = new Set();
  for (const row of rows) {
    if (!row[O.business]) continue;
    orders++;
    amount += row[O.amount];
    if (row[O.buyer] !== null) buyers.add(row[O.buyer]);
  }
  return {all: rows.length, orders, amount, buyers: buyers.size, perBuyer: divide(amount, buyers.size),
    ticket: divide(amount, orders), frequency: divide(orders, buyers.size)};
}

export function delivery(rows, O, breakdown = false) {
  let delivered = 0, validPromise = 0, late = 0, seconds = 0, common = 0, commonSeconds = 0;
  const durations = [], histogram = [0, 0, 0, 0, 0], stageSeconds = [0, 0, 0], independent = [0, 0, 0];
  const stages = [O.approval, O.preparation, O.transit];
  for (const row of rows) {
    delivered += row[O.delivered];
    const lag = row[O.late], duration = row[O.delivery];
    if (lag !== null) { validPromise++; late += lag; }
    if (duration !== null) {
      durations.push(duration);
      seconds += duration;
      if (breakdown) {
        const days = duration / DAY;
        histogram[days < 7 ? 0 : days < 14 ? 1 : days < 21 ? 2 : days < 30 ? 3 : 4]++;
      }
    }
    if (!breakdown) continue;
    if (row[O.delivered]) stages.forEach((column, i) => { if (row[column] !== null) independent[i]++; });
    if (row[O.common]) {
      common++;
      commonSeconds += duration;
      stages.forEach((column, i) => { stageSeconds[i] += row[column]; });
    }
  }
  durations.sort((a, b) => a - b);
  const sample = durations.length;
  return {
    all: rows.length, delivered, deliveryRate: divide(delivered, rows.length), validPromise, late,
    delayRate: divide(late, validPromise), sample, mean: divide(seconds, DAY * sample),
    p90: sample ? durations[Math.ceil(0.9 * sample) - 1] / DAY : null,
    histogram, tail: divide(histogram[4], sample), common, independent,
    stageMean: stageSeconds.map(value => divide(value, common * DAY)),
    stageShare: stageSeconds.map(value => divide(value, commonSeconds))
  };
}

export function feedback(rows, O) {
  let rated = 0, sum = 0, good = 0, bad = 0;
  for (const row of rows) {
    const score = row[O.score];
    if (score === null || score < 1 || score > 5) continue;
    rated++;
    sum += score;
    good += Number(score >= 4);
    bad += Number(score <= 2);
  }
  return {orders: rows.length, rated, good, bad, mean: divide(sum, rated),
    coverage: divide(rated, rows.length), goodRate: divide(good, rated), badRate: divide(bad, rated)};
}

function promiseTotals(rows, O) {
  let valid = 0, late = 0;
  for (const row of rows) {
    if (row[O.late] === null) continue;
    valid++;
    late += row[O.late];
  }
  return {valid, late, rate: divide(late, valid)};
}

function calendarTiming(rows, O) {
  let promised = 0, actual = 0, buffer = 0, valid = 0;
  for (const row of rows) {
    if (row[O.late] === null) continue;
    promised += row[O.promised];
    actual += row[O.actual];
    buffer += row[O.buffer];
    valid++;
  }
  return {valid, promised: divide(promised, valid), actual: divide(actual, valid), buffer: divide(buffer, valid)};
}

function categoryRanking(model, accepts, total) {
  const {O, I} = model;
  const categoryTotals = new Map();
  for (const item of model.items) {
    const order = model.orders[item[I.order]];
    if (!order[O.business] || !accepts(order)) continue;
    const key = item[I.category];
    if (!categoryTotals.has(key)) categoryTotals.set(key, {category: model.categories[key], amount: 0, orders: new Set()});
    const entry = categoryTotals.get(key);
    entry.amount += item[I.price];
    entry.orders.add(item[I.order]);
  }
  const ranked = [...categoryTotals.values()].sort((a, b) => b.amount - a.amount || (a.category < b.category ? -1 : 1));
  let cumulative = 0;
  return ranked.map(({category, amount, orders}, i) => {
    cumulative += amount;
    return {category, amount, orders: orders.size, rank: i + 1, share: divide(amount, total), cumulative: divide(cumulative, total)};
  });
}

function bridge(prior, current) {
  const customer = (current.buyers - prior.buyers) * prior.frequency * prior.ticket;
  const frequency = current.buyers * (current.frequency - prior.frequency) * prior.ticket;
  const ticket = current.buyers * current.frequency * (current.ticket - prior.ticket);
  return {prior, current, customer, frequency, ticket, delta: current.amount - prior.amount};
}

function businessComparison(model, query, allMonths, windows) {
  const target = query.compareTarget || query.end;
  const previous = allMonths[allMonths.indexOf(target) - 1];
  const basis = query.compareBase || previous;
  const limited = Boolean(model.partialMonths?.some(month => month === basis || month === target));
  const prior = windows.get(basis), current = windows.get(target);
  let reason = "";
  if (query.start > query.end) reason = "请先修正顶部购买月份范围。";
  else if (!prior || !current || basis >= target) reason = "请选择两个可比月份，基期应早于对比期。";
  else if (!prior.orders || !current.orders || !prior.buyers || !current.buyers) reason = "两个月都需要有经营订单与购买客户。";
  else if (!prior.amount) reason = "基期交易额为 0，无法计算相对变化，请更换基期。";
  return {basis, target, limited, reason, bridge: reason ? null : bridge(prior, current)};
}

export function priority(rate, contribution, rateThreshold, shareThreshold) {
  if (rate >= rateThreshold) return contribution >= shareThreshold ? "priority" : "quality";
  return contribution >= shareThreshold ? "scale" : "monitor";
}

export function calculate(model, query) {
  const {O, months, states, statuses, routes} = model;
  const scopedQuery = {...query, route: query.page === "diagnosis" ? query.route : ""};
  const accepts = predicate(model, scopedQuery);
  const rows = model.orders.filter(accepts);
  const byMonth = group(rows, row => row[O.month]);
  const monthList = months.filter(month => month >= query.start && month <= query.end);
  const monthly = compute => monthList.map(month => ({month, ...compute(byMonth.get(months.indexOf(month)) ?? [], O)}));
  const byState = sampled => group(sampled, row => row[O.state]);
  if (query.page === "business") {
    const total = business(rows, O);
    const [start, end] = query.window === "main" ? model.main : [months[0], months.at(-1)];
    const comparisonMonths = months.filter(month => month >= start && month <= end);
    const candidates = group(model.orders.filter(predicate(model, {...scopedQuery, start, end})), row => row[O.month]);
    const windows = new Map(comparisonMonths.map(month => [month, business(candidates.get(months.indexOf(month)) ?? [], O)]));
    const partial = new Set(model.partialMonths ?? []);
    const trend = monthList.map(month => {
      const current = windows.get(month);
      const priorMonth = months[months.indexOf(month) - 1];
      const prior = windows.get(priorMonth);
      return {month, ...current, mom: current?.orders && prior?.amount ? current.amount / prior.amount - 1 : null,
        limited: partial.has(month) || partial.has(priorMonth)};
    });
    return {
      total, trend, comparisonMonths, comparison: businessComparison(model, query, comparisonMonths, windows),
      ranking: categoryRanking(model, accepts, total.amount),
      statuses: [...group(rows, row => row[O.status])].map(([key, values]) => ({key: statuses[key], count: values.length})).sort((a, b) => b.count - a.count),
      states: [...byState(rows)].map(([key, values]) => ({key: states[key], ...business(values, O)})).sort((a, b) => b.amount - a.amount),
    };
  }
  if (query.page === "delivery") {
    const focusedRows = query.focus ? (byMonth.get(months.indexOf(query.focus)) ?? []) : rows;
    return {
      total: delivery(focusedRows, O, true), trend: monthly(delivery),
      states: [...byState(focusedRows)].map(([key, values]) => ({key: states[key], ...delivery(values, O)})).sort((a, b) => b.late - a.late)
    };
  }

  const promisedRows = rows.filter(row => row[O.late] !== null);
  const allStates = model.orders.filter(predicate(model, {...scopedQuery, state: ""}));
  const dynamic = promiseTotals(allStates, O);
  const platformLate = dynamic.late;
  const stateStats = [...byState(rows)].map(([key, values]) => {
    const summary = delivery(values, O);
    return {key: states[key], ...summary, contribution: divide(summary.late, platformLate)};
  }).sort((a, b) => b.late - a.late);
  const byLate = group(promisedRows, row => row[O.late]);
  const byBand = group(promisedRows, row => row[O.band]);
  return {
    orderCount: rows.length, platformLate, total: delivery(rows, O), stateStats,
    baseline: {historical: model.history, dynamic},
    trend: monthly((values, keys) => ({...calendarTiming(values, keys), ...delivery(values, keys)}))
      .map(point => ({...point, partial: model.partialMonths?.includes(point.month) ?? false})),
    comparisons: [0, 1].map(value => feedback(byLate.get(value) ?? [], O)),
    bands: [0, 1, 2, 3, 4].map(value => feedback(byBand.get(value) ?? [], O)),
    routes: [...group(rows, row => row[O.route])].map(([key, values]) => {
      const result = delivery(values, O);
      const rated = feedback(values.filter(row => row[O.late] !== null), O);
      return {key: routes[key], ...result, rated: rated.rated, badRate: rated.badRate,
        contribution: divide(result.late, platformLate)};
    }).sort((a, b) => b.validPromise - a.validPromise),
  };
}

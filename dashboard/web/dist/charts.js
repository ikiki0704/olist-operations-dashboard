export const colors = {green: "#278e79", light: "#9ed2bc", deep: "#226959", risk: "#ce7251", gold: "#c99440", slate: "#6d8498"};
export const escape = value => String(value).replace(/[&<>"']/g, ch => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"})[ch]);
const number = new Intl.NumberFormat("zh-CN");
const amount = new Intl.NumberFormat("zh-CN", {minimumFractionDigits: 2, maximumFractionDigits: 2});
export const count = value => value == null ? "—" : number.format(value);
export const brl = cents => cents == null ? "—" : amount.format(cents / 100);
export const pct = (value, digits = 2) => value == null ? "—" : `${(value * 100).toFixed(digits)}%`;
export const decimal = (value, digits = 2) => value == null ? "—" : value.toFixed(digits);
export const empty = (text = "当前筛选没有可用数据。") => `<div class="empty">${escape(text)}</div>`;

function tip(text, action) {
  return `data-tip="${escape(text)}" tabindex="0" aria-label="${escape(text)}" ${action ? `role="button" data-action="${action.kind}" data-key="${escape(action.key)}"` : ""}`;
}
function chart(content, width, height, label) {
  return `<svg class="chart" role="group" aria-label="${escape(label)}" viewBox="0 0 ${width} ${height}">${content}</svg>`;
}
function text(x, y, value, anchor = "middle") {
  return `<text x="${x}" y="${y}" text-anchor="${anchor}">${escape(value)}</text>`;
}
function line(x1, y1, x2, y2, cls = "grid") {
  return `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" class="${cls}"/>`;
}
function nice(value) {
  if (!value) return 1;
  const unit = 10 ** Math.floor(Math.log10(value));
  const scaled = value / unit;
  return ([1, 2, 2.5, 4, 5, 8, 10].find(n => scaled <= n) ?? 10) * unit;
}
const round = value => Math.round(value * 100) / 100;
export function legend(entries) {
  return `<div class="legend">${entries.map(([label, color]) => `<span><i style="--key:${color}"></i>${escape(label)}</span>`).join("")}</div>`;
}

export function combo(points, config) {
  const {bars, lines, primary, secondary, label, tooltip, action, selected, reference} = config;
  const valueOf = (point, entry) => point[entry.key];
  const leftValues = points.flatMap(p => [bars ? valueOf(p, bars) : null, ...lines.filter(s => !s.secondary).map(s => valueOf(p, s))]).filter(x => x != null);
  if (!points.length || !leftValues.length) return empty();
  const rightValues = points.flatMap(p => lines.filter(s => s.secondary).map(s => valueOf(p, s))).filter(x => x != null);
  const range = values => ({min: Math.min(...values, 0) < 0 ? -nice(-Math.min(...values)) : 0, max: nice(Math.max(...values, 0))});
  const l = range(leftValues), r = range(rightValues);
  const w = 690, h = 246, x0 = 61, x1 = secondary ? 625 : 665, y0 = 15, y1 = 215;
  const step = (x1 - x0) / points.length;
  const x = i => x0 + step * (i + .5);
  const y = (value, bounds) => y1 - (value - bounds.min) / (bounds.max - bounds.min) * (y1 - y0);
  let markup = "";
  for (let i = 0; i <= 4; i++) {
    const ratio = i / 4;
    const yy = y1 - ratio * (y1 - y0);
    markup += line(x0, yy, x1, yy) + text(x0 - 7, yy + 4, primary(l.min + ratio * (l.max - l.min)), "end");
    if (secondary && rightValues.length) markup += text(x1 + 7, yy + 4, secondary(r.min + ratio * (r.max - r.min)), "start");
  }
  if (l.min < 0) markup += line(x0, y(0, l), x1, y(0, l), "zero");
  if (selected) {
    const i = points.findIndex(p => p.month === selected);
    if (i >= 0) markup += `<rect x="${x(i) - step / 2}" y="${y0}" width="${step}" height="${y1 - y0}" fill="#e5f3ee"/>`;
  }
  if (reference != null && rightValues.length) {
    const yy = y(reference, r);
    markup += `<line x1="${x0}" y1="${yy}" x2="${x1}" y2="${yy}" stroke="#aa7d3e" stroke-dasharray="4 4"/>`;
  }
  const barWidth = Math.min(34, step * .58);
  if (bars) points.forEach((point, i) => {
    const value = valueOf(point, bars);
    if (value == null) return;
    const yy = y(value, l), zero = y(0, l);
    markup += `<rect x="${round(x(i) - barWidth / 2)}" y="${round(Math.min(yy, zero))}" width="${round(barWidth)}" height="${round(Math.abs(yy - zero))}" rx="2" fill="${point.anomaly ? colors.risk : bars.color}"/>`;
  });
  for (const series of lines) {
    const bounds = series.secondary ? r : l;
    let path = "", previous = false, dots = "";
    points.forEach((point, i) => {
      const value = valueOf(point, series);
      if (value == null) { previous = false; return; }
      const xx = round(x(i)), yy = round(y(value, bounds));
      path += `${previous ? "L" : "M"}${xx},${yy}`;
      dots += `<circle cx="${xx}" cy="${yy}" r="2.8" fill="${series.color}"/>`;
      previous = true;
    });
    markup += `<path d="${path}" fill="none" stroke="${series.color}" stroke-width="2"/>${dots}`;
  }
  const every = Math.ceil(points.length / 11);
  points.forEach((point, i) => {
    if (i === points.length - 1 || i % every === 0 && i <= points.length - 1 - every) {
      markup += text(x(i), y1 + 18, points.length > 10 && point.month.includes("-") ? point.month.slice(2) : point.month);
    }
    if (point.orders === 0 && point.sample == null || point.sample === 0 && !point.valid) return;
    markup += `<rect x="${round(x(i) - step / 2)}" y="${y0}" width="${round(step)}" height="${y1 - y0}" fill="transparent" ${point.anomaly ? 'data-abnormal="true"' : ""} ${tip(tooltip(point), action ? {kind: action, key: point.month} : null)}/>`;
  });
  return chart(markup, w, h, label);
}

export function columns(groups, series, {label, format = count, tooltip, cap, width = 560} = {}) {
  const values = groups.flatMap(group => series.map(s => group[s.key])).filter(value => value != null);
  if (!values.length) return empty();
  const w = width, h = 221, x0 = 49, x1 = w - 15, y0 = 14, y1 = 177;
  const max = cap ?? nice(Math.max(...values));
  const step = (x1 - x0) / groups.length;
  const barWidth = Math.min(46, step * .66 / series.length);
  let markup = "";
  for (let i = 0; i <= 4; i++) {
    const yy = y1 - (y1 - y0) * i / 4;
    markup += line(x0, yy, x1, yy) + text(x0 - 7, yy + 4, format(max * i / 4), "end");
  }
  groups.forEach((group, index) => {
    const middle = x0 + step * (index + .5);
    markup += text(middle, y1 + 21, group.label);
    series.forEach((s, i) => {
      if (group[s.key] == null) return;
      const height = group[s.key] / max * (y1 - y0);
      const x = middle + (i - series.length / 2) * barWidth;
      markup += `<rect x="${x + 2}" y="${y1 - Math.max(2, height)}" width="${barWidth - 4}" height="${Math.max(2, height)}" rx="2" fill="${s.color}" ${tip(tooltip(group))}/>`;
    });
  });
  return chart(markup, w, h, label);
}

export function stageBar(values, labels, hoverText) {
  if (values.every(value => value == null)) return empty("没有三个阶段均有效的订单。");
  const palette = [colors.light, colors.green, colors.deep];
  let offset = 12;
  return chart(values.map((value, i) => {
    const x = offset, width = 536 * value;
    offset += width;
    return `<rect x="${x}" y="19" width="${width}" height="23" fill="${palette[i]}" ${tip(hoverText(i))}/>${width > 52 ? text(x + width / 2, 61, pct(value)) : ""}`;
  }).join(""), 560, 68, labels.join("、"));
}

export function waterfall(prior, current, effects) {
  let running = prior;
  const steps = [{name:"基期", from:0, to:prior, value:prior, color:colors.deep}, ...effects.map(([name,value])=>{
    const step = {name, from:running, to:running+value, value, color:value < 0 ? colors.risk : colors.green};
    running += value;
    return step;
  }), {name:"对比期", from:0, to:current, value:current, color:colors.deep}];
  const maximum = nice(Math.max(...steps.flatMap(s=>[s.from,s.to])));
  const minimum = Math.min(0,...steps.flatMap(s=>[s.from,s.to]));
  const y = value => 149 - 130 * (value-minimum) / (maximum-minimum);
  let markup = "";
  for (let i=0;i<=4;i++) {
    const value = minimum + i * (maximum-minimum) / 4;
    markup += line(108,y(value),682,y(value)) + text(103,y(value)+4,brl(value),"end");
  }
  steps.forEach((step,i)=>{
    const x = 152 + 115 * i;
    const top = Math.min(y(step.from),y(step.to));
    const height = Math.max(1,Math.abs(y(step.from)-y(step.to)));
    markup += `<rect x="${x-28}" y="${top}" width="56" height="${height}" rx="2" fill="${step.color}" ${tip(`${step.name}\n${step.value > 0 && i > 0 && i < 4 ? "+" : ""}${brl(step.value)} BRL`)}/>` + text(x,171,step.name);
    if (i < steps.length-1) markup += line(x+28,y(step.to),x+87,y(step.to),"axis");
  });
  return chart(markup,690,182,"交易额变动瀑布图，单位 BRL");
}

export function riskPlot(points, rateThreshold, shareThreshold, riskColors, hoverText) {
  if (!points.length) return empty("没有可计算风险矩阵的有效承诺样本。");
  const w = 650, h = 274, x0 = 57, x1 = 619, y0 = 18, y1 = 229;
  const maxX = Math.min(1, nice(Math.max(.06, shareThreshold, ...points.map(p => p.contribution)) * 1.1));
  const maxY = Math.min(1, nice(Math.max(.09, rateThreshold, ...points.map(p => p.delayRate)) * 1.1));
  const x = v => x0 + (x1 - x0) * v / maxX;
  const y = v => y1 - (y1 - y0) * v / maxY;
  const countMax = Math.max(...points.map(p => p.validPromise));
  let markup = "";
  for (let i = 0; i <= 4; i++) {
    const xx = x(maxX * i / 4), yy = y(maxY * i / 4);
    markup += line(x0, yy, x1, yy) + line(xx, y0, xx, y1) +
      text(x0 - 7, yy + 4, pct(maxY * i / 4, 0), "end") + text(xx, y1 + 16, pct(maxX * i / 4, 0));
  }
  markup += `<path d="M${x(shareThreshold)},${y0}V${y1} M${x0},${y(rateThreshold)}H${x1}" stroke="#98784a" stroke-dasharray="5 4" fill="none"/>`;
  for (const point of [...points].sort((a, b) => b.validPromise - a.validPromise)) {
    const xx = x(point.contribution), yy = y(point.delayRate);
    const radius = 4 + 16 * Math.sqrt(point.validPromise / countMax);
    markup += `<circle cx="${xx}" cy="${yy}" r="${radius}" fill="${riskColors[point.priority]}" opacity=".76" stroke="#fff" stroke-width="1.3" ${tip(hoverText(point), {kind: "state", key: point.key})}/>`;
    if (point.contribution >= .055 || points.length <= 6) markup += `<text x="${xx}" y="${yy - radius - 3}" text-anchor="middle" pointer-events="none">${escape(point.key)}</text>`;
  }
  markup += text(w / 2, 266, "延迟订单贡献率") + text(7, 11, "延迟率", "start");
  return chart(markup, w, h, "州履约风险矩阵");
}

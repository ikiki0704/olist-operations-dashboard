import {brl, colors, columns, combo, count, decimal, empty, escape, legend, pct, riskPlot, stageBar, waterfall} from "./charts.js";
import {diagnosisRules, riskGroup, riskSettings} from "./diagnostics.js";

export const routeLabels = {all_same_state: "全同州", all_cross_state: "全跨州", mixed: "混合路线", unknown_state: "州未知", no_items: "无商品明细"};
const stateNames = {AC:"阿克里", AL:"阿拉戈斯", AM:"亚马孙", AP:"阿马帕", BA:"巴伊亚", CE:"塞阿拉", DF:"联邦区", ES:"圣埃斯皮里图", GO:"戈亚斯", MA:"马拉尼昂", MG:"米纳斯吉拉斯", MS:"南马托格罗索", MT:"马托格罗索", PA:"帕拉", PB:"帕拉伊巴", PE:"伯南布哥", PI:"皮奥伊", PR:"巴拉那", RJ:"里约热内卢", RN:"北里奥格兰德", RO:"朗多尼亚", RR:"罗赖马", RS:"南里奥格兰德", SC:"圣卡塔琳娜", SE:"塞尔希培", SP:"圣保罗", TO:"托坎廷斯"};
export const stateLabel = (code,isOlist = true) => `${code}${isOlist && Object.hasOwn(stateNames,code) ? " · " + stateNames[code] : ""}`;
const statusLabels = {delivered:"已送达", shipped:"已发运", canceled:"已取消", unavailable:"不可用", invoiced:"已开票", processing:"处理中", created:"已创建", approved:"已确认"};
const categories = {health_beauty:"健康美容", watches_gifts:"手表礼品", bed_bath_table:"床品与餐桌用品", sports_leisure:"运动休闲", computers_accessories:"电脑配件", furniture_decor:"家具装饰", housewares:"家居用品", auto:"汽车用品", garden_tools:"园艺工具", toys:"玩具", pet_shop:"宠物用品", Unknown:"未知品类"};
const categoryLabel = (key,isOlist) => isOlist ? (Object.hasOwn(categories,key) ? categories[key] : key.replace(/_/g," ")) : key;
const riskLabels = {priority:"优先排查", quality:"局部质量排查", scale:"规模化改善", monitor:"常规监测", insufficient:"样本不足，仅供参考", unclassified:"基准不可用"};
const riskColors = {priority:colors.risk, quality:colors.gold, scale:colors.green, monitor:colors.slate, insufficient:"#a9b9b3", unclassified:"#a9b9b3"};
const stages = ["订单确认", "发货准备", "物流运输"];
const signed = (value, format) => (value > 0 ? "+" : "") + format(value);
const days = (value, digits = 2) => value == null ? "—" : `${decimal(value, digits)} 天`;
const money = v => v == null ? "—" : `${brl(v)} BRL`;
const option = (value, name, selected) => `<option value="${escape(value)}"${value === selected ? " selected" : ""}>${escape(name)}</option>`;
const labelValue = (label, value) => `<span>${label} <strong>${value}</strong></span>`;
const chip = (name, value) => `<span class="risk-tag ${name}">${value}</span>`;
const shortMoney = cents => cents === 0 ? "0" : `${Number((cents / 1e6).toFixed(1))} 万`;

function card(title, caption, body, options = {}) {
  return `<section class="card ${options.style ?? ""}" ${options.id ? `id="${options.id}"` : ""}>
    <header class="card-head"><div><h2>${title}</h2><p>${caption}</p></div>${options.action ?? ""}</header>${body}</section>`;
}
function kpis(items) {
  return `<section class="kpis" aria-label="核心指标">${items.map(([id, name, value, unit, definition], index) => `
    <article class="kpi ${index === 0 ? "primary" : ""}">
      <span class="kpi-name">${name}</span><strong id="kpi-${id}" class="kpi-value">${value}${unit && value !== "—" ? `<span class="unit">${unit}</span>` : ""}</strong>
      <small>${definition}</small>
    </article>`).join("")}</section>`;
}
function table(headers, data, content) {
  if (!data.length) return empty();
  return `<div class="table-wrap"><table><thead><tr>${headers.map(header => `<th scope="col">${header}</th>`).join("")}</tr></thead>
    <tbody>${data.map(content).join("")}</tbody></table></div>`;
}
const cells = values => values.map(value => `<td>${value}</td>`).join("");
const stateButton = (code,isOlist) => `<button type="button" class="table-button" data-action="state" data-key="${escape(code)}">${escape(stateLabel(code,isOlist))}</button>`;
const numeric = (id,name,value,max) => `<label>${name}<input aria-label="${name}" id="${id}" type="number" min="${id === "min-sample" ? 1 : 0}" ${max == null ? "" : `max="${max}"`} step="${id === "min-sample" ? 1 : "0.1"}" value="${value}"></label>`;

function businessTrend(result,ui) {
  const trend = result.trend.map(point => ({...point, chartAmount: point.orders ? point.amount : null,
    anomaly: !point.limited && point.mom != null && (point.mom > 0 && point.mom >= ui.growthThreshold / 100 ||
      point.mom < 0 && -point.mom >= ui.declineThreshold / 100)}));
  const key = legend([["交易额（BRL）", colors.light], ["交易额环比", colors.deep], ["达到环比阈值",colors.risk]]);
  return key + combo(trend, {
    label:"月度交易额与环比", bars:{key:"chartAmount", color:colors.light}, lines:[{key:"mom", color:colors.deep, secondary:true}],
    primary:shortMoney, secondary:value => pct(value, 0), action:"business-month", selected:result.comparison.target,
    tooltip:p => `${p.month}
商品交易额 ${money(p.amount)}
环比 ${signed(p.mom, pct)}
经营订单 ${count(p.orders)} · 全状态 ${count(p.all)}
笔单价 ${money(p.ticket)}${p.limited ? "\n本期或基期覆盖不足" : p.anomaly ? "\n达到异常阈值" : ""}
点击分析该月`
  });
}

function statusPanel(result) {
  if (!result.statuses.length) return empty();
  return `<div class="summary-line">${labelValue("全状态下单量", `<span id="all-orders">${count(result.total.all)}</span>`)}</div>
    ${result.statuses.map(({key, count: n}) => {
      const share = n / result.total.all;
      const label = Object.hasOwn(statusLabels,key) ? statusLabels[key] : key;
      return `<div class="status-bar" data-tip="${escape(`${label}：${count(n)} 单（${pct(share, 4)}）`)}" tabindex="0"><span>${escape(label)}</span><span class="status-track"><i style="width:${100 * share}%"></i></span><strong>${count(n)}</strong></div>`;
    }).join("")}`;
}

function categoryPanel(ranked, selected,isOlist) {
  if (!ranked.length) return empty();
  const crossing = ranked.find(row => row.cumulative >= .8);
  const selectedRow = ranked.find(row => row.category === selected);
  const chartRows = ranked.map(row => ({...row, month: String(row.rank)}));
  const chart = combo(chartRows, {
    label:"品类帕累托", bars:{key:"amount", color:colors.light}, lines:[{key:"cumulative", color:colors.deep, secondary:true}],
    primary:shortMoney, secondary:value=>pct(value, 0), reference:.8, action:"category", selected:selectedRow ? String(selectedRow.rank) : "",
    tooltip:p => `第 ${p.rank} · ${categoryLabel(p.category,isOlist)}（${p.category}）
交易额 ${money(p.amount)}
累计 ${pct(p.cumulative, 4)}
组内去重订单 ${count(p.orders)}`
  });
  const filtered = selected ? ranked.filter(row => row.category === selected) : ranked;
  return `<div class="summary-line">${labelValue("达到 80% 所需品类", count(crossing?.rank))}${labelValue("累计贡献", pct(crossing?.cumulative))}</div>
    ${legend([["品类交易额（BRL）", colors.light], ["累计贡献率", colors.deep]])}${chart}
    ${table(["品类","交易额（BRL）","订单数","贡献","累计"], filtered, row => `<tr class="${row.category === selected ? "selected" : ""}"><td><button class="table-button" type="button" data-action="category-label" data-key="${escape(row.category)}" title="${escape(row.category)}">${escape(categoryLabel(row.category,isOlist))}</button></td>${cells([brl(row.amount),count(row.orders),pct(row.share),pct(row.cumulative,4)])}</tr>`)}`;
}

function bridgePanel(comparison) {
  const {bridge:anomaly,basis,target,limited,reason} = comparison;
  if (!anomaly) return empty(reason);
  const {prior, current} = anomaly;
  const factors = [
    ["购买客户数", count(prior.buyers), count(current.buyers), anomaly.customer],
    ["人均订单数", decimal(prior.frequency, 4), decimal(current.frequency, 4), anomaly.frequency],
    ["笔单价（BRL）", brl(prior.ticket), brl(current.ticket), anomaly.ticket]
  ];
  const largest = [...factors].sort((a,b)=>Math.abs(b[3])-Math.abs(a[3]))[0];
  const change = anomaly.delta ? `${anomaly.delta > 0 ? "增长" : "下降"} ${pct(Math.abs(anomaly.delta / prior.amount))}（${signed(anomaly.delta,money)}）` : "持平";
  const summary = largest[3] === 0 ? "三个指标均无金额贡献变化。" : `${largest[0]}的贡献绝对值最大（${signed(largest[3],money)}）。`;
  return `<p class="summary-line" id="bridge-summary"><strong>${target} 相比 ${basis}，交易额${change}。</strong>${summary}</p>
    ${limited ? '<p class="scope-warning">本期或基期标记为覆盖不足，结果仅供参考。</p>' : ""}
    ${waterfall(prior.amount,current.amount,factors.map(([name,,,value])=>[name.replace("（BRL）",""),value]))}
    ${table(["拆解项",basis,target,"金额影响（BRL）"], factors, ([name,before,after,value]) => `<tr>${cells([name,before,after,`<strong class="${value < 0 ? "negative" : "positive"}">${signed(value, brl)}</strong>`])}</tr>`)}
    <p class="disclaimer">依次替换购买人数 × 人均订单数 × 笔单价。贡献值量化指标变动，业务原因需另行验证。</p>`;
}

export function businessPage(result, ui) {
  const {total} = result;
  const catSelect = `<div class="controls"><label>品类<select id="category">${option("", "查看全部", ui.category)}${result.ranking.map(row => option(row.category, categoryLabel(row.category,ui.isOlist), ui.category)).join("")}</select></label></div>`;
  const thresholds = `<div class="controls thresholds">${numeric("mom-growth","增长阈值 %",ui.growthThreshold)}${numeric("mom-decline","下降阈值 %",ui.declineThreshold,100)}</div>`;
  const monthOptions = (id,label,selected,auto) => `<label>${label}<select id="${id}">${option("",auto,selected)}${result.comparisonMonths.map(month=>option(month,month,selected)).join("")}</select></label>`;
  const comparison = `<div class="controls thresholds">${monthOptions("compare-base","基期",ui.compareBase,"自动 · 上一自然月")}${monthOptions("compare-target","对比期",ui.compareTarget,"自动 · 所选范围最后月")}</div>`;
  const regions = table(["客户州","交易额（BRL）","经营订单","购买客户","笔单价（BRL）"], result.states, row =>
    `<tr>${cells([stateButton(row.key,ui.isOlist),brl(row.amount),count(row.orders),count(row.buyers),brl(row.ticket)])}</tr>`);
  return kpis([
    ["trade","商品交易额",total.orders ? brl(total.amount) : "—","BRL","已送达且有明细的商品金额"],
    ["business","经营订单量",count(total.orders),"","已送达且有商品明细"],
    ["buyers","购买客户数",count(total.buyers),"","跨订单客户标识去重"],
    ["per-buyer","客单价",brl(total.perBuyer),"BRL","商品交易额 ÷ 购买客户"],
    ["ticket","笔单价",brl(total.ticket),"BRL","商品交易额 ÷ 经营订单"]
  ]) + `<div class="layout wide-first">
    ${card("月度经营趋势","按购买月比较交易额与自然月环比。点击月份可查看归因。覆盖不足的环比不标记异常。",businessTrend(result,ui),{id:"business-trend",action:thresholds})}
    ${card("订单状态分布","当前购买队列 · 全部订单状态。",statusPanel(result),{id:"status-panel"})}
    ${card("品类贡献与帕累托","按明细金额排序。品类选择仅收窄本表，累计线保留全部品类。",categoryPanel(result.ranking,ui.category,ui.isOlist),{action:catSelect,id:"categories"})}
    ${card("地区经营表现","按客户州排序。点击州名可以筛选。",regions,{id:"business-states"})}
    ${card("经营异动归因分析","按当前客户州重算。可在所选主窗或全期内指定两个购买月份。",bridgePanel(result.comparison),{style:"span",id:"business-bridge",action:comparison})}
  </div>`;
}

export function deliveryPage(result, ui) {
  const {total} = result;
  const trend = combo(result.trend, {
    label:"购买月配送用时与延迟率，可点击月份进行筛选", bars:{key:"mean", color:colors.light},
    lines:[{key:"delayRate", color:colors.risk, secondary:true}], primary:x=>days(x,0), secondary:x=>pct(x,0), action:"month",selected:ui.focus,
    tooltip:p=>`${p.month}
配送均值 ${days(p.mean)} · P90 ${days(p.p90,3)}
有效配送 ${count(p.sample)} 单
延迟 ${count(p.late)} / ${count(p.validPromise)}（${pct(p.delayRate,4)}）
点击查看该月地区与阶段`
  });
  const dashboardTrend = legend([["平均配送时长",colors.light],["延迟率",colors.risk]]) + trend;
  const histData = total.histogram.map((n,i) => ({n,label:["0–<7 天","7–<14 天","14–<21 天","21–<30 天","≥30 天"][i]}));
  const distribution = `<div class="summary-line">${labelValue("30 天及以上", pct(total.tail))}${labelValue("长尾订单", count(total.histogram[4]))}</div>${columns(histData,[{key:"n",color:colors.green}],{label:"有效订单配送时长分布",tooltip:p=>`${p.label}
${count(p.n)} / ${count(total.sample)} 有效配送单`})}`;
  const shared = `<div class="summary-line">${labelValue("三阶段共同有效", count(total.common)+" 单")}</div>
    ${legend(stages.map((name,i)=>[name,[colors.light,colors.green,colors.deep][i]]))}
    ${stageBar(total.stageShare,stages,i=>`${stages[i]}
共同样本 ${count(total.common)} 单
平均 ${days(total.stageMean[i],3)} · 占比 ${pct(total.stageShare[i],4)}
阶段独立有效 ${count(total.independent[i])} 单`)}
    ${table(["阶段","独立有效单","共同均值","耗时占比"], stages, (name,i)=>`<tr>${cells([name,count(total.independent[i]),days(total.stageMean[i],3),pct(total.stageShare[i],4)])}</tr>`)}`;
  const states = table(["客户州","有效承诺","延迟单","延迟率","P90"], result.states, p =>
    `<tr>${cells([stateButton(p.key,ui.isOlist),count(p.validPromise),count(p.late),pct(p.delayRate,4),days(p.p90,3)])}</tr>`);
  return kpis([
    ["delivery-rate","送达率",pct(total.deliveryRate,4),"",`${count(total.delivered)} / ${count(total.all)} 全状态订单`],
    ["mean","平均配送时长",decimal(total.mean,3),"天",`${count(total.sample)} 笔有效配送`],
    ["delay-rate","延迟率",pct(total.delayRate,4),"",`<span id="promise-sample">${count(total.validPromise)}</span> 笔有效承诺`],
    ["late","延迟订单数",count(total.late),"","晚于预计送达自然日"],
    ["p90","配送 P90",decimal(total.p90,3),"天","按有效秒数取 90% 最近秩"]
  ]) + `<div class="layout wide-first">
    ${card("月度配送时长与延迟率","点击月份筛选指标、地区、阶段和分布。趋势保留所选日期范围。", dashboardTrend,{id:"delivery-trend",action:ui.focus ? '<button type="button" class="quiet-button" data-action="clear-month">清除月份聚焦</button>' : ""})}
    ${card("地区履约排名","按延迟单量排序。可点击州名。",states,{id:"delivery-states"})}
    ${card("配送时长分布","按有效秒数换算实际使用天数，区间左闭右开。",distribution,{id:"histogram"})}
    ${card("阶段耗时构成","同一批确认、备货和运输均有效的订单。",shared,{id:"stages"})}
  </div>`;
}

function scorePanels(result, minimum) {
  const groups = result.comparisons.map((group,index)=>({...group,label:["准时或提前","延迟"][index]}));
  const summary = table(["承诺结果","均分","有评/有效承诺","评价覆盖","样本"],groups.filter(group=>group.orders),g =>
    `<tr>${cells([g.label,decimal(g.mean,4),`${count(g.rated)} / ${count(g.orders)}`,pct(g.coverage),g.rated < minimum ? chip("insufficient",riskLabels.insufficient) : "达到门槛"])}</tr>`);
  const rates = legend([["好评率",colors.green],["差评率",colors.risk]]) + columns(groups,[{key:"goodRate",color:colors.green},{key:"badRate",color:colors.risk}],{
    label:"按准时和延迟比较好评率和差评率",format:x=>pct(x,0),cap:1,
    tooltip:g=>`${g.label}
好评 ${pct(g.goodRate,4)} · 差评 ${pct(g.badRate,4)}
平均评分 ${decimal(g.mean,4)}
有评 ${count(g.rated)} / ${count(g.orders)}`
  }) + summary;
  const band = result.bands.map((group,index)=>({...group,label:["准时","迟1–3天","迟4–7天","迟8–14天","迟15天+" ][index]}));
  const bandChart = columns(band,[{key:"badRate",color:colors.risk}],{
    label:"按延迟自然日分档比较差评率",format:x=>pct(x,0),cap:1,
    tooltip:g=>`${g.label}
差评 ${count(g.bad)} / ${count(g.rated)}（${pct(g.badRate,4)}）
有效承诺 ${count(g.orders)} · 评价覆盖 ${pct(g.coverage)}${g.rated < minimum ? "\n样本不足，仅供参考" : ""}`
  });
  const small = band.filter(group=>group.orders && group.rated < minimum);
  return {rates,bandChart:bandChart + (small.length ? `<p class="subnote">样本不足，仅供参考：${small.map(g=>`${g.label}（${count(g.rated)} 条评分）`).join("、")}。</p>` : "")};
}

function riskSection(result, ui, settings) {
  const rows = result.stateStats.map(p => ({...p,priority:riskGroup(p,settings)}));
  const active = rows.filter(p=>p.delayRate != null && p.contribution != null);
  const modes = [["historical","历史基准"],["dynamic","动态基准"],["custom","自定义阈值"]];
  const thresholds = `<div class="controls thresholds"><label>延迟率模式<select id="risk-mode">${modes.map(([id,label])=>option(id,label,ui.riskMode)).join("")}</select></label>
    ${ui.riskMode === "custom" ? numeric("risk-rate","延迟率阈值 %",ui.rateThreshold,100) : ""}
    ${numeric("risk-share","贡献率阈值 %",ui.shareThreshold,100)}${numeric("min-sample","最小有效样本",ui.minSample)}</div>`;
  const baseline = result.baseline[ui.riskMode];
  const basis = ui.riskMode === "historical" ? `${ui.historyStart} 至 ${ui.historyEnd} · 全州、全路线`
    : ui.riskMode === "dynamic" ? `${ui.start} 至 ${ui.end} · 全州、${escape(routeLabels[ui.route] ?? "全部路线")}`
    : "手动设定的运营阈值";
  const plot = riskPlot(active,settings.rate,settings.share,riskColors,p=>
    `${stateLabel(p.key,ui.isOlist)} · ${riskLabels[p.priority]}
延迟率 ${pct(p.delayRate,4)} · 贡献 ${pct(p.contribution,4)}
${count(p.late)} 笔延迟 · ${count(p.validPromise)} 笔有效承诺
点击查看该州路线`);
  const results = table(["客户州","有效承诺","延迟单","延迟率","州贡献","优先级"],rows,p=>
    `<tr data-risk-state="${escape(p.key)}">${cells([stateButton(p.key,ui.isOlist),count(p.validPromise),count(p.late),pct(p.delayRate,4),pct(p.contribution,4),chip(p.priority,riskLabels[p.priority])])}</tr>`);
  return card("履约风险优先级矩阵","横轴是全州延迟贡献，纵轴是州内延迟率，气泡按有效承诺量缩放。",
    `<div class="summary-line">${labelValue("生效延迟率",`<span id="active-rate">${pct(settings.rate,4)}</span>`)}<span>${basis}${baseline ? ` · ${count(baseline.late)} / ${count(baseline.valid)} 单` : ""}。</span></div>` +
    legend(Object.entries(riskLabels).filter(([id])=>id!=="unclassified").map(([id,name])=>[name,riskColors[id]])) + plot +
    `<div class="summary-line">${labelValue("全州贡献分母",`<span id="platform-late">${count(result.platformLate)}</span> 单`)}<span>保留当前月份和路线。点击气泡查看州内路线。</span></div>` + results +
    '<p class="disclaimer">贡献率阈值用于运营分组。样本不足的州保留指标，以灰色标识。</p>',
    {id:"risk-matrix",action:thresholds});
}

const history = `<div class="summary-line"><span>历史报告 · 主分析窗口及指定峰值月份</span></div>
  <ul><li><strong>2017 年 11 月经营异动</strong>。交易额环比增长 52.37%，逐项替换中购买人数贡献最大。</li>
  <li><strong>RJ 全跨州</strong>。核查运输长尾与异常沟通，跟踪配送 P90、州路线延迟率和差评率。</li>
  <li><strong>2018 年 3 月 MG 全跨州、SP 全同州</strong>。按路线、品类及商家复核承诺余量，分别监控实际日历天、P90 和延迟单量。</li>
  <li><strong>延迟与评价</strong>。主窗延迟组差评率 62.42%，准时组 9.25%。核对物流和评价线索，用分档差评率、有评量及覆盖率验证异常告知方案。</li></ul>
  <p class="disclaimer">历史观察支持定位排查对象。路线仅表示商家州与客户州的关系，评价对应整笔订单。同期、同州与同路线差异仍可能受订单构成、承运商及沟通影响。</p>`;

function currentDiagnosis(result, settings, ui) {
  const notes = diagnosisRules(result,settings).map(note=>{
    const [prior,latest] = note.periods ?? [];
    const compare = prior && latest ? `${prior.month} → ${latest.month}` : "";
    if (note.rule === "time-insufficient") return "最近两个月缺少相邻可比时期，或包含标记覆盖不足的月份。";
    if (note.rule === "trend-insufficient") return `${compare} 有效配送 ${count(prior.sample)}/${count(latest.sample)} 单，有效承诺 ${count(prior.validPromise)}/${count(latest.validPromise)} 单。低于 ${count(settings.minimum)} 单的指标仅供参考。`;
    if (note.rule === "mean-down-late-up") return `${compare} 平均配送 ${days(prior.mean)} → ${days(latest.mean)}，延迟率 ${pct(prior.delayRate)} → ${pct(latest.delayRate)}（有效承诺 ${count(prior.validPromise)}/${count(latest.validPromise)} 单）。建议核查承诺自然日与配送长尾。`;
    if (note.rule === "tail-up") return `${compare} 配送 P90 从 ${days(prior.p90,3)} 升至 ${days(latest.p90,3)}（有效配送 ${count(prior.sample)}/${count(latest.sample)} 单）。建议查看较慢订单集中在哪些州或路线。`;
    if (note.rule === "state-priority" || note.rule === "route-priority") {
      const p = note.point;
      const name = note.rule === "state-priority" ? stateLabel(p.key,ui.isOlist) : routeLabels[p.key] ?? p.key;
      return `${escape(name)} 延迟率 ${pct(p.delayRate)}、贡献率 ${pct(p.contribution)}，均达到当前阈值（${count(p.late)} / ${count(p.validPromise)} 笔有效承诺）。建议优先复查。`;
    }
    if (note.rule === "risk-insufficient") return `部分州或路线的有效承诺少于 ${count(settings.minimum)} 单，样本不足，仅供参考。`;
    if (note.rule === "risk-no-baseline") return "当前基准无法计算或全州延迟分母为零，风险分级留空。";
    const {onTime,late} = note;
    if (note.rule === "review-insufficient") return `准时组有评 ${count(onTime.rated)} 单、延迟组 ${count(late.rated)} 单。至少一组有评样本不足，差评率仅供参考。`;
    return `延迟组差评率 ${pct(late.badRate)}，准时组 ${pct(onTime.badRate)}，差 ${decimal((late.badRate-onTime.badRate)*100)} 个百分点（有评 ${count(late.rated)}/${count(onTime.rated)} 单）。建议检视履约相关评价线索。`;
  });
  return `<ul class="diagnosis-notes">${(notes.length ? notes : ["当前筛选下没有触发的诊断提示。"]).map(note=>`<li>${note}</li>`).join("")}</ul>
    <details class="subnote"><summary>查看触发条件</summary>
    <p>比较顶部范围内最后两个月。任一月标记覆盖不足时暂停趋势判断。比较均值与延迟率时，两月的有效配送、有效承诺均须达到最小样本；均值下降且延迟率上升时提示检查承诺及尾部。P90 上升规则只要求两月有效配送充足。州与路线须同时达到延迟率、贡献率和最小样本门槛。评价比较要求两组有评样本均达门槛，且延迟组差评率至少高 10 个百分点。</p></details>
    <p class="disclaimer">提示由当前筛选的观察指标触发，需结合业务记录验证原因。</p>`;
}

export function diagnosisPage(result, ui) {
  const settings = riskSettings(result,ui);
  const {rates,bandChart} = scorePanels(result,settings.minimum);
  const timing = legend([["平均履约余量",colors.light],["平均承诺",colors.deep],["平均实际",colors.risk]]) +
    combo(result.trend,{
      label:"平均履约余量、承诺与实际自然日用时",bars:{key:"buffer",color:colors.light},
      lines:[{key:"promised",color:colors.deep},{key:"actual",color:colors.risk}],primary:x=>days(x,0),
      tooltip:p=>`${p.month}
承诺 ${days(p.promised,3)} · 实际 ${days(p.actual,3)}
余量 ${days(p.buffer,3)}
有效承诺 ${count(p.valid)} 单 · 延迟率 ${pct(p.delayRate,4)}`
    });
  const routes = table(["订单配送路线","有效承诺","延迟单","延迟率","配送 P90","差评率","有评订单","优先级"],result.routes,p=>{
    const group = riskGroup(p,settings);
    return `<tr>${cells([escape(routeLabels[p.key] ?? p.key),count(p.validPromise),count(p.late),pct(p.delayRate,4),days(p.p90,3),pct(p.badRate,4),count(p.rated),chip(group,riskLabels[group])])}</tr>`;
  });
  return `<div class="summary-line">${labelValue("当前有效承诺",`<span id="diagnosis-sample">${count(result.total.validPromise)}</span> 单`)}${labelValue("延迟订单",count(result.total.late))}${labelValue("延迟率",pct(result.total.delayRate,4))}</div>
  <div class="layout">
    ${card("承诺、实际与履约余量","跟随顶部月份、州及路线。余量为承诺减实际，负值表示超期。",timing,{style:"span",id:"promise-trend"})}
    ${card("准时与延迟的评价","好评 4–5 分，差评 1–2 分。按有合法评分的订单计算。",rates,{id:"feedback-compare"})}
    ${card("延迟程度与差评率","预计日当天为准时。悬停查看有效承诺、有评和差评样本。",bandChart,{id:"feedback-bands"})}
    ${riskSection(result,ui,settings)}
    ${card("地区与路线下钻",ui.state ? `当前客户州 ${escape(stateLabel(ui.state,ui.isOlist))}。准时、延迟均纳入有效承诺队列。` : "全部客户州。选择州或点击矩阵气泡查看州内路线。",routes,{id:"route-details"})}
    ${card("当前数据诊断","根据当前月份、州、路线及有效样本量生成。",currentDiagnosis(result,settings,ui),{style:"span",id:"current-diagnosis"})}
    ${ui.isOlist ? card("历史分析案例","Olist 专项分析成果，适用范围以历史报告为准。",history,{style:"history span",id:"historical-advice"}) : ""}
  </div>`;
}

import {count, escape} from "./charts.js";
import {businessPage, deliveryPage, diagnosisPage, routeLabels, stateLabel} from "./views.js";
import {ORDER_FIELDS, ITEM_FIELDS} from "./import-data.js";

const byId = id => document.getElementById(id);
const dashboard = byId("dashboard");
const tooltip = byId("tooltip");
const pages = {
  business: {nav:"经营表现", title:"电商经营表现分析", description:"观察订单、交易额与购买客户的变化，了解品类及地区对经营规模的贡献。", render:businessPage},
  delivery: {nav:"履约监控", title:"订单履约效率监控", description:"从购买队列定位延迟高峰，比较配送长尾、地区表现及各阶段耗时。", render:deliveryPage},
  diagnosis: {nav:"体验诊断", title:"履约异常与客户体验诊断", description:"复核承诺与实际用时，比较订单评价，并定位值得优先排查的州和路线。", render:diagnosisPage},
  data: {nav:"数据管理", title:"数据管理", description:"查看当前分析数据，或导入已建模的订单和商品明细。"}
};
const icons = {
  grid:'<rect x="3" y="3" width="7" height="7" rx="1.2"/><rect x="14" y="3" width="7" height="7" rx="1.2"/><rect x="3" y="14" width="7" height="7" rx="1.2"/><rect x="14" y="14" width="7" height="7" rx="1.2"/>',
  truck:'<path d="M3 5h12v12H3zM15 9h4l3 4v4h-7"/><circle cx="7" cy="18" r="2"/><circle cx="18" cy="18" r="2"/>',
  pulse:'<path d="M2 12h5l3-7 4 14 3-7h5"/><path d="M4 4h16v16H4z" opacity=".35"/>',
  database:'<ellipse cx="12" cy="5" rx="8" ry="3"/><path d="M4 5v14c0 4 16 4 16 0V5M4 12c0 4 16 4 16 0"/>',
  reset:'<path d="M4 11a8 8 0 1 1 2 7M4 5v6h6"/>'
};
document.querySelectorAll("[data-icon]").forEach(el => {
  el.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[el.dataset.icon]}</svg>`;
});

const initial = (page, isOlist = true) => ({page, isOlist, window:"main", start:"", end:"", state:"", route:"", focus:"", category:"",
  compareBase:"", compareTarget:"", growthThreshold:30, declineThreshold:20,
  riskMode:"historical", rateThreshold:6.8, shareThreshold:5, minSample:30});
const hash = location.hash.slice(1);
let ui = initial(Object.hasOwn(pages, hash) ? hash : "business");
let metadata, result, worker;
let requestId = 0;
let sourceOperation = "";
const files = {orders:null,items:null};

function fill(id, entries, selected) {
  const select = byId(id);
  select.replaceChildren(...entries.map(([value, label]) => new Option(label, value)));
  select.value = selected;
}

function scopeLimits() {
  return ui.window === "main" ? metadata.main : [metadata.months[0], metadata.months.at(-1)];
}
function updateMonthInputs() {
  const [from, to] = scopeLimits();
  const entries = metadata.months.filter(month => month >= from && month <= to).map(month => [month, month]);
  fill("start", entries, ui.start);
  fill("end", entries, ui.end);
}

function renderHeader() {
  const page = pages[ui.page];
  byId("page-title").textContent = page.title;
  byId("page-description").textContent = page.description;
  byId("breadcrumb").textContent = page.nav;
  byId("route-filter").hidden = ui.page !== "diagnosis";
  const manage = ui.page === "data";
  byId("filters").hidden = byId("scope-note").hidden = dashboard.hidden = manage;
  byId("data-manager").hidden = !manage;
  document.querySelectorAll("[data-page]").forEach(button => {
    const active = ui.page === button.dataset.page;
    button.classList.toggle("current", active);
    if (active) button.setAttribute("aria-current", "page");
    else button.removeAttribute("aria-current");
  });
}

function renderScope() {
  const range = ui.start === ui.end ? ui.start : `${ui.start} 至 ${ui.end}`;
  const state = ui.state ? stateLabel(ui.state,ui.isOlist) : "全部客户州";
  const partial = metadata.partialMonths.filter(month=>month >= ui.start && month <= ui.end);
  byId("scope-note").innerHTML = `<span>购买队列 <strong>${escape(range)}</strong></span><span>${escape(state)}</span>
    ${ui.page === "diagnosis" && ui.route ? `<span>路线 · ${escape(routeLabels[ui.route] ?? ui.route)}</span>` : ""}
    ${ui.focus && ui.page === "delivery" ? `<span class="risk-tag scale">已聚焦 ${escape(ui.focus)}</span>` : ""}
    ${partial.length ? `<span class="scope-warning">${ui.isOlist ? "2017-01 仅 27 个活跃日，首个环比有覆盖风险。" : `${escape(partial.join("、"))} 标记为覆盖不足。`}</span>` : ""}`;
}

function showError(message) {
  dashboard.setAttribute("aria-busy", "false");
  dashboard.innerHTML = `<section class="notice" role="alert"><h2>无法加载分析工作台</h2><p>${escape(message)}</p><p>运行数据准备脚本后，通过本地 HTTP 地址打开网页。</p></section>`;
}
function render() {
  if (!result || ui.page === "data") return;
  tooltip.hidden = true;
  if (ui.page === "business" && ui.category && !result.ranking.some(row=>row.category === ui.category)) ui.category = "";
  const n = result.total?.all ?? 0;
  dashboard.innerHTML = (n ? "" : '<section class="notice" id="empty-scope" role="status"><h2>当前范围没有订单</h2><p>可切换月份、客户州或配送路线，或重置筛选。</p></section>') + pages[ui.page].render(result, ui);
  dashboard.setAttribute("aria-busy", "false");
}

function refresh() {
  if (!metadata || ui.page === "data") return;
  renderScope();
  dashboard.setAttribute("aria-busy", "true");
  const {page, window, start, end, state, route, focus, compareBase, compareTarget} = ui;
  worker.postMessage({id:++requestId, query:{page, window, start, end, state, route, focus, compareBase, compareTarget}});
}
function changePage(page) {
  if (ui.page === page) return;
  requestId++;
  ui.page = page;
  history.replaceState(null, "", "#" + page);
  renderHeader();
  refresh();
}
function reset() {
  if (!metadata) return;
  ui = initial(ui.page, metadata.source === "olist");
  [ui.historyStart,ui.historyEnd] = metadata.main;
  [ui.start, ui.end] = scopeLimits();
  for (const property of ["window","state","route"]) byId(property).value = ui[property];
  updateMonthInputs();
  refresh();
}
function selectState(code) {
  ui.state = code;
  byId("state").value = code;
  refresh();
}
function dataMessage(message, error = false) {
  const el = byId("data-message");
  el.textContent = message;
  el.dataset.error = String(error);
}
function updateDataControls() {
  byId("import-tables").disabled = !metadata || Boolean(sourceOperation) || !files.orders || !files.items;
  byId("restore-data").disabled = !metadata || Boolean(sourceOperation) || metadata.source !== "custom";
}
function selectFile(kind, file) {
  files[kind] = file ?? null;
  byId(kind + "-name").textContent = file?.name ?? "尚未选择";
  updateDataControls();
}
function updateSource(next) {
  const operation = sourceOperation;
  sourceOperation = "";
  metadata = next;
  result = undefined;
  requestId++;
  const isOlist = next.source === "olist";
  const isDemo = next.source === "demo";
  const name = isOlist ? "Olist 默认示例" : isDemo ? "模拟演示数据" : "本地导入的分析数据";
  byId("demo-notice").hidden = !isDemo;
  byId("sidebar-source").textContent = name;
  byId("sidebar-source-note").textContent = isOlist ? "巴西电商历史订单" : isDemo ? "独立生成的示例" : "仅在当前标签页有效";
  byId("footer-source").textContent = isOlist ? "数据源 · Olist Brazilian E-Commerce Public Dataset" : `数据源 · ${name}`;
  byId("source-name").textContent = name;
  byId("source-period").textContent = `全期 ${next.months[0]} 至 ${next.months.at(-1)} · 主窗 ${next.main[0]} 至 ${next.main[1]}`;
  byId("source-size").textContent = `${count(next.orderCount)} 笔订单 · ${count(next.itemCount)} 条明细`;
  byId("source-files").textContent = next.names.join(" · ");
  fill("state", [["","全部州"], ...[...next.states].sort().map(code=>[code,stateLabel(code,isOlist)])], "");
  fill("route", [["","全部路线"], ...next.routes.map(code=>[code,routeLabels[code] ?? code])], "");
  if (operation) {
    for (const kind of ["orders","items"]) {
      byId(kind + "-file").value = "";
      selectFile(kind,null);
    }
    dataMessage(operation === "restore" ? `已恢复${name}。` : "两张表校验通过，已切换到本地数据。");
  }
  reset();
  updateDataControls();
}
renderHeader();

try {
  worker = new Worker(new URL("./worker.js", import.meta.url), {type:"module"});
  worker.addEventListener("error", event => {
    showError(event.message || "无法启动网页计算线程。");
  });
  worker.addEventListener("message", ({data}) => {
    if (data.type === "ready") {
      updateSource(data.metadata);
    } else if (data.type === "import-error") {
      sourceOperation = "";
      dataMessage(data.message + "。仍使用原数据。", true);
      updateDataControls();
    } else if (data.type === "error" && (data.id == null || data.id === requestId)) {
      showError(data.message);
    } else if (data.type === "result" && data.id === requestId) {
      result = data.result;
      render();
    }
  });
} catch (error) {
  showError(error.message);
}

document.querySelectorAll("[data-page]").forEach(button => button.addEventListener("click", () => changePage(button.dataset.page)));
byId("filters").addEventListener("submit", event=>event.preventDefault());
byId("reset").addEventListener("click", reset);
for (const [kind, fields] of [["orders", [...ORDER_FIELDS,"purchase_month_partial"]],["items",ITEM_FIELDS]]) {
  byId("download-" + kind).href = "data:text/csv;charset=utf-8," + encodeURIComponent("\ufeff" + fields.join(",") + "\r\n");
  byId(kind === "orders" ? "order-field-list" : "item-field-list").textContent = fields.join("、");
  byId(kind + "-file").addEventListener("change", event=>selectFile(kind,event.target.files[0]));
  const dropZone = document.querySelector(`[data-file-zone="${kind}"]`);
  dropZone.addEventListener("dragover", event=>{event.preventDefault();dropZone.classList.add("dragging");});
  dropZone.addEventListener("dragleave", ()=>dropZone.classList.remove("dragging"));
  dropZone.addEventListener("drop", event=>{
    event.preventDefault();
    dropZone.classList.remove("dragging");
    if (!sourceOperation) selectFile(kind,event.dataTransfer.files[0]);
  });
}
byId("import-tables").addEventListener("click", ()=>{
  sourceOperation = "import";
  dataMessage("正在本地校验两张表…");
  updateDataControls();
  worker.postMessage({type:"import",...files});
});
byId("restore-data").addEventListener("click", ()=>{
  sourceOperation = "restore";
  updateDataControls();
  worker.postMessage({type:"restore"});
});
byId("filters").addEventListener("change", ({target}) => {
  if (!metadata) return;
  ui[target.id] = target.value;
  if (target.id === "window") {
    [ui.start, ui.end] = scopeLimits();
    updateMonthInputs();
  }
  if (["start","end","window"].includes(target.id)) ui.focus = ui.compareBase = ui.compareTarget = "";
  refresh();
});

function activate(target) {
  if (!result || dashboard.getAttribute("aria-busy") === "true") return;
  const {action, key} = target.dataset;
  if (action === "month") {
    ui.focus = ui.focus === key ? "" : key;
    refresh();
  } else if (action === "clear-month") {
    ui.focus = "";
    refresh();
  } else if (action === "state") {
    selectState(key);
  } else if (action === "category" || action === "category-label") {
    ui.category = action === "category" ? result.ranking[Number(key)-1].category : key;
    render();
  } else if (action === "business-month") {
    ui.compareBase = "";
    ui.compareTarget = key;
    refresh();
  }
}

dashboard.addEventListener("click", event => {
  const target = event.target.closest("[data-action]");
  if (target) activate(target);
});
dashboard.addEventListener("keydown", event => {
  const target = event.target.closest("[data-action]");
  if (target?.tagName.toLowerCase() === "rect" || target?.tagName.toLowerCase() === "circle") {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      activate(target);
    }
  }
});

dashboard.addEventListener("change", ({target}) => {
  if (!result || dashboard.getAttribute("aria-busy") === "true") return;
  if (target.id === "category") ui.category = target.value;
  else if (target.id === "compare-base" || target.id === "compare-target") {
    if (target.id === "compare-base") ui.compareBase = target.value;
    else ui.compareTarget = target.value;
    refresh();
    return;
  } else if (target.id === "risk-mode") ui.riskMode = target.value;
  else {
    const keys = {"risk-rate":["rateThreshold",0,100],"risk-share":["shareThreshold",0,100],
      "min-sample":["minSample",1,Infinity],"mom-growth":["growthThreshold",0,Infinity],"mom-decline":["declineThreshold",0,100]};
    if (!Object.hasOwn(keys,target.id)) return;
    const [key,min,max] = keys[target.id];
    if (Number.isFinite(target.valueAsNumber)) {
      const value = Math.min(max, Math.max(min, target.valueAsNumber));
      ui[key] = key === "minSample" ? Math.floor(value) : value;
    }
  }
  const control = target.id;
  render();
  byId(control)?.focus({preventScroll:true});
});

function positionTooltip(x,y) {
  tooltip.style.left = `${Math.max(6,Math.min(x+12,innerWidth-tooltip.offsetWidth-8))}px`;
  tooltip.style.top = `${Math.max(6,Math.min(y+12,innerHeight-tooltip.offsetHeight-8))}px`;
}
function showTip(target,x,y) {
  tooltip.textContent = target.dataset.tip;
  tooltip.hidden = false;
  positionTooltip(x,y);
}
dashboard.addEventListener("pointerover", event => {
  const target = event.target.closest("[data-tip]");
  if (target) showTip(target,event.clientX,event.clientY);
});
dashboard.addEventListener("pointermove", event => {
  if (!tooltip.hidden) positionTooltip(event.clientX,event.clientY);
});
dashboard.addEventListener("pointerout", event => {
  if (event.target.closest("[data-tip]")) tooltip.hidden = true;
});
dashboard.addEventListener("focusin", event => {
  const target = event.target.closest("[data-tip]");
  if (target) {
    const {left,bottom} = target.getBoundingClientRect();
    showTip(target,left,bottom);
  }
});
dashboard.addEventListener("focusout", () => { tooltip.hidden = true; });

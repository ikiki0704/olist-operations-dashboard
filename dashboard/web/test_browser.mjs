import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {createServer} from "node:http";
import {createReadStream} from "node:fs";
import {mkdtemp, readFile, rm, writeFile} from "node:fs/promises";
import {tmpdir} from "node:os";
import {dirname, join, resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {ORDER_FIELDS,ITEM_FIELDS} from "./dist/import-data.js";

const root = dirname(fileURLToPath(import.meta.url));
const repo = resolve(root, "../..");
const pause = ms => new Promise(done => setTimeout(done, ms));
const types = {"/":"text/html", "/styles.css":"text/css", "/app.js":"text/javascript",
  "/views.js":"text/javascript", "/charts.js":"text/javascript", "/worker.js":"text/javascript",
  "/metrics.js":"text/javascript", "/import-data.js":"text/javascript", "/diagnostics.js":"text/javascript",
  "/data/analysis.json":"application/json"};
let payloadRequests = 0;
let uploadRequests = 0;
const server = createServer((request, response) => {
  if (request.method !== "GET") uploadRequests++;
  const path = new URL(request.url, "http://localhost").pathname;
  if (!Object.hasOwn(types, path)) {
    response.writeHead(404).end();
    return;
  }
  if (path === "/data/analysis.json") payloadRequests++;
  const file = createReadStream(join(root, "dist", path === "/" ? "index.html" : path.slice(1)));
  file.on("error", () => response.writeHead(500).end());
  file.on("open", () => {
    response.writeHead(200, {"Content-Type": types[path] + "; charset=utf-8"});
    file.pipe(response);
  });
});
const browserPath = process.argv[2] ?? "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const tempRoot = resolve(tmpdir());
const profile = await mkdtemp(join(tempRoot, "olist-browser-"));
let browser, socket;
const messages = [];
const checks = [];
let browserInfo;

try {
  await new Promise((done, reject)=>server.listen(0,"127.0.0.1",done).once("error",reject));
  const base = `http://127.0.0.1:${server.address().port}/`;
  browser = spawn(browserPath, ["--headless=new", "--disable-gpu", "--no-first-run",
    "--remote-debugging-port=0", "--disable-background-networking", "--window-size=1440,1000",
    "--user-data-dir=" + profile, "about:blank"], {windowsHide:true,stdio:["ignore","ignore","pipe"]});
  let browserStderr = "", launchError;
  browser.on("error", error=>{launchError = error;});
  browser.stderr.on("data", chunk=>{browserStderr = (browserStderr+chunk).slice(-4000);});
  let port;
  for (let i=0; i<100 && !port && !launchError; i++) {
    try { port = (await readFile(join(profile,"DevToolsActivePort"),"utf8")).split(/\r?\n/)[0]; }
    catch { await pause(100); }
  }
  if (!port) throw launchError ?? new Error("浏览器调试端口未启动：" + browserStderr);
  const endpoint=`http://127.0.0.1:${port}`;
  browserInfo = await (await fetch(endpoint+"/json/version")).json();
  const tabs=await (await fetch(endpoint+"/json/list")).json();
  socket = new WebSocket(tabs.find(tab=>tab.type==="page").webSocketDebuggerUrl);
  await new Promise((done,reject)=>{
    socket.addEventListener("open",done,{once:true});
    socket.addEventListener("error",reject,{once:true});
  });
  let serial=0;
  const pending=new Map();
  socket.addEventListener("message",({data})=>{
    const event=JSON.parse(data);
    if (event.id && pending.has(event.id)) {
      const {done,reject}=pending.get(event.id);
      pending.delete(event.id);
      if (event.error) reject(new Error(JSON.stringify(event.error))); else done(event.result);
    }
    if (event.method==="Runtime.exceptionThrown") messages.push(event.params.exceptionDetails.text);
    if (event.method==="Runtime.consoleAPICalled" && event.params.type==="error") messages.push(event.params.args.map(arg=>arg.value ?? arg.description).join(" "));
    if (event.method==="Log.entryAdded" && event.params.entry.level==="error") messages.push(event.params.entry.text);
  });
  const send=(method,params={})=>new Promise((done,reject)=>{
    const id=++serial;
    pending.set(id,{done,reject});
    socket.send(JSON.stringify({id,method,params}));
  });
  const evaluate=async expression=>{
    const value=await send("Runtime.evaluate",{expression,returnByValue:true});
    if (value.exceptionDetails) throw new Error(value.exceptionDetails.exception?.description ?? value.exceptionDetails.text);
    return value.result.value;
  };
  const waitFor=async expression=>{
    for(let i=0;i<120;i++) {
      try { if(await evaluate(expression)) return; } catch {}
      await pause(75);
    }
    throw new Error("等待页面条件超时：" + expression);
  };
  const text=selector=>evaluate(`document.querySelector(${JSON.stringify(selector)})?.textContent`);
  const click=selector=>evaluate(`document.querySelector(${JSON.stringify(selector)}).dispatchEvent(new MouseEvent("click",{bubbles:true}))`);
  const select=(selector,value)=>evaluate(`(() => {const el=document.querySelector(${JSON.stringify(selector)});el.value=${JSON.stringify(String(value))};el.dispatchEvent(new Event("change",{bubbles:true}));})()`);
  const ready=selector=>waitFor(`document.querySelector(${JSON.stringify(selector)}) && document.querySelector("#dashboard").getAttribute("aria-busy")==="false"`);
  const check=async(name,fn)=>{await fn();checks.push(name);console.log("通过 " + name);};
  const screenshot=async (name,selector)=>{
    if (!process.env.OLIST_TEST_SCREENSHOTS) return;
    if (selector) await evaluate(`document.querySelector(${JSON.stringify(selector)}).scrollIntoView({block:"start"})`);
    const image=await send("Page.captureScreenshot",{format:"png",captureBeyondViewport:false});
    await writeFile(join(process.env.OLIST_TEST_SCREENSHOTS,name+".png"),Buffer.from(image.data,"base64"));
    if (selector) await evaluate("scrollTo(0,0)");
  };
  const csv=async name=>{
    const [header,...rows]=(await readFile(join(repo,"outputs/tables",name+".csv"),"utf8")).replace(/^\uFEFF/,"").trim().split(/\r?\n/).map(line=>line.split(","));
    return rows.map(row=>Object.fromEntries(header.map((key,i)=>[key,row[i]])));
  };
  const group=(rows,key,value)=>rows.find(row=>row[key]===value);
  const ref=await csv("08_powerbi_reference");
  const reference=group(ref,"period_scope","main_window");
  const full=group(ref,"period_scope","full_period");
  const business=group(await csv("05_business_summary"),"window_scope","main_window");
  const peak=group(await csv("06_delivery_monthly"),"purchase_month","2018-03-01");
  const rj=group(await csv("06_delivery_by_state"),"customer_state","RJ");
  const ratings=await csv("07_rating_by_promise");
  const fmt=(value, digits=0)=>Number(value).toLocaleString("zh-CN",{minimumFractionDigits:digits,maximumFractionDigits:digits});
  console.log("浏览器 " + browserInfo.Browser);
  await send("Runtime.enable");
  await send("Log.enable");
  await send("Page.enable");
  await send("Page.navigate",{url:base});
  await ready("#kpi-trade");
  await check("经营 KPI 与全状态分母对账",async()=>{
    assert.equal(await text("#all-orders"),fmt(reference.orders));
    assert.equal(await text("#kpi-business"),fmt(reference.business_orders));
    assert.equal(await text("#kpi-buyers"),fmt(reference.buying_customers));
    assert.equal(await text("#kpi-trade"),fmt(reference.merchandise_amount,2)+"BRL");
    assert.equal(await text("#kpi-per-buyer"),fmt(business.amount_per_customer,2)+"BRL");
    assert.equal(await text("#kpi-ticket"),fmt(business.amount_per_order,2)+"BRL");
  });
  await screenshot("olist-business");
  await check("帕累托前 17、18 类及品类局部筛选",async()=>{
    const categories=await csv("05_category_pareto");
    const values=await evaluate('Array.from(document.querySelectorAll("#categories tbody tr")).slice(16,18).map(row=>row.lastElementChild.textContent)');
    assert.deepEqual(values,[categories[16].cumulative_amount_share_pct+"%", categories[17].cumulative_amount_share_pct+"%"]);
    await select("#category","health_beauty");
    assert.equal(await evaluate('document.querySelectorAll("#categories tbody tr").length'),1);
    assert.equal(await text("#categories tbody td:nth-child(2)"),fmt(categories[0].merchandise_amount,2));
    assert.equal(await text("#kpi-trade"),fmt(reference.merchandise_amount,2)+"BRL");
  });
  await check("11 月异动拆解和重置",async()=>{
    assert.match(await text("#bridge-summary"),/2018-08 相比 2018-07/);
    await click('[data-action="business-month"][data-key="2017-11"]');
    await ready("#business-bridge");
    assert.match(await text("#business-bridge tbody"),/405,943\.63/);
    assert.match(await text("#business-bridge tbody"),/-67,410\.41/);
    assert.equal(await evaluate('document.querySelector("#start").value'),"2017-01");
    assert.match(await text("#bridge-summary"),/2017-11 相比 2017-10/);
    await screenshot("olist-business-bridge","#business-bridge");
    await click("#reset");
    await ready("#all-orders");
    assert.equal(await text("#all-orders"),fmt(reference.orders));
    assert.equal(await evaluate('document.querySelector("#category").value'),"");
  });
  await click('[data-page="delivery"]');
  await ready("#kpi-delay-rate");
  await check("主窗履约、P90、长尾和共同时长",async()=>{
    assert.equal(await text("#kpi-delivery-rate"),reference.delivered_pct+"%");
    assert.equal(await text("#promise-sample"),fmt(reference.valid_promise));
    assert.equal(await text("#kpi-late"),fmt(reference.late_orders));
    assert.equal(await text("#kpi-delay-rate"),reference.late_pct+"%");
    assert.equal(await text("#kpi-p90"),Number(reference.p90_delivery_days).toFixed(3)+"天");
    assert.match(await text("#histogram"),new RegExp(fmt(reference.deliveries_at_least_30_days)));
    assert.match(await text("#stages"),new RegExp(fmt(reference.common_stage_orders)));
    assert.match(await text("#stages tbody"),/74\.4069%/);
  });
  await screenshot("olist-delivery");
  await check("点击 2018-03 动态更新 KPI、地区、阶段",async()=>{
    await click('[data-action="month"][data-key="2018-03"]');
    await ready("#promise-sample");
    assert.equal(await text("#promise-sample"),fmt(peak.promise_valid_orders));
    assert.equal(await text("#kpi-late"),fmt(peak.late_orders));
    assert.equal(await text("#kpi-delay-rate"),peak.late_pct+"%");
    assert.match(await text("#delivery-states"),/280/);
    assert.match(await text("#stages"),/7,001/);
    await click('[data-action="clear-month"]');
    await ready("#promise-sample");
    assert.equal(await text("#promise-sample"),fmt(reference.valid_promise));
  });
  await click('[data-page="diagnosis"]');
  await ready("#risk-matrix");
  await check("准时与延迟差评率、顶部月份控制完整趋势",async()=>{
    const tips=await evaluate('Array.from(document.querySelectorAll("#feedback-compare svg [data-tip]")).map(x=>x.dataset.tip)');
    assert(tips.some(x=>x.includes(group(ratings,"promise_group","on_time").bad_pct+"%")));
    assert(tips.some(x=>x.includes(group(ratings,"promise_group","late").bad_pct+"%")));
    assert.equal(await evaluate('document.querySelectorAll("#promise-trend svg [data-tip]").length'),20);
    assert.equal(await evaluate('document.querySelector("#peak") === null'),true);
  });
  await screenshot("olist-diagnosis");
  await check("点击 RJ 后保持全州贡献分母并下钻路线",async()=>{
    await click('#risk-matrix svg [data-action="state"][data-key="RJ"]');
    await ready("#route-details");
    assert.equal(await evaluate('document.querySelector("#state").value'),"RJ");
    const row=await text('[data-risk-state="RJ"]');
    assert(row.includes(fmt(rj.late_orders)) && row.includes(rj.contribution_pct+"%"));
    assert.equal(await text("#platform-late"),fmt(reference.late_orders));
    assert.match(await text("#route-details"),/全跨州/);
  });
  await check("路线分母、阈值重分类和跨页范围",async()=>{
    await select("#route","all_cross_state");
    await ready("#risk-matrix");
    assert.equal(await text("#platform-late"),"4,968");
    assert.match(await text('[data-risk-state="RJ"]'),/1,450/);
    await select("#risk-mode","custom");
    await select("#risk-rate",30);
    await select("#risk-share",35);
    assert.match(await text('[data-risk-state="RJ"]'),/常规监测/);
    await select("#risk-rate",10);
    await select("#risk-share",20);
    assert.match(await text('[data-risk-state="RJ"]'),/优先排查/);
    await click('[data-page="delivery"]');
    await ready("#kpi-late");
    assert.equal(await text("#kpi-late"),fmt(rj.late_orders));
    assert(await evaluate('document.querySelector("#route-filter").hidden'));
  });
  await check("全期、单月空数据、分母留空与一键重置",async()=>{
    await click("#reset");
    await ready("#kpi-late");
    await select("#window","full");
    await ready("#kpi-late");
    assert.equal(await text("#promise-sample"),fmt(full.valid_promise));
    await select("#start","2016-11");
    await ready("#kpi-late");
    await select("#end","2016-11");
    await ready("#empty-scope");
    assert.equal(await text("#kpi-delay-rate"),"—");
    assert.equal(await text("#kpi-delivery-rate"),"—");
    await click("#reset");
    await ready("#kpi-late");
    assert.equal(await text("#kpi-late"),fmt(reference.late_orders));
    await click('[data-page="diagnosis"]');
    await ready("#diagnosis-sample");
    await select("#route","no_items");
    await ready("#diagnosis-sample");
    assert.equal(await text("#diagnosis-sample"),"0");
    assert.match(await text("#risk-matrix"),/没有可计算风险矩阵的有效承诺样本/);
    await click("#reset");
    await ready("#diagnosis-sample");
    await click('[data-page="delivery"]');
    await ready("#kpi-late");
  });
  await check("交互提示、窄屏及单次数据请求",async()=>{
    await evaluate('document.querySelector("#delivery-trend [data-tip]").dispatchEvent(new PointerEvent("pointerover",{bubbles:true,clientX:300,clientY:300}))');
    assert.match(await text("#tooltip"),/有效配送/);
    await send("Emulation.setDeviceMetricsOverride",{width:390,height:844,deviceScaleFactor:1,mobile:false});
    assert(await evaluate('document.documentElement.scrollWidth <= innerWidth + 1'));
    assert.equal(payloadRequests,1);
    assert.deepEqual(messages,[]);
  });
  await send("Emulation.clearDeviceMetricsOverride");
  await check("选择非相邻月份、验证完整拆解及异常阈值",async()=>{
    await click('[data-page="business"]');
    await ready("#business-bridge");
    await select("#compare-base","2017-09");
    await ready("#bridge-summary");
    await select("#compare-target","2017-11");
    await ready("#bridge-summary");
    const monthly = await csv("05_business_monthly");
    const a = group(monthly,"purchase_month","2017-09-01");
    const b = group(monthly,"purchase_month","2017-11-01");
    const aTicket = a.merchandise_amount/a.business_orders;
    const bTicket = b.merchandise_amount/b.business_orders;
    const aFrequency = a.business_orders/a.buying_customers;
    const bFrequency = b.business_orders/b.buying_customers;
    const effects = [(b.buying_customers-a.buying_customers)*aFrequency*aTicket,
      b.buying_customers*(bFrequency-aFrequency)*aTicket,
      b.buying_customers*bFrequency*(bTicket-aTicket)];
    const values = await evaluate('Array.from(document.querySelectorAll("#business-bridge tbody tr")).map(row=>row.lastElementChild.textContent)');
    assert.deepEqual(values,effects.map(n=>(n>0?"+":"")+fmt(n,2)));
    assert.equal(await evaluate('document.querySelectorAll("#business-bridge svg rect").length'),5);
    assert.match(await text("#bridge-summary"),/2017-11 相比 2017-09/);
    const mark = '[data-action="business-month"][data-key="2017-11"]';
    assert.equal(await evaluate(`document.querySelector(${JSON.stringify(mark)}).dataset.abnormal`),"true");
    await select("#mom-growth",500);
    assert.equal(await evaluate(`document.querySelector(${JSON.stringify(mark)}).hasAttribute("data-abnormal")`),false);
    await click('[data-action="business-month"][data-key="2017-02"]');
    await ready("#bridge-summary");
    assert.match(await text("#business-bridge"),/覆盖不足/);
    assert.equal(await evaluate('document.querySelector(\'[data-key="2017-02"]\').hasAttribute("data-abnormal")'),false);
  });

  await check("日期与州改变诊断，风险动态分母保持全地区",async()=>{
    await click("#reset");
    await ready("#kpi-trade");
    await click('[data-page="diagnosis"]');
    await ready("#risk-matrix");
    assert.equal(await text("#active-rate"),reference.late_pct+"%");
    await select("#start","2018-02");
    await ready("#risk-matrix");
    await select("#end","2018-03");
    await ready("#risk-matrix");
    const all = await text("#current-diagnosis");
    assert.match(all,/2018-02 → 2018-03 平均配送/);
    assert.match(all,/配送 P90 从/);
    assert.equal(await evaluate('document.querySelectorAll("#promise-trend svg [data-tip]").length'),2);
    await select("#risk-mode","dynamic");
    const platform = await text("#platform-late");
    const dynamic = await text("#active-rate");
    const feb=group(await csv("06_delivery_monthly"),"purchase_month","2018-02-01");
    const rate = 100*(Number(feb.late_orders)+Number(peak.late_orders))/(Number(feb.promise_valid_orders)+Number(peak.promise_valid_orders));
    assert.equal(dynamic,rate.toFixed(4)+"%");
    await select("#state","RJ");
    await ready("#risk-matrix");
    assert.notEqual(await text("#current-diagnosis"),all);
    assert.equal(await text("#platform-late"),platform);
    assert.equal(await text("#active-rate"),dynamic);
    await screenshot("olist-diagnosis-rj","#risk-matrix");
    await select("#route","all_cross_state");
    await ready("#risk-matrix");
    assert.notEqual(await text("#active-rate"),dynamic);
    const crossRate = await text("#active-rate");
    const crossLate = await text("#platform-late");
    await select("#state","");
    await ready("#risk-matrix");
    assert.equal(await text("#active-rate"),crossRate);
    assert.equal(await text("#platform-late"),crossLate);
    await select("#start","2018-03");
    await ready("#risk-matrix");
    assert.match(await text("#current-diagnosis"),/缺少相邻可比时期/);
    await click("#reset");
    await ready("#risk-matrix");
  });

  const fixture = [
    ["one","2024-01","SP","buyer-a",0,5,6,4,"SP"],
    ["two","2024-03","SP","buyer-a",100,20,19,1,"SP"],
    ["three","2024-03","SP","buyer-b",200,12,12,4,"SP"],
    ["four","2024-03","ZZ","buyer-c",150,18,20,5,"ZZ"],
    ["five","2024-03","ZZ","buyer-d",50,8,9,4,"ZZ"],
    ["six","2024-04","SP","buyer-a",160,8,5,1,"ZZ"],
    ["seven","2024-04","SP","buyer-b",120,6,5,2,"SP"],
    ["eight","2024-04","ZZ","buyer-c",200,9,10,4,"ZZ"],
    ["nine","2024-04","ZZ","buyer-d",120,10,10,5,"ZZ"],
    ["ten","2024-04","SP","buyer-e",null,null,null,null,""]
  ];
  const makeCsv=(header,rows)=>[header,...rows].map(row=>row.map(v=>{
    const value=String(v ?? "");
    return /[,"\r\n]/.test(value) ? '"'+value.replaceAll('"','""')+'"' : value;
  }).join(",")).join("\r\n")+"\r\n";
  const fixtureOrders = fixture.map(([id,month,state,buyer,price,actual,promised,score,seller])=>{
    const delivered = Number(price !== null);
    const seconds = delivered ? 86400*actual : null;
    const buffer = delivered ? promised-actual : null;
    const band = delivered ? (buffer >= 0 ? 0 : buffer >= -3 ? 1 : 2) : null;
    return [id,buyer,state,delivered ? "delivered" : "canceled",month,delivered,delivered,delivered,price,
      seconds,delivered,delivered,delivered ? Number(buffer<0) : null,promised,actual,buffer,
      delivered ? 3600 : null,delivered ? 3600 : null,delivered ? seconds-7200 : null,delivered,score,
      delivered ? (seller===state ? "all_same_state" : "all_cross_state") : "no_items",band,Number(month==="2024-01")];
  });
  const fixtureItems = fixture.filter(row=>row[4]!==null).map(([id,,state,,price,,,,seller])=>
    [id,1,"用品,家居",price,seller,Number(seller!==state)]);
  const ordersCsv = makeCsv([...ORDER_FIELDS,"purchase_month_partial"],fixtureOrders);
  const itemsCsv = makeCsv(ITEM_FIELDS,fixtureItems);
  const attach=(kind,contents,drop=false)=>evaluate(`(() => {
    const transfer = new DataTransfer();
    transfer.items.add(new File([${JSON.stringify(contents)}], ${JSON.stringify(kind+".csv")},{type:"text/csv"}));
    if (${drop}) {
      document.querySelector(${JSON.stringify('[data-file-zone="'+kind+'"]')}).dispatchEvent(new DragEvent("drop",{bubbles:true,cancelable:true,dataTransfer:transfer}));
    } else {
      const input = document.getElementById(${JSON.stringify(kind+"-file")});
      input.files = transfer.files;
      input.dispatchEvent(new Event("change",{bubbles:true}));
    }
  })()`);
  await click('[data-page="data"]');
  await waitFor('!document.querySelector("#data-manager").hidden');
  await screenshot("olist-data");
  await check("模板、导入校验错误与原数据原子保留",async()=>{
    assert.match(await text("#source-size"),/99,441 笔订单 · 112,650 条明细/);
    const template=await evaluate('decodeURIComponent(document.querySelector("#download-orders").href.split(",")[1])');
    assert(template.includes("purchase_month_partial") && template.includes("order_id"));
    const ordered = [...ORDER_FIELDS,"purchase_month_partial"];
    const wrongFlag = fixtureOrders.map(row=>[...row]);
    wrongFlag[0][ORDER_FIELDS.indexOf("promise_valid")]=2;
    const wrongClock = fixtureOrders.map(row=>[...row]);
    wrongClock[0][ORDER_FIELDS.indexOf("actual_calendar_days")]=100;
    const wrongRoute = fixtureOrders.map(row=>[...row]);
    wrongRoute[0][ORDER_FIELDS.indexOf("route_group")]="all_cross_state";
    const wrongType = fixtureItems.map(row=>[...row]);
    wrongType[0][ITEM_FIELDS.indexOf("price")]="ten";
    const wrongPrice = fixtureItems.map(row=>[...row]);
    wrongPrice[0][ITEM_FIELDS.indexOf("price")]=1;
    const orphan = fixtureItems.map(row=>[...row]);
    orphan[0][0]="unknown-order";
    const attempts = [
      ["order_id\none",itemsCsv,/缺少必需字段/],
      [makeCsv(ordered,[...fixtureOrders,fixtureOrders[0]]),itemsCsv,/重复的 order_id/],
      [ordersCsv,makeCsv(ITEM_FIELDS,[...fixtureItems,fixtureItems[0]]),/重复的订单商品明细键/],
      [ordersCsv,makeCsv(ITEM_FIELDS,wrongType),/非负 BRL 金额/],
      [ordersCsv,makeCsv(ITEM_FIELDS,orphan),/找不到明细所属订单/],
      [ordersCsv,makeCsv(ITEM_FIELDS,wrongPrice),/两表商品金额不一致/],
      [makeCsv(ordered,wrongFlag),itemsCsv,/promise_valid/],
      [makeCsv(ordered,wrongClock),itemsCsv,/actual_calendar_days 与配送秒数/],
      [makeCsv(ordered,wrongRoute),itemsCsv,/route_group 与实际商品明细路线/],
    ];
    for (const [orders,items,error] of attempts) {
      await attach("orders",orders);
      await attach("items",items);
      await click("#import-tables");
      await waitFor('document.querySelector("#data-message").dataset.error==="true"');
      assert.match(await text("#data-message"),error);
      assert.equal(await text("#source-name"),"Olist 默认示例");
    }
  });

  const importFixture=async()=>{
    await attach("orders",ordersCsv);
    await attach("items",itemsCsv,true);
    await click("#import-tables");
    await waitFor('document.querySelector("#data-message").textContent.includes("已切换到本地数据")');
  };
  await check("文件及拖拽导入，切换新覆盖范围与通用标签",async()=>{
    await importFixture();
    assert.match(await text("#source-size"),/10 笔订单 · 9 条明细/);
    assert.match(await text("#source-period"),/2024-01 至 2024-04/);
    await click('[data-page="business"]');
    await ready("#kpi-trade");
    assert.equal(await text("#kpi-trade"),"1,100.00BRL");
    assert.match(await text("#scope-note"),/2024-01 标记为覆盖不足/);
    assert(!/2017|27 个/.test(await text("#scope-note")));
    assert.equal(await text('#state option[value="SP"]'),"SP");
    assert.equal(await text('#category option[value="用品,家居"]'),"用品,家居");
    assert.match(await text("#bridge-summary"),/2024-04 相比 2024-03.*20\.00%/);
    await select("#compare-base","2024-01");
    await ready("#business-bridge");
    assert.match(await text("#business-bridge"),/基期交易额为 0/);
    await select("#compare-base","2024-02");
    await ready("#business-bridge");
    assert.match(await text("#business-bridge"),/两个月都需要/);
  });

  await check("新源动态基准、小样本、零分母和历史隔离",async()=>{
    await click('[data-page="diagnosis"]');
    await ready("#risk-matrix");
    assert.equal(await text("#active-rate"),"33.3333%");
    assert.equal(await evaluate('document.querySelector("#historical-advice")===null'),true);
    assert.match(await text('[data-risk-state="SP"]'),/样本不足，仅供参考/);
    assert.match(await text("#current-diagnosis"),/有评样本不足/);
    await select("#min-sample",1);
    assert.match(await text("#current-diagnosis"),/差评率.*百分点/);
    await select("#risk-mode","dynamic");
    await select("#start","2024-04");
    await ready("#risk-matrix");
    await select("#state","SP");
    await ready("#risk-matrix");
    assert.equal(await text("#active-rate"),"50.0000%");
    assert.equal(await text("#platform-late"),"2");
    assert.match(await text('[data-risk-state="SP"]'),/100\.0000%.*100\.0000%/);
    await select("#state","ZZ");
    await ready("#risk-matrix");
    assert.equal(await text("#active-rate"),"50.0000%");
    assert.equal(await text("#platform-late"),"2");
    await select("#route","no_items");
    await ready("#risk-matrix");
    assert.equal(await text("#active-rate"),"—");
    assert.equal(await text("#platform-late"),"0");
    assert.match(await text("#current-diagnosis"),/分母为零/);
    await click('[data-page="data"]');
    await click("#restore-data");
    await waitFor('document.querySelector("#source-name").textContent==="Olist 默认示例"');
    assert.equal(payloadRequests,1);
    await importFixture();
    await send("Page.reload");
    await waitFor('document.querySelector("#source-size")?.textContent.includes("99,441")');
    assert.equal(await text("#source-name"),"Olist 默认示例");
    assert.equal(payloadRequests,2);
    assert.equal(uploadRequests,0);
    assert.deepEqual(messages,[]);
  });
  console.log(`完成 ${checks.length} 组浏览器检查，JSON 请求 ${payloadRequests} 次，浏览器错误 ${messages.length} 条。`);
} finally {
  socket?.close();
  server.close();
  if (browser?.pid && browser.exitCode===null) {
    browser.kill();
    await new Promise(done=>{browser.once("close",done);setTimeout(done,800);});
  }
  if (dirname(resolve(profile))===tempRoot) {
    await rm(profile,{recursive:true,force:true,maxRetries:4,retryDelay:200}).catch(error=>console.warn("测试临时目录待系统清理：" + error.code));
  }
}

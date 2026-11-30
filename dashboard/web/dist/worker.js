import {calculate, createModel} from "./metrics.js";
import {importTables} from "./import-data.js";

const defaultModel = fetch("./data/analysis.json")
  .then(response => {
    if (!response.ok) throw new Error("无法读取网页明细，请先运行数据准备脚本。");
    return response.json();
  })
  .then(data => createModel(data.source === "demo"
    ? {...data, partialMonths:[]}
    : {...data, source:"olist", partialMonths:["2017-01"]}));

let model, lastKey, lastResult;
function switchModel(next, names = []) {
  model = next;
  lastKey = lastResult = undefined;
  const {months, main, states, routes, categories, partialMonths, source, orders, items} = model;
  self.postMessage({type:"ready", metadata:{months, main, states, routes, categories, partialMonths, source, names,
    orderCount:orders.length, itemCount:items.length}});
}
defaultModel.then(next=>switchModel(next)).catch(error=>self.postMessage({type:"error",message:error.message}));

async function utf8(file, label) {
  try {
    return new TextDecoder("utf-8", {fatal:true}).decode(await file.arrayBuffer());
  } catch {
    throw new Error(label + "无法以 UTF-8 读取");
  }
}

self.onmessage = async ({data: message}) => {
  const {id, query} = message;
  if (message.type === "import" || message.type === "restore") {
    try {
      if (message.type === "restore") switchModel(await defaultModel);
      else {
        const {orders, items} = message;
        const [orderText, itemText] = await Promise.all([utf8(orders,"订单 CSV"),utf8(items,"商品明细 CSV")]);
        switchModel(createModel(importTables(orderText, itemText)), [orders.name,items.name]);
      }
    } catch (error) {
      self.postMessage({type:"import-error", message:error.message});
    }
    return;
  }
  try {
    const current = model ?? await defaultModel;
    const key = JSON.stringify(query);
    if (key !== lastKey) {
      lastResult = calculate(current, query);
      lastKey = key;
    }
    self.postMessage({type:"result", id, result:lastResult});
  } catch (error) {
    self.postMessage({type:"error", id, message:error.message});
  }
};

import {priority} from "./metrics.js";

export function riskSettings(result, ui) {
  return {
    rate: ui.riskMode === "custom" ? ui.rateThreshold / 100 : result.baseline[ui.riskMode].rate,
    share: ui.shareThreshold / 100,
    minimum: ui.minSample
  };
}

export function riskGroup(point, settings) {
  if (point.validPromise < settings.minimum) return "insufficient";
  if (point.delayRate === null || point.contribution === null || settings.rate === null) return "unclassified";
  return priority(point.delayRate, point.contribution, settings.rate, settings.share);
}

export function diagnosisRules(result, settings) {
  const notes = [];
  const latest = result.trend.at(-1), previous = result.trend.at(-2);
  if (!previous || !latest || previous.partial || latest.partial) {
    notes.push({rule:"time-insufficient", periods:[previous,latest]});
  } else {
    const enoughDelivery = previous.sample >= settings.minimum && latest.sample >= settings.minimum;
    const enoughPromise = previous.validPromise >= settings.minimum && latest.validPromise >= settings.minimum;
    if (!enoughDelivery || !enoughPromise) notes.push({rule:"trend-insufficient", periods:[previous,latest]});
    if (enoughDelivery && enoughPromise && latest.mean < previous.mean && latest.delayRate > previous.delayRate) {
      notes.push({rule:"mean-down-late-up", periods:[previous,latest]});
    }
    if (enoughDelivery && latest.p90 > previous.p90) notes.push({rule:"tail-up", periods:[previous,latest]});
  }

  const state = result.stateStats.find(point => riskGroup(point,settings) === "priority");
  const route = result.routes.filter(point => riskGroup(point,settings) === "priority").sort((a,b)=>b.late-a.late)[0];
  if (state) notes.push({rule:"state-priority",point:state});
  if (route) notes.push({rule:"route-priority",point:route});
  if (result.stateStats.some(point => point.validPromise < settings.minimum) ||
      result.routes.some(point => point.validPromise < settings.minimum)) notes.push({rule:"risk-insufficient"});
  if (settings.rate === null || result.platformLate === 0) notes.push({rule:"risk-no-baseline"});

  const [onTime, late] = result.comparisons;
  if (onTime.rated < settings.minimum || late.rated < settings.minimum) {
    notes.push({rule:"review-insufficient", onTime, late});
  } else if (late.badRate - onTime.badRate >= 0.10) {
    notes.push({rule:"review-gap", onTime, late});
  }
  return notes;
}

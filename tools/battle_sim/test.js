// Node smoke test for engine.js: node tools/battle_sim/test.js
const E = require("./engine.js");
global.window = {}; require("./data.js"); const D = window.SIM_DATA;
const T = E.defaultTuning();
function dis(name, side, lvl, realm, extra) {
  const s = {}; for (const k of ["breathing","body","fighting","striking","footwork","stance"]) s[k] = lvl;
  return E.makeDisciple(Object.assign({ name, side, stats: s, realm, weapon: "sword", affection: 0.8 }, extra || {}), T);
}
function run(make, n, mode, terms) {
  const tally = { ally: 0, enemy: 0, none: 0, fled: 0, min: 0, dead: 0, severed: 0, unfinished: 0 };
  for (let i = 0; i < n; i++) {
    const b = new E.Battle({ fighters: make(i), mode, terms, seed: 1000 + i });
    const r = b.step(200000);
    if (r.need !== "done") { tally.unfinished++; if (tally.unfinished === 1) console.log("UNFINISHED", r.need, b.events.slice(-5).map(e=>e.text)); continue; }
    tally[r.result.winner]++; if (r.result.fled) tally.fled++; tally.beastKilled = (tally.beastKilled||0) + b.fighters.filter(f=>f.kind==="beast"&&f.out==="dead").length; tally.min += r.result.minutes;
    tally.dead += b.fighters.filter(f => f.out === "dead").length;
    tally.severed += b.fighters.reduce((a, f) => a + f.log.severed, 0);
  }
  tally.min = +(tally.min / n).toFixed(1);
  return tally;
}
const beast = (i) => D.beasts[6 + (i % 200)];
console.log("duel even 0.4 vs 0.4 :", run(() => [dis("A","ally",.4,0), dis("B","enemy",.4,0)], 200, "duel", "any"));
console.log("duel 0.7 vs 0.3      :", run(() => [dis("A","ally",.7,0), dis("B","enemy",.3,0)], 200, "duel", "any"));
console.log("duel realm1 vs realm0:", run(() => [dis("A","ally",.4,1), dis("B","enemy",.4,0)], 200, "duel", "any"));
console.log("kung fu duel         :", run(() => [dis("A","ally",.4,0), dis("B","enemy",.4,0)], 200, "duel", "kungfu"));
console.log("1 novice vs beast    :", run((i) => [dis("A","ally",.4,0), E.makeBeast(beast(i), T, "enemy")], 200, "hunt"));
console.log("5 novices vs beast   :", run((i) => [0,1,2,3,4].map(k=>dis("A"+k,"ally",.4,0)).concat([E.makeBeast(beast(i), T, "enemy")]), 200, "hunt"));
console.log("1 core form. vs beast:", run((i) => [dis("A","ally",.6,3), E.makeBeast(beast(i), T, "enemy")], 200, "hunt"));
console.log("1 foundation vs beast:", run((i) => [dis("A","ally",.6,2), E.makeBeast(beast(i), T, "enemy")], 200, "hunt"));
// odds table sanity: aiming head, equal stats
const a = dis("A","ally",.3,0), d = dis("B","enemy",.3,0);
const tab = E.oddsTable(a, d, d.parts[0], T);
console.log(tab.rows.map(r => r.part.name + " " + (r.pct*100).toFixed(1)).join(", "), "miss", (tab.miss*100).toFixed(1));

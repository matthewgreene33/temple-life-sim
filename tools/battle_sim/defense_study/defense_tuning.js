// Why is defending so strong, and which tunings make "take the hit" sometimes right?
// Usage: node defense_tuning.js [repo] [fights]
const path = require("path");
const REPO = process.argv[2] || path.join(__dirname, "../../.."), N = +(process.argv[3] || 600);
const E = require(path.join(REPO, "tools/battle_sim/engine.js"));
global.window = {}; require(path.join(REPO, "tools/battle_sim/data.js")); const D = window.SIM_DATA;
const ST = ["breathing", "body", "fighting", "striking", "footwork", "stance"];
const opt = (a, t) => a.options.find((o) => o.type === t && o.ok);
const parry = (a) => opt(a, "deflect") ? { type: "deflect" } : opt(a, "block") ? { type: "block" } : { type: "take" };
const POL = {
  take: () => ({ type: "take" }),
  defend_all: parry,
  big_only: (a, b) => b.estimate(a) / Math.max(1, a.def.hp) > 0.15 ? parry(a) : { type: "take" },
};

// ---------------------------------------------------------------- variants: tuning changes plus optional rule hooks
const V = {
  "baseline": {},
  "no crits or disarm on clean hits": { t: { critBase: 0, critStriking: 0, disarmOnHit: 0, disarmOnCrit: 0 } },
  "reaction cost x2 (30-60)": { t: { reactCost: 60, reactCostMin: 30 } },
  "reaction cost x3 (45-90)": { t: { reactCost: 90, reactCostMin: 45 } },
  "reaction cost x2.5 (38-75)": { t: { reactCost: 75, reactCostMin: 38 } },
  "weaker reduction (block 70-75%, deflect 50%)": { t: { blockMult: 0.75, blockVsSwordMult: 0.7, deflectMult: 0.5, stanceBlockBonus: 0.15 } },
  "cost x2 + weaker reduction": { t: { reactCost: 60, reactCostMin: 30, blockMult: 0.75, blockVsSwordMult: 0.7, deflectMult: 0.5, stanceBlockBonus: 0.15 } },
  "cost x1.5 + weaker reduction": { t: { reactCost: 45, reactCostMin: 23, blockMult: 0.75, blockVsSwordMult: 0.7, deflectMult: 0.5, stanceBlockBonus: 0.15 } },
  "cost x2 + milder cut (block 55-60%, deflect 40%)": { t: { reactCost: 60, reactCostMin: 30, blockMult: 0.6, blockVsSwordMult: 0.55, deflectMult: 0.4, stanceBlockBonus: 0.2 } },
  "guard fatigue (+15 per reaction, resets on attack)": { fatigue: 15 },
  "take = +30 ATB (momentum)": { momentum: 30 },
  "fatigue 15 + momentum 30": { fatigue: 15, momentum: 30 },
  "cost x1.5 + momentum 30": { t: { reactCost: 45, reactCostMin: 23 }, momentum: 30 },
};

function hook(b, v) {
  if (v.fatigue) {
    const reactions = b.reactions.bind(b);
    b.reactions = (def, a) => reactions(def, a).map((o) => {
      if (o.type === "take") return o;
      const c = o.cost + (def._fat || 0) * v.fatigue;
      return Object.assign({}, o, { cost: c, ok: def.atb >= c });
    });
    const doTurn = b.doTurn.bind(b);
    b.doTurn = (f, c) => { f._fat = 0; return doTurn(f, c); };
    const declare = b.declare.bind(b);
    b.declare = (att, c) => { att._fat = 0; return declare(att, c); };
  }
  const resolve = b.resolve.bind(b);
  b.resolve = (a, r) => {
    const type = (r && r.type) || "take";
    if (v.fatigue && type !== "take" && type !== "guard") a.def._fat = (a.def._fat || 0) + 1;
    const hpBefore = a.def.hp;
    resolve(a, r);
    if (v.momentum && type === "take" && a.def.hp < hpBefore && !a.def.out) a.def.atb = Math.min(a.def.cap, a.def.atb + v.momentum);
  };
}

function mulberry(s) { return () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const flat = (v) => { const s = {}; for (const k of ST) s[k] = v; return s; };
const varied = (r, lo, hi) => { const s = {}; for (const k of ST) s[k] = lo + (hi - lo) * r(); return s; };

const SC = {
  "Sword duel r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Sword duel r1": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 1 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 1 }, T)] },
  "Kung fu duel r0": { mode: "duel", terms: "kungfu", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Beast, solo r3": { mode: "hunt", make: (T, i) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.6), realm: 3 }, T), E.makeBeast(D.beasts[i % D.beasts.length], T, "enemy")] },
  "1v5 r3 vs r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.7), realm: 3 }, T)].concat([0, 1, 2, 3, 4].map((k) => E.makeDisciple({ name: "E" + k, side: "enemy", stats: varied(r, 0.2, 0.4), realm: 0, affection: 0.5 }, T))) },
};

function run(vname, sname, p) {
  const v = V[vname], sc = SC[sname];
  const T = Object.assign(E.defaultTuning(), v.t || {});
  let w = 0, d = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(31 + i);
    const fs = sc.make(T, i, r); const A = fs[0];
    const b = new E.Battle({ fighters: fs, mode: sc.mode, terms: sc.terms, seed: 4000 + i, tuning: v.t || {} });
    hook(b, v);
    const base = b.aiReaction.bind(b);
    b.aiReaction = (a) => a.def === A ? POL[p](a, b) : base(a);
    const res = b.step(600000);
    if (res.need !== "done") continue;
    d++; if (res.result.winner === "ally") w++;
  }
  return Math.round(100 * w / d);
}

console.log(`\n## Win % for A: take / defend everything / defend big hits only (over 15% of HP). Opponents use the game AI under the same rules.`);
console.log("| change | " + Object.keys(SC).join(" | ") + " |\n|---|" + Object.keys(SC).map(() => "---").join("|") + "|");
const ONLY = process.argv[4] ? process.argv[4].split(",") : null;
for (const vn in V) {
  if (ONLY && !ONLY.some((o) => vn.startsWith(o))) continue;
  const cells = Object.keys(SC).map((sn) => Object.keys(POL).map((p) => run(vn, sn, p)).join(" / "));
  console.log(`| ${vn} | ${cells.join(" | ")} |`);
}

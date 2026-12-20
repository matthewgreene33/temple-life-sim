// With the new reaction costs, damage roll and blow warnings: which reaction habit wins?
// Usage: node blow_warnings_sim.js [repo] [fights]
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
  fierce_or_fatal: (a, b) => ["fierce", "fatal"].includes(b.blowWord(a).tier) ? parry(a) : { type: "take" },
  fatal_only: (a, b) => b.blowWord(a).tier === "fatal" ? parry(a) : { type: "take" },
  all_but_wimpy: (a, b) => b.blowWord(a).tier === "wimpy" ? { type: "take" } : parry(a),
};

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

function run(sname, p) {
  const sc = SC[sname], T = E.defaultTuning();
  let w = 0, d = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(31 + i);
    const fs = sc.make(T, i, r); const A = fs[0];
    const b = new E.Battle({ fighters: fs, mode: sc.mode, terms: sc.terms, seed: 4000 + i });
    const base = b.aiReaction.bind(b);
    b.aiReaction = (a) => a.def === A ? POL[p](a, b) : base(a);
    const res = b.step(600000);
    if (res.need !== "done") continue;
    d++; if (res.result.winner === "ally") w++;
  }
  return Math.round(100 * w / d);
}

// How often each warning shows, from the opponents' point of view as they defend.
function tiers() {
  const n = { fatal: 0, fierce: 0, fair: 0, wimpy: 0 };
  for (const sname in SC) for (let i = 0; i < 100; i++) {
    const r = mulberry(77 + i), T = E.defaultTuning(), sc = SC[sname];
    const b = new E.Battle({ fighters: sc.make(T, i, r), mode: sc.mode, terms: sc.terms, seed: 9000 + i });
    const base = b.aiReaction.bind(b);
    b.aiReaction = (a) => { n[b.blowWord(a).tier]++; return base(a); };
    b.step(600000);
  }
  const tot = Object.values(n).reduce((x, y) => x + y, 0);
  return Object.entries(n).map(([k, v]) => `${k} ${Math.round(100 * v / tot)}%`).join(", ");
}

console.log(`\n## Win % for A by reaction habit (new default rules). Opponents use the game AI under the same rules. ${N} fights each.`);
console.log("| habit | " + Object.keys(SC).join(" | ") + " |\n|---|" + Object.keys(SC).map(() => "---").join("|") + "|");
for (const p in POL) console.log(`| ${p} | ${Object.keys(SC).map((sn) => run(sn, p)).join(" | ")} |`);
console.log(`\nWarnings seen (all blows in these fights): ${tiers()}`);

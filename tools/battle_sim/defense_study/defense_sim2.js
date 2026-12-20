// Threshold sweeps with a varied opponent (each stat random 0.3-0.7) to wash out ATB timing lock.
// Usage: node defense_sim2.js <repo> <fights> <section>
const path = require("path");
const REPO = process.argv[2] || path.join(__dirname, "../../.."), N = +(process.argv[3] || 2000), which = process.argv[4] || "all";
const E = require(path.join(REPO, "tools/battle_sim/engine.js"));
global.window = {}; require(path.join(REPO, "tools/battle_sim/data.js")); const D = window.SIM_DATA;
const T = E.defaultTuning();
const STATS = ["breathing", "body", "fighting", "striking", "footwork", "stance"];
const opt = (a, t) => a.options.find((o) => o.type === t && o.ok);
const parry = (a) => opt(a, "deflect") ? { type: "deflect" } : opt(a, "block") ? { type: "block" } : { type: "take" };
const POL = {
  take: () => ({ type: "take" }),
  deflect_only: (a) => opt(a, "deflect") ? { type: "deflect" } : { type: "take" },
  block_all: parry,                                          // deflect a sword, block anything else
  dodge_all: (a) => opt(a, "dodge") ? { type: "dodge" } : parry(a),
  game_ai: null,
};
const PN = Object.keys(POL);
function mulberry(seed) { return () => { seed |= 0; seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const flat = (v, over) => { const s = {}; for (const k of STATS) s[k] = v; return Object.assign(s, over || {}); };
const varied = (r) => { const s = {}; for (const k of STATS) s[k] = 0.3 + 0.4 * r(); return s; };
const dis = (name, side, stats, realm) => E.makeDisciple({ name, side, stats, realm, weapon: "sword", affection: 0 }, T);

function run(make, p, mode, terms) {
  let win = 0, done = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(99 + i);
    const fs = make(i, r);
    const b = new E.Battle({ fighters: fs, mode, terms, seed: 5000 + i });
    if (POL[p]) { const base = b.aiReaction.bind(b); b.aiReaction = (a) => a.def.side === "ally" ? POL[p](a, b) : base(a); }
    const res = b.step(400000);
    if (res.need !== "done") continue;
    done++; if (res.result.winner === "ally") win++;
  }
  return win / done;
}
const pct = (x) => (100 * x).toFixed(0);
function sweep(title, vals, make, mode, terms) {
  console.log(`\n## ${title}`);
  console.log("| policy | " + vals.join(" | ") + " |\n|---|" + vals.map(() => "---").join("|") + "|");
  for (const p of PN) console.log(`| ${p} | ` + vals.map((v) => pct(run((i, r) => make(v, i, r), p, mode, terms))).join(" | ") + " |");
}
const V = [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1];

if (which === "all" || which === "duel") {
  for (const realm of [0, 1]) {
    for (const st of ["stance", "breathing", "footwork"]) {
      sweep(`Sword duel, realm ${realm}: A's ${st} swept (A's other stats 0.5; opponent varied 0.3-0.7, same realm)`, V,
        (v, i, r) => [dis("A", "ally", flat(0.5, { [st]: v }), realm), dis("B", "enemy", varied(r), realm)], "duel", "any");
    }
  }
  sweep(`Kung fu duel, realm 0: A's stance swept`, V,
    (v, i, r) => [dis("A", "ally", flat(0.5, { stance: v }), 0), dis("B", "enemy", varied(r), 0)], "duel", "kungfu");
  sweep(`Sword duel, realm 1: A's footwork minus the opponent's striking (A footwork 0.5 + gap, others 0.5; opponent striking 0.5)`, [-0.5, -0.25, 0, 0.25, 0.4, 0.5, 0.6, 0.75],
    (v, i, r) => [dis("A", "ally", flat(0.5, { footwork: Math.min(1, 0.5 + v), striking: 0.5 }), 1), dis("B", "enemy", Object.assign(varied(r), { striking: 0.5 - Math.max(0, 0.5 + v - 1) }), 1)], "duel", "any");
}
if (which === "all" || which === "beast") {
  const B = D.beasts;
  for (const realm of [2, 3]) {
    sweep(`Hunt, one disciple at realm ${realm} vs a Great Beast: footwork swept (others 0.6)`, V,
      (v, i) => [dis("A", "ally", flat(0.6, { footwork: v }), realm), E.makeBeast(B[i % B.length], T, "enemy")], "hunt");
    sweep(`Hunt, one disciple at realm ${realm} vs a Great Beast: stance swept (others 0.6)`, V,
      (v, i) => [dis("A", "ally", flat(0.6, { stance: v }), realm), E.makeBeast(B[i % B.length], T, "enemy")], "hunt");
  }
}

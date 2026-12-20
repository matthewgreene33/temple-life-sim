// One disciple against five weaker ones. Usage: node defense_sim_1v5.js [repo] [fights] [mode]
const path = require("path");
const REPO = process.argv[2] || path.join(__dirname, "../../.."), N = +(process.argv[3] || 1000), MODE = process.argv[4] || "duel";
const E = require(path.join(REPO, "tools/battle_sim/engine.js"));
const T = E.defaultTuning();
const ST = ["breathing", "body", "fighting", "striking", "footwork", "stance"];
const opt = (a, t) => a.options.find((o) => o.type === t && o.ok);
const parry = (a) => opt(a, "deflect") ? { type: "deflect" } : opt(a, "block") ? { type: "block" } : { type: "take" };
const POL = {
  take: () => ({ type: "take" }),
  deflect_only: (a) => opt(a, "deflect") ? { type: "deflect" } : { type: "take" },
  block_all: parry,
  // defend only with ATB to spare: never let a reaction push the bar below one attack
  spare_only: (a) => { const o = parry(a); if (o.type === "take") return o; const c = a.options.find((x) => x.type === o.type).cost; return a.def.atb - c >= T.attackCost ? o : { type: "take" }; },
  // defend only blows that hurt: more than 10% of current HP
  big_hits: (a, b) => b.estimate(a) / Math.max(1, a.def.hp) > 0.10 ? parry(a) : { type: "take" },
  game_ai: null,
};
function mulberry(s) { return () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const flat = (v) => { const s = {}; for (const k of ST) s[k] = v; return s; };
const around = (r, v) => { const s = {}; for (const k of ST) s[k] = Math.max(0, Math.min(1, v - 0.1 + 0.2 * r())); return s; };
const dis = (n, side, st, realm) => E.makeDisciple({ name: n, side, stats: st, realm, weapon: "sword", affection: 0.5 }, T);

function run(cfg, p) {
  let w = 0, d = 0, hp = 0, kos = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(77 + i);
    const A = dis("A", "ally", flat(cfg.aStat), cfg.aRealm);
    const fs = [A]; for (let k = 0; k < 5; k++) fs.push(dis("E" + k, "enemy", around(r, cfg.eStat), cfg.eRealm));
    const b = new E.Battle({ fighters: fs, mode: MODE, terms: "any", seed: 9000 + i });
    if (POL[p]) { const base = b.aiReaction.bind(b); b.aiReaction = (a) => a.def === A ? POL[p](a, b) : base(a); }
    const res = b.step(600000);
    if (res.need !== "done") continue;
    d++; if (res.result.winner === "ally") w++; hp += A.hp / A.maxHp;
    kos += fs.filter((f) => f.side === "enemy" && f.out).length;
  }
  return { win: Math.round(100 * w / d), hp: Math.round(100 * hp / d), kos: (kos / d).toFixed(1) };
}
const CFG = [
  ["Realm 3 (0.9) vs five realm 0 (0.5)", 3, 0.9, 0, 0.5],
  ["Realm 3 (0.7) vs five realm 0 (0.5)", 3, 0.7, 0, 0.5],
  ["Realm 3 (0.7) vs five realm 0 (0.3)", 3, 0.7, 0, 0.3],
  ["Realm 3 (0.5) vs five realm 0 (0.3)", 3, 0.5, 0, 0.3],
  ["Realm 3 (0.9) vs five realm 1 (0.3)", 3, 0.9, 1, 0.3],
  ["Realm 3 (0.9) vs five realm 1 (0.5)", 3, 0.9, 1, 0.5],
  ["Realm 2 (0.9) vs five realm 0 (0.3)", 2, 0.9, 0, 0.3],
  ["Realm 2 (0.7) vs five realm 0 (0.3)", 2, 0.7, 0, 0.3],
  ["Realm 2 (0.9) vs five realm 0 (0.1)", 2, 0.9, 0, 0.1],
  ["Realm 1 (0.9) vs five realm 0 (0.1)", 1, 0.9, 0, 0.1],
  ["Realm 0 (0.9) vs five realm 0 (0.1)", 0, 0.9, 0, 0.1],
];
console.log(`\n## One vs five weaker, mode ${MODE}: win % (foes beaten of 5)`);
console.log("| matchup | " + Object.keys(POL).join(" | ") + " |\n|---|" + Object.keys(POL).map(() => "---").join("|") + "|");
for (const [lbl, ar, as, er, es] of CFG) {
  const cells = Object.keys(POL).map((p) => { const x = run({ aRealm: ar, aStat: as, eRealm: er, eStat: es }, p); return `${x.win} (${x.kos})`; });
  console.log(`| ${lbl} | ${cells.join(" | ")} |`);
}

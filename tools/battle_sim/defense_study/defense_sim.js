// Defensive-options study for the ATB battle rules (tools/battle_sim/engine.js, the game's reference engine).
// Usage: node defense_sim.js <path-to-repo> [fights-per-cell]
const path = require("path");
const REPO = process.argv[2] || path.join(__dirname, "../../..");
const N = +(process.argv[3] || 2000);
const E = require(path.join(REPO, "tools/battle_sim/engine.js"));
global.window = {}; require(path.join(REPO, "tools/battle_sim/data.js")); const D = window.SIM_DATA;
const T = E.defaultTuning();
const STATS = ["breathing", "body", "fighting", "striking", "footwork", "stance"];

// ---------------------------------------------------------------- policies for the tested fighter
const opt = (a, t) => a.options.find((o) => o.type === t && o.ok);
const POL = {
  take:     () => ({ type: "take" }),
  dodge:    (a) => opt(a, "dodge") ? { type: "dodge" } : { type: "take" },
  block:    (a) => opt(a, "block") ? { type: "block" } : { type: "take" },
  deflect:  (a) => opt(a, "deflect") ? { type: "deflect" } : { type: "take" },
  parry:    (a) => opt(a, "deflect") ? { type: "deflect" } : opt(a, "block") ? { type: "block" } : { type: "take" },
  game_ai:  null, // the engine's own aiReaction
  smart:    (a) => { const d = opt(a, "dodge"); if (d && d.chance >= 70) return { type: "dodge" };
                     return opt(a, "deflect") ? { type: "deflect" } : opt(a, "block") ? { type: "block" } : { type: "take" }; },
  low_hp:   (a) => a.def.hp / a.def.maxHp < 0.6 ? POL.parry(a) : { type: "take" },
  big_hits: (a, b) => b.estimate(a) / Math.max(1, a.def.hp) > 0.15 ? POL.parry(a) : { type: "take" },
};

function disciple(name, side, stats, realm, weapon) {
  return E.makeDisciple({ name, side, stats, realm, weapon: weapon || "sword", affection: 0 }, T);
}
const flat = (v, over) => { const s = {}; for (const k of STATS) s[k] = v; return Object.assign(s, over || {}); };

/** Run n fights; A (ally) uses policy p, everyone else the game AI. Returns {win, draw, hpLeft, minutes}. */
function run(make, p, n, mode, terms, seed0) {
  let win = 0, draw = 0, hp = 0, min = 0, done = 0;
  for (let i = 0; i < n; i++) {
    const fs = make(i); const A = fs[0];
    const b = new E.Battle({ fighters: fs, mode, terms, seed: (seed0 || 7000) + i });
    if (POL[p]) { const base = b.aiReaction.bind(b); b.aiReaction = (a) => a.def.side === "ally" ? POL[p](a, b) : base(a); }
    const r = b.step(400000);
    if (r.need !== "done") continue;
    done++;
    if (r.result.winner === "ally") win++; else if (r.result.winner === "none") draw++;
    hp += A.hp / A.maxHp; min += r.result.minutes;
  }
  return { win: win / done, draw: draw / done, hp: hp / done, min: min / done, done };
}

const pct = (x) => (100 * x).toFixed(1).padStart(5);
function table(title, rows, cols, cell) {
  const out = [`\n## ${title}`, "| " + ["", ...cols].join(" | ") + " |", "|" + ["", ...cols].map(() => "---").join("|") + "|"];
  for (const r of rows) out.push("| " + [r.label, ...cols.map((c) => cell(r, c))].join(" | ") + " |");
  console.log(out.join("\n"));
}

const which = process.argv[4] || "all";
const POLS = ["take", "dodge", "block", "deflect", "parry", "smart", "game_ai", "low_hp", "big_hits"];

// 1. Mirror sword duels, everything at one level. Opponent: same stats, game AI.
if (which === "all" || which === "mirror") {
  const levels = [0.1, 0.3, 0.5, 0.7, 0.9];
  for (const realm of [0, 1, 2, 3]) {
    table(`Sword duel, mirror match, realm ${realm} (A win %; B uses the game AI)`, POLS.map((p) => ({ label: p, p })), levels.map(String),
      (r, c) => pct(run(() => [disciple("A", "ally", flat(+c), realm), disciple("B", "enemy", flat(+c), realm)], r.p, N, "duel", "any").win));
  }
}

// 2. One stat swept for A (others 0.5, realm 0), opponent all 0.5.
if (which === "all" || which === "stat") {
  const vals = [0.0, 0.25, 0.5, 0.75, 1.0];
  for (const st of ["footwork", "stance", "breathing", "body", "fighting", "striking"]) {
    table(`Sword duel, A's ${st} swept (others 0.5), opponent all 0.5, realm 0`, POLS.map((p) => ({ label: p, p })), vals.map(String),
      (r, c) => pct(run(() => [disciple("A", "ally", flat(0.5, { [st]: +c })), disciple("B", "enemy", flat(0.5))], r.p, N, "duel", "any").win));
  }
  // Opponent striking swept (lowers dodge odds); A all 0.5
  table(`Sword duel, opponent's striking swept, A all 0.5`, POLS.map((p) => ({ label: p, p })), vals.map(String),
    (r, c) => pct(run(() => [disciple("A", "ally", flat(0.5)), disciple("B", "enemy", flat(0.5, { striking: +c }))], r.p, N, "duel", "any").win));
}

// 3. Kung fu duels (no deflect: block or dodge only)
if (which === "all" || which === "kungfu") {
  const levels = [0.1, 0.3, 0.5, 0.7, 0.9];
  table(`Kung fu duel, mirror, realm 0`, POLS.map((p) => ({ label: p, p })), levels.map(String),
    (r, c) => pct(run(() => [disciple("A", "ally", flat(+c)), disciple("B", "enemy", flat(+c))], r.p, N, "duel", "kungfu").win));
}

// 4. Hunts: one disciple vs a Great Beast, and five vs one
if (which === "all" || which === "beast") {
  const beasts = D.beasts;
  for (const [lbl, lvl, realm, team] of [["1 disciple, 0.6, realm 2", 0.6, 2, 1], ["1 disciple, 0.6, realm 3", 0.6, 3, 1], ["1 disciple, 0.9, realm 3", 0.9, 3, 1], ["5 disciples, 0.4, realm 0", 0.4, 0, 5], ["5 disciples, 0.6, realm 1", 0.6, 1, 5]]) {
    const res = {};
    for (const p of POLS) res[p] = run((i) => {
      const us = []; for (let k = 0; k < team; k++) us.push(disciple("A" + k, "ally", flat(lvl), realm));
      return us.concat([E.makeBeast(beasts[i % beasts.length], T, "enemy")]);
    }, p, N, "hunt");
    console.log(`\n## Hunt, ${lbl} vs a Great Beast (policy used by every disciple)`);
    console.log("| policy | team wins % | A's HP left % |\n|---|---|---|");
    for (const p of POLS) console.log(`| ${p} | ${pct(res[p].win)} | ${pct(res[p].hp)} |`);
  }
}

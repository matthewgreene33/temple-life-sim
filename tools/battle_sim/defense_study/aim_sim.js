// Is there a best place to aim? A always aims at one place; everything else (reactions, attack type) is the game AI.
// Usage: node aim_sim.js [repo] [fights]
const path = require("path");
const REPO = process.argv[2] || path.join(__dirname, "../../.."), N = +(process.argv[3] || 600);
const E = require(path.join(REPO, "tools/battle_sim/engine.js"));
global.window = {}; require(path.join(REPO, "tools/battle_sim/data.js")); const D = window.SIM_DATA;
const ST = ["breathing", "body", "fighting", "striking", "footwork", "stance"];
function mulberry(s) { return () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const flat = (v) => { const s = {}; for (const k of ST) s[k] = v; return s; };
const varied = (r, lo, hi) => { const s = {}; for (const k of ST) s[k] = lo + (hi - lo) * r(); return s; };

const avail = (t) => t.parts.filter((p) => !p.severed);
const grp = (t, g, healthyFirst) => { const ps = avail(t).filter((p) => p.group === g); const ok = ps.filter((p) => !p.crippled); return healthyFirst && ok.length ? ok : ps; };
const first = (...xs) => { for (const x of xs) if (x && x.length) return x[0]; return null; };
const body = (t) => first(grp(t, "body")) || avail(t)[0];
const AIM = {
  "game AI mix": null,
  "always body": (t) => body(t),
  "always head": (t) => first(grp(t, "head", true)) || body(t),
  "always neck": (t) => first(grp(t, "neck")) || body(t),
  "arms (healthy first)": (t) => first(grp(t, "arm", true)) || body(t),
  "legs (healthy first)": (t) => first(grp(t, "leg", true)) || body(t),
  "legs, then neck once both are down": (t) => { const legs = grp(t, "leg"); const down = legs.filter((p) => p.crippled).length; return (legs.length && down < Math.min(2, legs.length)) ? first(legs.filter((p) => !p.crippled)) : first(grp(t, "neck"), grp(t, "head", true)) || body(t); },
  "eyes, then body": (t) => first(grp(t, "eye", true).filter((p) => !p.crippled)) || body(t),
};

const SC = {
  "Sword duel r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Sword duel r1": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 1 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 1 }, T)] },
  "Kung fu duel r0": { mode: "duel", terms: "kungfu", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Death match r0": { mode: "hunt", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "1v5 r3 vs r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.7), realm: 3 }, T)].concat([0, 1, 2, 3, 4].map((k) => E.makeDisciple({ name: "E" + k, side: "enemy", stats: varied(r, 0.2, 0.4), realm: 0, affection: 0.5 }, T))) },
  "Beast, solo r2": { mode: "hunt", make: (T, i) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.6), realm: 2 }, T), E.makeBeast(D.beasts[i % D.beasts.length], T, "enemy")] },
  "Beast, solo r3": { mode: "hunt", make: (T, i) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.6), realm: 3 }, T), E.makeBeast(D.beasts[i % D.beasts.length], T, "enemy")] },
};

function run(sname, aim) {
  const sc = SC[sname], T = E.defaultTuning();
  let w = 0, d = 0, min = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(31 + i);
    const fs = sc.make(T, i, r); const A = fs[0];
    const b = new E.Battle({ fighters: fs, mode: sc.mode, terms: sc.terms, seed: 4000 + i });
    if (AIM[aim]) { const base = b.aiAim.bind(b); b.aiAim = (f, t) => f === A ? AIM[aim](t) : base(f, t); }
    const res = b.step(600000);
    if (res.need !== "done") continue;
    d++; if (res.result.winner === "ally") w++; min += res.result.minutes;
  }
  return `${Math.round(100 * w / d)}% · ${(min / d).toFixed(1)}m`;
}

console.log(`\n## Win % · average fight length in minutes, for A aiming at one place. Reactions and attack types are the game AI's; opponents are the game AI. ${N} fights each.`);
console.log("| aim | " + Object.keys(SC).join(" | ") + " |\n|---|" + Object.keys(SC).map(() => "---").join("|") + "|");
for (const a in AIM) console.log(`| ${a} | ${Object.keys(SC).map((s) => (a === "eyes, then body" && !s.startsWith("Beast")) ? "n/a" : run(s, a)).join(" | ")} |`);

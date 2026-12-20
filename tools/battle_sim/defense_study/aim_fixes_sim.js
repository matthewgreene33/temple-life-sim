// Fixes for head/neck aiming. Same fights as aim_sim.js; each variant changes the rules for everyone.
// Usage: node aim_fixes_sim.js [repo] [fights] [variant names, comma separated]
const path = require("path"), fs = require("fs"), os = require("os");
const REPO = process.argv[2] || path.join(__dirname, "../../.."), N = +(process.argv[3] || 600);
const ONLY = (process.argv[4] || "").split(",").filter(Boolean);
global.window = {}; require(path.join(REPO, "tools/battle_sim/data.js")); const D = window.SIM_DATA;
const SRC = fs.readFileSync(path.join(REPO, "tools/battle_sim/engine.js"), "utf8");
// Load a private copy of the engine, with optional source edits.
function engine(edits) {
  let s = SRC; for (const [a, b] of edits || []) { if (!s.includes(a)) throw new Error("edit not found: " + a); s = s.replace(a, b); }
  const f = path.join(os.tmpdir(), `eng_${process.pid}_${Math.random().toString(36).slice(2)}.js`); fs.writeFileSync(f, s);
  const m = require(f); fs.unlinkSync(f); return m;
}
const NECK_TO_BODY = ['neck: ["head", "body", "arm"]', 'neck: ["body", "arm", "head"]'];
const HEAD_HP = (x) => ['const frac = { head: 0.3,', `const frac = { head: ${x},`];
const NECK_HP = (x) => ['neck: 0.12, body', `neck: ${x}, body`];
const HEAD_NECK_WHIFF = ['for (const g of NEAR[part.group] || NEAR.body) {', 'for (const g of (part.group === "head" || part.group === "neck") ? [] : (NEAR[part.group] || NEAR.body)) {'];
const HEAD_STUNS = ['if (part.group === "neck" || (part.group === "head" && f.kind === "disciple")) {',
  'if (part.group === "head" && f.kind === "disciple") { f.atb = 0; this.say(`${f.name} reels from the head blow.`, "cripple"); }\n    if (part.group === "neck") {'];
const V = {
  "current rules": { t: {} },
  "head aim 75→50": { t: { aimHead: 50 } },
  "head ×1.1, neck ×1.8": { t: { headMult: 1.1, neckMult: 1.8 } },
  "neck misses go to body first": { e: [NECK_TO_BODY] },
  "head HP 30%→45%": { e: [HEAD_HP(0.45)] },
  "crippled head stuns, doesn't end fight": { e: [HEAD_STUNS] },
  "head aim 50 + neck misses to body": { t: { aimHead: 50 }, e: [NECK_TO_BODY] },
  "head aim 55 + neck ×1.8 + neck misses to body": { t: { aimHead: 55, neckMult: 1.8 }, e: [NECK_TO_BODY] },
  "head aim 55 + neck misses to body + head stuns": { t: { aimHead: 55 }, e: [NECK_TO_BODY, HEAD_STUNS] },
  "neck HP 12%→30%": { e: [NECK_HP(0.3)] },
  "neck aim 25→12": { t: { aimNeck: 12 } },
  "missed head/neck blows whiff": { e: [HEAD_NECK_WHIFF] },
  "neck HP 30% + head HP 45%": { e: [NECK_HP(0.3), HEAD_HP(0.45)] },
  "neck HP 30% + head aim 55 + head/neck whiff": { t: { aimHead: 55 }, e: [NECK_HP(0.3), HEAD_NECK_WHIFF] },
  "neck aim 15 + head aim 55 + head/neck whiff": { t: { aimHead: 55, aimNeck: 15 }, e: [HEAD_NECK_WHIFF] },
  "neck HP 30% + head aim 55 + head stuns": { t: { aimHead: 55 }, e: [NECK_HP(0.3), HEAD_STUNS] },
  "neck HP 30% + head HP 45% + head/neck whiff": { e: [NECK_HP(0.3), HEAD_HP(0.45), HEAD_NECK_WHIFF] },
  "neck HP 30% + neck/head whiff + head stuns": { e: [NECK_HP(0.3), HEAD_NECK_WHIFF, HEAD_STUNS] },
  "neck HP 30% + neck/head whiff + head stuns + head aim 60": { t: { aimHead: 60 }, e: [NECK_HP(0.3), HEAD_NECK_WHIFF, HEAD_STUNS] },
  "neck HP 25% + neck/head whiff + head stuns": { e: [NECK_HP(0.25), HEAD_NECK_WHIFF, HEAD_STUNS] },
};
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
  "body": (t) => body(t),
  "arms": (t) => first(grp(t, "arm", true)) || body(t),
  "head": (t) => first(grp(t, "head", true)) || body(t),
  "neck": (t) => first(grp(t, "neck")) || body(t),
  "one leg, then neck": (t) => { const legs = grp(t, "leg"); return (legs.length && !legs.some((p) => p.crippled)) ? legs[0] : first(grp(t, "neck"), grp(t, "head", true)) || body(t); },
  "both legs, then neck": (t) => { const legs = grp(t, "leg"); const down = legs.filter((p) => p.crippled).length; return (legs.length && down < Math.min(2, legs.length)) ? first(legs.filter((p) => !p.crippled)) : first(grp(t, "neck"), grp(t, "head", true)) || body(t); },
};
const SC = {
  "Sword duel r0": { mode: "duel", terms: "any", make: (E, T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Sword duel r1": { mode: "duel", terms: "any", make: (E, T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 1 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 1 }, T)] },
  "Death match r0": { mode: "hunt", terms: "any", make: (E, T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "1v5 r3 vs r0": { mode: "duel", terms: "any", make: (E, T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.7), realm: 3 }, T)].concat([0, 1, 2, 3, 4].map((k) => E.makeDisciple({ name: "E" + k, side: "enemy", stats: varied(r, 0.2, 0.4), realm: 0, affection: 0.5 }, T))) },
  "Beast r3": { mode: "hunt", make: (E, T, i) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.6), realm: 3 }, T), E.makeBeast(D.beasts[i % D.beasts.length], T, "enemy")] },
};
function run(E, tune, sname, aim) {
  const sc = SC[sname], T = Object.assign(E.defaultTuning(), tune);
  let w = 0, d = 0, min = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(31 + i), fs = sc.make(E, T, i, r), A = fs[0];
    const b = new E.Battle({ fighters: fs, mode: sc.mode, terms: sc.terms, seed: 4000 + i, tuning: T });
    b.T = T;
    if (AIM[aim]) { const base = b.aiAim.bind(b); b.aiAim = (f, t) => f === A ? AIM[aim](t) : base(f, t); }
    const res = b.step(600000);
    if (res.need !== "done") continue;
    d++; if (res.result.winner === "ally") w++; min += res.result.minutes;
  }
  return `${Math.round(100 * w / d)}%`;
}
for (const vn in V) {
  if (ONLY.length && !ONLY.includes(vn)) continue;
  const E = engine(V[vn].e);
  console.log(`\n### ${vn}\n| aim | ${Object.keys(SC).join(" | ")} |\n|---|${Object.keys(SC).map(() => "---").join("|")}|`);
  for (const a in AIM) console.log(`| ${a} | ${Object.keys(SC).map((s) => run(E, V[vn].t || {}, s, a)).join(" | ")} |`);
}

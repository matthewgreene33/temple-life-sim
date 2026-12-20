// More levers on top of the new rules: realm-scaled reaction cost, guard break, fewer injuries between disciples.
// Usage: node levers_sim.js [repo] [fights] [variant prefixes, comma separated]
const path = require("path");
const REPO = process.argv[2] || path.join(__dirname, "../../.."), N = +(process.argv[3] || 600);
const E = require(path.join(REPO, "tools/battle_sim/engine.js"));
global.window = {}; require(path.join(REPO, "tools/battle_sim/data.js")); const D = window.SIM_DATA;
const ST = ["breathing", "body", "fighting", "striking", "footwork", "stance"];
const opt = (a, t) => a.options.find((o) => o.type === t && o.ok);
const parry = (a) => opt(a, "deflect") ? { type: "deflect" } : opt(a, "block") ? { type: "block" } : { type: "take" };
const tier = (a, b) => b.blowWord(a).tier;
const POL = {
  "take every hit": () => ({ type: "take" }),
  "defend everything": parry,
  "defend fierce + fatal only": (a, b) => ["fierce", "fatal"].includes(tier(a, b)) ? parry(a) : { type: "take" },
  "defend fierce + fatal + can't-tell": (a, b) => ["fierce", "fatal", "hidden"].includes(tier(a, b)) ? parry(a) : { type: "take" },
  "defend all but wimpy": (a, b) => tier(a, b) === "wimpy" ? { type: "take" } : parry(a),
};

function mulberry(s) { return () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const flat = (v) => { const s = {}; for (const k of ST) s[k] = v; return s; };
const varied = (r, lo, hi) => { const s = {}; for (const k of ST) s[k] = lo + (hi - lo) * r(); return s; };

const SC = {
  "Sword duel r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Sword duel r1": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 1 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 1 }, T)] },
  "Sword duel r3": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 3 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 3 }, T)] },
  "Kung fu duel r0": { mode: "duel", terms: "kungfu", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 0 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Duel r3 vs r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.5), realm: 3 }, T), E.makeDisciple({ name: "B", side: "enemy", stats: varied(r, 0.3, 0.7), realm: 0 }, T)] },
  "Beast, solo r3": { mode: "hunt", make: (T, i) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.6), realm: 3 }, T), E.makeBeast(D.beasts[i % D.beasts.length], T, "enemy")] },
  "1v5 r3 vs r0": { mode: "duel", terms: "any", make: (T, i, r) => [E.makeDisciple({ name: "A", side: "ally", stats: flat(0.7), realm: 3 }, T)].concat([0, 1, 2, 3, 4].map((k) => E.makeDisciple({ name: "E" + k, side: "enemy", stats: varied(r, 0.2, 0.4), realm: 0, affection: 0.5 }, T))) },
};


// ---------------------------------------------------------------- variants
// scale: reaction cost x (bar cap / 100) ^ scale.  gb: each block or deflect in a row lets this much more through,
// until that fighter attacks again. discOnly: the realm scaling applies only to blows from disciples, not beasts.  softCrit: crits between two disciples no longer snap a limb outright.
const V = {
  "current rules": {},
  "cost scales with realm (half)": { scale: 0.5 },
  "cost scales with realm (full)": { scale: 1 },
  "guard break +15% per block in a row": { gb: 0.15 },
  "guard break +25% per block in a row": { gb: 0.25 },
  "realm half + guard break 15%": { scale: 0.5, gb: 0.15 },
  "crits don't snap limbs (disciple vs disciple)": { softCrit: true },
  "realm half + guard break 15% + soft crits": { scale: 0.5, gb: 0.15, softCrit: true },
  "cost scales with realm (full), vs disciples only": { scale: 1, discOnly: true },
  "realm full vs disciples + soft crits": { scale: 1, discOnly: true, softCrit: true },
  "realm half vs disciples + soft crits": { scale: 0.5, discOnly: true, softCrit: true },
  "realm 0.75 vs disciples + soft crits": { scale: 0.75, discOnly: true, softCrit: true },
  "attacker realm (half) + soft crits": { atkScale: 0.5, softCrit: true },
  "attacker realm (0.75) + soft crits": { atkScale: 0.75, softCrit: true },
  "attacker realm (full) + soft crits": { atkScale: 1, softCrit: true },
};

function hook(b, v) {
  if (v.atkScale) {
    // Cost follows the attacker's realm: a master's blow costs more to answer, whoever answers it. Beasts count as bar 100.
    const reactions = b.reactions.bind(b);
    b.reactions = (def, a) => reactions(def, a).map((o) => {
      if (o.type === "take") return o;
      const c = Math.round(o.cost * Math.pow(a.att.cap / 100, v.atkScale));
      return Object.assign({}, o, { cost: c, ok: def.atb >= c });
    });
  }
  if (v.scale) {
    const reactions = b.reactions.bind(b);
    b.reactions = (def, a) => reactions(def, a).map((o) => {
      if (o.type === "take" || (v.discOnly && a.att.kind !== "disciple")) return o;
      const c = Math.round(o.cost * Math.pow(def.cap / 100, v.scale));
      return Object.assign({}, o, { cost: c, ok: def.atb >= c });
    });
  }
  if (v.gb) {
    const declare = b.declare.bind(b);
    b.declare = (att, c) => { att._streak = 0; return declare(att, c); };
    const resolve = b.resolve.bind(b), T = b.T, keep = { blockMult: T.blockMult, blockVsSwordMult: T.blockVsSwordMult, deflectMult: T.deflectMult };
    b.resolve = (a, r) => {
      const type = (r && r.type) || "take";
      const who = type === "guard" ? r.guard : a.def;
      if (type === "block" || type === "deflect" || type === "guard") {
        const k = (who._streak || 0) * v.gb;
        for (const key in keep) T[key] = Math.min(1, keep[key] + k);
        resolve(a, r);
        for (const key in keep) T[key] = keep[key];
        who._streak = (who._streak || 0) + 1;
      } else resolve(a, r);
    };
  }
  if (v.softCrit) {
    const damage = b.damage.bind(b);
    b.damage = (att, f, part, dmg, o) => damage(att, f, part, dmg, att && att.kind === "disciple" && f.kind === "disciple" ? Object.assign({}, o, { crit: false }) : o);
  }
}

function run(v, sname, p) {
  const sc = SC[sname], T = E.defaultTuning();
  let w = 0, d = 0, limbs = 0;
  for (let i = 0; i < N; i++) {
    const r = mulberry(31 + i);
    const fs = sc.make(T, i, r); const A = fs[0];
    const b = new E.Battle({ fighters: fs, mode: sc.mode, terms: sc.terms, seed: 4000 + i });
    hook(b, v);
    const base = b.aiReaction.bind(b);
    b.aiReaction = (a) => a.def === A ? POL[p](a, b) : base(a);
    const res = b.step(600000);
    if (res.need !== "done") continue;
    d++; if (res.result.winner === "ally") w++;
    limbs += A.parts.filter((x) => x.crippled || x.severed).length;
  }
  return [Math.round(100 * w / d), limbs / d];
}

const ONLY = process.argv[4] ? process.argv[4].split(",") : null;
for (const vn in V) {
  if (ONLY && !ONLY.some((o) => vn.startsWith(o))) continue;
  console.log(`\n### ${vn}\nEach cell: wins · crippled limbs per fight. ${N} fights each; opponents use the game AI under the same rules.`);
  console.log("| habit | " + Object.keys(SC).join(" | ") + " |\n|---|" + Object.keys(SC).map(() => "---").join("|") + "|");
  for (const p in POL) console.log(`| ${p} | ${Object.keys(SC).map((sn) => { const [w, l] = run(V[vn], sn, p); return `${w}% · ${l.toFixed(2)}`; }).join(" | ")} |`);
}

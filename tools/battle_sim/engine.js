// Battle rules engine for the browser battle simulator (docs/battle-system-design.md).
// Plain JavaScript with no DOM access, so it runs in the page and in Node (tools/battle_sim/test.js).
// Every number that the design doc leaves open is a TUNING value the player can change in the page.
(function (root) {
"use strict";

// ------------------------------------------------------------------ tunable values
// [default, label, group]. The page builds its Tuning tab from this list.
const TUNING_DEFS = {
  // ATB
  atbFillBase:      [1.0,  "ATB fill per tick (base)", "ATB"],
  atbBreathing:     [2.0,  "Fill speed at max Breathing (x)", "ATB"],
  atbStartStance:   [60,   "Starting ATB from Stance (at max)", "ATB"],
  atbStartRandom:   [15,   "Random extra starting ATB", "ATB"],
  attackCost:       [100,  "Attack cost", "ATB"],
  capRealm0:        [100,  "Bar max: uncultivated", "ATB"],
  capRealm1:        [150,  "Bar max: Qi Condensation", "ATB"],
  capRealm2:        [300,  "Bar max: Foundation Establishment", "ATB"],
  capRealm3:        [500,  "Bar max: Core Formation", "ATB"],
  realmSpeed:       [0.15, "Fill speed bonus per realm", "ATB"],
  aiReserve:        [60,   "AI keeps this much ATB banked when its bar allows", "ATB"],
  ticksPerMinute:   [100,  "Ticks per game minute", "ATB"],

  // Reactions
  reactCost:        [45,   "Block / deflect / dodge cost (novice)", "Reactions"],
  reactCostMin:     [23,   "Reaction cost at max stat", "Reactions"],
  guardCost:        [45,   "Guard an ally cost", "Reactions"],
  dodgeBase:        [50,   "Dodge success % (equal footwork vs striking)", "Reactions"],
  dodgeStatScale:   [40,   "Dodge % per point of footwork over striking", "Reactions"],
  dodgeLegPenalty:  [20,   "Dodge % lost per crippled leg", "Reactions"],
  dodgeFailCritX:   [3,    "Crit chance multiplier when hit mid-dodge", "Reactions"],
  blockMult:        [0.75, "Damage taken when blocking", "Reactions"],
  blockVsSwordMult: [0.7,  "Damage taken when blocking a sword", "Reactions"],
  deflectMult:      [0.5,  "Damage taken when deflecting (blade on blade)", "Reactions"],
  stanceBlockBonus: [0.15, "Stance: extra damage cut on block (at max)", "Reactions"],

  // Aiming (design doc: aiming and misses)
  aimBody:          [85,   "Aim % body", "Aiming"],
  aimHead:          [75,   "Aim % head", "Aiming"],
  aimArm:           [70,   "Aim % arm / wing / tail", "Aiming"],
  aimLeg:           [70,   "Aim % leg", "Aiming"],
  aimEye:           [35,   "Aim % eye", "Aiming"],
  aimSmall:         [55,   "Aim % horn / tusk / other small parts", "Aiming"],
  aimNeck:          [25,   "Aim % neck (no legs crippled)", "Aiming"],
  aimSword:         [60,   "Aim % at the opponent's sword", "Aiming"],
  precisionScale:   [40,   "Aim % per point of striking over footwork", "Aiming"],
  realmAimScale:    [8,    "Aim % per realm of difference", "Aiming"],
  strayNear:        [50,   "Stray % nearest part", "Aiming"],
  strayMid:         [30,   "Stray % next part", "Aiming"],
  strayFar:         [20,   "Stray % far part", "Aiming"],
  strayNeck:        [2,    "Stray % neck (always)", "Aiming"],

  // Damage
  swordDamage:      [24,   "Sword base damage", "Damage"],
  kungfuDamage:     [16,   "Kung fu base damage", "Damage"],
  kungfuLimbBonus:  [0.3,  "Kung fu extra damage to the struck limb", "Damage"],
  fightingScale:    [1.4,  "Fighting: damage x at max (from 0.6)", "Damage"],
  strikingDmg:      [0.2,  "Striking: small damage bonus at max", "Damage"],
  realmDamage:      [0.6,  "Damage bonus per realm", "Damage"],
  neckMult:         [2.5,  "Neck damage multiplier", "Damage"],
  headMult:         [1.3,  "Head damage multiplier", "Damage"],
  critBase:         [5,    "Crit % base", "Damage"],
  critStriking:     [10,   "Crit % from striking at max", "Damage"],
  critMult:         [1.6,  "Crit damage multiplier", "Damage"],
  dmgRoll:          [0.4,  "Damage roll: up to this much above or below (two dice, rolled when the blow is announced)", "Damage"],
  fierceRoll:       [1.2,  "Roll at or above this reads as a fierce blow", "Damage"],
  wimpyRoll:        [0.8,  "Roll at or below this reads as a wimpy blow", "Damage"],
  hiddenChance:     [15,   "% of blows you can't make out (no fierce/fair/wimpy hint)", "Reactions"],
  blindSpotChance:  [10,   "% of blows that come at your blind spot", "Reactions"],
  blindSpotCost:    [0.35, "Blind spot: extra reaction cost (x)", "Reactions"],
  crippledArmMult:  [0.7,  "Damage with a crippled attacking arm", "Damage"],
  teamMult:         [2.2,  "Team attack damage multiplier", "Damage"],
  severBonusAim:    [15,   "Aim % bonus when severing a crippled limb", "Damage"],

  // HP
  discipleHp:       [120,  "Disciple HP (no body hardening)", "Health"],
  bodyHardHp:       [1.5,  "Body hardening: extra HP at max (x)", "Health"],
  realmHp:          [0.5,  "HP bonus per realm", "Health"],

  // Disarming
  disarmOnHit:      [8,    "Disarm % when hit (unblocked)", "Disarm"],
  disarmOnCrit:     [30,   "Disarm % when crit", "Disarm"],
  disarmTarget:     [40,   "Disarm % when targeting the sword lands", "Disarm"],
  recoverCost:      [100,  "Recover a dropped sword (ATB)", "Disarm"],

  // Beasts
  beastHpPerPart:   [200,  "Beast HP per point of part size", "Beasts"],
  beastDamage:      [60,   "Beast base damage", "Beasts"],
  beastAtbMult:     [0.6,  "Beast ATB speed vs disciples", "Beasts"],
  beastRealmGap:    [3,    "Realm needed to pierce a beast's hide", "Beasts"],
  hideMult:         [0.45, "Damage through hide, per realm below (eyes exempt)", "Beasts"],
  areaChance:       [25,   "Chance % a body/tail/wing move hits the whole side", "Beasts"],
  areaMult:         [0.6,  "Area attack damage per target", "Beasts"],
  beastNeck:        [0.2,  "Beast neck size (share of its whole body)", "Beasts"],
  stunAtb:          [30,   "ATB lost to a stunning hit", "Beasts"],
  fleeChance:       [70,   "Beast flee success %", "Beasts"],

  // Ending
  yieldSpar:        [0.7,  "Spar: yield below this HP", "Ending"],
  yieldDuel:        [0.35, "Duel: yield below this HP", "Ending"],
  teamAffection:    [0.6,  "Team attack: affection needed", "Ending"],
  fireDamage:       [4,    "Fire damage per minute", "Ending"],
};
function defaultTuning() { const t = {}; for (const k in TUNING_DEFS) t[k] = TUNING_DEFS[k][0]; return t; }

const REALMS = ["Uncultivated", "Qi Condensation", "Foundation Establishment", "Core Formation"];

// Beast retreat by temperament: flee below this HP fraction (0 = never). Eye loss makes the
// "early" ones leave at once. Dumb beasts with these temperaments fight to the death.
const RETREAT = {
  territorial: { at: 0.25, eye: false }, hungry: { at: 0.2, eye: false }, cunning: { at: 0.5, eye: true },
  curious: { at: 0.5, eye: true }, vengeful: { at: 0.15, eye: false }, sorrowful: { at: 0.45, eye: true },
};
const TO_THE_DEATH = ["territorial", "hungry", "vengeful"];

// Part groups and what a stray blow lands on first, nearest to farthest.
const NEAR = {
  head: ["body", "arm", "leg"], eye: ["head", "body", "arm"], neck: ["head", "body", "arm"],
  body: ["arm", "leg", "head"], arm: ["body", "head", "leg"], leg: ["body", "arm", "tail"],
  tail: ["body", "leg", "arm"], wing: ["body", "arm", "head"], small: ["head", "body", "arm"],
};
function groupOf(kind) {
  if (kind === "head" || kind === "body" || kind === "neck" || kind === "eye" || kind === "leg") return kind;
  if (kind === "arm") return "arm";
  if (kind === "tail") return "tail";
  if (kind === "wing" || kind === "fin") return "wing";
  return "small";
}
const LIMBS = ["arm", "leg", "tail", "wing", "horn", "tusk", "fin", "whiskers", "mane", "spines", "mouth", "face", "eye"];

// ------------------------------------------------------------------ rng
function makeRng(seed) {
  // splitmix-style scramble so neighbouring seeds give unrelated fights
  let s = (seed >>> 0) ^ 0x9e3779b9; s = Math.imul(s ^ (s >>> 16), 0x85ebca6b); s = Math.imul(s ^ (s >>> 13), 0xc2b2ae35); s = (s ^ (s >>> 16)) >>> 0 || 1;
  const r = () => { s ^= s << 13; s >>>= 0; s ^= s >> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; };
  r.pick = (a) => a[Math.floor(r() * a.length)];
  return r;
}

// ------------------------------------------------------------------ fighters
let nextId = 1;

/** A disciple spec: {name, stats:{breathing, body, fighting, striking, footwork, stance}, realm, weapon, blade, affection, control} */
function makeDisciple(spec, T) {
  const st = Object.assign({ breathing: 0.3, body: 0.3, fighting: 0.3, striking: 0.3, footwork: 0.3, stance: 0.3 }, spec.stats || {});
  const realm = spec.realm | 0;
  const maxHp = Math.round(T.discipleHp * (1 + st.body * (T.bodyHardHp)) * (1 + realm * T.realmHp));
  const frac = { head: 0.3, neck: 0.12, body: 0.5, arm: 0.22, leg: 0.25 };
  const P = (key, kind, name) => ({ key, kind, group: groupOf(kind), name, max: Math.round(maxHp * frac[kind]), hp: Math.round(maxHp * frac[kind]), crippled: false, severed: false });
  return {
    id: nextId++, name: spec.name || "Disciple", kind: "disciple", side: spec.side || "ally",
    control: spec.control || "ai", stats: st, realm, weapon: spec.weapon || "sword", blade: spec.blade || "plain",
    affection: spec.affection == null ? 0.5 : spec.affection,
    parts: [P("head", "head", "head"), P("neck", "neck", "neck"), P("body", "body", "body"),
      P("arm_l", "arm", "left arm"), P("arm_r", "arm", "right arm"), P("leg_l", "leg", "left leg"), P("leg_r", "leg", "right leg")],
    maxHp, hp: maxHp, atb: 0, disarmed: false, bladeReturn: false, out: "", team: null, dishonour: 0,
    log: { dealt: 0, taken: 0, severed: 0 },
  };
}

/** A beast from the game's generator export (data.js). */
function makeBeast(b, T, side) {
  const parts = [];
  const count = {}, total = {};
  for (const p of b.parts) total[p.kind] = (total[p.kind] || 0) + 1;
  let sizeSum = 0;
  const add = (kind, name, size) => {
    count[kind] = (count[kind] || 0) + 1;
    const n = count[kind];
    parts.push({ key: kind + n, kind, group: groupOf(kind), name: name + ((total[kind] || 1) > 1 ? " " + n : ""), size, crippled: false, severed: false });
    sizeSum += size;
  };
  for (const p of b.parts) add(p.kind, p.name, p.max);
  // Every beast gets a neck to aim for.
  add("neck", "neck", sizeSum * T.beastNeck);
  const maxHp = Math.round(sizeSum * T.beastHpPerPart);
  for (const p of parts) { p.max = Math.max(8, Math.round(p.size * T.beastHpPerPart)); p.hp = p.max; }
  // Name the parts nicely: "leg 1" -> "foreleg" etc. are left as numbers to stay generic.
  return {
    id: nextId++, name: b.name, title: b.title, kind: "beast", side: side || "enemy", control: "ai", src: b,
    stats: { breathing: 0.5, body: 0.5, fighting: b.skill, striking: b.skill, footwork: Math.min(1, b.evasion * 2 + b.speed * 0.1), stance: 0.4 },
    realm: 0, weapon: "beast", blade: "", affection: 0, armor: b.armor || 0, evasion: b.evasion || 0,
    speed: b.speed || 2, might: b.might || 1, temperament: b.temperament, intelligence: b.intelligence,
    moves: b.moves, parts, maxHp, hp: maxHp, atb: 0, disarmed: false, out: "", team: null, dishonour: 0,
    log: { dealt: 0, taken: 0, severed: 0 },
  };
}

function cap(f, T) { return f.kind === "beast" ? 100 : [T.capRealm0, T.capRealm1, T.capRealm2, T.capRealm3][f.realm] || 100; }
function fillRate(f, T) {
  if (f.kind === "beast") return T.atbFillBase * (0.6 + 0.2 * f.speed) * T.beastAtbMult;
  return T.atbFillBase * (1 + f.stats.breathing * (T.atbBreathing - 1)) * (1 + f.realm * T.realmSpeed);
}
function alive(f) { return !f.out; }
function partsOf(f, group) { return f.parts.filter((p) => p.group === group && !p.severed); }
function crippledLegs(f) { return f.parts.filter((p) => p.group === "leg" && (p.crippled || p.severed)).length; }
function legCount(f) { return f.parts.filter((p) => p.group === "leg").length; }
function hasSword(f) { return f.kind === "disciple" && f.weapon === "sword" && !f.disarmed && workingArms(f) > 0; }
function workingArms(f) { return f.parts.filter((p) => p.group === "arm" && !p.crippled && !p.severed).length; }
function realmOf(f, T) { return f.kind === "beast" ? T.beastRealmGap : f.realm; }
function precision(f) { return f.stats.striking + (f.kind === "beast" ? f.src.skill * 0.2 : 0); }
function evasiveness(f) { return f.stats.footwork + (f.kind === "beast" ? f.evasion : 0); }
function reactCost(f, stat, T) { return Math.round(T.reactCost - (T.reactCost - T.reactCostMin) * Math.min(1, f.stats[stat])); }

// ------------------------------------------------------------------ odds
function baseAim(part, T) {
  switch (part.group) {
    case "body": return T.aimBody; case "head": return T.aimHead; case "arm": case "wing": case "tail": return T.aimArm;
    case "leg": return T.aimLeg; case "eye": return T.aimEye; case "neck": return T.aimNeck; default: return T.aimSmall;
  }
}

/** The aimed chance (0..100) for attacker att hitting part of def. */
function aimChance(att, def, part, T, extra) {
  let c = baseAim(part, T);
  if (part.group === "neck") {
    // Crippled legs open up the neck: both legs (or half of a beast's legs) = head accuracy.
    const need = Math.max(1, Math.min(2, legCount(def)));
    const frac = legCount(def) ? Math.min(1, crippledLegs(def) / need) : 0;
    c = T.aimNeck + (T.aimHead - T.aimNeck) * frac;
  }
  c += (precision(att) - evasiveness(def)) * T.precisionScale;
  c += (realmOf(att, T) - realmOf(def, T)) * T.realmAimScale * (att.kind === "beast" || def.kind === "beast" ? 0.5 : 1);
  if (att.kind === "beast" && partsOf(att, "eye").filter((p) => !p.crippled).length === 0 && att.parts.some((p) => p.group === "eye")) c -= 25;
  c += extra || 0;
  return Math.max(5, Math.min(95, c));
}

/** One table of final odds: [{part, pct}] plus {miss}. The stray chain (doc §4) flattened. */
function oddsTable(att, def, part, T, extra) {
  const aimed = aimChance(att, def, part, T, extra) / 100;
  const rows = [{ part, pct: aimed }];
  let rest = 1 - aimed;
  const used = new Set([part.key]);
  const neck = def.parts.find((p) => p.group === "neck" && !p.severed);
  if (part.group !== "neck" && neck) { const h = rest * T.strayNeck / 100; rows.push({ part: neck, pct: h }); rest -= h; used.add(neck.key); }
  const chances = [T.strayNear, T.strayMid, T.strayFar];
  let ci = 0;
  for (const g of NEAR[part.group] || NEAR.body) {
    const cands = def.parts.filter((p) => p.group === g && !p.severed && !used.has(p.key));
    if (!cands.length) continue;
    const h = rest * chances[ci++] / 100;
    for (const p of cands) { rows.push({ part: p, pct: h / cands.length }); used.add(p.key); }
    rest -= h;
    if (ci >= chances.length) break;
  }
  return { rows, miss: rest };
}

function rollTable(tab, rng) {
  let r = rng();
  for (const row of tab.rows) { if ((r -= row.pct) < 0) return row.part; }
  return null;
}

// ------------------------------------------------------------------ battle
/**
 * new Battle({fighters:[...], mode:"spar"|"duel"|"hunt", terms:"kungfu"|"sword"|"any", fire:bool, seed, tuning})
 * Drive it with step(): it runs until a fighter controlled by the player must choose something
 * and returns {need:"turn", f} or {need:"react", pending}, or {need:"done", result}.
 * Answer with chooseTurn(choice) or chooseReaction(choice).
 */
class Battle {
  constructor(o) {
    this.T = Object.assign(defaultTuning(), o.tuning || {});
    this.rng = makeRng(o.seed || (Date.now() & 0xffffffff));
    this.mode = o.mode || "duel";
    this.terms = o.terms || "any";
    this.fire = !!o.fire;
    this.fighters = o.fighters;
    this.tick = 0;
    this.minute = 0;
    this.events = [];   // {t, text, kind, ...}
    this.pending = null; // attack waiting for a reaction
    this.waitTurn = null;
    this.result = null;
    const T = this.T;
    for (const f of this.fighters) {
      f.atb = Math.min(cap(f, T), f.stats.stance * T.atbStartStance + this.rng() * T.atbStartRandom);
      f.cap = cap(f, T);
    }
    this.say(this.mode === "hunt" ? "The beast is upon the temple. This fight is to the death." :
      this.mode === "spar" ? "A friendly spar. First to falter yields." :
      `A duel: ${{ kungfu: "kung fu only", sword: "swords only", any: "anything goes" }[this.terms]}.`, "info");
  }

  say(text, kind, extra) { this.events.push(Object.assign({ t: this.minute, text, kind: kind || "" }, extra || {})); }
  side(s) { return this.fighters.filter((f) => f.side === s && alive(f)); }
  foes(f) { return this.side(f.side === "ally" ? "enemy" : "ally"); }
  friends(f) { return this.side(f.side).filter((g) => g !== f); }
  lethal() { return this.mode === "hunt"; }

  // ---------------------------------------------------------------- the loop
  step(maxTicks) {
    maxTicks = maxTicks || 1e6;
    for (let n = 0; n < maxTicks; n++) {
      if (this.result) return { need: "done", result: this.result };
      if (this.pending) return { need: "react", pending: this.pending };
      if (this.waitTurn) return { need: "turn", f: this.waitTurn };
      // Who acts? Anyone full at their cap, or an AI that has reached its threshold.
      const ready = this.fighters.filter((f) => alive(f) && this.wantsToAct(f));
      if (ready.length) {
        ready.sort((a, b) => b.atb - a.atb || b.stats.footwork - a.stats.footwork);
        const f = ready[0];
        if (f.bladeReturn) { f.bladeReturn = false; f.disarmed = false; this.say(`${f.name}'s flying blade whistles back into their hand.`, "move"); }
        if (f.control === "player") { this.waitTurn = f; return { need: "turn", f }; }
        this.aiTurn(f); continue;
      }
      this.advance();
      this.checkEnd();
    }
    return { need: "tick" };
  }

  wantsToAct(f) {
    if (f.team && f.team.waiting) return false;
    if (f.atb >= f.cap - 1e-9) return true;
    if (f.control === "player") return false; // the player uses the Act button above 100
    const want = Math.min(f.cap, this.T.attackCost + (f.cap > this.T.attackCost ? this.T.aiReserve : 0));
    return f.atb >= want;
  }

  /** The Act button: a player fighter with 100+ ATB may act early. */
  actNow(f) { if (f.control === "player" && alive(f) && f.atb >= this.T.attackCost && !this.pending && !this.result && !(f.team && f.team.waiting)) this.waitTurn = f; }

  advance() {
    const T = this.T;
    this.tick++;
    for (const f of this.fighters) {
      if (!alive(f)) continue;
      if (f.team && f.team.waiting) continue; // bar frozen while waiting on a partner
      f.atb = Math.min(f.cap, f.atb + fillRate(f, T));
    }
    if (this.tick % T.ticksPerMinute === 0) {
      this.minute++;
      if (this.fire) for (const f of this.fighters) if (alive(f)) {
        const p = this.rng.pick(f.parts.filter((x) => !x.severed));
        this.damage(null, f, p, T.fireDamage, { fire: true });
        this.say(`The fire burns ${f.name}'s ${p.name} (${T.fireDamage}).`, "fire");
      }
    }
  }

  // ---------------------------------------------------------------- choices
  /** Everything a fighter could do now: [{type, label, cost, ok, why}] */
  actions(f) {
    const T = this.T, out = [];
    const termsBlock = (t) => this.mode === "duel" && this.terms !== "any" && this.terms !== t;
    if (f.kind === "beast") return [{ type: "beast", label: "Attack", cost: T.attackCost, ok: true }];
    if (f.weapon === "sword") {
      if (f.disarmed) out.push({ type: "recover", label: "Recover sword", cost: T.recoverCost, ok: f.atb >= T.recoverCost });
      else out.push({ type: "sword", label: "Sword attack", cost: T.attackCost, ok: hasSword(f), dishonour: termsBlock("sword") });
    }
    out.push({ type: "kungfu", label: "Kung fu", cost: T.attackCost, ok: true, dishonour: termsBlock("kungfu") });
    if (hasSword(f)) {
      out.push({ type: "sever", label: "Sever a crippled limb", cost: T.attackCost, ok: this.foes(f).some((e) => this.severable(e).length), dishonour: termsBlock("sword") });
      out.push({ type: "disarm", label: "Strike their sword", cost: T.attackCost, ok: this.foes(f).some((e) => hasSword(e)), dishonour: termsBlock("sword") });
    }
    const partners = this.teamPartners(f);
    if (f.control === "player" && this.friends(f).length) out.push({ type: "team", label: "Offer a team attack", cost: 0, ok: partners.length > 0 && !f.team, why: partners.length ? "" : "No ally likes you enough" });
    if (f.atb >= T.attackCost + 1 && f.atb < f.cap) out.push({ type: "wait", label: "Keep charging", cost: 0, ok: true });
    return out;
  }
  teamPartners(f) { return this.friends(f).filter((g) => g.kind === "disciple" && g.control !== "player" && g.affection >= this.T.teamAffection && !g.team); }
  severable(e) { return e.parts.filter((p) => p.crippled && !p.severed && LIMBS.includes(p.kind)); }

  chooseTurn(c) {
    const f = this.waitTurn; this.waitTurn = null;
    if (!f) return;
    if (c.type === "wait") return;
    this.doTurn(f, c);
  }

  doTurn(f, c) {
    const T = this.T;
    if (c.type === "recover") {
      f.atb -= T.recoverCost; f.disarmed = false;
      this.say(`${f.name} snatches up the fallen sword.`, "move"); return;
    }
    if (c.type === "team") {
      const g = c.partner;
      const yes = this.rng() < 0.35 + g.affection * 0.65;
      if (!yes) { this.say(`${f.name} calls to ${g.name} for a joint attack. ${g.name} pretends not to hear.`, "team"); f.atb -= 20; return; }
      f.team = { partner: g, target: c.target, part: c.part, waiting: true, kind: c.kind || (hasSword(f) ? "sword" : "kungfu") };
      g.team = { partner: f, leader: false, target: c.target, part: c.part };
      this.say(`${f.name} and ${g.name} lock eyes. A team attack is coming the next time ${g.name} is ready.`, "team");
      return;
    }
    if ((c.type === "sword" || c.type === "kungfu" || c.type === "sever" || c.type === "disarm")) {
      const viol = this.mode === "duel" && this.terms !== "any" && ((this.terms === "kungfu" && c.type !== "kungfu") || (this.terms === "sword" && c.type === "kungfu"));
      if (viol) {
        f.dishonour++;
        this.say(`${f.name} breaks the duel's terms! Everyone saw it. (A crime under temple law.)`, "crime");
      }
    }
    f.atb -= T.attackCost;
    this.declare(f, c);
  }

  /** Declare an attack. If the target can react, pause for it. */
  declare(att, c) {
    const T = this.T;
    let move = null, kind = c.type, area = false;
    if (att.kind === "beast") {
      move = c.move;
      kind = "beast";
      area = c.area;
    }
    const team = att.team && att.team.partner && !att.team.waiting ? att.team.partner : null;
    const targets = area ? this.foes(att) : [c.target];
    const attacks = targets.map((def) => {
      const part = area ? this.rng.pick(partsOf(def, "body").concat(partsOf(def, "leg"), partsOf(def, "arm"))) || def.parts[0] : c.part;
      const roll = 1 + T.dmgRoll * (this.rng() + this.rng() - 1);
      const hidden = this.rng() * 100 < T.hiddenChance, blind = this.rng() * 100 < T.blindSpotChance;
      return { att, def, part, kind, move, area, team, roll, hidden, blind, sever: kind === "sever", disarm: kind === "disarm" };
    });
    this.queue = attacks;
    const what = kind === "beast" ? `${att.name} ${move.verb}` : kind === "disarm" ? `${att.name} strikes at ${targets[0].name}'s sword` :
      kind === "sever" ? `${att.name} swings to sever ${targets[0].name}'s ${c.part.name}` :
      `${att.name} ${kind === "sword" ? "slashes" : "strikes"} at ${targets[0].name}'s ${c.part.name}`;
    const ev = { att: att.id, def: targets[0].id, team: team ? team.id : 0, area };
    if (team) this.say(`TEAM ATTACK! ${att.name} and ${team.name} strike together at ${targets[0].name}'s ${c.part.name}!`, "team", ev);
    else if (area) this.say(`${what} the whole line!`, "attack", ev);
    else if (kind === "beast") this.say(`${what} ${targets[0].name}, aiming at the ${c.part.name}.`, "attack", ev);
    else this.say(what + ".", "attack", ev);
    this.nextInQueue();
  }

  nextInQueue() {
    while (this.queue && this.queue.length) {
      const a = this.queue.shift();
      if (!alive(a.def)) continue;
      a.options = this.reactions(a.def, a);
      a.guards = this.guards(a);
      if (a.def.control === "player" || a.guards.some((g) => g.f.control === "player")) { this.pending = a; return; }
      this.resolve(a, this.aiReaction(a));
    }
    this.queue = null;
    this.afterAttack();
  }

  /** Reactions open to the defender: [{type, label, cost, ok, chance}] */
  reactions(def, a) {
    const T = this.T, out = [];
    const legs = crippledLegs(def);
    const bx = a.blind ? 1 + T.blindSpotCost : 1;
    const dodgeCost = Math.round(reactCost(def, "footwork", T) * bx), blockCost = Math.round(reactCost(def, "stance", T) * bx);
    const dodgePct = Math.max(5, Math.min(95, T.dodgeBase + (evasiveness(def) - precision(a.att)) * T.dodgeStatScale - legs * T.dodgeLegPenalty));
    out.push({ type: "dodge", label: "Dodge roll", cost: dodgeCost, ok: def.atb >= dodgeCost, chance: dodgePct });
    if (def.kind === "beast" || workingArms(def) > 0)
      out.push({ type: "block", label: "Block", cost: blockCost, ok: def.atb >= blockCost });
    if (hasSword(def) && (a.kind === "sword" || a.kind === "sever" || a.kind === "disarm"))
      out.push({ type: "deflect", label: "Deflect", cost: blockCost, ok: def.atb >= blockCost });
    out.push({ type: "take", label: "Take the hit", cost: 0, ok: true });
    return out;
  }

  guards(a) {
    if (a.area) return [];
    const T = this.T;
    return this.friends(a.def).filter((g) => g.kind === "disciple" && workingArms(g) > 0 && g.atb >= T.guardCost && !(g.team && g.team.waiting)).map((g) => ({ f: g, cost: T.guardCost }));
  }

  /** Estimated damage of an attack, for reaction prompts and AI. */
  estimate(a) {
    return this.rawDamage(a.att, a.def, a.part, a.kind, a.move, a.team) * (a.area ? this.T.areaMult : 1) * (a.roll || 1);
  }

  /** Damage the defender can read off the blow: the average roll when they can't make it out. */
  seenEstimate(a) {
    return a.hidden ? this.estimate(Object.assign({}, a, { roll: 1 })) : this.estimate(a);
  }

  /** How the coming blow reads to the defender: {tier: "fatal"|"hidden"|"fierce"|"fair"|"wimpy", text, blind}.
   *  Killing intent shows even on a blow they can't make out. Crits are not counted. */
  blowWord(a) {
    const w = this.blowTier(a);
    if (a.blind) { w.blind = true; w.text += ` It comes at your blind spot: reacting costs ${Math.round(this.T.blindSpotCost * 100)}% more.`; }
    return w;
  }

  blowTier(a) {
    const T = this.T, def = a.def, est = this.estimate(a), roll = a.roll || 1;
    if (a.disarm) return { tier: "fair", text: "No damage, but the sword could fly." };
    const part = a.part, headish = part && (part.group === "neck" || (part.group === "head" && def.kind === "disciple"));
    if (this.lethal()) {
      if (est >= def.hp || (headish && est >= part.hp)) return { tier: "fatal", text: "You sense killing intent! A fatal blow." };
    } else if (def.kind === "disciple") {
      const y = this.mode === "spar" ? T.yieldSpar : T.yieldDuel;
      if (est >= def.hp || (def.hp - est) / def.maxHp < y || (headish && est >= part.hp)) return { tier: "fatal", text: "A finishing blow! It would end the fight for you." };
    } else if (est >= def.hp) return { tier: "fatal", text: "A finishing blow!" };
    if (a.hidden) return { tier: "hidden", text: "You can't make out much about it." };
    if (roll >= T.fierceRoll) return { tier: "fierce", text: "A fierce blow!" };
    if (roll <= T.wimpyRoll) return { tier: "wimpy", text: "A wimpy blow." };
    return { tier: "fair", text: "A fair blow." };
  }

  chooseReaction(r) {
    const a = this.pending; this.pending = null;
    if (!a) return;
    this.resolve(a, r);
    this.nextInQueue();
  }

  aiReaction(a) {
    const def = a.def, est = this.seenEstimate(a);
    // A blow that would finish them is always worth answering.
    const threat = this.blowWord(a).tier === "fatal" ? Math.max(1, est / Math.max(1, def.hp)) : est / Math.max(1, def.hp);
    // Guard a hurt friend if they're in real danger.
    if (a.guards.length && threat > 0.35 && def.kind === "disciple") {
      const g = a.guards.find((x) => x.f.control !== "player" && x.f.affection > 0.4);
      if (g) return { type: "guard", guard: g.f };
    }
    if (threat < 0.08 && !a.disarm) return { type: "take" };
    const opts = a.options.filter((o) => o.ok && o.type !== "take");
    if (!opts.length) return { type: "take" };
    // Waiting on a team attack: only defend if it's really bad.
    if (def.team && def.team.waiting && threat < 0.4) return { type: "take" };
    const deflect = opts.find((o) => o.type === "deflect"), block = opts.find((o) => o.type === "block"), dodge = opts.find((o) => o.type === "dodge");
    if (deflect) return { type: "deflect" };
    if (dodge && dodge.chance >= 65) return { type: "dodge" };
    if (block && (threat > 0.15 || this.rng() < 0.6)) return { type: "block" };
    if (dodge && this.rng() < 0.5) return { type: "dodge" };
    return { type: "take" };
  }

  // ---------------------------------------------------------------- resolving
  rawDamage(att, def, part, kind, move, team) {
    const T = this.T;
    let base;
    if (att.kind === "beast") base = T.beastDamage * (move ? move.power : 1) * att.might * (0.6 + att.src.skill);
    else {
      base = (kind === "kungfu" ? T.kungfuDamage : T.swordDamage) * (0.6 + att.stats.fighting * (T.fightingScale - 0.6) / 1) * (1 + att.stats.striking * T.strikingDmg) * (1 + att.realm * T.realmDamage);
      if (att.parts.some((p) => p.group === "arm" && (p.crippled || p.severed))) base *= T.crippledArmMult;
    }
    if (part && part.group === "neck") base *= T.neckMult;
    if (part && part.group === "head") base *= T.headMult;
    if (def.kind === "beast") {
      base *= 1 - Math.min(0.6, def.armor || 0);
      if (att.kind !== "beast" && att.realm < T.beastRealmGap && part && part.group !== "eye") base *= Math.pow(T.hideMult, T.beastRealmGap - att.realm);
    }
    if (team) base *= T.teamMult;
    return base;
  }

  resolve(a, r) {
    const T = this.T, rng = this.rng, { att, def } = a;
    r = r || { type: "take" };
    let target = def, reaction = r.type;
    // Reacting while waiting on a team attack cancels it.
    if (reaction !== "take" && def.team && def.team.waiting) this.cancelTeam(def, `${def.name} breaks off to defend. The team attack is lost.`);
    if (reaction === "guard") {
      const g = r.guard; g.atb -= T.guardCost; target = g;
      this.say(`${g.name} throws themself in the way to guard ${def.name}!`, "guard");
      reaction = "block";
    } else if (reaction !== "take") {
      const opt = a.options.find((o) => o.type === reaction);
      if (!opt || !opt.ok) reaction = "take"; else target.atb -= opt.cost;
    }
    // Aim.
    let part = a.part;
    if (target !== def) part = target.parts.find((p) => p.group === "arm" && !p.severed) || target.parts.find((p) => p.group === "body");
    if (a.disarm) {
      const chance = aimChance(att, def, { group: "x" }, T, T.aimSword - T.aimBody) ;
      if (reaction === "dodge" && rng() * 100 < (a.options.find((o) => o.type === "dodge") || {}).chance) { this.say(`${def.name} twists away; the blades never meet.`, "miss"); return; }
      if (reaction === "deflect") { this.say(`${def.name} turns the blow aside, blade on blade.`, "block"); return; }
      const knock = (rng() * 100 < chance) && (rng() * 100 < T.disarmTarget * (reaction === "block" ? 0.5 : 1) * 2);
      if (knock) { this.disarm(def, "The sword spins out of " + def.name + "'s hand!"); } else this.say(`${def.name} keeps a grip on the sword.`, "miss");
      return;
    }
    let hitPart;
    if (a.area || target !== def) hitPart = part;
    else hitPart = rollTable(oddsTable(att, def, part, T, a.sever ? T.severBonusAim : 0), rng);
    if (!hitPart) { this.say(`${att.name} misses ${def.name} completely.`, "miss", { target: def.id, miss: true }); return; }
    if (hitPart !== part && !a.area) this.say(`Missed the ${part.name}, but hit the ${hitPart.name}!`, "stray");
    // Dodge.
    let critX = 1;
    if (reaction === "dodge") {
      const pct = (a.options.find((o) => o.type === "dodge") || {}).chance || 0;
      if (rng() * 100 < pct) { this.say(`${target.name} rolls clear!`, "dodge", { target: target.id, miss: true }); return; }
      critX = T.dodgeFailCritX;
      this.say(`${target.name} dodges too late!`, "dodge");
    }
    // Damage.
    let dmg = this.rawDamage(att, target, hitPart, a.kind, a.move, a.team) * (a.area ? T.areaMult : 1) * (a.roll || 1);
    let crit = false;
    if (reaction === "block" || reaction === "deflect") {
      const swordish = a.kind === "sword" || a.kind === "sever";
      let m = reaction === "deflect" ? T.deflectMult : swordish ? T.blockVsSwordMult : T.blockMult;
      m *= 1 - target.stats.stance * T.stanceBlockBonus;
      dmg *= m;
      this.say(`${target.name} ${reaction === "deflect" ? "deflects" : "blocks"}${reaction === "block" && a.att.kind === "beast" ? " with an arm" : ""}.`, "block");
    } else {
      const critPct = (T.critBase + precision(att) * T.critStriking) * critX;
      if (rng() * 100 < critPct) { crit = true; dmg *= T.critMult; }
    }
    dmg = Math.max(1, Math.round(dmg));
    // Sever: a crippled limb that is hit and not blocked comes off.
    if (a.sever && hitPart === part && part.crippled && reaction !== "block" && reaction !== "deflect") {
      this.damage(att, target, hitPart, dmg, { kind: a.kind });
      this.sever(att, target, hitPart);
      return;
    }
    this.damage(att, target, hitPart, dmg, { kind: a.kind, crit });
    if (a.move && a.move.effect === "stun" && alive(target) && reaction !== "block") {
      target.atb = Math.max(0, target.atb - T.stunAtb);
      this.say(`${target.name} is stunned (-${T.stunAtb} ATB).`, "effect");
    }
    // Disarm on a clean hit.
    if (hasSword(target) && reaction !== "block" && reaction !== "deflect" && alive(target)) {
      if (rng() * 100 < (crit ? T.disarmOnCrit : T.disarmOnHit)) this.disarm(target, `The blow knocks ${target.name}'s sword away!`);
    }
  }

  damage(att, f, part, dmg, o) {
    const T = this.T;
    const limbX = o.kind === "kungfu" && LIMBS.includes(part.kind) ? 1 + T.kungfuLimbBonus : 1;
    const before = part.hp;
    part.hp = Math.max(0, part.hp - dmg * limbX);
    f.hp = Math.max(0, f.hp - dmg);
    f.log.taken += dmg; if (att) att.log.dealt += dmg;
    if (!o.fire) {
      const tag = o.crit ? " CRITICAL!" : "";
      this.say(`${o.crit ? "" : ""}${f.name}'s ${part.name} takes ${dmg}${limbX > 1 ? ` (+${Math.round((limbX - 1) * 100)}% to the limb)` : ""}.${tag}`, o.crit ? "crit" : "hit", { target: f.id, dmg });
    }
    let crippleNow = before > 0 && part.hp <= 0;
    if (o.crit && LIMBS.includes(part.kind) && !part.crippled) { part.hp = 0; crippleNow = true; this.say(`The crit breaks the ${part.name} outright!`, "crit"); }
    if (crippleNow && !part.crippled) {
      part.crippled = true;
      this.say(`${f.name}'s ${part.name} is crippled!`, "cripple");
      this.onCripple(f, part);
    }
    this.checkFighter(f);
  }

  onCripple(f, part) {
    if (part.group === "neck" || (part.group === "head" && f.kind === "disciple")) {
      if (this.lethal()) { this.kill(f, part.group === "neck" ? "The neck blow is fatal." : "The head blow is fatal."); }
      else this.outOf(f, "yields", `${f.name} staggers, clutching the ${part.name}, and yields.`);
    }
    if (f.kind === "beast" && part.group === "eye") f.lostEye = true;
    if (f.kind === "beast" && part.kind === "head" && f.parts.filter((p) => p.kind === "head").every((p) => p.crippled || p.severed)) this.kill(f, "Its last head falls still.");
    if (part.group === "arm" && f.kind === "disciple" && workingArms(f) === 0 && f.weapon === "sword" && !f.disarmed) { f.disarmed = true; this.say(`With no working arm, ${f.name} drops the sword.`, "disarm"); }
  }

  sever(att, f, part) {
    part.severed = true; part.hp = 0;
    att.log.severed++;
    this.say(`${att.name} SEVERS ${f.name}'s ${part.name}! It is gone for good.`, "sever");
    if (f.kind === "beast" && part.group === "eye") f.lostEye = true;
    this.checkFighter(f);
  }

  disarm(f, text) {
    f.disarmed = true;
    if (f.blade === "flying") { f.bladeReturn = true; this.say(text + " (It's a flying blade: it will return on their next turn.)", "disarm"); }
    else this.say(text, "disarm");
  }

  cancelTeam(f, text) {
    const g = f.team && f.team.partner;
    if (g) g.team = null;
    f.team = null;
    if (text) this.say(text, "team");
  }

  checkFighter(f) {
    if (!alive(f)) return;
    const T = this.T;
    if (f.hp <= 0) {
      if (this.lethal()) this.kill(f, `${f.name} falls and does not rise.`);
      else this.outOf(f, "down", `${f.name} is down.`);
      return;
    }
    if (f.kind === "disciple" && !this.lethal()) {
      const y = this.mode === "spar" ? T.yieldSpar : T.yieldDuel;
      if (f.hp / f.maxHp < y) this.outOf(f, "yields", `${f.name} raises a hand and yields.`);
    }
  }

  kill(f, text) { this.outOf(f, "dead", text + ` ${f.name} is dead.`); }
  outOf(f, why, text) {
    if (!alive(f)) return;
    f.out = why;
    this.say(text, why === "dead" ? "death" : "out");
    if (f.team) {
      const g = f.team.partner;
      this.cancelTeam(f, g ? `The team attack falls through.` : "");
      if (g && g.control === "player" && alive(g)) { this.say(`${g.name} acts at once instead.`, "team"); this.waitTurn = g; }
    }
    if (this.waitTurn === f) this.waitTurn = null;
  }

  afterAttack() {
    // Flying blades come home at the end of their wielder's turn.
    this.checkEnd();
  }

  checkEnd() {
    if (this.result) return;
    const allies = this.side("ally"), enemies = this.side("enemy");
    if (!allies.length || !enemies.length) {
      const winner = allies.length ? "ally" : enemies.length ? "enemy" : "none";
      this.result = { winner, minutes: this.minute, fled: this.fighters.some((f) => f.out === "fled") };
      this.say(winner === "ally" ? "Your side wins." : winner === "enemy" ? "Your side is beaten." : "Nobody is left standing.", "end");
    }
  }

  // ---------------------------------------------------------------- AI
  aiTurn(f) {
    const T = this.T, rng = this.rng;
    // A beast that wants to leave tries to flee.
    if (f.kind === "beast" && this.wantsToFlee(f)) {
      f.atb -= T.attackCost;
      const legs = crippledLegs(f);
      const ok = rng() * 100 < T.fleeChance - legs * 25 + (f.src.flies && f.parts.filter((p) => p.group === "wing" && !p.crippled && !p.severed).length ? 20 : 0);
      if (ok) { this.outOf(f, "fled", `${f.name} breaks away and flees into the hills!${f.temperament === "vengeful" ? " It will remember who hurt it." : ""}`); this.checkEnd(); }
      else this.say(`${f.name} tries to flee but can't get away.`, "move");
      return;
    }
    // Team leader whose partner is ready: the partner fires the team attack.
    if (f.team && !f.team.waiting && f.team.partner) {
      const lead = f.team.partner;
      const tgt = f.team.target;
      if (alive(lead) && alive(tgt)) {
        f.atb -= T.attackCost; lead.atb = Math.max(0, lead.atb - T.attackCost);
        const part = tgt.parts.includes(f.team.part) && !f.team.part.severed ? f.team.part : tgt.parts.find((p) => p.group === "body");
        lead.team.waiting = false;
        const kind = lead.team.kind;
        this.declare(lead, { type: kind, target: tgt, part });
        this.cancelTeam(lead, "");
        return;
      }
      this.cancelTeam(f, "");
    }
    const c = this.aiChoice(f);
    if (c.type === "wait") return;
    if (f.kind === "beast") { f.atb -= T.attackCost; this.declare(f, c); return; }
    this.doTurn(f, c);
  }

  wantsToFlee(f) {
    const r = RETREAT[f.temperament] || { at: 0.3 };
    if (f.intelligence === "dumb" && TO_THE_DEATH.includes(f.temperament)) return false;
    if (this.mode !== "hunt" && false) return false;
    if (r.eye && f.lostEye) return true;
    return f.hp / f.maxHp < r.at;
  }

  aiChoice(f) {
    const T = this.T, rng = this.rng;
    const foes = this.foes(f);
    if (!foes.length) return { type: "wait" };
    // Target the most hurt foe, mostly.
    foes.sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp);
    const tgt = rng() < 0.7 ? foes[0] : rng.pick(foes);
    if (f.kind === "beast") {
      const usable = f.moves.filter((m) => !m.needs || f.parts.some((p) => p.kind === m.needs && !p.crippled && !p.severed));
      const move = usable.length ? rng.pick(usable) : { name: "thrash", verb: "thrashes at", power: 0.8 };
      const area = ["body", "tail", "wing"].includes(move.needs) && foes.length > 1 && rng() * 100 < T.areaChance;
      return { type: "beast", move, area, target: tgt, part: this.aiAim(f, tgt) };
    }
    if (f.weapon === "sword" && f.disarmed) {
      if (f.blade === "flying") return { type: "kungfu", target: tgt, part: this.aiAim(f, tgt) };
      if (this.mode !== "duel" || this.terms !== "kungfu") if (rng() < 0.6 && f.atb >= T.recoverCost) return { type: "recover" };
    }
    const swordOk = hasSword(f) && !(this.mode === "duel" && this.terms === "kungfu");
    const kfOk = !(this.mode === "duel" && this.terms === "sword" && hasSword(f));
    if (swordOk) {
      const sev = this.severable(tgt);
      if (sev.length && rng() < 0.6) return { type: "sever", target: tgt, part: rng.pick(sev) };
      if (hasSword(tgt) && rng() < 0.12) return { type: "disarm", target: tgt, part: tgt.parts[0] };
    }
    let type = swordOk ? "sword" : "kungfu";
    // Against a careful defender kung fu is as good; mix it in.
    if (swordOk && kfOk && tgt.atb > 60 && rng() < 0.35) type = "kungfu";
    if (!swordOk && !kfOk) type = "kungfu";
    return { type, target: tgt, part: this.aiAim(f, tgt) };
  }

  aiAim(f, tgt) {
    const rng = this.rng;
    const avail = tgt.parts.filter((p) => !p.severed);
    const neck = avail.find((p) => p.group === "neck");
    const legs = avail.filter((p) => p.group === "leg");
    if (neck && crippledLegs(tgt) >= Math.min(2, legCount(tgt)) && legCount(tgt) && rng() < 0.7) return neck;
    // Beasts below the realm gap: go for the eyes.
    if (tgt.kind === "beast" && f.kind === "disciple" && f.realm < this.T.beastRealmGap) {
      const eyes = avail.filter((p) => p.group === "eye" && !p.crippled);
      if (eyes.length && rng() < 0.45) return rng.pick(eyes);
    }
    const r = rng();
    if (legs.length && r < 0.35) return rng.pick(legs.filter((p) => !p.crippled).length ? legs.filter((p) => !p.crippled) : legs);
    if (r < 0.5) { const arms = avail.filter((p) => p.group === "arm" && !p.crippled); if (arms.length) return rng.pick(arms); }
    if (r < 0.6) { const h = avail.find((p) => p.group === "head"); if (h) return h; }
    return avail.find((p) => p.group === "body") || avail[0];
  }
}

const api = { TUNING_DEFS, defaultTuning, REALMS, Battle, makeDisciple, makeBeast, oddsTable, aimChance, cap, fillRate, reactCost, hasSword, makeRng };
if (typeof module !== "undefined" && module.exports) module.exports = api;
else root.BattleEngine = api;
})(typeof window !== "undefined" ? window : globalThis);

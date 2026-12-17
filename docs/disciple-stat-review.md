# Disciple statistics — implementation review, 2026-12-17

Reference for later game-design discussion, based on reading the existing gameplay code on main. No changes to game balance or gameplay code are proposed as approved by this document.

## Trainable proficiency
All seven practice bars run from 0 to 1. Six underlying skills plus separate Fighting.
| Stat | Current mechanical use | Training sources |
|---|---|---|
| Fighting | Base effective combat skill; improves hit chance and damage | Sparring, martial skill practice |
| Stance | Adds to Fighting through practice; promotion and technique prerequisites | Forms, sweeping, stance drills |
| Strength | Grapple escape and strength-dependent techniques; promotion prerequisite | Water carrying, chopping wood, kitchen and repair work |
| Striking | Adds to Fighting through practice; offensive technique and promotion prerequisites | Forms, wood chopping, combat |
| Footwork | Adds to Fighting through practice; initiative and movement-technique prerequisites | Dusting, combat, patrol |
| Breathing | Qi sensing, meditation gain, lower breakthrough risk; internal techniques | Breathing, meditation, prayer |
| Scripture | Faster technique learning; protective/medical technique prerequisites | Sutra copying, lectures, teaching, herb work |

Important distinction: Stance, Striking and Footwork are the three MARTIAL skills. Practice gain contributes 35% of that gain to Fighting. They are not independent damage/defense/evasion multipliers in the basic combat formula. Strength is not a universal direct damage multiplier; a general carrying-capacity effect was not established by the code reviewed. Learned movement techniques add evasion. Effective combat skill is Fighting + 0.06 for a held sword + 0.10 for a legendary blade - 0.15 below 50% health - 0.30 × eye injury - 0.08 × worst arm injury - 0.08 × worst leg injury. Base hit chance 55%, adjusted by effective combat skill differential, fortune, formation and defender evasion, clamped 10–95%. Base hit amount is 0.07 × move power × (0.6 + effective combat skill) × random factor 0.7–1.3, with additional context modifiers.

Practice base rate 0.0006 per game minute, weighted by activity. Gain diminishes by (1 - current skill) × (1 - 0.5 × current skill). Diligence, fortune, health, fatigue, food, teachers, temple blessing and training partners can modify gains. Full stomach +30%, empty stomach ×0.6 for qualifying activities; low energy ×0.5 and low health ×0.6. Nearby eligible teacher ×1.5 for training/meditation/breathing practice; training partner ×1.25.

## Cultivation and institutional progress
Body Tempering -> Qi Condensation (9 layers) -> Foundation Establishment (3) -> Core Formation (3). Breathing >=0.28 permits sensing qi; meditation fills current layer to 1.0, then breakthrough roll. Base failure risk 10% for a small breakthrough and 32% for a major one, before adjustments. Meridians are the separate internal health bar. Injury, poor mood, temper, some techniques and existing deviation raise risk; breathing, wards, high qi density and teachers reduce it. Failed breakthroughs can cause internal wounds, wild temper or rampage. Techniques have realm and skill requirements; learning progress is accelerated by Scripture and Curiosity. Learned strike techniques, movement/evasion, qi gain, healing, ward and utility effects are distinct from base practice.
Rank (Outer -> Inner -> Core -> Elder) is institutional, not identical to cultivation realm. Merit comes from duties, prayer, praise, lectures, breakthroughs and other contributions; penalties can reduce it. Rank examinations use relevant skill groups: Outer to Inner = stance/strength/striking; Inner to Core = footwork/breathing/striking; Core to Elder = scripture/breathing/striking. Face is social standing, Fame is renown; authority standing includes rank, face and fame. Ordination is a separate religious milestone.

## Physical condition and temporary stats
Health is 1 minus weighted wounds, clamped 0–1. Bruise weight 0.6, cut 1, internal 1.2, chill 0.7, burn 0.9, poison 1, sickness 1. Down at zero health; weighted wounds >=1.5 kill. Downed severe wounds can bleed without treatment. Location-specific injuries (head, eyes, torso, both arms and legs) affect accuracy, damage, dodging and actions. Energy/rest and hunger/fed govern daily needs and learning. Mood ranges -1 to 1 and affects cultivation. Fortune is a daily prayer-associated luck modifier affecting training and various rolls. Evasion modifies incoming hit probability; guard and leg injuries also matter. Stun and grapple are temporary combat states.

## Personality and mind
Traits are tendencies, not combat power. Ten core traits shown on the character sheet: Courage (risk), Diligence (work and learning), Pride (status and humility), Greed (wealth and generosity), Piety (religious devotion), Sociability (company vs solitude), Honesty (truth vs deceit), Temper (anger/aggression), Curiosity (learning/exploration), Kindness (help vs cruelty). Six additional mind-system traits: Ambition (advancement), Humour (jokes), Vanity (appearance/showing off), Loyalty (commitment to others), Imagination (creativity and unusual ideas), Romance (romantic interest). All on 0–1 scales; values are weighted preferences, not the same as traits.
Six psychological needs: fun, social, spirit, comfort, esteem, novelty. Internally 0 means satisfied and 1 desperate; character sheet reverses them to satisfaction bars. With player needs effects enabled, low comfort reduces meditation practice time 25%, high spirit makes fear decay 35% faster. Emotions tracked: joy, fear, anger, shame, pride, envy, awe, disgust, love, grief, curiosity, suspicion. They decay and influence mood and action choice. Relationships track affection, respect and grudges separately; memories, values, interests, ambitions and beliefs shape decisions. Normal play reveals only what the character knows; All-seeing shows deeper numbers.

## Follow-up
User asked to preserve this review for later, not rebalance skills. The next discussion can examine whether the three martial practice skills should gain distinct direct mechanical effects, rather than all primarily feeding Fighting. This is a design question, not a decided change. No exhaustive cross-repository stat usage audit or playtest was performed.

Sources: scripts/disciple.gd, scripts/cultivation.gd, scripts/combat.gd, scripts/progression.gd, scripts/authority.gd, scripts/ui/unit_sheet.gd, scripts/mind/mind.gd, data/mind/personality.json, scripts/cast_generator.gd (main read during review).

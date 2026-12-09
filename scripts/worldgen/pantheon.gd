extends RefCounted
## The Pantheon generator (pantheon.md). Builds about 100 invented gods for a world seed:
## domains, rank, form, temperament, virtues, taboos, offerings, sacred things, holy days,
## relations and short myths. Everything here is plain data (Dictionaries, Arrays, Strings,
## ints, floats) so a world can be saved to JSON and reloaded across Seasons.
##
## Entry points:
##   generate(world_seed) -> Array of god Dictionaries (index == god["id"])
##   temple_weights(god)  -> summed generation weights the temple generator reads
##   describe(god)        -> a short multi-line text profile (for the codex / debug)

const GOD_COUNT := 100

## About 48 domains in 8 groups (pantheon.md §2).
const GROUPS := {
	"sky": ["Rain", "Thunder", "Wind", "Snow", "Sun", "Moon", "Stars", "Clouds"],
	"earth": ["Mountains", "Rivers", "Sea", "Springs", "Caves", "Earthquakes"],
	"life": ["Healing", "Fertility", "Harvest", "Animals", "Forests", "Medicine", "Longevity"],
	"death": ["Death", "Ghosts", "Ancestors", "Graves", "Judgment of the Dead", "Rebirth"],
	"war": ["War", "Swords", "Courage", "Victory", "Protection", "Vengeance"],
	"craft": ["Smithing", "Fire", "the Hearth", "Building", "Alchemy", "Trade"],
	"mind": ["Wisdom", "Scholarship", "Music", "Dreams", "Meditation", "Fate", "Luck"],
	"order": ["Law", "Family", "Love", "Hospitality", "Oaths", "Travellers", "Mischief", "Secrets"],
}

## Natural pairings (generator prefers these) and clashes (allowed, rarely).
const LINKS := {
	"Rain": ["Clouds", "Harvest", "Rivers", "Thunder", "Fertility"],
	"Thunder": ["War", "Rain", "Law", "Vengeance", "Mountains"],
	"Wind": ["Clouds", "Travellers", "Music", "Sea"],
	"Snow": ["Mountains", "Death", "Meditation", "Longevity"],
	"Sun": ["Harvest", "Fire", "Victory", "Law"],
	"Moon": ["Dreams", "Love", "Ghosts", "Secrets", "Sea"],
	"Stars": ["Fate", "Scholarship", "Travellers", "Dreams"],
	"Clouds": ["Rain", "Wind", "Dreams", "Mountains"],
	"Mountains": ["Caves", "Earthquakes", "Longevity", "Meditation", "Protection"],
	"Rivers": ["Rain", "Travellers", "Trade", "Fertility", "Springs"],
	"Sea": ["Trade", "Travellers", "Moon", "Wind", "Death"],
	"Springs": ["Healing", "Longevity", "Rivers", "Medicine"],
	"Caves": ["Mountains", "Secrets", "Meditation", "Graves"],
	"Earthquakes": ["Mountains", "Vengeance", "Building", "Fate"],
	"Healing": ["Medicine", "Springs", "Longevity", "Fertility", "Love"],
	"Fertility": ["Harvest", "Love", "Family", "Rain"],
	"Harvest": ["Rain", "Sun", "Fertility", "Hospitality", "Trade"],
	"Animals": ["Forests", "Mountains", "Fertility", "Travellers"],
	"Forests": ["Animals", "Longevity", "Secrets", "Medicine"],
	"Medicine": ["Healing", "Alchemy", "Longevity", "Forests"],
	"Longevity": ["Medicine", "Mountains", "Alchemy", "Meditation"],
	"Death": ["Graves", "Ghosts", "Judgment of the Dead", "Rebirth", "Snow"],
	"Ghosts": ["Death", "Moon", "Graves", "Secrets", "Vengeance"],
	"Ancestors": ["Family", "Graves", "Oaths", "Wisdom", "Protection"],
	"Graves": ["Death", "Ancestors", "Ghosts", "Caves"],
	"Judgment of the Dead": ["Law", "Death", "Rebirth", "Oaths"],
	"Rebirth": ["Death", "Fertility", "Fire", "Fate"],
	"War": ["Swords", "Victory", "Courage", "Thunder", "Smithing"],
	"Swords": ["War", "Smithing", "Courage", "Oaths"],
	"Courage": ["War", "Swords", "Protection", "Victory"],
	"Victory": ["War", "Sun", "Luck", "Courage"],
	"Protection": ["Family", "Mountains", "Courage", "Hospitality", "Ancestors"],
	"Vengeance": ["Thunder", "Ghosts", "Oaths", "War"],
	"Smithing": ["Fire", "Swords", "Building", "Trade"],
	"Fire": ["Smithing", "the Hearth", "Sun", "Alchemy", "Rebirth"],
	"the Hearth": ["Family", "Fire", "Hospitality", "Harvest"],
	"Building": ["Smithing", "Mountains", "Law", "Trade"],
	"Alchemy": ["Fire", "Medicine", "Longevity", "Secrets"],
	"Trade": ["Travellers", "Rivers", "Luck", "Sea", "Oaths"],
	"Wisdom": ["Scholarship", "Meditation", "Ancestors", "Law"],
	"Scholarship": ["Wisdom", "Stars", "Music", "Law"],
	"Music": ["Wind", "Love", "Scholarship", "Hospitality"],
	"Dreams": ["Moon", "Fate", "Secrets", "Meditation"],
	"Meditation": ["Wisdom", "Mountains", "Snow", "Dreams"],
	"Fate": ["Stars", "Luck", "Dreams", "Death"],
	"Luck": ["Fate", "Trade", "Victory", "Mischief"],
	"Law": ["Judgment of the Dead", "Oaths", "Thunder", "Wisdom"],
	"Family": ["Ancestors", "the Hearth", "Fertility", "Love", "Protection"],
	"Love": ["Family", "Moon", "Music", "Fertility"],
	"Hospitality": ["the Hearth", "Travellers", "Harvest", "Music"],
	"Oaths": ["Law", "Swords", "Vengeance", "Ancestors"],
	"Travellers": ["Wind", "Trade", "Rivers", "Stars"],
	"Mischief": ["Luck", "Secrets", "Wind", "Dreams"],
	"Secrets": ["Moon", "Caves", "Mischief", "Ghosts"],
}
const CLASHES := [["Law", "Mischief"], ["Healing", "War"], ["Fire", "Rain"], ["Death", "Longevity"],
	["Sun", "Moon"], ["Oaths", "Mischief"], ["Hospitality", "Vengeance"], ["Secrets", "Law"],
	["Fertility", "Graves"], ["Meditation", "War"], ["Snow", "Fire"], ["Love", "Vengeance"]]

const RANKS := ["Great God", "Lesser God", "Local Spirit", "Deified Mortal"]
const RANK_WEIGHTS := [6.0, 30.0, 40.0, 24.0]
const FORMS := ["human", "beast", "object", "abstract"]
const TEMPERAMENTS := ["merciful", "wrathful", "capricious", "aloof", "playful", "jealous", "sorrowful", "stern"]
const VIRTUES := ["courage", "honesty", "hard work", "music", "charity", "cleverness", "vigilance", "duty",
	"patience", "hospitality", "filial piety", "silence", "cleanliness", "loyalty", "humility", "generosity"]
const TABOOS := [
	{"id": "lying", "text": "lying", "precept": "No lie shall be speak inside the walls."},
	{"id": "kill_animals", "text": "killing animals", "precept": "Not one creature to be kill, not even the mosquito."},
	{"id": "meat", "text": "eating meat", "precept": "Meat is not enter the kitchen."},
	{"id": "fire_at_night", "text": "fire at night", "precept": "After lights out, no flame. Not even small one."},
	{"id": "cutting_hair", "text": "cutting hair", "precept": "Hair is belong to the god. Do not cut. Ordination is by red cord."},
	{"id": "speaking_name", "text": "speaking their name", "precept": "The god's name is not for the mouth. Say only 'the Honoured One'."},
	{"id": "back_to_shrine", "text": "sitting with your back to the shrine", "precept": "Never you sit with back to the shrine."},
	{"id": "sleeping_on_watch", "text": "sleeping on watch", "precept": "Who is sleep on night watch, is shamed."},
	{"id": "silence_in_rites", "text": "silence during rites", "precept": "Rites must be chant loud. Whisper is insult."},
	{"id": "wine", "text": "wine", "precept": "Wine is forbid. Also the rice wine. Also that one."},
	{"id": "weeping", "text": "weeping in the hall", "precept": "No tears in the Sacred Hall. Go to outside to cry."},
	{"id": "white_clothes", "text": "wearing white", "precept": "White robe is for the dead only."},
	{"id": "whistling", "text": "whistling after dark", "precept": "No whistle after dark. It calls the wrong guest."},
	{"id": "breaking_oaths", "text": "breaking an oath", "precept": "An oath given is iron. Break it, be broken."},
	{"id": "drawn_blade", "text": "a drawn blade in the hall", "precept": "Blade stay in scabbard inside the Sacred Hall."},
	{"id": "wasting_rice", "text": "wasting rice", "precept": "Every grain is eat. Every one."},
	{"id": "counting_coins", "text": "counting money in the temple", "precept": "Coins are not count inside the gate."},
	{"id": "turning_away_guests", "text": "turning away a guest", "precept": "No guest is turn away. Not even the smelly one."},
]
const OFFERINGS := ["incense", "fruit", "wine", "blood", "songs", "swords", "rice", "paper money", "salt",
	"silence", "clean water", "flowers", "tea", "candles", "rice cakes", "a lock of hair"]
const COLOURS := ["red", "gold", "black", "white", "blue-green", "jade", "vermilion", "indigo", "ochre", "silver", "violet", "grey"]
const ANIMALS := ["heron", "crane", "tiger", "carp", "fox", "ox", "crow", "deer", "tortoise", "snake", "monkey",
	"rooster", "toad", "bat", "rabbit", "horse", "magpie", "dragonfly", "boar", "owl"]
const PLANTS := ["plum blossom", "bamboo", "lotus", "pine", "peony", "chrysanthemum", "willow", "ginseng", "orchid", "peach"]
const SEASONS := ["spring", "summer", "autumn", "winter"]
const TIMES := ["dawn", "noon", "dusk", "midnight", "the Hour of the Rat", "the Hour of the Ox", "the Hour of the Snake", "the Hour of the Monkey"]

## Per-domain flavour: title nouns, sacred animal, colours, focus kinds, temple buildings,
## preferred site, prayer blessing, NPC trait tendencies, event weights and look.
## Any field left out falls back to the group default below.
const DOMAIN := {
	"Rain": {"noun": ["Ninth Rain", "Long Drizzle", "Thirsty Field"], "animal": "toad", "colour": "blue-green", "focus": ["spring", "pearl"], "build": ["pond"], "site": "valley", "bless": "health", "event": {"storm": 1.0, "drought": -0.5}},
	"Thunder": {"noun": ["Ninth Thunder", "Split Sky", "Drum of Heaven"], "animal": "rooster", "colour": "violet", "focus": ["bell", "sword"], "build": ["drum_tower"], "site": "peak", "bless": "energy", "trait": {"temper": 0.1, "courage": 0.1}, "event": {"storm": 1.5}},
	"Wind": {"noun": ["Restless Wind", "Torn Banner", "Eight Directions"], "animal": "magpie", "colour": "white", "focus": ["bell"], "build": ["bell_tower"], "site": "peak", "bless": "energy", "event": {"storm": 0.5}},
	"Snow": {"noun": ["White Silence", "First Snow", "Frozen Pine"], "animal": "crane", "colour": "white", "focus": ["spring", "body"], "build": ["meditation_cells"], "site": "peak", "bless": "health", "event": {"cold": 1.5}},
	"Sun": {"noun": ["Noon Sun", "Golden Eye", "Long Day"], "animal": "rooster", "colour": "gold", "focus": ["lamp", "buddha"], "build": ["star_terrace"], "site": "valley", "bless": "energy"},
	"Moon": {"noun": ["Moon", "Silver Lantern", "Full Moon Night"], "animal": "rabbit", "colour": "silver", "focus": ["pearl", "mirror"], "build": ["pond", "star_terrace"], "site": "riverside", "bless": "mood", "event": {"ghost": 0.3}},
	"Stars": {"noun": ["Fallen Star", "Seven Stars", "Night Road"], "animal": "owl", "colour": "indigo", "focus": ["star"], "build": ["star_terrace", "scripture_pavilion"], "site": "peak", "bless": "fortune", "trait": {"curiosity": 0.15}, "event": {"omen": 1.0}},
	"Clouds": {"noun": ["Drifting Cloud", "Sea of Clouds", "Grey Veil"], "animal": "crane", "colour": "grey", "focus": ["pearl", "mirror"], "build": ["meditation_cells"], "site": "peak", "bless": "mood"},
	"Mountains": {"noun": ["Old Mountain", "Unmoving Peak", "Stone Shoulder"], "animal": "tiger", "colour": "ochre", "focus": ["buddha", "bones"], "build": ["meditation_cells"], "site": "peak", "bless": "health"},
	"Rivers": {"noun": ["Fast River", "Brown Water", "Ford"], "animal": "heron", "colour": "blue-green", "focus": ["pearl", "bell"], "build": ["pond", "river_shrine"], "site": "riverside", "bless": "health", "event": {"flood": 1.5}},
	"Sea": {"noun": ["Grey Sea", "Drowned Bell", "Salt Wind"], "animal": "carp", "colour": "blue-green", "focus": ["pearl"], "build": ["pond", "river_shrine"], "site": "riverside", "bless": "fortune", "event": {"flood": 1.0}},
	"Springs": {"noun": ["Warm Spring", "Hidden Well", "Clear Water"], "animal": "tortoise", "colour": "jade", "focus": ["spring"], "build": ["bathhouse", "pond"], "site": "valley", "bless": "health"},
	"Caves": {"noun": ["Deep Cave", "Dark Mouth", "Echo"], "animal": "bat", "colour": "black", "focus": ["bones", "lamp"], "build": ["meditation_cells"], "site": "cliff", "bless": "mood", "event": {"secret_passage": 1.0}},
	"Earthquakes": {"noun": ["Shaking Earth", "Cracked Road", "Restless Floor"], "animal": "ox", "colour": "ochre", "focus": ["bones", "bell"], "build": ["watch_post"], "site": "cliff", "bless": "energy", "event": {"quake": 1.5}},
	"Healing": {"noun": ["Bitter Herb", "Closed Wound", "Kind Hand"], "animal": "deer", "colour": "jade", "focus": ["tree", "spring"], "build": ["healing_hall", "herb_garden"], "site": "valley", "bless": "health", "trait": {"kindness": 0.15}},
	"Fertility": {"noun": ["Hundred Sons", "Swollen Seed", "Red Thread"], "animal": "rabbit", "colour": "red", "focus": ["tree"], "build": ["herb_garden", "guest_house"], "site": "valley", "bless": "mood", "event": {"pilgrims": 1.0}},
	"Harvest": {"noun": ["Golden Field", "Heavy Ear", "Full Granary"], "animal": "ox", "colour": "gold", "focus": ["tree", "buddha"], "build": ["vegetable_terraces", "granary"], "site": "valley", "bless": "energy", "trait": {"diligence": 0.1}},
	"Animals": {"noun": ["Hundred Beasts", "Lost Calf", "Wild Herd"], "animal": "deer", "colour": "ochre", "focus": ["bones", "tree"], "build": ["grove"], "site": "valley", "bless": "energy", "event": {"beast": 0.5}},
	"Forests": {"noun": ["Thousand-Year Tree", "Green Dark", "Old Pine"], "animal": "fox", "colour": "jade", "focus": ["tree"], "build": ["grove", "herb_garden"], "site": "valley", "bless": "health"},
	"Medicine": {"noun": ["Ten Thousand Pills", "Bitter Root", "Mortar"], "animal": "tortoise", "colour": "jade", "focus": ["tree", "lamp"], "build": ["healing_hall", "herb_garden", "alchemy_chamber"], "site": "valley", "bless": "health", "trait": {"curiosity": 0.1}},
	"Longevity": {"noun": ["Ten Thousand Years", "White Beard", "Peach of Heaven"], "animal": "crane", "colour": "jade", "focus": ["tree", "body"], "build": ["meditation_cells", "herb_garden"], "site": "peak", "bless": "health"},
	"Death": {"noun": ["Last Door", "Quiet Bell", "Cold Hand"], "animal": "crow", "colour": "black", "focus": ["body", "bones", "bell"], "build": ["ossuary", "cemetery", "ancestor_hall"], "site": "cliff", "bless": "mood", "trait": {"sociability": -0.1, "piety": 0.1}, "event": {"ghost": 1.0}},
	"Ghosts": {"noun": ["Hungry Ghost", "Pale Lantern", "Unswept Grave"], "animal": "bat", "colour": "white", "focus": ["lamp", "mirror", "bell"], "build": ["cemetery", "ancestor_hall"], "site": "cliff", "bless": "mood", "event": {"ghost": 2.0}},
	"Ancestors": {"noun": ["Grandfathers", "Ancestral Tablet", "Old Name"], "animal": "crane", "colour": "black", "focus": ["body", "buddha"], "build": ["ancestor_hall", "cemetery"], "site": "valley", "bless": "fortune", "trait": {"piety": 0.15}},
	"Graves": {"noun": ["Grave Mound", "Bone Hill", "Long Sleep"], "animal": "crow", "colour": "grey", "focus": ["bones", "body"], "build": ["cemetery", "ossuary"], "site": "cliff", "bless": "mood", "event": {"ghost": 1.0}},
	"Judgment of the Dead": {"noun": ["Black Ledger", "Ten Courts", "Weighed Heart"], "animal": "owl", "colour": "black", "focus": ["mirror", "body"], "build": ["discipline_hall", "ancestor_hall"], "site": "cliff", "bless": "fortune", "trait": {"honesty": 0.15}},
	"Rebirth": {"noun": ["Second Life", "Turning Wheel", "Spring After"], "animal": "snake", "colour": "red", "focus": ["lamp", "tree"], "build": ["pond"], "site": "riverside", "bless": "health"},
	"War": {"noun": ["Red Banner", "Ten Thousand Spears", "Burning Camp"], "animal": "tiger", "colour": "red", "focus": ["sword", "bones"], "build": ["armoury", "watch_post", "big_training_yard", "discipline_hall"], "site": "peak", "bless": "combat", "trait": {"courage": 0.15, "pride": 0.1}, "event": {"raid": 1.0}},
	"Swords": {"noun": ["Unsheathed Blade", "Sword Too Long", "Iron Edge"], "animal": "crane", "colour": "silver", "focus": ["sword"], "build": ["armoury", "big_training_yard"], "site": "peak", "bless": "combat", "trait": {"pride": 0.1, "courage": 0.1}, "event": {"duel": 1.5}},
	"Courage": {"noun": ["Unbent Back", "Held Bridge", "Lion Heart"], "animal": "tiger", "colour": "red", "focus": ["sword", "bones"], "build": ["big_training_yard"], "site": "peak", "bless": "combat", "trait": {"courage": 0.2}},
	"Victory": {"noun": ["Last Charge", "Raised Banner", "Won Field"], "animal": "horse", "colour": "gold", "focus": ["sword", "buddha"], "build": ["big_training_yard", "armoury"], "site": "valley", "bless": "combat", "trait": {"pride": 0.15}},
	"Protection": {"noun": ["Closed Gate", "Shield Wall", "Watchful Eye"], "animal": "ox", "colour": "vermilion", "focus": ["bell", "buddha"], "build": ["watch_post", "discipline_hall"], "site": "peak", "bless": "health", "feng_shui": 0.3},
	"Vengeance": {"noun": ["Unpaid Debt", "Red Hand", "Long Memory"], "animal": "snake", "colour": "black", "focus": ["sword", "mirror"], "build": ["armoury", "discipline_hall"], "site": "cliff", "bless": "combat", "trait": {"temper": 0.15}, "event": {"feud": 1.0}},
	"Smithing": {"noun": ["Black Anvil", "Bellows", "Thousand Folds"], "animal": "ox", "colour": "black", "focus": ["sword", "lamp"], "build": ["forge_court", "armoury"], "site": "cliff", "bless": "energy", "trait": {"diligence": 0.1}},
	"Fire": {"noun": ["Ever-Burning Lamp", "Red Ember", "Kiln"], "animal": "rooster", "colour": "vermilion", "focus": ["lamp"], "build": ["alchemy_chamber", "forge_court"], "site": "cliff", "bless": "energy", "event": {"fire": 1.5}},
	"the Hearth": {"noun": ["Kitchen God", "Warm Stove", "Rice Pot"], "animal": "rooster", "colour": "ochre", "focus": ["lamp", "buddha"], "build": ["granary", "guest_house"], "site": "valley", "bless": "mood", "trait": {"kindness": 0.1}},
	"Building": {"noun": ["Straight Beam", "Mason's Line", "Raised Roof"], "animal": "ox", "colour": "ochre", "focus": ["buddha", "bell"], "build": ["works_yard"], "site": "valley", "bless": "energy", "feng_shui": 0.25},
	"Alchemy": {"noun": ["Golden Pill", "Furnace of Eight Trigrams", "Quicksilver"], "animal": "snake", "colour": "gold", "focus": ["lamp", "pearl"], "build": ["alchemy_chamber", "herb_garden"], "site": "cliff", "bless": "energy", "trait": {"curiosity": 0.15}, "event": {"fire": 0.5}},
	"Trade": {"noun": ["Full Purse", "Abacus", "Long Road"], "animal": "monkey", "colour": "gold", "focus": ["pearl", "buddha"], "build": ["guest_house", "gate_office", "granary"], "site": "riverside", "bless": "fortune", "trait": {"greed": 0.1}, "event": {"pilgrims": 1.0}},
	"Wisdom": {"noun": ["Open Book", "Old Sage", "Clear Mirror"], "animal": "owl", "colour": "indigo", "focus": ["body", "mirror", "buddha"], "build": ["scripture_pavilion"], "site": "peak", "bless": "fortune", "trait": {"curiosity": 0.15}},
	"Scholarship": {"noun": ["Ten Thousand Scrolls", "Inkstone", "Brush That Never Dry"], "animal": "crane", "colour": "indigo", "focus": ["body", "star"], "build": ["scripture_pavilion"], "site": "valley", "bless": "fortune", "trait": {"curiosity": 0.15, "diligence": 0.05}},
	"Music": {"noun": ["Hollow Bell", "Seven Strings", "Night Flute"], "animal": "magpie", "colour": "jade", "focus": ["bell"], "build": ["bell_tower", "drum_tower", "performance_terrace"], "site": "riverside", "bless": "mood", "trait": {"sociability": 0.1}},
	"Dreams": {"noun": ["Butterfly Dream", "Long Night", "Pillow"], "animal": "dragonfly", "colour": "violet", "focus": ["pearl", "mirror"], "build": ["meditation_cells"], "site": "peak", "bless": "mood", "event": {"omen": 0.8}},
	"Meditation": {"noun": ["Empty Mind", "Still Water", "Single Breath"], "animal": "tortoise", "colour": "grey", "focus": ["buddha", "body"], "build": ["meditation_cells"], "site": "peak", "bless": "mood", "trait": {"temper": -0.15, "piety": 0.1}},
	"Fate": {"noun": ["Red Thread", "Written Day", "Turning Stick"], "animal": "crow", "colour": "red", "focus": ["star", "mirror"], "build": ["star_terrace"], "site": "peak", "bless": "fortune", "event": {"omen": 1.0}},
	"Luck": {"noun": ["Lucky Coin", "Three-Legged Toad", "Falling Dice"], "animal": "toad", "colour": "gold", "focus": ["pearl", "buddha"], "build": ["guest_house"], "site": "riverside", "bless": "fortune", "fortune_width": 0.5},
	"Law": {"noun": ["Iron Rule", "Magistrate's Seal", "Straight Line"], "animal": "ox", "colour": "black", "focus": ["body", "mirror"], "build": ["discipline_hall"], "site": "valley", "bless": "fortune", "trait": {"honesty": 0.1}},
	"Family": {"noun": ["Many Grandchildren", "Shared Table", "Red Door"], "animal": "magpie", "colour": "red", "focus": ["buddha", "tree"], "build": ["ancestor_hall", "guest_house"], "site": "valley", "bless": "mood", "event": {"letters": 1.0}},
	"Love": {"noun": ["Red Thread", "Magpie Bridge", "Two Lanterns"], "animal": "magpie", "colour": "red", "focus": ["pearl", "tree"], "build": ["pond", "performance_terrace"], "site": "riverside", "bless": "mood", "trait": {"kindness": 0.1}},
	"Hospitality": {"noun": ["Open Door", "Extra Bowl", "Warm Tea"], "animal": "magpie", "colour": "vermilion", "focus": ["lamp", "buddha"], "build": ["guest_house", "gate_office"], "site": "riverside", "bless": "mood", "trait": {"sociability": 0.15}},
	"Oaths": {"noun": ["Sworn Word", "Cut Finger", "Peach Garden"], "animal": "tiger", "colour": "red", "focus": ["sword", "bell"], "build": ["discipline_hall"], "site": "peak", "bless": "combat", "trait": {"honesty": 0.15}},
	"Travellers": {"noun": ["Long Road", "Lost Traveller", "Lantern at the Crossroads"], "animal": "horse", "colour": "ochre", "focus": ["lamp", "star"], "build": ["guest_house", "gate_office"], "site": "riverside", "bless": "energy", "event": {"pilgrims": 1.5}},
	"Mischief": {"noun": ["Hidden Shoe", "Laughing Fox", "Upside-Down Bowl"], "animal": "fox", "colour": "violet", "focus": ["mirror", "pearl"], "build": ["performance_terrace"], "site": "valley", "bless": "mood", "trait": {"honesty": -0.15, "sociability": 0.1}, "event": {"prank": 1.5}},
	"Secrets": {"noun": ["Closed Mouth", "Sealed Letter", "Back Door"], "animal": "bat", "colour": "violet", "focus": ["mirror", "lamp"], "build": ["meditation_cells"], "site": "cliff", "bless": "fortune", "event": {"secret_passage": 1.0}},
}

const HONORIFICS := ["Lady", "Lord", "Grandfather", "Grandmother", "Old Mother", "Young Master", "Venerable",
	"Elder Sister", "Uncle", "Little Brother", "Auntie", "Duke", "Immortal", "Holy Mother", "General"]
const VERBS := ["Is Weep", "Holding", "Is Sing", "Is Forget", "Swallow", "Is Count", "Walking On", "Guarding",
	"Is Laugh At", "Bite", "Is Sleep In", "Remember", "Carry", "Is Wait For"]
const ORDINALS := ["First", "Second", "Third", "Fifth", "Seventh", "Ninth", "Hundredth", "Last"]
const ADJS := ["Never-Closing", "Too Much", "Very Patient", "Broken", "Hungry", "Unfinished", "Sideways",
	"Golden", "Crying", "Silent", "Iron", "Smiling", "Lonely", "Ten Thousand"]
const SYL_A := ["Qan", "Mo", "Lu", "Shen", "Hai", "Xu", "Tai", "Yao", "Bai", "Zhu", "Ling", "Kun", "Fu",
	"Wei", "Ao", "Pan", "Gu", "Heng", "Ru", "Sha", "Tuo", "Yin", "Jiao", "Ming", "Nuo", "Que", "Dao", "Rong"]
const SYL_B := ["mo", "lin", "shu", "ya", "tan", "gu", "wen", "lo", "hu", "ji", "qi", "zhen", "ran", "po",
	"xian", "dou", "yue", "lan", "she", "ku"]
const MORTAL_DEEDS := [
	"was a bell-ringer who rang all night to warn a village of a flood and died at the rope",
	"was a ferry-woman who carried a hundred people across the burning river and did not come back",
	"was a scholar who refused a corrupt emperor and was walled into his own library",
	"was a cook who fed a starving army with one pot for nine days",
	"was a swordsman who held a mountain pass alone until the snow buried him",
	"was a midwife who walked into a plague village and came out with every baby alive",
	"was a gatekeeper who would not open the gate for the bandit king, even after they took his eyes",
	"was a beggar boy who gave his last bun to a fox, and the fox was a god",
	"was a magistrate who judged his own son guilty",
	"was a mason who built the temple's first wall and was buried standing inside it",
	"was a girl who sang so long at her mother's grave that the willow learned the song",
	"was a herbalist who tasted every plant on the mountain, the last one too",
]

const GROUP_DEFAULT := {
	"sky": {"bless": "fortune", "site": "peak", "colour": "blue-green", "animal": "crane"},
	"earth": {"bless": "health", "site": "valley", "colour": "ochre", "animal": "tortoise"},
	"life": {"bless": "health", "site": "valley", "colour": "jade", "animal": "deer"},
	"death": {"bless": "mood", "site": "cliff", "colour": "black", "animal": "crow"},
	"war": {"bless": "combat", "site": "peak", "colour": "red", "animal": "tiger"},
	"craft": {"bless": "energy", "site": "valley", "colour": "ochre", "animal": "ox"},
	"mind": {"bless": "fortune", "site": "peak", "colour": "indigo", "animal": "owl"},
	"order": {"bless": "mood", "site": "valley", "colour": "red", "animal": "magpie"},
}


# ---------------------------------------------------------------- public

static func all_domains() -> Array:
	var out: Array = []
	for g in GROUPS.keys():
		out.append_array(GROUPS[g])
	return out


static func group_of(domain: String) -> String:
	for g in GROUPS.keys():
		if GROUPS[g].has(domain):
			return g
	return "order"


## A field of a domain's flavour, falling back to its group's default.
static func dfield(domain: String, key: String, fallback = null):
	var d: Dictionary = DOMAIN.get(domain, {})
	if d.has(key):
		return d[key]
	var gd: Dictionary = GROUP_DEFAULT.get(group_of(domain), {})
	return gd.get(key, fallback)


static func generate(world_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 7919 + 17
	var gods: Array = []
	var used_names := {}
	for i in GOD_COUNT:
		gods.append(_make_god(rng, i, used_names))
	# Every pantheon has a lesser household spirit of the hearth (systems-map.md §30c).
	var has_hearth := false
	for g in gods:
		if g["domains"][0] == "the Hearth":
			has_hearth = true
	if not has_hearth:
		var g: Dictionary = gods[GOD_COUNT - 1]
		g["domains"] = ["the Hearth", "Family"]
		g["rank"] = "Local Spirit"
		g["title"] = _make_title(rng, g["domains"], g["rank"])
		g["holy_days"] = _make_holy_days(rng, g)
	for g in gods:
		if g["domains"][0] == "the Hearth":
			g["hearth_spirit"] = true
			break
	_make_relations(rng, gods)
	for g in gods:
		g["myths"] = _make_myths(rng, g, gods)
	return gods


## Summed weights from a god's domains: the major domain counts double.
## The temple generator, the cast generator and the event system all read from this.
static func temple_weights(god: Dictionary) -> Dictionary:
	var w := {"site": {}, "build": {}, "focus": {}, "bless": {}, "trait": {}, "event": {}, "colour": {}, "feng_shui": 0.0, "fortune_width": 0.0}
	var doms: Array = god["domains"]
	for i in doms.size():
		var dom: String = doms[i]
		var k := 2.0 if i == 0 else 1.0
		_addw(w["site"], dfield(dom, "site", "valley"), k)
		_addw(w["bless"], dfield(dom, "bless", "fortune"), k)
		_addw(w["colour"], dfield(dom, "colour", "red"), k)
		for b in dfield(dom, "build", []):
			_addw(w["build"], b, k)
		var foci: Array = dfield(dom, "focus", ["buddha"])
		for j in foci.size():
			_addw(w["focus"], foci[j], k * (1.0 if j == 0 else 0.6))
		var tr: Dictionary = dfield(dom, "trait", {})
		for t in tr.keys():
			_addw(w["trait"], t, float(tr[t]) * k * 0.5)
		var ev: Dictionary = dfield(dom, "event", {})
		for e in ev.keys():
			_addw(w["event"], e, float(ev[e]) * k * 0.5)
		w["feng_shui"] += float(dfield(dom, "feng_shui", 0.0)) * k * 0.5
		w["fortune_width"] += float(dfield(dom, "fortune_width", 0.0)) * k * 0.5
	match god["form"]:
		"human":
			_addw(w["focus"], "buddha", 1.0)
		"object":
			_addw(w["focus"], "mirror", 0.4)
			_addw(w["focus"], "bell", 0.4)
		"beast":
			_addw(w["focus"], "bones", 0.6)
	return w


## Pick a key from a {key: weight} dictionary.
static func pick_weighted(rng: RandomNumberGenerator, weights: Dictionary, fallback = null):
	var total := 0.0
	for k in weights.keys():
		total += maxf(0.0, float(weights[k]))
	if total <= 0.0:
		return fallback
	var r := rng.randf() * total
	for k in weights.keys():
		r -= maxf(0.0, float(weights[k]))
		if r <= 0.0:
			return k
	return weights.keys()[0]


static func describe(god: Dictionary) -> String:
	var s := "%s, %s\n" % [god["name"], god["title"]]
	s += "%s. Domains: %s (major), %s.\n" % [god["rank"], god["domains"][0], ", ".join(god["domains"].slice(1)) if god["domains"].size() > 1 else "none"]
	s += "Form: %s. Temperament: %s.\n" % [god["form_desc"], god["temperament"]]
	s += "Pleased by %s. Offended by %s.\n" % [" and ".join(god["virtues"]), ", ".join(god["taboos"].map(func(t): return t["text"]))]
	s += "Offerings: %s. Sacred: the %s, %s, the number %d, %s, %s, %s.\n" % [", ".join(god["offerings"]), god["sacred"]["animal"], god["sacred"]["colour"], god["sacred"]["number"], god["sacred"]["plant"], god["sacred"]["season"], god["sacred"]["time"]]
	for h in god["holy_days"]:
		s += "Holy day: %s (day %d of the Season): %s\n" % [h["name"], h["day"], h["rite"]]
	for r in god.get("relations", []):
		s += "%s: %s\n" % [r["kind"].capitalize(), r["name"]]
	for m in god.get("myths", []):
		s += "Myth: %s\n" % m
	return s


# ---------------------------------------------------------------- building a god

static func _make_god(rng: RandomNumberGenerator, id: int, used_names: Dictionary) -> Dictionary:
	var rank: String = RANKS[_pick_index(rng, RANK_WEIGHTS)]
	var domains := _pick_domains(rng, rank)
	var form: String = FORMS[_pick_index(rng, [5.0, 2.5, 1.5, 1.0] if rank != "Deified Mortal" else [1.0, 0.0, 0.0, 0.0])]
	var name := _make_name(rng, used_names)
	var g := {
		"id": id,
		"name": name,
		"rank": rank,
		"domains": domains,
		"form": form,
		"temperament": TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)],
		"virtues": _pick_n(rng, VIRTUES, rng.randi_range(1, 3)),
		"taboos": _pick_taboos(rng, domains),
		"offerings": _pick_n(rng, OFFERINGS, rng.randi_range(2, 3)),
		"sacred": {
			"animal": dfield(domains[0], "animal", "crane") if rng.randf() < 0.65 else ANIMALS[rng.randi_range(0, ANIMALS.size() - 1)],
			"colour": dfield(domains[0], "colour", "red") if rng.randf() < 0.7 else COLOURS[rng.randi_range(0, COLOURS.size() - 1)],
			"number": [3, 5, 7, 8, 9, 12, 81, 108][rng.randi_range(0, 7)],
			"plant": PLANTS[rng.randi_range(0, PLANTS.size() - 1)],
			"season": SEASONS[rng.randi_range(0, 3)],
			"time": TIMES[rng.randi_range(0, TIMES.size() - 1)],
		},
		"relations": [],
		"myths": [],
		"mortal_life": "",
	}
	if rank == "Deified Mortal":
		g["mortal_life"] = MORTAL_DEEDS[rng.randi_range(0, MORTAL_DEEDS.size() - 1)]
	g["title"] = _make_title(rng, domains, rank)
	g["form_desc"] = _form_desc(rng, g)
	g["holy_days"] = _make_holy_days(rng, g)
	return g


static func _pick_domains(rng: RandomNumberGenerator, rank: String) -> Array:
	var all := all_domains()
	var n := 2
	var r := rng.randf()
	if rank == "Great God":
		n = 3 if r < 0.6 else 4
	elif rank == "Local Spirit":
		n = 2 if r < 0.8 else 3
	else:
		n = 2 if r < 0.55 else (3 if r < 0.9 else 4)
	var out: Array = [all[rng.randi_range(0, all.size() - 1)]]
	var guard := 0
	while out.size() < n and guard < 50:
		guard += 1
		var cand: String
		# Prefer a domain linked to one we already have; now and then allow anything (even a clash).
		if rng.randf() < 0.75:
			var base: String = out[rng.randi_range(0, out.size() - 1)]
			var links: Array = LINKS.get(base, [])
			if links.is_empty():
				continue
			cand = links[rng.randi_range(0, links.size() - 1)]
		else:
			cand = all[rng.randi_range(0, all.size() - 1)]
			if _clashes_with(cand, out) and rng.randf() < 0.7:
				continue
		if not out.has(cand):
			out.append(cand)
	return out


static func _clashes_with(dom: String, doms: Array) -> bool:
	for c in CLASHES:
		if (c[0] == dom and doms.has(c[1])) or (c[1] == dom and doms.has(c[0])):
			return true
	return false


static func _pick_taboos(rng: RandomNumberGenerator, domains: Array) -> Array:
	var pool := TABOOS.duplicate()
	var out: Array = []
	# Domain-flavoured first picks.
	var pref := {"Animals": "kill_animals", "Harvest": "wasting_rice", "Protection": "sleeping_on_watch", "Music": "silence_in_rites",
		"Oaths": "breaking_oaths", "Law": "lying", "Fire": "fire_at_night", "Ghosts": "whistling", "Death": "white_clothes",
		"Hospitality": "turning_away_guests", "Trade": "counting_coins", "Swords": "drawn_blade", "Secrets": "speaking_name",
		"Meditation": "wine", "Ancestors": "back_to_shrine", "Healing": "meat"}
	for d in domains:
		if pref.has(d) and rng.randf() < 0.7:
			for t in pool:
				if t["id"] == pref[d]:
					out.append(t)
					pool.erase(t)
					break
	var want := rng.randi_range(1, 3)
	while out.size() < want and not pool.is_empty():
		var j := rng.randi_range(0, pool.size() - 1)
		out.append(pool[j])
		pool.remove_at(j)
	return out


static func _make_name(rng: RandomNumberGenerator, used: Dictionary) -> String:
	for _i in 200:
		var n: String = SYL_A[rng.randi_range(0, SYL_A.size() - 1)]
		if rng.randf() < 0.8:
			n += "-" + SYL_B[rng.randi_range(0, SYL_B.size() - 1)].capitalize()
		if not used.has(n):
			used[n] = true
			return n
	return "Nameless-%d" % rng.randi_range(100, 999)


static func _make_title(rng: RandomNumberGenerator, domains: Array, rank: String) -> String:
	var nouns: Array = dfield(domains[0], "noun", ["Mountain"])
	var noun: String = nouns[rng.randi_range(0, nouns.size() - 1)]
	var minor_nouns: Array = dfield(domains[domains.size() - 1], "noun", ["Mountain"])
	var noun2: String = minor_nouns[rng.randi_range(0, minor_nouns.size() - 1)]
	var hon: String = HONORIFICS[rng.randi_range(0, HONORIFICS.size() - 1)]
	if rank == "Deified Mortal" and rng.randf() < 0.5:
		hon = ["Grandfather", "Grandmother", "Old Mother", "Uncle", "Auntie", "Little Brother"][rng.randi_range(0, 5)]
	match rng.randi_range(0, 5):
		0:
			return "%s Who %s the %s %s" % [hon, VERBS[rng.randi_range(0, VERBS.size() - 1)], ORDINALS[rng.randi_range(0, ORDINALS.size() - 1)], _strip_ordinal(noun)]
		1:
			return "%s of the %s %s" % [hon, ADJS[rng.randi_range(0, ADJS.size() - 1)], noun]
		2:
			return "%s %s" % [noun, hon]
		3:
			return "%s Who %s %s" % [hon, VERBS[rng.randi_range(0, VERBS.size() - 1)], noun2]
		4:
			return "%s of %s and %s" % [hon, noun, noun2] if noun != noun2 else "%s of %s" % [hon, noun]
		_:
			return "The %s %s Who Is Not Forget" % [ADJS[rng.randi_range(0, ADJS.size() - 1)], hon]


static func _strip_ordinal(noun: String) -> String:
	for o in ORDINALS:
		if noun.begins_with(o + " "):
			return noun.substr(o.length() + 1)
	return noun


static func _form_desc(rng: RandomNumberGenerator, g: Dictionary) -> String:
	var dom: String = g["domains"][0]
	match g["form"]:
		"human":
			var looks := ["an old man with a very long beard", "a stern woman in armour", "a smiling fat child", "a thin scholar holding a brush",
				"a tall figure with a red face", "a grandmother with a basket", "a young general with three eyes", "a weeping lady in blue"]
			return "human-like: %s" % looks[rng.randi_range(0, looks.size() - 1)]
		"beast":
			return "beast: a great %s (built by the beast method, great-beasts.md)" % g["sacred"]["animal"]
		"object":
			var objs := {"Thunder": "a bronze drum", "Music": "a cracked bell", "Mountains": "a mountain", "Swords": "a sword with no hilt",
				"Wisdom": "a mirror", "Fire": "a lamp", "Rivers": "a stone in the river", "Stars": "a black stone that fell from the sky"}
			return "object: %s" % objs.get(dom, ["a mirror", "a stone", "a bowl", "a lantern"][rng.randi_range(0, 3)])
		_:
			var abs := ["a light that moves against the wind", "a voice from the well", "a smell of plum blossom", "a cold spot in the hall"]
			return "abstract: %s" % abs[rng.randi_range(0, abs.size() - 1)]


static func _make_holy_days(rng: RandomNumberGenerator, g: Dictionary) -> Array:
	var out: Array = []
	var n := 1 if g["rank"] == "Local Spirit" else rng.randi_range(1, 3)
	var dom: String = g["domains"][0]
	var rites := {
		"Moon": "night rites under the full moon", "Music": "a night of bells and drums, the whole temple ringing in turns",
		"Death": "the hall is hung in white and everyone fasts", "Ancestors": "tablets are washed and fed",
		"War": "a tournament in the training yard", "Swords": "blades are polished and shown to the god",
		"Harvest": "the first rice is cooked for the god", "Fire": "a great bonfire that must not go out",
		"Rivers": "lanterns are floated on the water", "Rain": "a dragon dance to call the rain",
		"Ghosts": "empty seats are left at every table", "Mischief": "everyone swaps sandals and nobody may complain",
		"Love": "red threads are tied in the trees", "Scholarship": "scrolls are sunned and read aloud",
		"Healing": "the sick are carried to the shrine", "Hospitality": "every traveller eats for free",
		"Stars": "a night vigil reading the sky", "Luck": "coins are thrown into the well",
	}
	var names := ["Feast of the %s", "Night of the %s", "Day of the %s", "Vigil of the %s"]
	for i in n:
		var day := rng.randi_range(2, 28)
		var hd_dom: String = dom if i == 0 else g["domains"][rng.randi_range(0, g["domains"].size() - 1)]
		var hd_nouns: Array = dfield(hd_dom, "noun", ["God"])
		var noun: String = _strip_ordinal(hd_nouns[rng.randi_range(0, hd_nouns.size() - 1)])
		var rite: String = rites.get(hd_dom, "incense, a procession and %s offered at the altar" % g["offerings"][0])
		out.append({"name": names[rng.randi_range(0, names.size() - 1)] % noun, "day": day, "rite": rite, "god": g["id"]})
	if g["rank"] == "Deified Mortal":
		out[0]["name"] = "Night of %s's Death" % g["name"]
		out[0]["rite"] = "a vigil retelling how %s %s" % [g["name"], g["mortal_life"].replace("was a", "once was a")]
	return out


static func _make_relations(rng: RandomNumberGenerator, gods: Array) -> void:
	var kinds := ["rival", "spouse", "sibling", "parent", "old enemy"]
	for g in gods:
		var want: int = rng.randi_range(1, 3) - (g["relations"] as Array).size()
		for _i in maxi(0, want):
			var other: Dictionary = gods[rng.randi_range(0, gods.size() - 1)]
			if other["id"] == g["id"] or _related(g, other):
				continue
			var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
			# Clashing domains make rivals and enemies; linked ones make spouses and siblings.
			var clash := false
			var link := false
			for a in g["domains"]:
				if _clashes_with(a, other["domains"]):
					clash = true
				for b in other["domains"]:
					if LINKS.get(a, []).has(b):
						link = true
			if clash:
				kind = "rival" if rng.randf() < 0.5 else "old enemy"
			elif link and rng.randf() < 0.5:
				kind = "spouse" if rng.randf() < 0.5 else "sibling"
			var back := kind
			if kind == "parent":
				back = "child"
			g["relations"].append({"kind": kind, "god": other["id"], "name": other["name"]})
			other["relations"].append({"kind": back, "god": g["id"], "name": g["name"]})


static func _related(a: Dictionary, b: Dictionary) -> bool:
	for r in a["relations"]:
		if r["god"] == b["id"]:
			return true
	return false


static func _make_myths(rng: RandomNumberGenerator, g: Dictionary, gods: Array) -> Array:
	var out: Array = []
	var dom: String = g["domains"][0]
	var nouns: Array = dfield(dom, "noun", ["Mountain"])
	if g["rank"] == "Deified Mortal":
		out.append("Before %s was a god, they %s. The people built a shrine where they fell, and the shrine began to answer." % [g["name"], g["mortal_life"]])
	else:
		var rises := [
			"%s was born from the %s when the world was still soft, and was hungry from the first day.",
			"%s was a servant in the court of Heaven who stole the %s and was thrown down the mountain, still holding it.",
			"%s was the last one awake when the %s fell silent, and has refused to sleep since.",
			"%s won the %s in a game of go against the Jade Emperor, who has been asking for a rematch for nine thousand years.",
		]
		out.append(rises[rng.randi_range(0, rises.size() - 1)] % [g["name"], _strip_ordinal(nouns[0]).to_lower()])
	for r in g["relations"]:
		if out.size() >= 3:
			break
		match r["kind"]:
			"rival", "old enemy":
				var why := ["over a stolen peach", "over who first named the rain", "because of a broken engagement", "over the colour of the sky", "over a game of dice that is still not finished"]
				out.append("%s and %s quarrelled %s. Their temples still do not exchange greetings." % [g["name"], r["name"], why[rng.randi_range(0, why.size() - 1)]])
			"spouse":
				out.append("%s married %s on the %s night. They meet once a year and argue the rest of it." % [g["name"], r["name"], ["third", "seventh", "ninth"][rng.randi_range(0, 2)]])
			"sibling":
				out.append("%s and %s were hatched from the same egg. Only one of them admits it." % [g["name"], r["name"]])
			"child":
				out.append("%s ran away from %s's palace to live with mortals. They have not spoken since." % [g["name"], r["name"]])
	if out.size() < 2:
		var weep := ["%s weeps every %s, and nobody is brave enough to ask why.", "%s once turned away an army with only a %s. People still argue which one."]
		out.append(weep[rng.randi_range(0, 1)] % [g["name"], g["sacred"]["season"] if rng.randf() < 0.5 else g["sacred"]["animal"]])
	return out


# ---------------------------------------------------------------- helpers

static func _addw(d: Dictionary, k, v: float) -> void:
	d[k] = float(d.get(k, 0.0)) + v


static func _pick_index(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0:
			return i
	return weights.size() - 1


static func _pick_n(rng: RandomNumberGenerator, from: Array, n: int) -> Array:
	var pool := from.duplicate()
	var out: Array = []
	for _i in mini(n, pool.size()):
		var j := rng.randi_range(0, pool.size() - 1)
		out.append(pool[j])
		pool.remove_at(j)
	return out

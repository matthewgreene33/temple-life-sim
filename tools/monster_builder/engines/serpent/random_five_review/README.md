# Five uncurated random Serpents
All five are the first draw of RNG seed 7575763002578027369. All 8 heads, 2 necks, 20 eye styles, 31 body materials, optional marks, all stripe/spot/belly patterns, all 5 body accessory states and 8 tail states were eligible. Random material overrides are independent; inherited overrides are also eligible. The exact game-look dictionaries are saved in random_looks.json and snake_01.json through snake_05.json. Labels are descriptive names added after rolling. No head or material was rerolled to force variety; 3 hooded necks, 2 plain necks, 2 blunt, 2 cobra, 1 viper, and no supernatural head happened to be drawn. This is not a curated diversity sample. Independent pattern material overrides still use their palette, not every full surface effect.

Actual images, maps and metadata are in raw. All ten static idle renders are within the atlas cell and structurally contain exactly two eyes. No new animated all-pose visual review is implied. Reproduce:
    python random_five_review/generate.py --seed 7575763002578027369 --count 5
    python random_five_review/make_previews.py
This separate review generator does not modify the Godot runtime or its loot randomization. No GitHub push requested.

# Instrument sound fonts

Each file here is the sound font of one instrument, named by its id in `scripts/music/instruments.gd`.
The game uses a font from `user://soundfonts/<id>.sf2` first (drop your own in to replace one),
then the one here, and if neither exists, the voice built in code (`instrument_synth.gd`).

There are no freely licensed SoundFonts of real Chinese instruments that can be redistributed, so
these are the nearest instruments from **GeneralUser GS v2.0.3** by S. Christian Collins
(<https://www.schristiancollins.com/generaluser>), each cut down to its one preset.
Its license (`GeneralUser-GS-LICENSE.txt`) allows use in software projects, with or without changes.

| Instrument | Font here | GeneralUser GS preset |
|---|---|---|
| dizi 笛子 | dizi.sf2 | 73 Flute |
| xiao 箫 | xiao.sf2 | 77 Shakuhachi (also an end-blown bamboo flute) |
| erhu 二胡 | erhu.sf2 | 110 Fiddle |
| pipa 琵琶 | pipa.sf2 | 106 Shamisen |
| ruan 阮 | ruan.sf2 | 24 Nylon Guitar |
| suona 唢呐 | suona.sf2 | 111 Shenai (a shawm, like the suona) |
| sheng 笙 | sheng.sf2 | 20 Reed Organ (free reeds, like the sheng) |
| wooden fish 木鱼 | muyu.sf2 | 115 Wood Block |
| guzheng 古筝 | guzheng.sf2 | 107 Koto (the koto descends from the guzheng) |
| yangqin 扬琴 | yangqin.sf2 | 15 Dulcimer (the yangqin is a hammered dulcimer) |
| bianzhong 编钟 | bianzhong.sf2 | 14 Tubular Bells |
| hall drum 堂鼓 | tanggu.sf2 | 116 Taiko Drum |

The guqin, bangu and gong keep their built-in voices: nothing in the bank is close enough.

Exported builds must include these files: add `assets/soundfonts/*.sf2` to the export preset's
"Filters to export non-resource files" (`include_filter`).

`tools/extract_sf2_preset.py` is the script that cut them out:
`python3 tools/extract_sf2_preset.py GeneralUser-GS.sf2 0 107 guzheng.sf2 Koto`.

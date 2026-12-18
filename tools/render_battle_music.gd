extends SceneTree
## Mixes the battle music loops into assets/generated/music/battle_*.wav with the game's own
## composer (MusicGen, "battle" mood) and soundfont instruments.
##   godot --headless --path . -s res://tools/render_battle_music.gd

const Gen = preload("res://scripts/music/music_gen.gd")
const Render = preload("res://scripts/music/offline_render.gd")

const SEEDS := [11, 23, 47]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/generated/music"))
	for i in SEEDS.size():
		var s = Gen.compose(SEEDS[i], {"mood": "battle", "beats_min": 96.0})
		var players := [
			{"inst": "dizi", "parts": [0], "skill": 0.95},
			{"inst": "pipa", "parts": [0], "skill": 0.95},
			{"inst": "erhu", "parts": [1], "skill": 0.9},
			{"inst": "ruan", "parts": [2], "skill": 0.9},
			{"inst": "tanggu", "parts": [4], "skill": 1.0},
			{"inst": "bangu", "parts": [4], "skill": 1.0},
			{"inst": "luo", "parts": [4], "skill": 1.0},
		]
		var pcm := Render.render(s, players, float(s.length) + 3.0)
		# fold the ring-out back onto the start so the loop doesn't click
		var n := int(float(s.length) * Render.RATE)
		var tail := pcm.size() - n
		for k in tail:
			if k < n:
				pcm[k] += pcm[n + k]
		pcm.resize(n)
		var path := "res://assets/generated/music/battle_%d.wav" % (i + 1)
		Render.save_wav(pcm, ProjectSettings.globalize_path(path))
		print("%s  %s  %d bpm  %.1fs" % [path, s.title, int(s.bpm), float(n) / Render.RATE])
	quit()

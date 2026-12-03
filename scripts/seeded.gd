class_name Seeded
## Randomness that replays: Array.shuffle() and pick_random() use Godot's global generator, which
## breaks same-seed Seasons, so every shuffle goes through the Season's own generator here.


static func shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp

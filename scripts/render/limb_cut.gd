extends RefCounted
## Which limbs a disciple has lost, for the sprite shaders: the mask that marks each limb on a
## body's sheets (assets/tools/build_limb_masks.py) and the switch for the lost ones.

const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const ORDER := ["arm_l", "arm_r", "leg_l", "leg_r"]

static var _masks := {}


static func of(who) -> Vector4:
	var lost = who.get("lost") if who != null else null
	var cut := Vector4.ZERO
	if lost is Dictionary:
		for i in ORDER.size():
			if lost.has(ORDER[i]):
				cut[i] = 1.0
	return cut


## The mask beside the sheets in dir (a body folder or its attacks folder), or null.
static func mask(dir: String) -> Texture2D:
	if not _masks.has(dir):
		_masks[dir] = SpriteSheet._load_tex(dir.path_join("limb_mask.png"))
	return _masks[dir]

extends Node2D
## Reusable FE candle effect: looping flame overlay from the manifest
## (`HudSkin.candle_flame_slot`, default `vfx_candle_flicker`) at each wick,
## plus a tiny flickering PointLight2D. The sprite is unshaded so it stays
## visible in the dark. Start-frame is offset per flame. Falls back to a still
## (or no sprite) when the slot is missing. Lead places the candelabra body.

const META := &"fe_candle_fx"
const UNSHADED := "shader_type canvas_item;\nrender_mode unshaded;\n"
## Wick offsets from a bottom-centre host pivot for the 32x64 3-candle prop.
const CANDELABRA_WICKS: Array[Vector2] = [Vector2(-10, -49), Vector2(0, -54), Vector2(9, -49)]

var skin: HudSkin
var flame: AnimatedSprite2D
var light: PointLight2D
var flames: Array[AnimatedSprite2D] = []
var _phase: float = 0.0
var _mat: ShaderMaterial


## Add the flicker component under `host` if one is not already there. Returns it.
static func attach_to(host: Node2D, skin: HudSkin = null) -> Node2D:
	if host == null or not is_instance_valid(host):
		return null
	for c in host.get_children():
		if c is Node2D and c.get_meta(META, false):
			return c
	var fx: Node2D = load("res://scripts/ui/decor_candle.gd").new()
	if skin:
		fx.skin = skin
	fx.name = "FeCandleFx"
	fx.set_meta(META, true)
	host.add_child(fx)
	return fx


func _ready() -> void:
	if skin == null:
		skin = HudSkin.load_default()
	set_meta(META, true)
	_phase = randf() * TAU
	_build_flames()
	_build_light()


func _flame_slot() -> String:
	return skin.candle_flame_slot if skin else "vfx_candle_flicker"


func _unshaded() -> ShaderMaterial:
	if _mat:
		return _mat
	var sh := Shader.new()
	sh.code = UNSHADED
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	return _mat


func _build_flames() -> void:
	var slot := _flame_slot()
	var fr := UiArt.frames(slot)
	var still := UiArt.first_frame(slot) if fr == null else null
	var positions := _wick_positions()
	for i in positions.size():
		var spr := AnimatedSprite2D.new()
		spr.name = "Flame" if i == 0 else "Flame%d" % (i + 1)
		spr.position = positions[i]
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.material = _unshaded()
		if fr:
			spr.sprite_frames = fr
			spr.animation = slot
			spr.offset = AnimLibrary.offset_for(slot)
			var n: int = fr.get_frame_count(slot)
			var host := get_parent()
			var seed_n := (host.get_instance_id() if host else get_instance_id()) + i * 17
			var start := (absi(int(seed_n)) % n) if n > 0 else 0
			spr.play(slot)
			if n > 0:
				spr.set_frame_and_progress(start, 0.0)
		elif still:
			# Missing SpriteFrames but a still exists: show one unlit frame.
			var holder := Sprite2D.new()
			holder.name = spr.name
			holder.texture = still
			holder.position = spr.position
			holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			holder.material = _unshaded()
			if AnimLibrary.has_slot(slot):
				holder.centered = true
				holder.offset = AnimLibrary.offset_for(slot)
			add_child(holder)
			if i == 0:
				# Keep `flame` as an AnimatedSprite2D for tests; leave it empty.
				pass
			continue
		add_child(spr)
		flames.append(spr)
		if i == 0:
			flame = spr


func _build_light() -> void:
	light = PointLight2D.new()
	light.name = "Glow"
	var at := flame.position if flame else (_wick_positions()[0] if not _wick_positions().is_empty() else Vector2(0, -18))
	light.position = at + Vector2(0, 2)
	light.energy = skin.candle_light_energy
	light.color = Color(1.0, 0.78, 0.45, 1)
	light.texture_scale = 0.55
	var blob := UiArt.texture("flashlight_blob")
	if blob:
		light.texture = blob
	light.shadow_enabled = false
	add_child(light)


func _host_slot() -> String:
	var host := get_parent()
	if host == null:
		return ""
	for key in [&"art_slot", &"slot"]:
		if host.has_meta(key):
			return str(host.get_meta(key))
		if key in host:
			return str(host.get(key))
	return ""


func _wick_positions() -> Array[Vector2]:
	if _host_slot() == "prop_candelabra":
		return CANDELABRA_WICKS
	return [Vector2(0, _flame_y())]


func _flame_y() -> float:
	var host := get_parent() as Node2D
	if host:
		for c in host.get_children():
			if c == self:
				continue
			if c is Sprite2D and (c as Sprite2D).texture:
				var spr := c as Sprite2D
				var sz := spr.texture.get_size()
				return spr.position.y - sz.y * 0.45
			if c is AnimatedSprite2D:
				return (c as Node2D).position.y - 12.0
	return -18.0


func _process(delta: float) -> void:
	# The flame art already breathes; only the light energy flickers here.
	_phase += delta * 8.0
	if light and skin:
		light.energy = skin.candle_light_energy * (0.82 + 0.18 * sin(_phase) + 0.06 * sin(_phase * 2.7))

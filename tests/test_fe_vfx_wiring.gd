extends RefCounted
## #64 VFX wiring: candle flicker, beam motes, and footstep/land dust use the
## manifest slots as real frame animations, and fall back when a slot is missing.


func run_all() -> Dictionary:
	var failures: PackedStringArray = []
	var checks := [
		["candle_flame_uses_vfx_candle_flicker_and_animates", test_candle_anim],
		["candelabra_gets_one_flame_per_wick", test_candelabra_wicks],
		["prop_candelabra_binds_by_slot_without_group", test_candelabra_slot],
		["candle_missing_slot_is_safe", test_candle_fallback],
		["curtain_sway_is_unchanged", test_curtain],
		["ambient_motes_use_vfx_motes_and_animate", test_ambient_motes],
		["ambient_motes_fallback_when_slot_missing", test_ambient_fallback],
		["footstep_and_land_spawn_manifest_dust", test_dust_slots],
		["dust_falls_back_to_particles_when_slot_missing", test_dust_fallback],
		["anim_hooks_still_disconnect_on_exit", test_dust_disconnect],
	]
	for c in checks:
		var err: String = c[1].call()
		if not err.is_empty():
			failures.append("%s: %s" % [c[0], err])
	return {"passed": checks.size() - failures.size(), "total": checks.size(), "failures": failures}


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _free(nodes: Array) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			n.free()


func _skin() -> HudSkin:
	return HudSkin.new()


func test_candle_anim() -> String:
	var host := Node2D.new()
	host.name = "Candle"
	host.add_to_group(&"fe_candle")
	var body := Sprite2D.new()
	body.texture = UiArt.texture("flashlight_blob")
	host.add_child(body)
	_root().add_child(host)
	var fx: Node2D = load("res://scripts/ui/decor_candle.gd").attach_to(host, _skin())
	var err := ""
	var flame := host.find_child("Flame", true, false) as AnimatedSprite2D
	if fx == null or flame == null:
		err = "expected a Flame AnimatedSprite2D"
	elif flame.sprite_frames == null or not flame.sprite_frames.has_animation("vfx_candle_flicker"):
		err = "flame should use vfx_candle_flicker SpriteFrames"
	elif flame.sprite_frames.get_frame_count("vfx_candle_flicker") != 6:
		err = "vfx_candle_flicker should have 6 frames, got %d" % flame.sprite_frames.get_frame_count("vfx_candle_flicker")
	elif not is_equal_approx(flame.sprite_frames.get_animation_speed("vfx_candle_flicker"), 8.0):
		err = "vfx_candle_flicker should play at 8 fps, got %s" % flame.sprite_frames.get_animation_speed("vfx_candle_flicker")
	elif not flame.is_playing():
		err = "flame should be playing"
	elif flame.sprite_frames.get_animation_loop("vfx_candle_flicker") != true:
		err = "flame should loop"
	_free([host])
	return err


func test_candelabra_wicks() -> String:
	var host := Node2D.new()
	host.name = "Candelabra"
	host.add_to_group(&"fe_candle")
	host.set_meta(&"art_slot", "prop_candelabra")
	_root().add_child(host)
	load("res://scripts/ui/decor_candle.gd").attach_to(host, _skin())
	var flames: Array = []
	for c in host.find_children("*", "AnimatedSprite2D", true, false):
		if str(c.name).begins_with("Flame"):
			flames.append(c)
	var err := ""
	if flames.size() != 3:
		err = "prop_candelabra should get 3 wick flames, got %d" % flames.size()
	else:
		var frames := {}
		for f in flames:
			if not (f as AnimatedSprite2D).is_playing():
				err = "%s is not playing" % f.name
				break
			frames[(f as AnimatedSprite2D).frame] = true
		if err.is_empty() and frames.size() < 2:
			err = "per-candle start-frame offset should not leave every wick on the same frame"
	_free([host])
	return err


func test_candelabra_slot() -> String:
	# Lead may tag the prop with art_slot only (no fe_candle group yet).
	var host := Node2D.new()
	host.name = "Candelabra"
	host.add_to_group(&"world_objects")
	host.set_meta(&"art_slot", "prop_candelabra")
	_root().add_child(host)
	var dec: Node = load("res://scripts/ui/decor_fx.gd").new()
	dec.skin = _skin()
	_root().add_child(dec)
	var n: int = dec.bind()
	var err := ""
	if n < 1:
		err = "prop_candelabra on world_objects should bind without fe_candle, got %d" % n
	else:
		var flames := host.find_children("*", "AnimatedSprite2D", true, false)
		var count := 0
		for f in flames:
			if str(f.name).begins_with("Flame"):
				count += 1
		if count != 3:
			err = "slot-bound candelabra should get 3 flames, got %d" % count
	_free([dec, host])
	return err


func test_candle_fallback() -> String:
	var host := Node2D.new()
	host.add_to_group(&"fe_candle")
	_root().add_child(host)
	var skin := _skin()
	skin.candle_flame_slot = "no_such_flame_slot"
	load("res://scripts/ui/decor_candle.gd").attach_to(host, skin)
	var err := ""
	var glow := host.find_child("Glow", true, false)
	if glow == null or not (glow is PointLight2D):
		err = "missing slot must still attach the PointLight2D"
	_free([host])
	return err


func test_curtain() -> String:
	var host := Node2D.new()
	host.add_to_group(&"fe_curtain")
	var cloth := Sprite2D.new()
	cloth.name = "Cloth"
	cloth.texture = UiArt.texture("decor_curtain")
	if cloth.texture == null:
		cloth.texture = UiArt.texture("flashlight_blob")
	host.add_child(cloth)
	_root().add_child(host)
	load("res://scripts/ui/decor_curtain.gd").attach_to(host, _skin())
	var err := ""
	if not (cloth.material is ShaderMaterial):
		err = "curtain should still get the sway shader"
	_free([host])
	return err


func test_ambient_motes() -> String:
	var amb: Node2D = load("res://scripts/ui/ambient_overlay.gd").new()
	amb.skin = _skin()
	_root().add_child(amb)
	var err := ""
	if amb.skin.mote_slot != "vfx_motes":
		err = "default mote_slot should be vfx_motes, got %s" % amb.skin.mote_slot
	var sprs: Array = amb._mote_sprites
	if err.is_empty() and sprs.is_empty():
		sprs = amb.find_children("*", "AnimatedSprite2D", true, false)
	if err.is_empty() and sprs.is_empty():
		err = "beam should spawn AnimatedSprite2D motes"
	else:
		var speeds := {}
		var starts := {}
		for s in sprs:
			var spr := s as AnimatedSprite2D
			if spr.sprite_frames == null or not spr.sprite_frames.has_animation("vfx_motes"):
				err = "%s should use vfx_motes SpriteFrames" % spr.name
				break
			if spr.sprite_frames.get_frame_count("vfx_motes") != 8:
				err = "vfx_motes should have 8 frames"
				break
			if not is_equal_approx(spr.sprite_frames.get_animation_speed("vfx_motes"), 6.0):
				err = "vfx_motes should play at 6 fps"
				break
			if not spr.is_playing() or not spr.sprite_frames.get_animation_loop("vfx_motes"):
				err = "motes should be a playing loop"
				break
			starts[spr.frame] = true
		if err.is_empty() and sprs.size() >= 2 and starts.size() < 2:
			err = "mote instances should offset their start frames"
	_free([amb])
	return err


func test_ambient_fallback() -> String:
	var amb: Node2D = load("res://scripts/ui/ambient_overlay.gd").new()
	var skin := _skin()
	skin.mote_slot = "no_such_mote_slot"
	amb.skin = skin
	_root().add_child(amb)
	var err := ""
	if not amb._mote_sprites.is_empty():
		err = "missing mote slot should not spawn sprite-sheet instances"
	elif amb.beam_particles == null or not (amb.beam_particles is CPUParticles2D):
		err = "missing mote slot should fall back to particles"
	_free([amb])
	return err


func test_dust_slots() -> String:
	var h: Node2D = _FakeHost.new()
	h.name = "Boy"
	h.add_to_group(&"player")
	_root().add_child(h)
	var juice: Node2D = load("res://scripts/ui/anim_juice.gd").new()
	juice.skin = _skin()
	_root().add_child(juice)
	juice.rebind()
	var err := ""
	h.anim_event.emit(&"footstep")
	var step := _find_dust(juice, "vfx_dust_step")
	if step == null:
		err = "footstep should spawn an AnimatedSprite2D of vfx_dust_step"
	elif not step.is_playing():
		err = "footstep dust should be playing"
	elif step.sprite_frames.get_animation_loop("vfx_dust_step"):
		err = "vfx_dust_step should play once, not loop"
	elif not is_equal_approx(step.sprite_frames.get_animation_speed("vfx_dust_step"), 16.0):
		err = "vfx_dust_step should play at 16 fps"
	elif step.sprite_frames.get_frame_count("vfx_dust_step") != 5:
		err = "vfx_dust_step should have 5 frames"
	h.anim_event.emit(&"land")
	var land := _find_dust(juice, "vfx_dust_land")
	if err.is_empty() and land == null:
		err = "land should spawn an AnimatedSprite2D of vfx_dust_land"
	elif err.is_empty() and not land.is_playing():
		err = "land dust should be playing"
	elif err.is_empty() and land.sprite_frames.get_animation_loop("vfx_dust_land"):
		err = "vfx_dust_land should play once, not loop"
	elif err.is_empty() and not is_equal_approx(land.sprite_frames.get_animation_speed("vfx_dust_land"), 14.0):
		err = "vfx_dust_land should play at 14 fps"
	elif err.is_empty() and land.sprite_frames.get_frame_count("vfx_dust_land") != 6:
		err = "vfx_dust_land should have 6 frames"
	_free([juice, h])
	return err


func _find_dust(juice: Node, slot: String) -> AnimatedSprite2D:
	for c in juice.get_children():
		if c is AnimatedSprite2D and (c as AnimatedSprite2D).animation == slot:
			return c
	return null


class _FakeHost extends Node2D:
	signal anim_event(event: StringName)
	signal anim_state_changed(old_state: StringName, new_state: StringName)


func test_dust_fallback() -> String:
	var h := _FakeHost.new()
	h.add_to_group(&"player")
	_root().add_child(h)
	var juice: Node2D = load("res://scripts/ui/anim_juice.gd").new()
	var skin := _skin()
	skin.dust_step_slot = "no_such_dust"
	skin.dust_land_slot = "no_such_dust"
	juice.skin = skin
	_root().add_child(juice)
	juice.rebind()
	h.anim_event.emit(&"footstep")
	var err := ""
	var parts := 0
	for c in juice.get_children():
		if c is CPUParticles2D:
			parts += 1
	if parts < 1:
		err = "missing dust slot should fall back to CPUParticles2D"
	_free([juice, h])
	return err


func test_dust_disconnect() -> String:
	var h := _FakeHost.new()
	h.add_to_group(&"player")
	_root().add_child(h)
	var juice: Node2D = load("res://scripts/ui/anim_juice.gd").new()
	juice.skin = _skin()
	_root().add_child(juice)
	juice.rebind()
	var err := ""
	if not h.anim_event.is_connected(juice._on_anim_event):
		err = "should connect in rebind / _enter_tree"
	juice.free()
	if err.is_empty() and h.anim_event.get_connections().size() != 0:
		err = "anim_event left a connection after exit"
	_free([h])
	return err

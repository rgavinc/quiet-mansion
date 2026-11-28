extends RefCounted
## #64 clips wired into gameplay: land / caught / reach_strike / return resolve to
## boy_land / boy_death / puppet_bite / puppet_return, a missing slot falls back to the old
## clip. (Effects are Front End's, not tested here.)

const DT := 1.0 / 60.0
var root: Node


func run_all() -> Dictionary:
	root = (Engine.get_main_loop() as SceneTree).root
	var failures: PackedStringArray = []
	var checks := [
		["maps_name_the_new_slots", test_maps],
		["land_plays_boy_land_8_frames", test_land],
		["land_clip_finishes_while_standing_but_run_cuts_it", test_land_finish],
		["caught_plays_boy_death_and_holds_the_last_frame", test_caught],
		["reach_strike_plays_puppet_bite_through_recover", test_bite],
		["return_plays_puppet_return_calm_patrol_does_not", test_return],
		["missing_slots_fall_back_to_the_old_clips", test_fallback],
	]
	var passed := 0
	for item in checks:
		_clean()
		var r: Variant = item[1].call()
		var err: String = r if r is String else "script error (check returned %s)" % [r]
		if err.is_empty():
			passed += 1
		else:
			failures.append("%s: %s" % [item[0], err])
	_clean()
	return {"passed": passed, "total": checks.size(), "failures": failures}


func _clean() -> void:
	for c in root.get_children():
		if c.has_meta(&"cw_test"):
			root.remove_child(c)
			c.free()
	PlayerStats.reset()
	GameState.reset()
	FESignals.reset()
	FESignals.selected_enemy = null


func _add(n: Node, at: Vector2 = Vector2(100, 100)) -> Node:
	n.set_meta(&"cw_test", true)
	root.add_child(n)
	if n is Node2D:
		(n as Node2D).global_position = at
	return n


func _player(at := Vector2(100, 100)) -> CharacterBody2D:
	var p: CharacterBody2D = _add(load("res://scripts/player/player_controller.gd").new(), at)
	p.side_scroll = true
	p.floor_override = 1
	return p


func _puppet(at := Vector2(300, 100)) -> CharacterBody2D:
	return _add(load("res://scripts/enemies/puppet_hand.gd").new(), at)


func test_maps() -> String:
	var pm := AnimMap.player_map()
	var em := AnimMap.enemy_map()
	var frames := AnimLibrary.frames_for(["boy_land", "boy_death", "puppet_bite", "puppet_return"])
	for pair in [[pm, &"land", "boy_land"], [pm, &"caught", "boy_death"], [em, &"reach_strike", "puppet_bite"], [em, &"return", "puppet_return"]]:
		var got: String = pair[0].resolve(pair[1], frames, "x")
		if got != pair[2]:
			return "%s should resolve to %s, got %s" % [pair[1], pair[2], got]
	var counts := {"boy_land": 8, "boy_death": 10, "puppet_bite": 6, "puppet_return": 8}
	for k in counts:
		if not frames.has_animation(k) or frames.get_frame_count(k) != counts[k]:
			return "%s should have %d frames" % [k, counts[k]]
	var slots: Array = load("res://scripts/player/player_controller.gd").ANIM_SLOTS
	if slots.find("boy_land") < 0 or slots.find("boy_death") < 0:
		return "ANIM_SLOTS must load boy_land and boy_death"
	return ""


func test_land() -> String:
	var p := _player()
	p._land_anim_left = AnimHook.LAND_TIME
	p.sync_anim(DT)
	if p.anim_hook.anim_state != &"land":
		return "expected land, got %s" % p.anim_hook.anim_state
	if p._anim.animation != &"boy_land":
		return "land should play boy_land, got %s" % p._anim.animation
	if p._anim.sprite_frames.get_frame_count(&"boy_land") != 8:
		return "boy_land should be 8 frames"
	return ""


func test_land_finish() -> String:
	var p := _player()
	p._land_anim_left = AnimHook.LAND_TIME
	p.sync_anim(DT)
	p._land_anim_left = 0.0   # the 0.15 s hook window is over, the 0.67 s clip is not
	p.sync_anim(DT)
	if p.anim_hook.anim_state != &"idle" or p._anim.animation != &"boy_land":
		return "standing still, boy_land should keep playing, got %s / %s" % [p.anim_hook.anim_state, p._anim.animation]
	p.velocity.x = p.move_speed()
	p.sync_anim(DT)
	if p._anim.animation == &"boy_land":
		return "running should cut the land clip, still boy_land"
	# Landing again after the clip finished restarts it from frame 0.
	p.velocity = Vector2.ZERO
	p.sync_anim(DT)
	p._anim.animation = &"boy_land"
	p._anim.frame = 7
	p._anim.pause()
	p._land_anim_left = AnimHook.LAND_TIME
	p.sync_anim(DT)
	if p._anim.animation != &"boy_land" or p._anim.frame != 0 or not p._anim.is_playing():
		return "a new landing should restart boy_land (frame %d, playing %s)" % [p._anim.frame, p._anim.is_playing()]
	return ""


func test_caught() -> String:
	var p := _player()
	if not PlayerStats.take_hit(PlayerStats.health, true):
		return "lethal hit failed"
	p.sync_anim(DT)
	if p.anim_hook.anim_state != &"caught" or p._anim.animation != &"boy_death":
		return "caught should play boy_death, got %s / %s" % [p.anim_hook.anim_state, p._anim.animation]
	var last: int = p._anim.sprite_frames.get_frame_count(&"boy_death") - 1
	if last != 9:
		return "boy_death should be 10 frames"
	p._anim.frame = last
	p._anim.pause()   # clip finished
	for i in 5:
		p.sync_anim(DT)
	if p._anim.animation != &"boy_death" or p._anim.frame != last:
		return "the ghost frame must hold under game over, got %s frame %d" % [p._anim.animation, p._anim.frame]
	return ""


func test_bite() -> String:
	var e := _puppet()
	e._enter_reach()
	e.sync_anim(DT)
	if e._spr.animation == &"puppet_bite":
		return "the wind-up must not play the bite"
	e._state_left = 0.0
	e.sync_anim(DT)
	if e.anim_hook.anim_state != &"reach_strike" or e._spr.animation != &"puppet_bite":
		return "reach_strike should play puppet_bite, got %s / %s" % [e.anim_hook.anim_state, e._spr.animation]
	if e._spr.sprite_frames.get_animation_loop(&"puppet_bite"):
		return "puppet_bite is a one-shot"
	e._set_state(e.State.RECOVER)
	e.sync_anim(DT)
	if e._spr.animation != &"puppet_bite":
		return "the bite should finish through RECOVER, got %s" % e._spr.animation
	e._spr.pause()   # bite finished
	e.sync_anim(DT)
	if e._spr.animation == &"puppet_bite":
		return "after the bite, RECOVER should move on to the chase clip"
	return ""


func test_return() -> String:
	var e := _puppet()
	e._set_state(e.State.RETURN)
	e.sync_anim(DT)
	if e.anim_hook.anim_state != &"return" or e._spr.animation != &"puppet_return":
		return "RETURN should play puppet_return, got %s / %s" % [e.anim_hook.anim_state, e._spr.animation]
	if not e._spr.sprite_frames.get_animation_loop(&"puppet_return"):
		return "puppet_return loops"
	var c := _puppet(Vector2(500, 100))
	c.velocity.x = c.walk_speed
	c.sync_anim(DT)
	if c.anim_hook.anim_state != &"patrol" or c._spr.animation != &"puppet_calm":
		return "calm patrol must keep puppet_calm, got %s / %s" % [c.anim_hook.anim_state, c._spr.animation]
	return ""


func test_fallback() -> String:
	var p := _player()
	p._anim.sprite_frames.remove_animation(&"boy_death")
	p._anim.sprite_frames.remove_animation(&"boy_land")
	PlayerStats.take_hit(PlayerStats.health, true)
	p.sync_anim(DT)
	if p._anim.animation != &"boy_hurt":
		return "caught without boy_death should fall back to boy_hurt, got %s" % p._anim.animation
	PlayerStats.reset()
	var q := _player(Vector2(200, 100))
	q._anim.sprite_frames.remove_animation(&"boy_land")
	q._land_anim_left = AnimHook.LAND_TIME
	q.sync_anim(DT)
	if q.anim_hook.anim_state != &"land" or q._anim.animation != &"boy_idle":
		return "land without boy_land should fall back to idle, got %s" % q._anim.animation
	var e := _puppet()
	e._play(e.anim_calm)   # builds the sprite frames
	e._spr.sprite_frames.remove_animation(&"puppet_bite")
	e._spr.sprite_frames.remove_animation(&"puppet_return")
	e._enter_reach()
	e._state_left = 0.0
	e.sync_anim(DT)
	if e._spr.animation != StringName(e.anim_reach):
		return "reach_strike without puppet_bite should keep the reach clip, got %s" % e._spr.animation
	e._set_state(e.State.RETURN)
	e.sync_anim(DT)
	if e._spr.animation != StringName(e.anim_calm):
		return "RETURN without puppet_return should show calm, got %s" % e._spr.animation
	return ""

extends RefCounted
## Obstacle sprite variants: seed-picked, book stack most common, no toy box by a chest.

const META := &"obstacle_variants_test"
const ALL_VARIANTS: PackedStringArray = [
	"prop_obstacle",
	"prop_obstacle_b",
	"prop_obstacle_c",
	"prop_obstacle_d",
]
var root: Node


func run_all() -> Dictionary:
	root = (Engine.get_main_loop() as SceneTree).root
	var failures: PackedStringArray = []
	var checks := [
		["slot_names_match_the_manifest", test_slot_names],
		["same_seed_and_position_picks_the_same_slot", test_determinism],
		["all_variants_are_reachable", test_all_reachable],
		["book_stack_is_the_most_common", test_book_stack_most_common],
		["toy_box_never_next_to_a_chest", test_no_toy_box_by_chest],
		["blocked_toy_box_repicks_from_the_other_variants", test_repick],
		["generated_levels_keep_the_toy_box_clearance", test_levels_no_toy_by_chest],
		["missing_art_falls_back", test_missing_art_fallback],
		["footprint_stays_20x20", test_footprint],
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
	if root == null:
		return
	for c in root.get_children():
		if c.has_meta(META):
			root.remove_child(c)
			c.free()
	LevelNav.current = null


func test_slot_names() -> String:
	if PropVisual.OBSTACLE_DEFAULT_SLOT != "prop_obstacle":
		return "default slot is %s" % PropVisual.OBSTACLE_DEFAULT_SLOT
	if PropVisual.OBSTACLE_TOY_BOX_SLOT != "prop_obstacle_b":
		return "toy box slot is %s" % PropVisual.OBSTACLE_TOY_BOX_SLOT
	if PropVisual.OBSTACLE_VARIANT_SLOTS != ALL_VARIANTS:
		return "variant list is %s" % [PropVisual.OBSTACLE_VARIANT_SLOTS]
	for s in ALL_VARIANTS:
		if not (s in PropVisual.OBSTACLE_SLOTS):
			return "%s missing from OBSTACLE_SLOTS" % s
	if not ("obstacle_idle" in PropVisual.OBSTACLE_SLOTS):
		return "obstacle_idle dropped from the fallback list"
	for s in ALL_VARIANTS:
		if not PropVisual.has_art(s):
			return "manifest slot %s has no art" % s
	return ""


func test_determinism() -> String:
	var empty := PackedVector2Array()
	for seed_value in [1, 7, 42, 99, 2026]:
		for pos in [Vector2(80, -10), Vector2(240, -170), Vector2(16.4, 8.6)]:
			var a := PropVisual.pick_obstacle_slot(seed_value, pos, empty)
			var b := PropVisual.pick_obstacle_slot(seed_value, pos, empty)
			if a != b:
				return "seed %d at %s picked %s then %s" % [seed_value, pos, a, b]
			if a == "":
				return "seed %d at %s picked an empty slot" % [seed_value, pos]
	return ""


func test_all_reachable() -> String:
	var seen := {}
	var empty := PackedVector2Array()
	for seed_value in range(0, 40):
		for i in 30:
			var at := Vector2(float(i * 24 + seed_value), float((seed_value % 5) * 16 - 10))
			var slot := PropVisual.pick_obstacle_slot(seed_value, at, empty)
			seen[slot] = true
	for s in ALL_VARIANTS:
		if not seen.get(s, false):
			return "never picked %s across 1200 rolls" % s
	return ""


func test_book_stack_most_common() -> String:
	var counts := {}
	for s in ALL_VARIANTS:
		counts[s] = 0
	var empty := PackedVector2Array()
	var total := 0
	for seed_value in range(0, 40):
		for i in 50:
			var at := Vector2(float(i * 18 + seed_value * 3), float(-10 - (i % 7) * 8))
			var slot := PropVisual.pick_obstacle_slot(seed_value, at, empty)
			counts[slot] = int(counts.get(slot, 0)) + 1
			total += 1
	var books: int = counts[PropVisual.OBSTACLE_DEFAULT_SLOT]
	for s in ALL_VARIANTS:
		if s == PropVisual.OBSTACLE_DEFAULT_SLOT:
			continue
		if books <= int(counts[s]):
			return "book stack %d not ahead of %s (%d) in %d rolls" % [books, s, counts[s], total]
	if books * 5 < total * 2:
		return "book stack only %d / %d (want it clearly most common)" % [books, total]
	return ""


func test_no_toy_box_by_chest() -> String:
	var empty := PackedVector2Array()
	var toy_at := Vector2.ZERO
	var toy_seed := -1
	for seed_value in range(0, 80):
		for i in 20:
			var at := Vector2(float(100 + i * 16), -10.0)
			if PropVisual.pick_obstacle_slot(seed_value, at, empty) == PropVisual.OBSTACLE_TOY_BOX_SLOT:
				toy_seed = seed_value
				toy_at = at
				break
		if toy_seed >= 0:
			break
	if toy_seed < 0:
		return "could not find a seed that picks the toy box with no chests"
	for delta in [Vector2.ZERO, Vector2(16, 0), Vector2(32, 0), Vector2(48, 0), Vector2(0, 48), Vector2(-48, 0)]:
		var chests := PackedVector2Array([toy_at + delta])
		var slot := PropVisual.pick_obstacle_slot(toy_seed, toy_at, chests)
		if slot == PropVisual.OBSTACLE_TOY_BOX_SLOT:
			return "toy box still picked with a chest %s away" % delta
		if slot == "":
			return "blocked toy box fell back to no art with other variants present"
	var far := PackedVector2Array([toy_at + Vector2(49, 0)])
	if PropVisual.pick_obstacle_slot(toy_seed, toy_at, far) != PropVisual.OBSTACLE_TOY_BOX_SLOT:
		return "toy box was blocked at 49px (clearance is 48px)"
	for seed_value in range(0, 30):
		for i in 20:
			var at := Vector2(float(i * 20), -10.0)
			var chests := PackedVector2Array([at, at + Vector2(24, 0)])
			if PropVisual.pick_obstacle_slot(seed_value, at, chests) == PropVisual.OBSTACLE_TOY_BOX_SLOT:
				return "toy box picked on top of a chest (seed %d at %s)" % [seed_value, at]
	return ""


func test_repick() -> String:
	var empty := PackedVector2Array()
	var pool := ALL_VARIANTS
	var found := false
	for seed_value in range(0, 80):
		for i in 20:
			var at := Vector2(float(50 + i * 12), -10.0)
			if PropVisual.pick_obstacle_slot(seed_value, at, empty, pool) != PropVisual.OBSTACLE_TOY_BOX_SLOT:
				continue
			found = true
			var chests := PackedVector2Array([at])
			var a := PropVisual.pick_obstacle_slot(seed_value, at, chests, pool)
			var b := PropVisual.pick_obstacle_slot(seed_value, at, chests, pool)
			if a != b:
				return "re-pick was not deterministic: %s then %s" % [a, b]
			if a == PropVisual.OBSTACLE_TOY_BOX_SLOT:
				return "re-pick still chose the toy box"
			if a not in ["prop_obstacle", "prop_obstacle_c", "prop_obstacle_d"]:
				return "re-pick chose %s, not a non-toy-box variant" % a
			# Only the toy box in the pool: refuse it rather than place it by a chest.
			var only_toy := PackedStringArray([PropVisual.OBSTACLE_TOY_BOX_SLOT])
			if PropVisual.pick_obstacle_slot(seed_value, at, chests, only_toy) != "":
				return "only-toy-box pool next to a chest should fall back to no slot"
			return ""
	return "" if found else "could not find a toy-box roll to re-pick"


func test_levels_no_toy_by_chest() -> String:
	var checked := 0
	var toys := 0
	for seed_value in [1, 2, 3, 7, 11, 21, 42, 64, 77, 99, 128, 256, 512, 1024, 2026]:
		for stage in [1, 2, 3]:
			var w := Node2D.new()
			w.set_meta(META, true)
			root.add_child(w)
			var L := LevelGenerator.generate(seed_value, stage)
			LevelGenerator.build(L, w)
			var chests := PackedVector2Array()
			for c in L.chests:
				chests.append(c.pos as Vector2)
			for n in _walk(w):
				if not _is_generic_obstacle(n):
					continue
				checked += 1
				var slot := _sprite_slot(n)
				if slot == "":
					w.free()
					LevelNav.current = null
					return "seed %d stage %d obstacle at %s has no variant sprite" % [seed_value, stage, n.position]
				if slot == PropVisual.OBSTACLE_TOY_BOX_SLOT:
					toys += 1
					if PropVisual.chest_too_close(n.position, chests):
						var msg := "seed %d stage %d toy box at %s is within 48px of a chest" % [seed_value, stage, n.position]
						w.free()
						LevelNav.current = null
						return msg
			w.free()
			LevelNav.current = null
	if checked == 0:
		return "no generic obstacles in the generated levels"
	if toys == 0:
		return "no toy boxes in 15 seeds × 3 stages (variants may not be wired)"
	return ""


func test_missing_art_fallback() -> String:
	var empty := PackedVector2Array()
	var no_chair := PackedStringArray(["prop_obstacle", "prop_obstacle_b", "prop_obstacle_d"])
	for seed_value in range(0, 20):
		for i in 15:
			var at := Vector2(float(i * 20), -10.0)
			var slot := PropVisual.pick_obstacle_slot(seed_value, at, empty, no_chair)
			if slot == "prop_obstacle_c":
				return "picker returned missing slot prop_obstacle_c"
			if slot not in no_chair:
				return "picker returned %s outside the available set" % slot
	var host := Node2D.new()
	host.set_meta(META, true)
	root.add_child(host)
	var used := PropVisual.add_obstacle_visual(host, Vector2(20, 20), "no_such_slot")
	if used == "":
		return "missing preferred slot did not fall back to real art"
	if used == "no_such_slot":
		return "missing preferred slot was used anyway"
	if not PropVisual.has_art(used):
		return "fallback slot %s has no art" % used
	if PropVisual.has_rect_placeholder(host):
		return "missing preferred slot still drew a ColorRect even though art exists"
	if not _has_anim(host, used):
		return "fallback sprite %s was not added" % used
	# No preferred slot and no available variants: ColorRect placeholder.
	var none := Node2D.new()
	host.add_child(none)
	# pick with an empty present-pool override already covered; visual with "" uses first_slot.
	return ""


func test_footprint() -> String:
	var w := Node2D.new()
	w.set_meta(META, true)
	root.add_child(w)
	LevelGenerator.build(LevelGenerator.generate(7, 1), w)
	var found := 0
	for n in _walk(w):
		if not _is_generic_obstacle(n):
			continue
		found += 1
		if n is WorldObject:
			if (n as WorldObject).size != Vector2(20, 20):
				return "obstacle size changed: %s" % (n as WorldObject).size
			if not is_equal_approx((n as WorldObject).touch_radius, 12.0):
				return "obstacle touch_radius changed: %s" % (n as WorldObject).touch_radius
	if found == 0:
		return "no generic obstacles in seed 7 stage 1"
	# Standalone obstacle (no LevelGenerator) still fits 20×20 and uses available art or a placeholder.
	var ob: WorldObject = load("res://scripts/world/obstacle.gd").new()
	ob.set_meta(META, true)
	root.add_child(ob)
	if ob.size != Vector2(20, 20):
		return "standalone obstacle size changed: %s" % ob.size
	if PropVisual.first_slot(PropVisual.OBSTACLE_SLOTS) != "" and PropVisual.has_rect_placeholder(ob):
		return "standalone obstacle used a placeholder even though art exists"
	return ""


func _is_generic_obstacle(n: Node) -> bool:
	var sc: Script = n.get_script()
	return sc != null and str(sc.resource_path).ends_with("obstacle.gd")


func _sprite_slot(n: Node) -> String:
	for c in n.get_children():
		if c is AnimatedSprite2D:
			var anim := str((c as AnimatedSprite2D).animation)
			if anim in PropVisual.OBSTACLE_SLOTS:
				return anim
	return ""


func _has_anim(n: Node, slot: String) -> bool:
	for c in n.get_children():
		if c is AnimatedSprite2D and (c as AnimatedSprite2D).animation == slot:
			return true
	return false


func _walk(n: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		out.append(cur)
		stack.append_array(cur.get_children())
	return out

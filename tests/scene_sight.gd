extends RefCounted
## PD fairness rulings (Nov 28), real physics frames. Back End.
##  1. Sight: two rays from the walker's head, to the boy's chest and to his head; seen if EITHER
##     is clear. A 1-tile piece never hides him, tall cover (2+ tiles) does.
##  2. Sight range is capped at 240 px (whatever `sight_range` says); a noise that starts a
##     pursuit from off screen raises the edge cue `offscreen_approach(direction)`.
##  3. Reach: every reach (restarts included) replays its full visible wind-up and no catch lands
##     within 0.5 s of any wind-up start.

const FLOOR_Y := 400.0

var _holder: Node2D
var _base: RefCounted   # tests/scene_enemy.gd helpers (furniture, perch boy, walker under him)


func run_async(tree: SceneTree) -> Dictionary:
	var failures: PackedStringArray = []
	var checks := [
		["sight_one_tile_obstacle_does_not_hide_the_boy", _one_tile],
		["sight_tall_wall_hides_the_boy", _tall.bind(64.0)],
		["sight_two_tile_piece_hides_the_boy", _tall.bind(32.0)],
		["sight_seen_when_only_the_head_ray_is_clear", _head_clear],
		["sight_seen_when_only_the_chest_ray_is_clear", _chest_clear],
		["sight_rays_follow_the_boys_collider_size", _targets],
		["sight_open_floor_seen_at_239_not_at_241_even_with_560_export", _range],
		["edge_cue_fires_on_noise_pursuit_from_off_screen", _edge_cue],
		["edge_cue_silent_on_screen_and_throttled", _edge_cue_quiet],
		["reach_windup_never_under_0_5s_even_with_a_short_reach_time", _min_windup],
		["no_catch_within_0_5s_of_any_windup_start_including_restarts", _restarts],
	]
	for c in checks:
		PlayerStats.reset(); GameState.reset(); FESignals.reset()
		_holder = Node2D.new()
		tree.root.add_child(_holder)
		_base = load("res://tests/scene_enemy.gd").new()
		_base._holder = _holder
		var r: Variant = await c[1].call(tree)
		var err: String = r if r is String else "script error (check returned %s)" % [r]
		_holder.queue_free()
		await tree.process_frame
		if not err.is_empty():
			failures.append("%s: %s" % [c[0], err])
	PlayerStats.reset(); GameState.reset(); FESignals.reset()
	return {"passed": checks.size() - failures.size(), "total": checks.size(), "failures": failures}


# --- rig ------------------------------------------------------------------------------
## Walker (r 14 circle, origin at its centre, feet on the floor) at x, boy (r 12 circle, origin at
## his feet like the generator's) at x2. No Enemy tick: only can_see() is under test.
func _rig(walker_x: float, boy_x: float) -> Array:
	var e: CharacterBody2D = load("res://scripts/enemies/puppet_hand.gd").new()
	var cs := CollisionShape2D.new(); var c := CircleShape2D.new(); c.radius = 14; cs.shape = c
	e.add_child(cs)
	_holder.add_child(e); e.global_position = Vector2(walker_x, FLOOR_Y - 14.0)
	var p: CharacterBody2D = load("res://scripts/player/player_controller.gd").new()
	var pcs := CollisionShape2D.new(); var pc := CircleShape2D.new(); pc.radius = 12; pcs.shape = pc
	pcs.position = Vector2(0, -12)
	p.add_child(pcs)
	_holder.add_child(p); p.global_position = Vector2(boy_x, FLOOR_Y)
	return [e, p]


## World box (collision layer WORLD) from x0..x1, y0..y1.
func _box(x0: float, x1: float, y0: float, y1: float) -> void:
	var b := StaticBody2D.new()
	b.collision_layer = PlayerStats.LAYER_WORLD
	b.collision_mask = 0
	var cs := CollisionShape2D.new(); var r := RectangleShape2D.new()
	r.size = Vector2(x1 - x0, y1 - y0); cs.shape = r
	b.add_child(cs)
	_holder.add_child(b); b.global_position = Vector2((x0 + x1) * 0.5, (y0 + y1) * 0.5)


func _settle(tree: SceneTree) -> void:
	for i in 3: await tree.physics_frame


# --- ruling 1: sight ---------------------------------------------------------------------
func _one_tile(tree: SceneTree) -> Variant:
	var r := _rig(0.0, 120.0)
	_box(44.0, 76.0, FLOOR_Y - 16.0, FLOOR_Y)   # 2 wide x 1 tile tall, between them
	await _settle(tree)
	var e: Enemy = r[0]
	if not e.can_see(r[1]): return "1-tile piece hides the boy (old feet ray behaviour)"
	# control: the old ray (walker origin -> boy's feet) really is blocked by this piece
	var q := PhysicsRayQueryParameters2D.create(e.global_position, r[1].global_position, PlayerStats.LAYER_WORLD, [e.get_rid()])
	if e.get_world_2d().direct_space_state.intersect_ray(q).is_empty(): return "rig error: the piece doesn't block the old centre-to-feet ray"
	return ""


func _tall(tree: SceneTree, h: float) -> Variant:
	var r := _rig(0.0, 120.0)
	_box(44.0, 76.0, FLOOR_Y - h, FLOOR_Y)
	await _settle(tree)
	if r[0].can_see(r[1]): return "a %.0f px wall does not hide the boy" % h
	return ""


## Thin overhang right at his head height beside him blocks the head ray only.
func _head_clear(tree: SceneTree) -> Variant:
	var r := _rig(0.0, 120.0)
	await _settle(tree)
	var e: Enemy = r[0]
	var t: Array = Enemy.sight_targets(r[1])
	var chest: Vector2 = t[0]
	# piece covering the chest ray only: sits low next to the boy, below his head
	_box(100.0, 110.0, chest.y - 3.0, FLOOR_Y)
	await _settle(tree)
	if not _ray_blocked(e, chest): return "rig error: chest ray not blocked"
	if _ray_blocked(e, t[1]): return "rig error: head ray blocked"
	if not e.can_see(r[1]): return "head ray clear but boy counted hidden"
	return ""


func _chest_clear(tree: SceneTree) -> Variant:
	var r := _rig(0.0, 120.0)
	await _settle(tree)
	var e: Enemy = r[0]
	var t: Array = Enemy.sight_targets(r[1])
	var head: Vector2 = t[1]
	# overhang around the head ray, 3 px above the chest ray's path near the boy
	var mid_y := e.eye_point().y + (head.y - e.eye_point().y) * (105.0 / 120.0)
	_box(100.0, 110.0, mid_y - 2.0, mid_y + 2.0)
	await _settle(tree)
	if not _ray_blocked(e, head): return "rig error: head ray not blocked"
	if _ray_blocked(e, t[0]): return "rig error: chest ray blocked"
	if not e.can_see(r[1]): return "chest ray clear but boy counted hidden"
	return ""


func _ray_blocked(e: Enemy, to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(e.eye_point(), to, PlayerStats.LAYER_WORLD, [e.get_rid()])
	return not e.get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func _targets(_tree: SceneTree) -> Variant:
	var r := _rig(0.0, 120.0)
	var t: Array = Enemy.sight_targets(r[1])
	# r 12 circle with feet at FLOOR_Y: chest = centre (y 388), head = 2 px under the top (y 378)
	if absf(t[0].y - (FLOOR_Y - 12.0)) > 0.01: return "chest y %.2f, want %.2f" % [t[0].y, FLOOR_Y - 12.0]
	if absf(t[1].y - (FLOOR_Y - 22.0)) > 0.01: return "head y %.2f, want %.2f" % [t[1].y, FLOOR_Y - 22.0]
	var cs: CollisionShape2D = r[1].get_child(0)
	(cs.shape as CircleShape2D).radius = 20.0
	cs.position = Vector2(0, -20)
	var t2: Array = Enemy.sight_targets(r[1])
	if absf(t2[0].y - (FLOOR_Y - 20.0)) > 0.01 or t2[1].y >= t[1].y: return "targets did not follow a taller collider: %s" % [t2]
	return ""


# --- ruling 2: range + edge cue ------------------------------------------------------------
func _range(tree: SceneTree) -> Variant:
	var e: Enemy = load("res://scripts/enemies/puppet_hand.gd").new()
	_holder.add_child(e); e.global_position = Vector2(0, 0)
	var p: CharacterBody2D = load("res://scripts/player/player_controller.gd").new()
	_holder.add_child(p)
	await _settle(tree)
	if absf(e.sight_range - 240.0) > 0.01: return "default sight_range %.0f, want 240" % e.sight_range
	p.global_position = Vector2(239.0, 0)
	if not e.can_see(p): return "not seen at 239 px on open floor"
	p.global_position = Vector2(241.0, 0)
	if e.can_see(p): return "seen at 241 px"
	e.sight_range = 560.0   # a def / test asking for more is still clamped
	if e.can_see(p): return "seen at 241 px with sight_range 560 (cap not enforced)"
	p.global_position = Vector2(500.0, 0)
	if e.can_see(p): return "seen at 500 px with sight_range 560"
	return ""


class CueLog:
	var dirs: Array = []
	var fe: Array = []
	var events: Array = []
	func on_cue(d: Vector2) -> void: dirs.append(d)
	func on_fe(_e: Node2D, d: Vector2) -> void: fe.append(d)
	func on_event(ev: StringName) -> void: events.append(ev)


func _cue_rig(enemy_at: Vector2) -> Array:
	var p: CharacterBody2D = load("res://scripts/player/player_controller.gd").new()
	_holder.add_child(p); p.global_position = Vector2.ZERO
	var e: Enemy = load("res://scripts/enemies/puppet_hand.gd").new()
	_holder.add_child(e); e.global_position = enemy_at
	e.sight_override = 0
	e.tick(0.0)
	var log := CueLog.new()
	e.offscreen_approach.connect(log.on_cue)
	FESignals.offscreen_approach.connect(log.on_fe)
	e.anim_hook.anim_event.connect(log.on_event)
	return [e, p, log]


func _edge_cue(tree: SceneTree) -> Variant:
	var r := _cue_rig(Vector2(-700.0, 0.0))   # off screen (half-width 640 without a camera), in earshot
	await _settle(tree)
	var e: Enemy = r[0]
	var log: CueLog = r[2]
	if not e.is_off_screen(): return "rig error: enemy on screen"
	NoiseBus.emit_noise(Vector2.ZERO, 760.0, 1.0, null)
	if e.state != Enemy.State.CHASE: return "noise did not start a chase (state %d)" % e.state
	if log.dirs.size() != 1: return "offscreen_approach emitted %d times, want 1" % log.dirs.size()
	if log.dirs[0].distance_to(Vector2.LEFT) > 0.01: return "direction %s, want (-1, 0) (boy -> enemy)" % log.dirs[0]
	if log.fe.size() != 1: return "FESignals.offscreen_approach emitted %d times" % log.fe.size()
	if not log.events.has(&"offscreen_approach"): return "anim_event offscreen_approach missing (%s)" % [log.events]
	return ""


func _edge_cue_quiet(tree: SceneTree) -> Variant:
	var r := _cue_rig(Vector2(300.0, 0.0))   # on screen
	await _settle(tree)
	var e: Enemy = r[0]
	var log: CueLog = r[2]
	NoiseBus.emit_noise(Vector2.ZERO, 760.0, 1.0, null)
	if e.state != Enemy.State.CHASE: return "noise did not start a chase"
	if not log.dirs.is_empty(): return "cue fired for an on-screen enemy"
	# off screen: a burst of noises gives one cue, not one each
	e.global_position = Vector2(700.0, 0.0)
	NoiseBus.emit_noise(Vector2.ZERO, 760.0, 1.0, null)
	NoiseBus.emit_noise(Vector2.ZERO, 760.0, 1.0, null)
	if log.dirs.size() != 1: return "burst of noises raised %d cues, want 1" % log.dirs.size()
	return ""


# --- ruling 3: reach wind-up -----------------------------------------------------------------
class Reach:
	var starts: Array = []
	var frame := 0
	var windup_state_ok := true
	var e: Enemy
	func on_start() -> void:
		starts.append(frame)
		if e.anim_hook == null or e.anim_hook.anim_state != &"reach_windup":
			windup_state_ok = false


func _reach_rig(tree: SceneTree, reach_time: float) -> Array:
	var furn: StaticBody2D = _base._furniture(2)
	var p: CharacterBody2D = _base._perch_boy(Vector2(_base.PERCH_X, _base.PERCH_FLOOR - 32))
	for i in 3: await tree.physics_frame
	var e: Enemy = _base._under_walker(furn)
	e.reach_time = reach_time
	var w := Reach.new()
	w.e = e
	e.reach_started.connect(w.on_start)
	return [e, p, w]


func _min_windup(tree: SceneTree) -> Variant:
	var r: Array = await _reach_rig(tree, 0.1)
	var e: Enemy = r[0]
	var w: Reach = r[2]
	if e.reach_delay() < Enemy.REACH_MIN_WINDUP - 1e-6: return "reach_delay %.3f under the %.1f s minimum" % [e.reach_delay(), Enemy.REACH_MIN_WINDUP]
	var hp := PlayerStats.health
	var hit := -1
	for f in 150:
		w.frame = f
		await tree.physics_frame
		if PlayerStats.health < hp:
			hit = f
			break
	if w.starts.is_empty(): return "never started a reach"
	if hit < 0: return "never caught"
	var t := (hit - int(w.starts[0])) / 60.0
	if t < Enemy.REACH_MIN_WINDUP - 1.5 / 60.0: return "caught %.3f s after the wind-up started (reach_time 0.1)" % t
	if not w.windup_state_ok: return "anim state was not reach_windup when the reach started"
	return ""


## The boy hops in place twice (each restart is a fresh reach), then stays: every catch is at
## least 0.5 s after the LATEST wind-up start, and each start shows `reach_windup`.
func _restarts(tree: SceneTree) -> Variant:
	var r: Array = await _reach_rig(tree, 0.0)
	var e: Enemy = r[0]
	var p: CharacterBody2D = r[1]
	var w: Reach = r[2]
	var hp := PlayerStats.health
	var jumps := 0
	var armed_at := -1
	var hits: Array = []
	var seen_starts := 0
	for f in 600:
		w.frame = f
		await tree.physics_frame
		if w.starts.size() > seen_starts:
			seen_starts = w.starts.size()
			armed_at = f
		# hop 0.4 s into each of the first two reaches (0.5 s is just before the old catch)
		if jumps < 2 and armed_at >= 0 and f - armed_at == 24 and p.is_on_floor() and e.state == Enemy.State.REACH:
			p.jump()
			jumps += 1
		if PlayerStats.health < hp:
			hits.append(f)
			hp = PlayerStats.health
			if hits.size() >= 1:
				break
	if jumps < 2: return "rig error: only %d hops (starts %s)" % [jumps, w.starts]
	if w.starts.size() < 3: return "expected >= 3 reach starts (2 restarts), got %s" % [w.starts]
	if hits.is_empty(): return "never caught (starts %s)" % [w.starts]
	for h in hits:
		var last := -1
		for s in w.starts:
			if int(s) <= int(h): last = int(s)
		var t := (int(h) - last) / 60.0
		if t < Enemy.REACH_MIN_WINDUP - 1.5 / 60.0:
			return "catch at frame %d only %.3f s after the wind-up start at %d (starts %s)" % [h, t, last, w.starts]
	if not w.windup_state_ok: return "a reach started without anim state reach_windup"
	return ""

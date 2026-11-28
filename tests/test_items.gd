extends RefCounted
## Items, shop and chests — Back End checks (sync; chest checks use the live tree).

var root: Node


func _stats() -> Node:
	var s: Node = load("res://scripts/autoload/player_stats.gd").new()
	s.reset()
	return s


func run_all() -> Dictionary:
	root = (Engine.get_main_loop() as SceneTree).root
	var failures: PackedStringArray = []
	var checks := [
		["db_has_20_unique_valid_items", test_db_valid],
		["every_item_is_a_tradeoff", test_tradeoffs],
		["apply_changes_stats", test_apply_changes],
		["apply_remove_round_trip", test_round_trip],
		["two_copies_stack_and_remove_separately", test_two_copies],
		["roll_stock_deterministic_no_dupes", test_roll_deterministic],
		["roll_stock_stage_gating", test_stage_gating],
		["buy_without_gold_changes_nothing", test_buy_no_gold],
		["buy_spends_applies_and_owns", test_buy_ok],
		["buy_same_offer_twice_fails", test_buy_twice],
		["reset_clears_items_and_effects", test_reset],
		["owned_items_survive_stage_continue", test_survive_continue],
		["max_health_items_heal_and_clamp", test_max_health],
		["chest_opens_once_grants_one_item", test_chest_once],
		["chest_loot_deterministic", test_chest_deterministic],
		["chest_opens_through_hold_channel", test_chest_channel],
		["fe_shop_adapter_finds_shop", test_fe_adapter],
		["desc_no_hand_typed_numbers", test_desc_no_handtyped],
		["desc_numbers_match_effective_capped_delta_1_to_6_copies", test_desc_scan],
		["every_item_has_max_copies", test_max_copies],
		["offers_never_past_max_or_useless", test_offers_never_useless],
		["exhausted_pool_falls_back_to_gold", test_exhausted_pool_gives_gold],
		["gold_pickup_uses_gold_coin_sprites", test_gold_pickup_sprites],
		["stage1_gold_and_obstacles_use_sprites_when_art_exists", test_stage1_pickup_sprites],
	]
	var passed := 0
	for item in checks:
		_clean()
		var err: String = item[1].call()
		if err.is_empty():
			passed += 1
		else:
			failures.append("%s: %s" % [item[0], err])
	_clean()
	return {"passed": passed, "total": checks.size(), "failures": failures}


func _clean() -> void:
	for c in root.get_children():
		if c.has_meta(&"it_test"):
			root.remove_child(c)
			c.free()
	PlayerStats.reset()
	GameState.reset()
	FESignals.reset()


func _add(n: Node, at: Vector2) -> Node:
	n.set_meta(&"it_test", true)
	root.add_child(n)
	n.global_position = at
	return n


func _snapshot(s: Node) -> Dictionary:
	var d := {}
	for k in s.BASE:
		d[k] = s.get_stat(k)
	d[&"_health"] = s.health
	d[&"_gold"] = s.gold
	return d


func _diff(a: Dictionary, b: Dictionary) -> String:
	for k in a:
		if not is_equal_approx(float(a[k]), float(b[k])):
			return "%s %s -> %s" % [k, a[k], b[k]]
	return ""


func test_db_valid() -> String:
	var ids := ItemDb.ids()
	if ids.size() != 20: return "want 20 items, got %d" % ids.size()
	var seen := {}
	for r in ItemDb.ITEMS:
		var id := str(r.id)
		if seen.has(id): return "duplicate id " + id
		seen[id] = true
		var it := ItemDb.make(id)
		if it == null: return "make(%s) null" % id
		if it.display_name.is_empty() or it.description.is_empty() or it.icon_slot.is_empty():
			return id + ": empty name/description/icon_slot"
		if it.price <= 0: return id + ": price <= 0"
		if not ItemDb.RARITY.has(it.rarity): return id + ": bad rarity " + it.rarity
		# Behaviour items may carry their whole effect (and cost) in the hooks.
		if it.mods.is_empty() and not it.has_behavior(): return id + ": no modifiers"
		if r.has("script") and not it.has_behavior(): return id + ": script has no behaviour"
		for m in it.mods:
			if not PlayerStats.BASE.has(m.stat): return "%s: unknown stat %s" % [id, m.stat]
	# The icons Designer already drew are used by the matching items.
	for pair in [["extra_heart", "item_icon_extra_heart"], ["minimap", "item_icon_minimap"],
			["bright_bulb", "item_icon_bright_bulb"], ["soft_shoes", "item_icon_soft_shoes"]]:
		if ItemDb.make(pair[0]).icon_slot != pair[1]: return pair[0] + " icon slot"
		if not AnimLibrary.has_slot(pair[1]): return "manifest missing " + pair[1]
	# PD's binding mix: exactly 6 common / 7 uncommon / 5 rare / 2 legendary.
	var mix := {}
	for r in ItemDb.ITEMS:
		mix[r.rarity] = int(mix.get(r.rarity, 0)) + 1
	for k in {"common": 6, "uncommon": 7, "rare": 5, "legendary": 2}.merged(mix):
		var want: int = {"common": 6, "uncommon": 7, "rare": 5, "legendary": 2}.get(k, 0)
		if int(mix.get(k, 0)) != want: return "rarity mix %s, want 6/7/5/2" % [mix]
	if ItemDb.MIX != {"common": 6, "uncommon": 7, "rare": 5, "legendary": 2}: return "ItemDb.MIX changed"
	# PD's removals stay removed (their icons are manifest spares).
	for gone in ["dim_filter", "lucky_coin", "strong_arm", "wide_lens", "spring_socks", "golden_heart"]:
		if not ItemDb.row(gone).is_empty(): return "removed item back: " + gone
	return ""


## Brotato-style: every item makes at least one stat better and at least one worse.
func test_tradeoffs() -> String:
	# Direction in which a stat is "good" for the player.
	var good_up := {&"max_health": true, &"move_speed": true, &"jump_velocity": true, &"climb_speed": true,
		&"pickup_time": false, &"pickup_range": true, &"throw_speed": true, &"light_range": true,
		&"light_angle_deg": true, &"light_startle_time": true, &"light_detect_mult": false,
		&"noise_mult": false, &"invuln_time": true, &"inventory_slots": true, &"gold_find_mult": true,
		&"minimap": true}
	for id in ItemDb.ids():
		var s := _stats()
		var before := _snapshot(s)
		ItemDb.make(id).apply(s)
		var better := false
		var worse := false
		# Behaviour items: the hook is the upside; a downside_behavior row's cost is in the
		# hook too (tests/test_item_behaviors.gd checks each one through the real code).
		var it_row := ItemDb.row(id)
		if it_row.has("script"):
			better = true
			worse = bool(it_row.get("downside_behavior", false))
		for k in good_up:
			var dv: float = s.get_stat(k) - float(before[k])
			if absf(dv) < 0.0001: continue
			if (dv > 0.0) == good_up[k]: better = true
			else: worse = true
		s.free()
		if not (better and worse): return "%s is not a trade-off (better=%s worse=%s)" % [id, better, worse]
	return ""


func test_apply_changes() -> String:
	var s := _stats()
	ItemDb.make("soft_shoes").apply(s)
	var n: float = s.get_stat(&"noise_mult")
	var sp: float = s.get_stat(&"move_speed")
	ItemDb.make("gold_magnet").apply(s)
	var g: float = s.get_stat(&"gold_find_mult")
	s.free()
	if not is_equal_approx(n, 0.75): return "soft_shoes noise_mult want 0.75 got %s" % n
	if not is_equal_approx(sp, 140.0 * 0.92): return "soft_shoes move_speed got %s" % sp
	return "" if is_equal_approx(g, 1.6) else "gold_magnet gold_find_mult want 1.6 got %s" % g


func test_round_trip() -> String:
	for id in ItemDb.ids():
		var s := _stats()
		var before := _snapshot(s)
		var it := ItemDb.make(id)
		it.apply(s)
		if _diff(before, _snapshot(s)).is_empty() and not (it.has_behavior() and it.mods.is_empty()):
			s.free(); return id + ": apply changed nothing"
		it.apply(s)   # second apply is a no-op
		it.remove(s)
		var after := _snapshot(s)
		if after[&"_health"] > s.max_health() or after[&"_health"] < 1:
			s.free(); return "%s: health %d out of 1..max" % [id, after[&"_health"]]
		# Hearts lost to a lower max aren't handed back (test_max_health covers health).
		after[&"_health"] = before[&"_health"] if id in ["ghost_slippers", "rabbits_foot"] else after[&"_health"]
		var d := _diff(before, after)
		s.free()
		if not d.is_empty(): return "%s not restored: %s" % [id, d]
	return ""


func test_two_copies() -> String:
	var s := _stats()
	var a := ItemDb.make("sneakers")
	var b := ItemDb.make("sneakers")
	a.apply(s); b.apply(s)
	var both: float = s.get_stat(&"move_speed")
	a.remove(s)
	var one: float = s.get_stat(&"move_speed")
	s.free()
	if not is_equal_approx(both, 140.0 * 1.15 * 1.15): return "copies don't stack: %s" % both
	return "" if is_equal_approx(one, 140.0 * 1.15) else "removing one copy removed both: %s" % one


func _ids(items: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		out.append(it.id)
	return out


func test_roll_deterministic() -> String:
	var differs := false
	for sd in range(0, 60):
		for st in range(1, 5):
			var a := _ids(Shop.roll_stock(st, sd))
			var b := _ids(Shop.roll_stock(st, sd))
			if a != b: return "stage %d seed %d not deterministic" % [st, sd]
			if a.size() != ItemDb.STOCK_SIZE: return "stock size %d" % a.size()
			var u := {}
			for id in a: u[id] = true
			if u.size() != a.size(): return "duplicate in stock %s" % [a]
		if _ids(Shop.roll_stock(1, sd)) != _ids(Shop.roll_stock(1, 0)):
			differs = true
	return "" if differs else "every seed rolls the same stock"


func test_stage_gating() -> String:
	var seen := {1: {}, 2: {}, 4: {}}
	for st in seen:
		for sd in 300:
			for it in Shop.roll_stock(st, sd):
				seen[st][it.rarity] = true
	if seen[1].has("rare") or seen[1].has("legendary"): return "stage 1 rolled rare/legendary"
	if not seen[1].has("common") or not seen[1].has("uncommon"): return "stage 1 missing common/uncommon"
	if not seen[2].has("rare"): return "stage 2 never rolls rare"
	if seen[2].has("legendary"): return "stage 2 rolled legendary"
	return "" if seen[4].has("legendary") else "stage 4 never rolls legendary"


func test_buy_no_gold() -> String:
	var s := _stats()
	s.add_gold(3)
	var before := _snapshot(s)
	var it := ItemDb.make("extra_heart")   # 10 g
	var ok := Shop.buy(it, s)
	var d := _diff(before, _snapshot(s))
	var n: int = s.owned_items.size()
	s.free()
	if ok: return "buy succeeded with 3 gold"
	if not d.is_empty(): return "state changed: " + d
	if n != 0: return "owned_items grew"
	return "" if not it.sold and not it.is_applied() else "item marked sold/applied"


func test_buy_ok() -> String:
	var s := _stats()
	s.add_gold(20)
	var sig := [0]
	s.items_changed.connect(func(_i): sig[0] += 1)
	var it := ItemDb.make("soft_shoes")   # 7 g
	var ok := Shop.buy(it, s)
	var res := [s.gold, s.get_stat(&"noise_mult"), s.owned_items.size(), s.owned_items.has(it), s.owns("soft_shoes")]
	s.free()
	if not ok: return "buy failed with 20 gold"
	if res[0] != 13: return "gold want 13 got %d" % res[0]
	if not is_equal_approx(res[1], 0.75): return "item not applied (noise_mult %s)" % res[1]
	if res[2] != 1 or not res[3] or not res[4]: return "owned_items not updated"
	return "" if sig[0] == 1 else "items_changed fired %d times" % sig[0]


func test_buy_twice() -> String:
	var s := _stats()
	s.add_gold(30)
	var it := ItemDb.make("soft_shoes")
	Shop.buy(it, s)
	var ok2 := Shop.buy(it, s)
	var res := [s.gold, s.owned_items.size(), s.get_stat(&"noise_mult")]
	s.free()
	if ok2: return "same offer bought twice"
	if res[0] != 23 or res[1] != 1: return "second buy changed gold/items %s" % [res]
	return "" if is_equal_approx(res[2], 0.75) else "applied twice"


func test_reset() -> String:
	var s := _stats()
	var base := _snapshot(s)
	s.add_gold(60)
	Shop.buy(ItemDb.make("extra_heart"), s)
	Shop.buy(ItemDb.make("bright_bulb"), s)
	var bought: Array = s.owned_items.duplicate()
	s.reset()
	var d := _diff(base, _snapshot(s))
	var n: int = s.owned_items.size()
	var still := false
	for it in bought:
		still = still or it.is_applied()
	s.free()
	if n != 0: return "owned_items not cleared"
	if not d.is_empty(): return "effects remain after reset: " + d
	return "" if not still else "items still think they're applied"


## Shop Continue keeps the PlayerStats autoload as is; only restart_run() resets it.
func test_survive_continue() -> String:
	PlayerStats.add_gold(20)
	Shop.buy(ItemDb.make("soft_shoes"))
	FESignals.reset()   # what a stage swap does to FE state
	GameState.reset()
	var kept := PlayerStats.owned_items.size() == 1 and is_equal_approx(PlayerStats.get_stat(&"noise_mult"), 0.75)
	return "" if kept else "owned item lost on stage swap"


func test_max_health() -> String:
	var s := _stats()
	s.take_hit(1, true)   # 2/3
	var heart := ItemDb.make("extra_heart")
	heart.apply(s)
	if s.max_health() != 4 or s.health != 3: var m: String = "extra heart want 3/4 got %d/%d" % [s.health, s.max_health()]; s.free(); return m
	heart.remove(s)
	if s.max_health() != 3 or s.health != 3: var m: String = "remove want 3/3 got %d/%d" % [s.health, s.max_health()]; s.free(); return m
	var h1 := ItemDb.make("extra_heart")
	var h2 := ItemDb.make("extra_heart")
	h1.apply(s); h2.apply(s)
	if s.max_health() != 5 or s.health != 5: var m: String = "two extra hearts want 5/5 got %d/%d" % [s.health, s.max_health()]; s.free(); return m
	h1.remove(s); h2.remove(s)
	s.take_hit(1, true); s._invuln_left = 0.0; s.take_hit(1, true)   # 1/3
	var slip := ItemDb.make("ghost_slippers")   # -1 max heart
	slip.apply(s)
	var ok: bool = s.max_health() == 2 and s.health == 1
	slip.remove(s)
	ok = ok and s.max_health() == 3 and s.health == 1
	s.free()
	return "" if ok else "ghost slippers at 1 heart should keep 1 heart alive"


func _chest(at := Vector2(120, 100), sd := 7, st := 1) -> Chest:
	var c := Chest.new()
	c.loot_seed = sd
	c.stage = st
	return _add(c, at)


func test_chest_once() -> String:
	var c := _chest()
	if c.art_slot != Chest.SLOT_CLOSED: return "chest not closed at start"
	var noises := [0]
	var cb := func(_a, _r, _l, src): if src == c: noises[0] += 1
	NoiseBus.noise.connect(cb)
	var first := c.open()
	var second := c.open()
	NoiseBus.noise.disconnect(cb)
	if first == null: return "no item granted"
	if second != null: return "opened twice"
	if PlayerStats.owned_items.size() != 1 or PlayerStats.owned_items[0] != first: return "owned_items want 1"
	if not first.is_applied(): return "chest item not applied"
	if c.art_slot != Chest.SLOT_OPEN: return "art slot not switched to open"
	if c.can_pick_up: return "open chest still interactable"
	return "" if noises[0] == 1 else "chest noise fired %d times" % noises[0]


func test_chest_deterministic() -> String:
	for sd in 30:
		var a := ItemDb.roll_chest(2, sd)
		var b := ItemDb.roll_chest(2, sd)
		if a == null or a.id != b.id: return "seed %d differs" % sd
		if ItemDb.roll_chest(1, sd).rarity in ["rare", "legendary"]: return "stage 1 chest rolled rare+"
	return ""


func test_chest_channel() -> String:
	var p: CharacterBody2D = _add(load("res://scripts/player/player_controller.gd").new(), Vector2(100, 100))
	var c := _chest(Vector2(120, 100))
	for i in 3:   # full hands must not block opening a chest
		p.inventory.add({id = "x%d" % i, name = "x", throwable = true})
	p.interact_pressed()
	var dt := 1.0 / 60.0
	var t := 0.0
	while t < 1.0:   # chest = 1.5 s channel
		p.tick(dt, Vector2.ZERO); t += dt
	if c.is_open: return "opened before its 1.5 s channel"
	while t < 1.7:
		p.tick(dt, Vector2.ZERO); t += dt
	if not c.is_open: return "hold channel didn't open the chest"
	if p.inventory.items.size() != 3: return "chest went into the hands"
	if not is_instance_valid(c) or c.is_queued_for_deletion(): return "chest removed from world"
	return "" if PlayerStats.owned_items.size() == 1 else "no item owned"


func test_fe_adapter() -> String:
	var offers: Array = FESignals.get_shop_offer(3, 2, 42)
	if offers.size() != 3: return "FE got %d offers (Shop not found?)" % offers.size()
	var o: Dictionary = offers[0]
	if not (o.item is Item) or o.id != o.item.id or o.price != o.item.price: return "offer dict doesn't mirror Item"
	PlayerStats.add_gold(100)
	if not FESignals.buy_offer(o): return "buy_offer failed"
	var ok := PlayerStats.gold == 100 - int(o.price) and PlayerStats.owned_items.size() == 1
	if FESignals.buy_offer(o): return "FE bought the same offer twice"
	return "" if ok else "FE buy didn't spend/own (gold %d)" % PlayerStats.gold


## PRODUCT.md "Item text": no hand-typed numbers. The raw desc holds no digits and no number
## words (all numbers come from {tokens}), and every filled desc has no "{" left.
func test_desc_no_handtyped() -> String:
	var tok := RegEx.create_from_string(ItemDb.TOKEN_RE)
	var digit := RegEx.create_from_string("\\d")
	var words := RegEx.create_from_string("(?i)\\b(once|twice|thrice|one|two|three|four|five|half|double|triple|quarter)\\b")
	for r in ItemDb.ITEMS:
		var raw := tok.sub(str(r.desc), "", true)
		if digit.search(raw): return "%s: hand-typed digit in '%s'" % [r.id, r.desc]
		var w := words.search(raw)
		if w: return "%s: hand-typed number word '%s'" % [r.id, w.get_string()]
		var text := ItemDb.make(str(r.id)).description
		if text.contains("{"): return "%s: unfilled token in '%s'" % [r.id, text]
	return ""


## PRODUCT.md (94b9cfa): at a cap the text drops the zero clause (or says "(at limit)"); it never
## shows "0%", "-0", "+0 s" ... QA: ghost_slippers "-0 max heart" at 1 max health, "0% closer",
## "0% sooner", "0% slower", "0% less far". 1-8 copies of every item, then adversarial combos.
func _zero_text_problem(id: String, text: String, ctx: String) -> String:
	var num := RegEx.create_from_string("(?<![\\w.])[-+]?\\d+(?:\\.\\d+)?%?")
	var params := []
	for v in ItemDb.row(id).get("params", {}).values():
		params.append(ItemDb.fmt_num(float(v)))
	for m in num.search_all(text):
		var g := m.get_string()
		var bare := g.lstrip("+-").trim_suffix("%")
		if is_zero_approx(float(bare)) and not params.has(bare):
			return "%s %s: zero clause '%s' in '%s'" % [id, ctx, g, text]
	if text.contains("\u0001") or text.contains("{"): return "%s %s: marker left in '%s'" % [id, ctx, text]
	if text.contains("  ") or text.contains(", ,") or text.contains(". .") or text.contains(" ,") or text.contains(" ."):
		return "%s %s: dangling punctuation in '%s'" % [id, ctx, text]
	if text == "" or not text.ends_with(".") and not text.ends_with(")"): return "%s %s: bad ending '%s'" % [id, ctx, text]
	if text.substr(0, 1) != text.substr(0, 1).to_upper(): return "%s %s: lower-case start '%s'" % [id, ctx, text]
	return ""


func test_desc_no_zero_clause() -> String:
	# 1-8 copies of each item alone (fresh run).
	for r in ItemDb.ITEMS:
		var id := str(r.id)
		PlayerStats.reset()
		for n in range(0, 9):
			var bad := _zero_text_problem(id, ItemDb.make(id).description, "alone, %d owned" % n)
			if bad != "": return bad
			PlayerStats.grant_item(ItemDb.make(id))
	# Adversarial combos: every item stacked in forward / reverse / seeded-random order, text of
	# every item re-read after each grant (other items' caps and floors reach into its numbers).
	var ids: Array = []
	for r in ItemDb.ITEMS:
		ids.append(str(r.id))
	var orders: Array = [ids.duplicate(), ids.duplicate()]
	orders[1].reverse()
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for k in 4:
		var o := ids.duplicate()
		for i in range(o.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = o[i]; o[i] = o[j]; o[j] = tmp
		orders.append(o)
	for order in orders:
		PlayerStats.reset()
		for round in 4:
			for gid in order:
				PlayerStats.grant_item(ItemDb.make(gid))
				for id in ids:
					var bad := _zero_text_problem(id, ItemDb.make(id).description, "after %s round %d" % [gid, round])
					if bad != "": PlayerStats.reset(); return bad
	PlayerStats.reset()
	# The QA cases by name.
	for _i in 2:
		PlayerStats.grant_item(ItemDb.make("ghost_slippers"))   # 3 -> 1 max health
	var gs := ItemDb.make("ghost_slippers").description
	if PlayerStats.get_stat(&"max_health") != 1.0: return "ghost_slippers setup: max_health %s" % PlayerStats.get_stat(&"max_health")
	if gs.contains("max heart"): return "ghost_slippers at 1 max health still shows a heart clause: " + gs
	PlayerStats.reset()
	return ""


const _VASE := {slot = "vase_idle", script_path = "res://scripts/world/vase.gd", throwable = true}

## Independent measurement of a desc token key on the live PlayerStats (public API only).
func _measure(key: String, id: String) -> float:
	if PlayerStats.BASE.has(StringName(key)):
		return PlayerStats.get_stat(StringName(key))
	match key:
		"vase_noise":
			return PlayerStats.get_stat(&"noise_mult") * PlayerStats.noise_hook_mult(Vector2.ZERO, 100.0, 1.0, _VASE)
		"stun":
			var d := _VASE.duplicate()
			d["stun_mult"] = 1.0
			PlayerStats.dispatch_throw(d, null)
			return float(d.stun_mult)
		"carry":
			return PlayerStats.carry_speed_mult([_VASE])
		"give_up":
			return PlayerStats.memory_drain_mult(null, true)
		"uses":
			var n := 0
			for it in PlayerStats.owned_items:
				if str(it.id) == id: n += int(it.max_charges)
			return float(n)
	return NAN


## The text a token must show, from measured before/after values (PRODUCT.md formats).
static func _expect(kind: String, v0: float, v1: float) -> String:
	match kind:
		"mul": return "%d%%" % int(round(absf(v1 / v0 - 1.0) * 100.0)) if v0 != 0.0 else "0%"
		"inv": return "%d%%" % int(round(absf(v0 / v1 - 1.0) * 100.0)) if v1 != 0.0 else "0%"
		"add": return "%d%%" % int(round(absf(v1 - v0) * 100.0))
		"sec": return ItemDb.fmt_num(absf(v1 - v0))
	return str(int(round(absf(v1 - v0))))


## For every item and 1..6 copies: the description offered for copy n (n-1 owned) shows, for
## each token, the delta copy n REALLY makes (measured by granting it, caps included), and
## carries the "adds nothing" line iff no token improves anything and it isn't a first copy
## of a non-numeric upside (Minimap / Greedy Sack's gold).
func test_desc_scan() -> String:
	var tok := RegEx.create_from_string(ItemDb.TOKEN_RE)
	var num := RegEx.create_from_string("\\d+(?:\\.\\d+)?%?")
	for r in ItemDb.ITEMS:
		var id := str(r.id)
		var toks := tok.search_all(str(r.desc))
		PlayerStats.reset()
		for n in range(1, 7):
			var text := ItemDb.make(id).description
			var before: Array = []
			for m in toks:
				before.append(_measure(m.get_string(2) if m.get_string(1) != "uses" else "uses", id))
			PlayerStats.grant_item(ItemDb.make(id))
			var want: Array = []
			var upside := false
			for i in toks.size():
				var kind := toks[i].get_string(1)
				var key := toks[i].get_string(2)
				if kind == "p":
					want.append(ItemDb.fmt_num(float(r.params[key])))
					continue
				var after := _measure(key if kind != "uses" else "uses", id)
				var shown := _expect(kind, before[i], after)
				if shown == "0%" or shown == "0":
					continue   # PRODUCT.md: a zero clause is dropped from the text, never shown
				want.append(shown)
				var good := int(ItemDb.GOOD.get("uses" if kind == "uses" else key, 0))
				if shown != "0%" and shown != "0" and good != 0 and signf(after - before[i]) == signf(good):
					upside = true
			var got: Array = []
			for m in num.search_all(text):
				got.append(m.get_string())
			if got != want: return "%s copy %d: text %s vs measured %s ('%s')" % [id, n, got, want, text]
			var nothing := not upside and not (n == 1 and not ItemDb._numeric_upside(id))
			if text.begins_with(ItemDb.NOTHING_TEXT) != nothing:
				return "%s copy %d: 'adds nothing' %s but upside=%s ('%s')" % [id, n, text.begins_with(ItemDb.NOTHING_TEXT), upside, text]
	# Spot checks PD named.
	PlayerStats.reset()
	PlayerStats.grant_item(ItemDb.make("heavy_vases"))
	var hv2 := ItemDb.make("heavy_vases").description
	if not hv2.contains("stun puppets 25% longer"): return "Heavy Vases 2nd copy: " + hv2
	PlayerStats.grant_item(ItemDb.make("heavy_vases"))
	if not ItemDb.make("heavy_vases").description.begins_with(ItemDb.NOTHING_TEXT): return "Heavy Vases 3rd copy not 'adds nothing'"
	PlayerStats.reset()
	PlayerStats.grant_item(ItemDb.make("greedy_sack"))
	var gs2 := ItemDb.make("greedy_sack").description
	if not gs2.contains("33% louder"): return "Greedy Sack 2nd copy (x1.5 -> cap x2): " + gs2
	PlayerStats.reset()
	var cloak := ItemDb.make("shadow_cloak").description
	return "" if cloak.contains("67%") else "shadow cloak text: " + cloak


## max_copies on every item: PD's explicit ones, and the cap-derived ones.
func test_max_copies() -> String:
	var want := {music_box = 3, minimap = 1, heavy_vases = 2, cracked_mirror = 4, greedy_sack = 1, flash_bulb = 2, rabbits_foot = 2}
	for id in want:
		if ItemDb.max_copies(id) != want[id]: return "%s max_copies %d, want %d" % [id, ItemDb.max_copies(id), want[id]]
		if ItemDb.make(id).max_copies != want[id]: return "%s Item.max_copies not set" % id
	for id in ItemDb.ids():
		var mc := ItemDb.max_copies(id)
		if mc < 1: return "%s max_copies %d" % [id, mc]
		if ItemDb.make(id).to_dict().get("max_copies", -1) != mc: return "%s to_dict lacks max_copies" % id
		# The derived cap is real: copy mc still adds, copy mc+1 adds nothing (rows set by PD excepted).
		if not ItemDb.row(id).has("max_copies"):
			PlayerStats.reset()
			for i in mc - 1: PlayerStats.grant_item(ItemDb.make(id))
			if ItemDb.make(id).description.begins_with(ItemDb.NOTHING_TEXT): return "%s copy %d (its max) adds nothing" % [id, mc]
			PlayerStats.grant_item(ItemDb.make(id))
			if not ItemDb.make(id).description.begins_with(ItemDb.NOTHING_TEXT): return "%s copy %d past max still adds" % [id, mc + 1]
	return ""


## Over many seeds and random owned loadouts, shops and chests never offer a copy past
## max_copies or one whose (honest) text says it adds nothing.
func test_offers_never_useless() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids := ItemDb.ids()
	for trial in 80:
		PlayerStats.reset()
		for k in rng.randi_range(0, 30):
			PlayerStats.grant_item(ItemDb.make(ids[rng.randi() % ids.size()]))
		var st := rng.randi_range(1, 4)
		var offers: Array = Shop.roll_stock(st, trial)
		var chest := ItemDb.roll_chest(st, trial)
		if chest != null: offers.append(chest)
		if offers.is_empty(): return "trial %d: empty stock (no gold fallback)" % trial
		for it in offers:
			if it.id == Shop.GOLD_POUCH_ID: continue
			if PlayerStats.copies(it.id) >= ItemDb.max_copies(it.id): return "trial %d: offered %s copy %d > max %d" % [trial, it.id, PlayerStats.copies(it.id) + 1, ItemDb.max_copies(it.id)]
			if it.description.begins_with(ItemDb.NOTHING_TEXT): return "trial %d: offered useless %s ('%s')" % [trial, it.id, it.description]
	return ""


## Own every item up to its max: the shop offers a gold pouch (buying it pays gold, owns
## nothing), the chest gives gold instead of an item, nothing crashes.
func test_exhausted_pool_gives_gold() -> String:
	for id in ItemDb.ids():
		for i in ItemDb.max_copies(id): PlayerStats.grant_item(ItemDb.make(id))
	var owned := PlayerStats.owned_items.size()
	var stock := Shop.roll_stock(3, 1)
	if stock.size() != 1 or stock[0].id != Shop.GOLD_POUCH_ID: return "exhausted stock %s, want one gold pouch" % [_ids(stock)]
	var pouch: Item = stock[0]
	if pouch.price != 0 or int(pouch.params.gold) != ItemDb.fallback_gold(3): return "pouch price %d gold %s" % [pouch.price, pouch.params]
	var find := PlayerStats.get_stat(&"gold_find_mult")
	var paid := int(round(ItemDb.fallback_gold(3) * find))
	if pouch.description.contains("{") or not pouch.description.contains(" %d gold" % paid): return "pouch text (want %d): %s" % [paid, pouch.description]
	var g := PlayerStats.gold
	if not Shop.buy(pouch): return "couldn't take the pouch"
	if PlayerStats.gold != g + paid: return "pouch paid %d gold, text said %d" % [PlayerStats.gold - g, paid]
	if PlayerStats.owned_items.size() != owned: return "pouch became an owned item"
	if ItemDb.roll_chest(3, 1) != null: return "exhausted chest still rolled an item"
	var c := _chest()
	g = PlayerStats.gold
	var got := c.open()
	if got != null: return "exhausted chest granted %s" % got.id
	if not c.is_open: return "exhausted chest didn't open"
	var cg := int(round(ItemDb.fallback_gold(maxi(c.stage, 1)) * find))
	if PlayerStats.gold != g + cg: return "chest gave %d gold, want %d" % [PlayerStats.gold - g, cg]
	# FE path too.
	var offers: Array = FESignals.get_shop_offer(3, 2, 42)
	return "" if offers.size() == 1 else "FE got %d offers from an exhausted pool" % offers.size()


## gold_coin sprite (stacked for amount > 1), never a ColorRect when the slot exists.
func test_gold_pickup_sprites() -> String:
	var g := Node2D.new()
	g.set_script(load("res://scripts/world/gold_pickup.gd"))
	g.set("amount", 3)
	_add(g, Vector2(80, 80))
	if g.amount != 3:
		return "amount changed"
	if not PropVisual.has_art(PropVisual.GOLD_SLOT):
		return "gold_coin missing from the manifest (unexpected on development)"
	if PropVisual.has_rect_placeholder(g):
		return "gold pile still has a ColorRect/Polygon2D placeholder"
	var coins := 0
	for c in g.get_children():
		if c is AnimatedSprite2D and (c as AnimatedSprite2D).animation == PropVisual.GOLD_SLOT:
			coins += 1
	if coins != 3:
		return "amount 3 should draw 3 coins, got %d" % coins
	# Collection radius and node origin are unchanged: a player 14 px away collects, 15 does not.
	var p := Node2D.new()
	p.add_to_group("player")
	_add(p, Vector2(80, 80) + Vector2(14.1, 0))
	g._physics_process(0.0)
	if g.is_queued_for_deletion():
		return "collected from 14.1 px (radius should stay 14)"
	p.global_position = Vector2(80, 80) + Vector2(14.0, 0)
	var gold_before: int = PlayerStats.gold
	g._physics_process(0.0)
	if not g.is_queued_for_deletion():
		return "should collect at 14 px"
	if PlayerStats.gold != gold_before + 3:
		return "collected amount: want +3, gold %d -> %d" % [gold_before, PlayerStats.gold]
	return ""


## Generated stage-1 gold / generic obstacles: no rect placeholder when the sprite exists.
func test_stage1_pickup_sprites() -> String:
	var found_gold := 0
	var found_obs := 0
	for seed_value in [3, 7, 42]:
		var w := Node2D.new()
		w.set_meta(&"it_test", true)
		root.add_child(w)
		LevelGenerator.build(LevelGenerator.generate(seed_value, 1), w)
		for n in _walk(w):
			if n.is_in_group("gold"):
				found_gold += 1
				if PropVisual.has_art(PropVisual.GOLD_SLOT) and PropVisual.has_rect_placeholder(n):
					return "seed %d gold still uses a ColorRect placeholder" % seed_value
				if PropVisual.has_art(PropVisual.GOLD_SLOT) and not _has_anim(n, PropVisual.GOLD_SLOT):
					return "seed %d gold missing gold_coin sprite" % seed_value
			elif n.get_script() and str(n.get_script().resource_path).ends_with("obstacle.gd"):
				found_obs += 1
				# Hitbox footprint and break-on-touch radius stay 20×20 / 12.
				if n is WorldObject:
					if (n as WorldObject).size != Vector2(20, 20):
						return "obstacle size changed: %s" % (n as WorldObject).size
					if not is_equal_approx((n as WorldObject).touch_radius, 12.0):
						return "obstacle touch_radius changed: %s" % (n as WorldObject).touch_radius
				var any_slot := PropVisual.first_slot(PropVisual.OBSTACLE_SLOTS)
				if any_slot != "" and PropVisual.has_rect_placeholder(n):
					return "seed %d obstacle still uses a ColorRect placeholder" % seed_value
				if any_slot != "" and not _has_any_anim(n, PropVisual.OBSTACLE_SLOTS):
					return "seed %d obstacle missing a floor-junk sprite" % seed_value
		w.free()
		LevelNav.current = null
	if found_gold == 0:
		return "no gold piles in stage-1 seeds 3/7/42"
	if found_obs == 0:
		return "no generic obstacles in stage-1 seeds 3/7/42"
	return ""


func _has_anim(n: Node, slot: String) -> bool:
	for c in n.get_children():
		if c is AnimatedSprite2D and (c as AnimatedSprite2D).animation == slot:
			return true
	return false


func _has_any_anim(n: Node, slots: PackedStringArray) -> bool:
	for s in slots:
		if _has_anim(n, s):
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

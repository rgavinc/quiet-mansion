# Backend — Quiet Mansion (round 1)

## Owned

| Path | Role |
|------|------|
| `scripts/autoload/game_state.gd` | Exit win, caught lose, noise bus, 3 puppets |
| `scripts/player/player_controller.gd` | WASD + knock (Space/RMB) |
| `scripts/player/flashlight.gd` | Mouse-aim cone |
| `scripts/enemies/enemy_base.gd` | `Enemy` base: state machine, senses, walk/float movement, stairs, hits |
| `scripts/enemies/puppet_hand.gd` | Type 1 (`puppet_hand`): an `Enemy` that only sets its type id and art slots |
| `scripts/world/obstacle.gd` | Break → `make_noise` |
| `scripts/world/exit_zone.gd` | Reach → win |
| `scripts/map/main.gd` | Round 1 layout wiring |

## Loop

Noise alerts puppets within hear radius. Knocking a calm puppet has a 50% kill chance; miss or enraged miss escalates. More noise while chased can wake the rest.

## PlayerStats (redesign foundation, step 1)
- Autoload `PlayerStats` (`scripts/autoload/player_stats.gd`) is the only place player numbers live (`BASE` dict).
- Read: `PlayerStats.get_stat(&"pickup_time")`. Items change stats only via `add_modifier(stat, add, mul, source)` / `remove_modifiers_from(source)`.
- Health: 3 hits (`take_hit`) = `died` + `GameState.on_caught()`. Gold: `add_gold`, `try_spend`.
- Signals for FE: `health_changed(current, max)`, `gold_changed(current, delta)`, `stat_changed(stat, value)`, `died`.
- Input map actions (no hard-coded keys): `move_left/right/up/down`, `jump` (Space), `flashlight_toggle` (RMB toggle), `interact` (LMB: tap < `tap_threshold` = throw, hold = pickup), `inv_next`/`inv_prev` (wheel).

## NoiseBus, WorldObject, Inventory, pickup and throw (foundation step 2)
- `NoiseBus.emit_noise(at, radius, loudness, source)`: every sound goes here. Enemies hear it if they're inside `radius`, on screen or not. `DEFAULT_RADIUS` is 760px, slightly past the screen edge.
- `WorldObject` (`scripts/world/world_object.gd`) is the base for all props. Override the defaults in a subclass `_init()`: `can_pick_up`, `throwable`, `breakable`, `break_on_touch`, `noise_radius`, `pickup_time_mult`, `gold_inside`, `blocks_throws`, `art_slot`.
- `WorldObject.broke(at)` fires once after `broken = true` and immediately before `queue_free` on every break (touch, knock, hit by a throw, and thrown-item shatter via `WorldObject.announce_broke`); not on pickup collection, Music Box lure land, or level unload.
- `Vase` is pickable and throwable, uses the default radius, and has a 45% chance of 1 to 3 gold. `obstacle.gd` is a generic breakable that can't be picked up. It draws a floor-junk sprite from `PropVisual.OBSTACLE_SLOTS` (`prop_obstacle` book stack, `prop_obstacle_b` toy box, `_c` broken chair, `_d` coal bucket, then `obstacle_idle` as a last-resort name) when that slot exists, scaled to the existing 20x20 footprint with the feet on the floor; otherwise the same brown ColorRect. LevelGenerator picks the slot from the level seed and the obstacle's position (same seed, same sprite). The book stack is the most common. The toy box is never placed within 48px of a chest; that roll is re-drawn from the other variants.
- Loose gold (`gold_pickup.gd`) draws the `gold_coin` spin (stacked, offset coins for amounts > 1, up to 5 sprites; the collected amount is unchanged). The node stays at the generator position and the pickup radius stays 14 px; coin bottoms sit on the slab. A 6x6 ColorRect is only used if `gold_coin` is missing. Thrown vases use `vase_thrown` (flip_h when flying left), or the same 10x12 ColorRect if that slot is missing. Helpers live in `scripts/world/prop_visual.gd`.
- Player: a LMB tap throws the held item at `FESignals.selected_enemy`. With empty hands, a tap knocks over the nearest prop you're facing. Holding LMB longer than `tap_threshold` starts a pickup that lasts `pickup_time * pickup_time_mult`. During a pickup you can't move or toggle the light. The pickup cancels if you leave range, get hit, or let go, and a cancel ends the press completely (`_cancel_pickup` clears the held flag and time): even with the button still down, nothing resumes; a new press starts from 0 (PRODUCT.md "Holds", first-look blocker). The wheel cycles the `Inventory` (capacity is `inventory_slots`).
- A thrown object flies at the target. Physics bodies (walls) and props with `blocks_throws` stop it. It always shatters with its own noise radius where it stops, so a miss is still loud. A calm puppet that gets hit dies, and an enraged one is stunned for 1.5s.
- Hovering the mouse over a lit puppet selects it through `FESignals.select_enemy`. The selection stays when the light goes off.
- Not done yet: the jump and gravity wait for Lead's floor layout.

## Items, shop and chests
- `Item` (`scripts/items/item.gd`, a Resource) has `id`, `display_name`, `description`, `icon_slot`, `price`, `rarity` and `mods` (`[{stat, add, mul}]`). `apply()` and `remove()` only call `PlayerStats.add_modifier` / `remove_modifiers_from`. Each instance uses its own source key (`item:<id>#<instance>`), so two copies stack and come off separately. A second `apply()` does nothing. `to_dict()` gives the FE offer fields.
- `ItemDb` (`scripts/items/item_db.gd`) is the single table: 20 trade-off items (14 stat items + 6 behaviour items, see below). Each one has at least one upside and one downside, and only uses stats that gameplay reads. `ItemDb.make(id)` returns a fresh instance.
- Rarity: common (weight 60, stage 1+), uncommon (30, 1+), rare (14, 2+), legendary (6, 4+).
- `Shop.roll_stock(stage, seed) -> Array[Item]` returns 4 different items, weighted by rarity and gated by stage, each priced `ItemDb.shop_price(id, stage)` (see Gold economy). The same (stage, seed) always gives the same stock. The shop shows all 4 offers (`STOCK_SIZE`; FE #34).
- `Shop.buy(item) -> bool` spends through `try_spend`. It then marks the item `sold` and calls `PlayerStats.grant_item` (apply + add to `owned_items` + `items_changed`). It returns false and changes nothing if gold is short or the item is already sold or applied.
- `PlayerStats.owned_items`: items stay owned across Continue (PlayerStats is an autoload). `reset()` clears them along with every modifier. Signal: `items_changed(items)`. Helpers: `owns(id)` and `has_minimap()`.
- Honest item text (PRODUCT.md): every number in a `desc` is a token (`{mul:}`, `{inv:}`, `{add:}`, `{sec:}`, `{param:}` ...) filled by `ItemDb.describe(row, stats)` from the EFFECTIVE, CAPPED value read through `PlayerStats.effect(key, extra_copies)` / `stat_with`, including what the NEXT copy would add (so a copy that is already capped says so). `test_desc_scan` builds 1–6 copies of every item and checks each text against the measured numbers; hand-typed numbers are rejected.
- `max_copies` (`Item.max_copies`, `ItemDb.max_copies(id)`, also in `to_dict()`): the row's value if set (Music Box 3, Rabbit's Foot 2, Flash Bulb 2, Minimap 1), else derived: the last copy that still adds something before its upside hits `STAT_BOUNDS`. `ItemDb.would_add(id, stats)` is false once `copies(id) >= max_copies` or another copy changes nothing. `Shop.roll_stock(stage, seed, stats)` and `Chest.open` (`ItemDb.roll_chest(stage, seed, stats)`) never offer such an item, so the same (stage, seed, owned items) gives the same stock. Short of items the shop tops up from the rest of the catalogue; with nothing useful left it offers ONE free `gold_pouch` (`ItemDb.fallback_gold(stage)` gold via `add_gold`), and a chest gives that gold instead.
- Music Box lure pocket (PRODUCT.md: lures never use hand slots): each copy refills one lure per stage in `begin_stage` (`Item.charges`, per copy, #38). Hands (`Inventory`) never hold a lure, so owning boxes never blocks a vase pickup. FE API on `PlayerStats`: `lure_charges()`, `lure_max()` (sums over copies), signal `lures_changed(charges, max)` (fires on throw, refill, buy, reset), `tap_throws_lure()` (true when a tap with nothing ringed would throw a lure now: lures left, and the tap is not a knock because hands are full or no prop is in reach; false with no live player). `PlayerController._tap` throws `PlayerStats.next_lure()` in the facing direction; `dispatch_throw` spends exactly that copy's charge. `lure_hint.gd` listens to `lures_changed`.
- Max health: a higher max heals by the same amount. A lower max only clamps current health, so it never costs you an extra heart.
- Stat bounds (PRODUCT.md "Stat caps"): `PlayerStats.STAT_BOUNDS` is the one table, a `[min, max]` in each stat's OWN units for EVERY `BASE` stat (a test enforces a row per stat). `get_stat` = `stat_with(stat, [])` clamps through `clamp_stat`; `clamp_mult(stat, m)` does the same on a multiplier vs base. `MIN` is gone. Hook-only keys (no BASE row) are multipliers on 1 and clamp in their dispatcher; noise and move speed also clamp stat × hook.

  | Stat | min | max | Note |
  |---|---|---|---|
  | `max_health` | 1 | **6** hearts | PD |
  | `move_speed` (+ carry hooks) | **105** (PD: above the walker's 95 chase speed) | 280 px/s | ×0.5–×2 |
  | `jump_velocity`, `gravity` | pinned | pinned | no item changes jump height (rails rule) |
  | `climb_speed` | 36 | 225 px/s | |
  | `pickup_time` | 0.3 | 3 s | |
  | `pickup_range` | 20 | 80 px | |
  | `tap_threshold` | 0.1 | 0.4 s | no item changes it |
  | `throw_speed` | 260 | 1040 px/s | no item changes it |
  | `light_range` | 130 | 520 px | |
  | `light_angle_deg` | 10 | **70**° | PD |
  | `light_startle_time` | **0.4** | **1.5** s | PD |
  | `light_detect_mult` | ×0.3 | ×3.0 | |
  | `noise_mult` (+ `on_noise` hooks) | ×0.3 | ×3.0 | PD |
  | `invuln_time` | **0.5** | **2.0** s | PD |
  | `inventory_slots` | 1 | **5** | PD |
  | `gold_find_mult` | ×0.25 | ×3.0 | |
  | `minimap` | 0 | 1 | flag |
  | `give_up_speed` (`memory_drain_mult`, hook only) | ×0.3 | ×3.0 | Cracked Mirror ×1.4 per copy |
  | `stun_mult` (Heavy Vases ×2 per copy, hook only) | ×0.5 | ×2.5 | 1 copy ×2, 2+ copies ×2.5 |
  | `item_noise_mult` (Greedy Sack ×1.5 per copy) | ×0.5 | ×2.0 | then `noise_mult` on stat × hooks |
  | `item_carry_mult` (Heavy Vases ×0.85 per copy) | ×0.7 | ×1.0 | then `move_speed` on stat × hooks |

  Stacked behaviour effects (PD): every behaviour effect that multiplies across copies has a row above, bounding the product of all copies. `stun_mult` is clamped in `PlayerStats.dispatch_throw` after the hooks write it and again in `Enemy.on_hit_by_throw` where the stun is computed. `item_noise_mult` / `item_carry_mult` are clamped in `noise_hook_mult` / `carry_speed_mult`, and Cracked Mirror's ×1.4 off-screen drain uses `give_up_speed`. Effects that don't multiply: Greedy Sack gold (it only fills empty vases), Cracked Mirror arrow distance (min), and Flash Bulb / Rabbit's Foot / Music Box (one copy per event).

  Additive stats keep the absolute `MIN` floors (max_health 1, pickup_time 0.1 s, tap_threshold 0.05 s, light_startle_time 0.2 s, inventory_slots 1, light_angle_deg 10). Tests: each bound stat stacked 10× at ×2 / ×0.5 lands exactly on its own max / min; 10 Greedy Sacks / Cracked Mirrors / Heavy Vases clamp through the hooks; every stat an item multiplies must have a bound.
- Item text: `desc` in ItemDb holds tokens, not numbers, for every percentage; `ItemDb.describe(row)` fills them from the row's own mods / params (`{mul:stat}` = \|mul−1\|, `{inv:stat}` = \|1/mul−1\| for time-based effects like `light_detect_mult` ×0.6 → "67% longer", `{add:stat}`, `{param:key}` = \|param−1\|). `test_items` rejects hand-written "N%" and checks every % against the effect measured through PlayerStats with the item granted.
- `Chest` (`scripts/world/chest.gd`, a WorldObject) opens through the normal LMB hold channel (`pickup_time × 1.5`), even when the inventory is full, via the new `WorldObject.on_hold_complete(by)` hook. It opens only once. It grants one item from `ItemDb.roll_chest(stage, seed)`. The seed is `loot_seed`, or a hash of run seed + stage + position. It also adds `gold_inside` and swaps the art from `prop_chest_closed` to `prop_chest_open`. It makes a creak: `DEFAULT_RADIUS × 0.5 × noise_mult`, loudness 0.6. Signal: `opened(item)`.
- Stats waiting on other work: `light_detect_mult` and `light_startle_time` only matter once the enemy state machine (PR #26) lands. Nothing draws a minimap yet: FE should show it when `PlayerStats.has_minimap()` (or `stat_changed(&"minimap", ...)`).

## Item behaviour hooks (`be/item-behaviors`)
Behaviour items are ItemDb rows with `script` (an `Item` subclass in `scripts/items/behaviors/`), `params` (every tunable; scripts read only `params`), optional `charges` (uses per stage) and `downside_behavior` (the cost is in the hook, not a stat mod). `ItemDb.make()` loads the script, deep-copies `params`, sets `max_charges`/`charges`.

Hooks on `Item` (base = no-op) and where they are dispatched (all iterate `PlayerStats.owned_items`):

| Hook | Dispatcher | Called from |
|---|---|---|
| `on_stage_start(player)` | `PlayerStats.begin_stage(player)` (refills charges first, then emits `items_changed` once) | end of `PlayerController._ready` (every stage builds a fresh player: main.gd and #13's LevelGenerator both) |
| `on_hit(amount) -> int` (≤0 cancels) / `on_lethal_hit() -> bool` | inside `PlayerStats.take_hit` | enemy hits |
| `on_throw(item_dict, target)` (may write into the dict) | `PlayerStats.dispatch_throw` | `PlayerController._throw` (throw_at / throw_toward) and `_try_knock` |
| `on_noise(at, radius, loudness, source) -> mult` | `PlayerStats.noise_hook_mult` | `NoiseBus.emit_noise` (scales radius and loudness) |
| `on_startle(enemy) -> bool` (true = handled, no chase) | `PlayerStats.startle_handled` | `Enemy.tick` STARTLED → chase |
| `on_vase_gold(gold, vase) -> int` | `PlayerStats.vase_gold` | `WorldObject.break_apart` and `thrown_object._shatter` (vases only, `Item.is_vase`) |
| `carry_speed_mult(held) -> mult` | `PlayerStats.carry_speed_mult` | `PlayerController.move_speed()` |
| `memory_drain_mult(enemy, off_screen) -> mult` | `PlayerStats.memory_drain_mult` | `Enemy._tick_hunt` SEARCH drain (`Enemy.is_off_screen()`: outside `PlayerStats.visible_world_rect`; fallback \|dx\|>640 or \|dy\|>360 from the boy) |
| `arrow_reveal_distance() -> float` | `PlayerStats.arrow_reveal_distance()` (min over items; `INF` with none) | FE off-screen arrows |

Charges: `Item.charges` / `max_charges` (0/0 for plain items; also in `to_dict()`). `use_charge()` / `set_charges()` re-emit `PlayerStats.items_changed(owned_items)`; so does `begin_stage`. Stacked copies: each copy has its own charges (the FE tile sums them, e.g. 1/2), and one event spends at most one copy. `on_lethal_hit` / `on_startle` stop at the first item that handles the event (Rabbit's Foot, Flash Bulb). `on_throw` goes to every item, so Music Box spends only when the thrown dict is its OWN lure (`owns_lure`: the lure id is per instance). Tests: Music Box ×2 (QA repro), Rabbit's Foot ×2, Flash Bulb ×4. Hooks without charges (on_noise, carry, give-up, Heavy Vases' stun tag) stack as passive effects, bounded per effect by `STAT_BOUNDS` (see Stat caps). Vase gold doesn't stack.

| Item | Rarity | Base price | Upside | Cost | Tunables (`params`) |
|---|---|---|---|---|---|
| Rabbit's Foot `rabbits_foot` | rare | 14 | first lethal hit each stage leaves 1 heart (1 charge) | -1 max heart | — |
| Music Box `music_box` | uncommon | 9 | each stage refills one lure per copy in the lure pocket (charge = this copy's lure; never a hand slot); a tap throws one (at the ringed enemy, or 320 px in the FACING direction, `Vector2(facing, 0)`, with none ringed — never the last mouse aim) it lands (`MusicBoxLure`) and pulses a noise every 0.5 s for 4 s; hearers SEARCH toward the lure, not the boy (`Enemy.hear_lure`) | one lure per copy per stage (max_copies 3); doesn't kill/stun | lure_time 4, lure_interval 0.5, lure_radius 900, lure_loudness 1.2, world_slot |
| Heavy Vases `heavy_vases` | common | 6 | vase throw/knock stun ×2 (`stun_mult` in the dict) | move ×0.85 while any vase is held | stun_mult 2, carry_speed_mult 0.85 |
| Flash Bulb `flash_bulb` | rare | 14 | once per stage a completed startle stuns 2.5 s, then CALM (no chase, no FE chase report) | light_range ×0.9 | stun_time 2.5 |
| Cracked Mirror `cracked_mirror` | uncommon | 9 | off-screen SEARCH memory drains ×1.4 | arrows hidden beyond 1280 px | offscreen_drain_mult 1.4, arrow_reveal_distance 1280 |
| Greedy Sack `greedy_sack` | legendary | 22 | empty vases roll 1–3 gold | vase-break noise ×1.5 | gold_min 1, gold_max 3, noise_mult 1.5 |

Removed (PD's binding decision): dim_filter, lucky_coin, strong_arm, wide_lens, spring_socks, golden_heart. Their icons stay in the manifest as spares. Pool mix is exactly 6 common / 7 uncommon / 5 rare / 2 legendary (`ItemDb.MIX`, asserted in `test_items`); no kept item changed rarity. Extra Heart's cost changed from noise ×1.15 to climb ×0.85. Noise budget: only sneakers, grandfather_watch and greedy_sack pay with louder noise, and it is their only downside (test enforces ≤3 noise-cost items).

| Rarity | Items (base price) |
|---|---|
| common (6) | bright_bulb 7, soft_shoes 7, quick_hands 6, sneakers 6, banister_gloves 5, heavy_vases 6 |
| uncommon (7) | extra_heart 10, minimap 12, big_pockets 10, thick_sweater 9, gold_magnet 11, music_box 9, cracked_mirror 9 |
| rare (5) | night_eyes 15, ghost_slippers 16, grandfather_watch 15, rabbits_foot 14, flash_bulb 14 |
| legendary (2) | shadow_cloak 26, greedy_sack 22 |

Art: the Music Box uses ONE slot, `music_box_world` (Designer PR #30), in flight and landed (`MusicBoxLure.add_visual`: AnimatedSprite2D via AnimLibrary with the manifest pivot, or an amber 12×10 ColorRect when the slot is missing). Icons are `item_icon_<id>`; FE's letter tile covers missing ones.

## Gold economy — PROVISIONAL (pending Lead's per-stage numbers from the #13 sweep)
Model (`StageTable` stages 1–5 as of #13 @316edf3; Monte Carlo, 20k runs): ground floor = rand(rooms_min..max) rooms of 5–10 units × 4 tiles; every floor has the same width; props per room = round(width_tiles × prop_density); a prop is a vase with p = vase_ratio; a vase holds gold with p 0.45, amount 1–3; loose piles = count × rand(amount range); chests give items, not gold; gold_find_mult 1. Lead's rework (≥3 floors / ~240 tiles on stage 1) will raise these.

Everything collected:

| Stage | Vases | Vase gold | Pile gold | Mean | p10 | p90 | Cumulative mean |
|---|---|---|---|---|---|---|---|
| 1 | 9.0 | 8.1 | 6.0 | 14.1 | 9 | 20 | 14.1 |
| 2 | 12.4 | 11.1 | 12.0 | 23.2 | 17 | 30 | 37.2 |
| 3 | 19.0 | 17.1 | 17.5 | 34.6 | 26 | 44 | 71.9 |
| 4 | 24.7 | 22.2 | 27.0 | 49.2 | 40 | 59 | 121.1 |
| 5 | 33.0 | 29.6 | 42.0 | 71.6 | 60 | 84 | 192.7 |

Prices: offer = round(row price × `ItemDb.PRICE_SCALE[shop-1]`), `PRICE_SCALE = [1.1, 1.6, 2.2, 2.9]` for the shops after stages 1–4 (stage 5 is the win; no shop). Retune that one array (or row prices) when real numbers land. Check with "realistic" income = all piles + ~50% of vase gold, 4-offer stock rolled with the real weights:

| Shop | Realistic income mean (p10–p90) | Mean offer | Mean cheapest of 4 | P(afford ≥1 from this stage's gold) | P(≥1 with carry, buying the cheapest each shop) |
|---|---|---|---|---|---|
| 1 | 10.1 (7–14) | 8.7 | 6.7 | 0.92 | 0.92 |
| 2 | 17.6 (13–22) | 13.6 | 9.5 | 1.0 | 1.0 |
| 3 | 26.1 (20–32) | 18.6 | 12.7 | 1.0 | 1.0 |
| 4 | 38.1 (32–45) | 25.4 | 16.5 | 1.0 | 1.0 |

So ≈1 item per shop (income / mean offer 1.16, 1.29, 1.40, 1.50); a rare (shop 2: 22–26 g, shop 3: 31–35 g) or legendary (shop 4: 64–75 g) needs saving across shops. (Scale was lowered from [1.2, 1.8, 2.5, 3.3] when the 6/7/5/2 mix made the average offer pricier.) Greedy Sack adds ≈1.1 g per vase (≈+27 g on stage 4, +36 on stage 5) but can only be bought at shop 4, where little is left to spend on — flag for Designer. Script: re-run the Monte Carlo with the real per-stage numbers and adjust `PRICE_SCALE` so income/mean offer ≈ 1.2–1.5.

## Jump, stairs, animation (foundation step 3)
- `PlayerController.side_scroll` turns on gravity (`PlayerStats.gravity` 980), the Space jump (`jump_velocity` 320, about 52px, so you can't jump to the floor above), and stairs. The generator sets it to true. The old top-down map leaves it off.
- `Stair` (`scripts/world/stair.gd`) is an `Area2D` with local `bottom` and `top` points. Up or down anywhere inside its trigger enters `CLIMB` (see "Stairs" below), you move along the line at `climb_speed`, and you step off at either end. There's no jumping during pickup or climbing.
- The boy, the puppet and the exit door get their animations only from manifest slots through `AnimLibrary` (`boy_idle/run/jump/pickup/carry/throw/climb_stairs/hurt`, `puppet_calm/startle/chase`, `exit_door`). No BE script loads an art path anymore.

## Enemy state machine (`scripts/enemies/enemy_base.gd`, `class_name Enemy`)
Every enemy type is an `Enemy` subclass (or a plain `Enemy` with an `EnemyDef`) that overrides only what differs. `puppet_hand.gd` is type 1 and only sets `type_id`, `movement` and its three art slots.

| State | What it does | Leaves when |
|------|------|------|
| `CALM` | Idles / patrols `patrol_radius` around `home`. Light on it builds `startle` 0→1 over `PlayerStats` `light_startle_time` (1.0 s); light off resets it to 0. | startle hits 1 → `STARTLED`; a noise in range → `CHASE` |
| `STARTLED` | Plays `puppet_startle` once and holds the last frame; waits `startle_delay()`: the scream animation's length (manifest `frames / fps`, 7 / 14 = 0.5 s for the puppet), so the chase starts as the scream ends. | → `CHASE` |
| `CHASE` | Runs at `chase_speed` to the boy. Memory stays 1 while it sees him or while a noise / light lets it track him without sight (`noise_track_time` 3 s, `light_track_time` 1 s). | loses him → `SEARCH`; lands a hit → `RECOVER`; throw → `STUNNED` |
| `SEARCH` | Goes to `last_known`; `memory` drains, faster the farther the boy is: rate = `(1 / memory_time) * clamp(distance / give_up_distance, give_up_far_min 0.5, give_up_far_max 2)`; hard cap: gives up at most `give_up_cap` (6 s) after losing sight, `noise_track_time` (3 s) counting inside it. | sees / hears him → `CHASE`; memory 0 → `RETURN` |
| `RETURN` | Walks home (counts as calm: light can startle it, a throw kills it). | home → `CALM` |
| `RECOVER` | After a landed hit: shoves the boy `shove_distance`, backs off at `backoff_speed` for `recover_time` (1.5 s) and can't hit. | → `CHASE` / `SEARCH` |
| `STUNNED` | A throw hit a non-calm enemy: stands still `stun_time` (1.5 s), holding the startle frame. | → `CHASE` / `SEARCH` |

- Noise (`NoiseBus.noise`, radius × `hearing_mult`) is worse than light: instant `CHASE` for every enemy in range, so several chase at once. A calm enemy hit by a throw or knock dies; any other one is stunned.
- Hits: only the `Hitbox` `Area2D` (`hit_radius` 18) overlapping the boy, in `CHASE` / `SEARCH`. Bodies stay solid (layers world 1 / player 2 / enemy 4).
- Off-screen enemies run the same `_physics_process`; nothing depends on rendering.
- `is_chasing()` = from chase start until give-up or death (CHASE, SEARCH and the RECOVER / STUNNED pauses inside it). `enraged` (legacy, FE polls it) returns the same value.

### Tunables (exports; an `EnemyDef` can set any of them)
`type_id, movement, walk_speed 45, chase_speed 95, float_speed 45, climb_speed 80, hear_radius, hearing_mult 1, sight_range 240 (hard-capped at `SIGHT_RANGE_CAP` 240), memory_time 3, give_up_distance 900, noise_track_time 3, light_track_time 1, startle_reaction_time 0 (= use the startle anim length), recover_time 1.5, backoff_speed 60, stun_time 1.5, patrol_radius 0, shove_distance 48, hit_radius 18, anim_calm / anim_startle / anim_chase`.

### Startle → chase delay
`startle_delay()` = `startle_reaction_time` when it's > 0 (a per-type override in an `EnemyDef`, in seconds). At 0 or below (the default) it's `Enemy.startle_anim_length(anim_startle)` = the slot's `frames / fps` from `ASSETS_MANIFEST.toml` via `AnimLibrary`, so re-timing the scream art re-times the chase with no code change. A missing slot, or one with no frames or fps, falls back to `STARTLE_FALLBACK_TIME` (0.5 s). Measured on real frames: lit 1.00 s → `STARTLED`, then `CHASE` 30 frames (0.50 s) later.

### Ledge backstop (walkers)
Lead's stair-opening rail (#13) is the real fix; this is a backup that holds anywhere. Every frame a grounded side-scroll walker moves, `_ledge_ahead()` casts a ray straight down just ahead of its feet (half its collider width + 2 px + this frame's step) against `LAYER_WORLD`, from `LEDGE_PROBE_LIFT` (4 px) above the feet to `LEDGE_PROBE_DEPTH` (24 px) below them. No floor there means a floor edge or opening, so:
- `CALM` patrol turns back (`_patrol_dir` flips).
- `CHASE`, `SEARCH`, `RETURN` and the `RECOVER` back-off stop at the edge (`velocity.x = 0`, `ledge_stopped = true`) and never step off; they change floors only by stairs. A boy across a gap is waited for, and `SEARCH` memory drains as usual.
- Not applied within ~one body width of a stair entry it's heading for (the stair top sits at the opening), to floaters, to top-down enemies, or when `floor_override` is set (sync tests have no slabs).

### Feet come from the real collider (QA B1)
`_feet()` is the bottom-centre of the enemy's movement `CollisionShape2D` (its first enabled direct `CollisionShape2D` child with a shape), computed with the shape's global transform: `cs.global_transform * (0, half_height)`. Half extents come from `shape_half_extents()`: circle radius, capsule `height / 2` (height includes the caps), rectangle `size / 2`. So it's right both for a shape centred on the origin (the old map, older tests) and for Lead's generator, which puts the circle at `(0, -r)` so the origin is the feet. With no collider, the feet are the origin.
- `_feet()` drives the ledge ray, the stair trigger checks (`s.contains(feet)`, `rect.has_point(feet)`, the entry-x checks), the `LevelNav` and own-floor lookups (`next_waypoint(feet, ...)`, `floor_of(feet)`), the goal-x steering and the climb (`_tick_climb` moves the feet, then sets `global_position = feet - _feet_offset()`).
- `_feet_offset()` = feet − origin. `_foot()` (still used by tests) is now its y: 14 for a centred r=14 circle, 0 for the generator's.
- `_foot_half_width()` is the shape's half width (circle/capsule radius, rect half x), scaled.
- Before the fix, an offset shape put the ray start 10 px inside the slab, so `_ledge_ahead()` was true every frame and every generated walker froze; stair feet checks were 14 px low.

### Perch reach (`State.REACH`)
PRODUCT "Perching has risk": a walker under furniture the boy stands on can reach up and catch him. 1-2 tile furniture is catchable, 3 tiles (and taller) is safe.
- **Trigger.** A chasing walker (`CHASE`) that is within `perch_reach_x` (30 px) of the boy's feet x, with the boy perched (feet at least `PERCH_MIN_PX` = 8 px above the walker's feet) and `perch_height <= reach_height()`, enters `REACH` (`reach_started` signal, `anim_reach` plays, `puppet_reach_up` for the hand).
- **Reach height** `reach_height()`: the `perch_reach_height` export if set, else the manifest `reach_height_px` of the `anim_reach` slot, else `REACH_HEIGHT_FALLBACK` = 40 px (PD call). 40 px catches 1 tile (16) and 2 tile (32), not 3 (48).
- **Catch delay** `reach_delay()`: the `reach_time` export if set, else the slot's manifest `hit_frame / fps` (puppet_reach_up: 6 / 10 = 0.60 s), else `REACH_FALLBACK_TIME` = 0.6 s, and never less than `REACH_MIN_WINDUP` = 0.5 s. The hit lands when the timer runs out (and at least 0.5 s of wind-up has really elapsed since THIS reach started) and the boy is still in reach (`reach_ended(true)`, `take_hit`).
- **Cancel.** If the boy leaves reach (hops off, or climbs above `reach_height`) the reach stops, `reach_ended(false)`, and the walker goes back to `CHASE`. Coming back in reach starts a **new reach with its full wind-up**: the timer and the visible `reach_windup` state / `puppet_reach_up` clip restart together, `reach_started` fires again, so no catch can land within `REACH_MIN_WINDUP` (0.5 s) of any wind-up start (QA saw 0.03-0.5 s catches: the old 1 s resume rule carried the remaining time into the restarted clip; `REACH_RESUME_TIME` is gone). Hopping off at 0.5 s escapes; hopping in place just buys him a fresh telegraph.
- While in `REACH` the walker ignores `hear_noise` / `hear_lure`, and `_try_hit` skips the contact hit on a perched boy, so only the reach catches him.
- **Creak.** `PlayerController` checks for a landing after `move_and_slide`; landing on furniture (`furniture_under()`, a downward ray, `FURNITURE_PROBE_PX` = 80) calls `creak(height)`: a noise at the feet with radius `furniture_creak_radius` (half of `NoiseBus.DEFAULT_RADIUS`) times the `noise_mult` stat, loudness `furniture_creak_loudness` (0.6), then the `creaked(furniture_px)` signal. It applies to any furniture height.
- **`vfx_creak` hook.** `creak()` spawns a non-looping `AnimatedSprite2D` ("VfxCreak", the manifest `vfx_creak` slot, placed with `offset_for`) at the feet, freed on `animation_finished`. With no `vfx_creak` slot in the manifest nothing spawns. Likewise `_play` only asks `AnimLibrary` for `anim_reach` when `has_slot` is true, so there is no "unknown slot" warning before the art (#40) lands.
- Tests (`tests/scene_enemy.gd`, real physics): `perch_reach_delay_fallback_and_overrides`, `perch_{1,2}_tile_caught_after_reach`, `perch_2_tile_caught_after_reach_centred_boy`, `perch_{1,2}_tile_hop_off_at_0_5s_escapes`, `perch_hop_in_place_replays_full_windup_not_a_quick_catch`, `perch_3_tile_out_of_reach`, `perch_creak_on_furniture_scaled_by_noise_mult`, `perch_creak_wakes_calm_walker_below`, `perch_creak_vfx_hook_on_landing`.

### Sprite anchored to the real feet
The manifest pivot is the art's feet, so `_play()` sets `Anim.offset = AnimLibrary.offset_for(slot) + _feet_offset()` (origin -> feet from the collider, same math as `_feet()`), for every slot, walkers and floaters. A centred r=14 circle (tests, the old map, #13's generator) puts the feet 14px below the origin; without the term the art floated 14px. `tick()` re-applies the offset if the collider changes after `_ready`. Pivot row 63 sinks the bottom art row 1px into the floor. Tests: `sprite_feet_*`, `sprite_art_bottom_pixel_on_floor_*` in `tests/scene_enemy.gd` (pivot lands on the collider bottom for centred and (0,-14) shapes; the lowest opaque PNG row of every slot sits within 1px of the slab top).

### EnemyDef plug-in
Set `def` (any `Resource`) before the enemy enters the tree. `apply_def()` copies every field in `DEF_FIELDS` the resource actually has, duck-typed, so an `EnemyDef` class (not written yet) just has to use these names. `movement = &"float"` (stage 4+) makes the enemy ignore gravity and drift straight through slabs and walls; its chase art is `<anim_chase>_float` (`puppet_chase_float`) when the manifest has that slot, else `anim_chase`.

### FE signals (all from BE now)
- `FESignals.report_startle(enemy, 0..1)` whenever startle changes (1 on `STARTLED`, 0 on chase).
- `FESignals.report_chase(enemy, true)` on chase start; `false` on give-up (`RETURN`) and in `_exit_tree` (death / level unload), so FE never keeps a freed enemy.
- `FESignals.report_chase_memory(enemy, memory)` every hunting frame (1 while tracking, draining in `SEARCH`).
- `GameState.puppet_alerted(count)` fires whenever an enemy starts or stops chasing. `GameState.chasing_count()` / `enemy_count()` / `alerted_puppets` are live counts from group `enemies`. There's no `PUPPET_COUNT` cap anymore.

### Floors and stairs (walk movement, side-scroll)
- Gravity from `PlayerStats.gravity`; floor changes only by stairs, on and off screen.
- With Lead's `LevelNav.current` set (PR #13), the enemy asks `nav.next_waypoint(me, target)` and climbs the stair it names. Without it (unit tests, the old map) it scans group `stairs` for the nearest stair toward the target's floor. `LevelNav` is looked up by path, so this compiles before and after #13. `nav_override` is a test hook.
- `Stair` trigger = an `Area2D` rectangle derived only from `bottom` / `top`: x = the stair's run, y = from one rise above the top down to the lower slab (320 px for a 160 px rise). Any width or angle works (4 tiles now, 15 tiles per PRODUCT.md). Player and enemies use the same `Stair.trigger_rect()`. Entering anywhere in it walks you along the floor to the stair end first (no snap), then climbs.
- Top-down (`side_scroll` off) enemies move freely in 2D with no gravity.

### Test hooks and tests
`sight_override`, `lit_override`, `floor_override` (-1 real, 0/1 forced) and `nav_override`. Tests: `tests/test_enemy_fsm.gd` (sync, `tick()`), `tests/scene_enemy.gd` (real physics: hit back-off, walker gravity + stairs, walker without stairs, float through floors, startle → chase on real frames, walker turns at a floor gap while a floater crosses it; and, for a centred collider and one offset to `(0,-14)` with the origin at the feet: flat-floor chase moves >150 px in 600 frames with `ledge_stopped` false on most frames, the gap holds, and a stair climb ends with the collider bottom on the upper floor within 1 px). A check that hits a runtime script error counts as failed.

## Sprite facing (flip_h)
Enemies mirror their art toward where they are going. `Enemy.update_facing(vx)` runs each physics frame after `tick()`:
- `|vx| > FACE_VEL_DEADZONE (8 px/s)` -> `face_dir` follows the sign of the intended velocity (captured before the slide, so a wall-blocked walker keeps its facing).
- Inside the deadzone, while STARTLED/CHASE/SEARCH/REACH/RATTLE/STUNNED/RECOVER, it faces the boy only if `|dx| > FACE_TURN_PX (12 px)`; otherwise it keeps the last facing (no flicker when standing under the boy).
- Hysteresis: after any flip `face_dir` is held `FACE_HOLD_TIME (0.2 s)`, so a boy wobbling +-7 px around a still walker (QA saw 600 flips / 10 s) flips it 0 times, and nothing flips faster than once per 0.2 s. The first turn after standing is immediate; a real reversal turns within ~1 frame.
- `flip_h = (face_dir < 0) != art_faces_left(slot)`. Art is assumed to face right (chase art does). A manifest slot can set `flip = true` or `facing = "left"` (or a negative number) for art drawn facing left.
- The pivot is on the feet column (all puppet slots have pivot.x = frame_w/2, so `offset.x == 0`) and the mirror stays about the feet; the #42 lowest-pixel check holds with flip on/off.
Tests: `face_hysteresis_boy_wobbling_7px_no_flicker`, `face_chasing_left_flips_right_does_not`, `face_no_flicker_at_vx_zero_reach_faces_boy`, `face_flip_keeps_art_pivot_on_feet`.

## Perch reach: sweep notes
Catch sweep (real physics, generated #13 levels, 50 seeds/height) measures reach height from the walker's `_feet()` to the boy's feet. One early "seed never reached" miss was a floor-0 room wall between walker and furniture (walker detoured via stairs), not a gap in REACH; a walker that cannot physically get under the boy will not reach. Extra tests: `perch_height_measured_from_walker_feet_both_shapes`, `perch_2_tile_caught_walker_*`.

## Rattle (PD "No safe camping"; `be/perch-rattle`, builds on perch reach #44)
`State.RATTLE`. A grounded walker (not a floater) in CHASE/SEARCH counts `rattle_wait` (3 s) while `rattle_blocked(p)`: the boy stands (or hops in place, airborne over a known piece) on a piece he is out of reach of, i.e. `reach_height() < perch_height <= rattle_max_height (72)` (3 and 4 tiles; or a 2-tile piece with a lowered `perch_reach_height`) and the walker is within the piece's half-width + 40 px. The count **decays** (1/3 rate, `RATTLE_DECAY`) on frames he isn't blocked and is held while he is perched on a piece (a walker still walking over loses nothing), so hopping off and re-climbing doesn't restart it (QA #49 camping). A state change other than the hop (stun, hit) resets it. Then:
- RATTLE plays `puppet_rattle` (loops, faces the boy; flip like chase), spawns a looping `vfx_rattle` at the furniture-top centre (node `VfxRattle`, freed on end), emits `rattle_started`, and a loud `NoiseBus.emit_noise(top point, rattle_noise_radius, rattle_noise_loudness, self)` + signal `rattled(at)` per rattle: one per anim loop (`rattle_noise_every` 0 = loop time = frames/fps = 0.5 s, so 6 in 3 s; set it to tune). The walker ignores its own noise/lures while rattling.
- Approach: with a grounded walker and the boy standing on a rattle-height piece that stands on our floor, the walker heads straight for the piece base on its own side (`_rattle_approach_ok`: floor under every 24 px + no wall at body height, low furniture the walker passes ignored), independent of `LevelNav.node_for` (which puts a boy inside a blocker on the far segment), and holds there.
- After `rattle_time` (3 s) `_shake_off` -> `_plan_landing` picks the landing in PD's order: (1) the **step top on the walker's side**, (2) the **far step top**, (3) **floor past the whole cluster** (outward search), our side then far, (4) nothing: the walker **keeps rattling** (noise every loop, retry every 0.1 s) and never cancels. A *step* is the piece touching the tall one (`_cluster_edge(...).pieces[0]`) and is valid only if it is catchable: <= 2 tiles (`STEP_MAX_PX` 32), <= `reach_height()` above the walker's feet, boy-wide (>= 2*half-width+2), and free of world and bodies at its top (`_spot_state`); so the normal perch reach applies after touchdown (0.6 s telegraph, `shake_hit_grace` 0.4 s). The boy never lands on the tall piece itself or on any 3+/4-tall top (no drop-back onto the piece). The floor search is measured from the **outer edge of the whole furniture cluster** (`_cluster_edge`: the piece plus every contiguous floor-standing piece beside it), never from the walker's position (walkers pass through LowFurniture and can stand in the footprint): 4 spots 12 px apart, a walker body in a spot is stepped past, a world solid or a hole ends the search, a wall flush against the cluster blocks that side; on our side, a boy-wide gap right behind the walker's body counts. `PlayerController.shake_off(dir, target_x, target_y, stay, clear_x)` kicks the boy (`SHAKE_KICK_SPEED` up) with a **targeted arc**: `_solve_shake` picks the smallest sideways speed (110..260) that clears the tall piece's edge (`clear_x`) before it comes back down, then the sideways speed is zeroed once he is over `target_x` so he drops straight onto the step / floor spot (`shake_off(dir)` alone keeps the old fixed push). Real physics still stops him on walls and floors; input is ignored until he is back on a floor, max `SHAKE_MAX_TIME`. While he is airborne after a shake the walker **holds still** (`_shake_watch` + `_boy_shaken`) so it doesn't walk under the landing. Head nudge (defence in depth): if he ends up standing on an enemy body within `_post_shake_t` (4 s) of a shake, `_nudge_off_enemy` moves him to the nearest free floor beside it. `rattle_ended(true)`, the walker returns to CHASE and `_boy_off_perch` holds until he lands so contact hits resume at touchdown.
- Cancels (`rattle_ended(false)`): boy leaves / is no longer blocked, walker stunned or hit, any other state change; wobble, clock and vfx reset. If he only hopped away, the remaining rattle time is kept for `RATTLE_RESUME_TIME` (3 s) of time spent *away* from the piece (time on top doesn't use it up); stun/hit/other state clears it.
- Fairness: control returns at touchdown and the walker's hit can't land for `shake_hit_grace` (0.4 s, export; PD can veto/tune). The reach wind-up can't *start* until he has touched down and control is back (`_shake_watch` holds the walker still and ends only then, which also begins the grace), so the full telegraph (`reach_delay()` = hit_frame / fps = 0.6 s) is always reactable: first catch >= 0.60 s after control return (test `rattle_after_step_landing_the_perch_reach_catches_him`). Watchdogs: if the boy is stuck mid-air/still for 0.3 s (or airborne 1.6 s) after a shake, the walker clears `_boy_off_perch` and `PlayerController.end_shake()` returns control; the player also drops the lock after 0.3 s without movement.
- Cosmetic: during RATTLE the sprite (only) shifts `rattle_claw_px` (12) toward the piece so claw tips meet its edge; sign follows the piece side, collision unchanged.
- Wobble: each rattle frame (internal clock from manifest fps, so it is deterministic headless) shifts the furniture visual and the boy's `_anim` sprite by `furniture_wobble_px[frame]` (manifest `puppet_rattle`), negated when the walker is flipped. Collision (bodies, shapes, boy position) never moves. **Furniture visual contract:** the walker wobbles the per-piece visual it finds: a Sprite2D/ColorRect child of the piece's body, or any node in group `furniture_visual`, whose top is on the piece top, centred and as wide as the piece (+-4 px). Shared level-wide nodes are skipped; if none is found only the boy's sprite wobbles. Lead's furniture skin code: put each piece's sprite in group `furniture_visual`.
- Tunables (exports / `DEF_FIELDS`): `anim_rattle`, `rattle_wait`, `rattle_time`, `rattle_noise_every`, `rattle_noise_radius`, `rattle_noise_loudness`, `rattle_max_height`, `shake_hit_grace`, `rattle_claw_px`.
Tests: `rattle_*` in `scene_enemy.gd` (3 s start on 3/4-tile and lowered-reach pieces, floater never, noise count 6 + pulls another enemy, cadence, shake-off lands on the walker's side left/right/beside a wall, cancel on leave/stun/state change, camping cycle + resume grace, 200 px approach both sides, real-level far-half repros, wedge gaps 48-68 landing, no free landing keeps rattling and never cancels, cluster-edge landing with a walker inside a 3-tall footprint + adjacent step (QA seed 0 stage 1 f2 x171) and both-sides-walled keeps rattling then shakes once a spot opens, watchdog, hit grace, claw offset sign, wobble manifest steps/sign/collision fixed, vfx, `rattle_step_rule` (ours / far / tall neighbour never a landing / uncatchable step -> floor / reach), `rattle_level_wall` (walker flush against / a gap from the level wall: no bad landing), `rattle_head_nudge`, `rattle_vfx_orphan` (`_exit_tree` frees `VfxRattle` when the walker is freed mid-rattle)).
Rattle landing sweep (probe, not in the suite): real `LevelGenerator` levels, every 3+ tile piece, both sides, boy mid/far, a real walker spawned 200 and 350 px from the piece and chasing; asserts every shake lands on a catchable step top or floor (never a tall top / the piece itself / an enemy / solid), control returned, the walker's reach triggers on step landings, and no VfxRattle left over. Note: a walker whose chase path goes round by the stairs can take > 50 s to arrive (e.g. seed 18 stage 4 f0 x313), which is nav, not rattle.

### QA follow-up: stair immunity
`_boy_off_perch` (no contact hit while a hopped-off boy is airborne) is cleared on stair entry (`p.stair != null`) and on landing (recomputed from `boy_perched` once he stands), so walker contact on a stair hurts. Test: `stair_clears_off_perch_immunity_airborne_keeps_it`.

## Chase fairness (PD rulings; `be/chase-fairness`)
- **Speed floor:** `STAT_BOUNDS[move_speed]` min is now **105** px/s (walker `chase_speed` is 95), max stays 280 (the level validator only reads `stat_max(move_speed)`, unchanged).
- **Carry floor:** `PlayerStats.CARRY_SPEED_FLOOR = 100`. `_carry_mult` clamps the *product* `move_speed x carry` to `[min(100, move_speed), max(stat_max, move_speed)]` and returns it as a multiplier, so effective run speed with any number of vases never drops below 100 px/s (Heavy Vases x3+ at base 140 is capped at x0.714 instead of x0.7 = 98). `item_carry_mult` itself is still bounded [0.7, 1.0].
- **Give-up wait:** `memory_time` default 4 -> **3.0 s** (`@export` on `EnemyBase`, per-type via `DEF_FIELDS`/`EnemyDef`; one number to retune). Distance scaling softened to clamp 0.5..2, plus a hard `give_up_cap` of 6 s after lost sight (tracking time inside it). PROVISIONAL: PD/QA retune pending a corrected tactic probe.
- **Test:** `run_speed_at_least_105_free_100_carrying_every_combo` (`test_item_behaviors.gd`): 8640 combinations of min/base/max move_speed (modifier x0.001 / 1 / x1000) x Soft Shoes 0-3 x Big Pockets 0-3 x Thick Sweater 0-3 x Sneakers 0-2 x Heavy Vases 0-4, holding 0 / 1 / 3 vases through the real `PlayerController.move_speed()`: speed >= 105 empty-handed, >= 100 carrying, > walker chase 95, <= 280; and the floors are hit exactly (min stat 105, min stat + vase 100).
- **Probe:** `p_chase54.gd` (QA's tactic probe: run away / open floor / break LOS / vase / away stairs / hide-wait on every h>=3 piece, both sides, real LevelGenerator levels, 0.25 s reaction); run with `POLS=... RD=15 -s launch.gd -- p_chase54.gd <stage> <seed0> <seed1>`.

## Animation-state hooks (`be/anim-hooks`)

A visual-only layer so Designer/FE can drop in frames and VFX without touching gameplay code. Numbers (speeds, reach timing, startle, etc.) are unchanged.

### States
- **Boy** (derived each frame from physics / player FSM): `idle`, `walk`, `run`, `jump` (rise), `fall`, `land`, `climb`, `carry_idle`, `carry_walk`, `throw`, `hide`, `hurt`, `caught`. `pickup` is also published so the existing pickup clip keeps playing.
- **Enemies** (derived from `Enemy.State`): `CALM` still → `idle`, moving/`RETURN` → `patrol`, `STARTLED` → `alert`, `CHASE` → `chase`, `SEARCH` → `search`, `STUNNED` → `stunned`, `REACH` → `reach_windup` then `reach_strike`, `RATTLE` → `rattle`, `RECOVER` → `recover`.

### Signals (on the player and on each enemy)
- `anim_state_changed(old_state, new_state)` — fires when the derived state changes.
- `anim_event(name)` — one-shot cues for dust, shake, hit-flash, squash-stretch:
  - boy: `land`, `throw_release`, `footstep` (every 32 px of walk/run/carry_walk), `hit`, `caught`
  - enemy: `startle`, `reach_windup`, `reach_strike` (default catch is 36 frames at 60 fps / 0.6 s, the same as `reach_delay()`), `hit` (a landed grab or contact), `footstep` (patrol/chase/search)
- Facing (existing hysteresis on the enemy via `update_facing`; the boy's input facing) and `anim_hook.velocity` / `anim_hook.normalized_speed` (speed over the current move cap) are updated every sync for blend.

### How FE / Designer hook in
1. Connect `anim_state_changed` and `anim_event` on the boy or a puppet.
2. Read `anim_hook.anim_state`, `facing`, `velocity`, `normalized_speed`.
3. Edit `assets/anim_maps/player.tres` or `enemy.tres` (`AnimMap`) to point a state at a new SpriteFrames animation name (manifest slot). If that clip is missing, the layer falls back to the current placeholder (`boy_run` for walk, `boy_jump` for fall, `anim_calm` / `chase_slot()` / `anim_startle` / `anim_reach` / `anim_rattle` on enemies), so nothing breaks visually until the new strip exists.
4. The boy's `hiding` flag is visual-only (set it to play `hide`); it does not change movement.
5. Tests: `tests/test_anim_hooks.gd`. Call `sync_anim(delta)` to publish without a full physics frame.

## Visible world rect (camera zoom)

`PlayerStats.visible_world_rect(center)` is the world-pixel rectangle the player can actually see. With a current `Camera2D` it is centred on `get_screen_center_position()` (already inside the camera limits) and sized `viewport / zoom` (`zoom` is a Vector2). If a limit axis is smaller than the view, the centre sits on that axis. With no camera (headless unit tests) it falls back to a 1280×720 rectangle centred on `center` (the boy), which is the old behaviour.

`PlayerStats.is_off_screen(p, center)` and `Enemy.is_off_screen()` use that rect, so flashlight reach (`PlayerController.lights`) and Cracked Mirror's off-screen SEARCH drain agree with the zoomed view. At zoom 1, with the camera centred on the boy, the result matches the old half-extents of 640×360. At zoom 3 the view is about 427×240, so a puppet one floor away or just past the zoomed half-width is off-screen (and the mirror's faster drain applies) even though it sat inside the old 1280×720 rect. At zoom 1, `light_range` (260, cap 520) is shorter than the half-view, so the on-screen check does not change the cone. NoiseBus radii are unchanged. LevelValidator and the camera rig are not touched here (Lead / FE). Tests: `tests/test_zoom_offscreen.gd`.


## Fairness rulings (PD, Nov 28): sight, range, edge cue, wind-up
Tests: `tests/scene_sight.gd` (real physics; registered in `tests/run_tests.gd`).

### Sight: two rays (`Enemy.can_see`)
- The old ray ran from the walker's origin to the boy's origin (his feet), so any piece 1 tile tall hid him (QA `qa/los_probe.txt`). Now two rays are cast on `LAYER_WORLD` from the walker's head (`eye_point()`: top-centre of its collider, 2 px down) to the boy's **chest** (middle of his collider) and his **head** (`SIGHT_HEAD_INSET` 2 px under the top of his collider), both taken from his real `CollisionShape2D` through `Enemy.sight_targets(p)` / `body_top()` (works for any shape and size).
- **Seen if EITHER ray is clear.** Hidden needs both blocked: a 1-tile piece (16 px, below his head) no longer hides him; 2+ tile furniture, walls and doorway frames do. There is no hide-spot code to change: `hiding` on the boy is visual only, and perching / reach / rattle do not use `can_see`.
- `sight_override` still wins (tests). `lit_override` / `is_lit_by` use `can_see`, so the flashlight startle follows the same rule.

### Sight range
`sight_range` default 560 -> **240**, and `effective_sight_range()` = `min(sight_range, SIGHT_RANGE_CAP = 240)`, so no def or export can raise it. The visible half-width at the 3x camera is about 213 px, so a chase by sight starts on screen or at its edge. (It applies to floaters too.)

### Edge cue for off-screen noise pursuit
A noise (`NoiseBus.noise`, not a lure) that makes an enemy chase while `is_off_screen()` raises the cue, at most once per `OFFSCREEN_CUE_GAP` (1.5 s) per enemy. For FE to hook a sound or an eye glint at the screen edge (BE builds no visuals):
- `Enemy.offscreen_approach(direction: Vector2)`: `direction` is the world-space unit vector from the boy to the enemy (the edge it comes in from).
- `FESignals.offscreen_approach(enemy: Node2D, direction: Vector2)`: the same, one connection for every enemy.
- `anim_event(&"offscreen_approach")` on the enemy's `anim_hook` (no direction; read it from the signals).

### Reach wind-up
See "Perch reach": `reach_delay()` is clamped to >= `REACH_MIN_WINDUP` (0.5 s), every `REACH` starts from the full timer (`_reach_elapsed` counts the real time since this wind-up began and the catch waits for it), and the reach clip is explicitly rewound to frame 0.

### Tests changed / added
- Changed: `perch_hop_in_place_does_not_reset_reach` (asserted the old resume: caught <= 0.2 s after landing) -> `perch_hop_in_place_replays_full_windup_not_a_quick_catch` (asserts a second `reach_started` and a catch >= 0.5 s after it).
- Added (`scene_sight.gd`): `sight_one_tile_obstacle_does_not_hide_the_boy`, `sight_tall_wall_hides_the_boy`, `sight_two_tile_piece_hides_the_boy`, `sight_seen_when_only_the_head_ray_is_clear`, `sight_seen_when_only_the_chest_ray_is_clear`, `sight_rays_follow_the_boys_collider_size`, `sight_open_floor_seen_at_239_not_at_241_even_with_560_export`, `edge_cue_fires_on_noise_pursuit_from_off_screen`, `edge_cue_silent_on_screen_and_throttled`, `reach_windup_never_under_0_5s_even_with_a_short_reach_time`, `no_catch_within_0_5s_of_any_windup_start_including_restarts`.

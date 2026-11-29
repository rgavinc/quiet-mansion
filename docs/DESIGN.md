# DESIGN — Quiet Mansion (round 1)

Style: Dead Cells / fancy modern SNES — full-color creepy, flashlight as bright focus. ~64×64 characters, ~32×32 tiles.

## Replace loop
1. Open `assets/replace_me/` — every slot has `<slot>_template.png` (e.g. `boy_side_idle_template.png`, `boy_mid_jump_template.png`, `puppet_hand_calm_template.png`, `puppet_hand_enraged_template.png`, `exit_door_template.png`, `floor_dark_template.png`, …).
2. Overwrite the matching `assets/art/...` path from `ASSETS_MANIFEST.toml`.
3. Flip `status` to `"human"`. Watermark stays until art+audio are all human.

## Slots
| Slot | Path | Size | Notes |
|------|------|------|-------|
| boy_side_idle | art/characters/boy_side_idle.png | 64² | side view + flashlight |
| boy_mid_jump | art/characters/boy_mid_jump.png | 64² | mid-air |
| puppet_hand_calm | art/characters/puppet_hand_calm.png | 64² | friendly float |
| puppet_hand_enraged | art/characters/puppet_hand_enraged.png | 64² | mouth + teeth |
| exit_door | art/props/exit_door.png | 64² | round exit |
| floor_dark | art/tiles/floor_dark_32.png | 32² | mansion floor |

### Animated / strip slots (status = "ai", templates in `assets/replace_me/<slot>_template.png`)
| Slot | Path | Size | Notes |
|------|------|------|-------|
| boy_idle | art/characters/boy_idle.png | 64² | 8f @8fps loop, pivot [32, 63]: breathing (~2 px chest/head), weight shift, glance, blink, flashlight sway |
| boy_run | art/characters/boy_run.png | 64² | 12f @14fps loop, pivot [32, 63]: two-stride run with a stronger pose arc on the fast passing frames (no motion smear), hair lag, flashlight swing |
| boy_jump | art/characters/boy_jump.png | 64² | 7f @12fps, no loop, pivot [32, 63]: 0 anticipation crouch, **1 rise, 2 apex, 3 fall start** (same indices as before, so today's velocity frame-pick still reads right), 4–5 fall flutter (loop on a long fall), 6 brace for the floor, then `boy_land` |
| boy_land | art/characters/boy_land.png | 64² | 8f @12fps, no loop, pivot [32, 63]: contact, impact squash, deepest knee bend, hold, recoil, recover rise, settle (feet stay on the floor; no standing poses). Pair with `vfx_dust_land`. Needs FE wiring |
| boy_pickup | art/characters/boy_pickup.png | 64² | 6f @10fps loop, pivot [32, 63]: crouch-reach loop, hand_points |
| boy_carry | art/characters/boy_carry.png | 64² | 6f @10fps loop, pivot [32, 63]: carry walk, hand_points |
| boy_throw | art/characters/boy_throw.png | 64² | 6f @18fps (0.33 s = the controller's throw timer), pivot [32, 63]: wind-up, cocked, drive, **release on 3** (0.17 s in, as before), follow-through, recover. `hand_points` one per frame |
| boy_climb_stairs | art/characters/boy_climb_stairs.png | 64² | 8f @10fps loop, pivot [32, 62]: stairs up-right (6 px run / 4 px rise), pivot on the Stair.bottom→top line |
| boy_hurt | art/characters/boy_hurt.png | 64² | 6f @15fps (0.4 s = the controller's hurt timer), pivot [32, 63]: hit squash (light warm flash), knock-back (red tint), recoil overshoot, stagger catch, recover, settle |
| boy_death | art/characters/boy_death.png | 64² | 10f @10fps, no loop, pivot [32, 63]: solid hit squash, stumble back, knees buckle, fall, floor-impact squash, limp, still, then a faded ghost on the last frame only (no motion smear). Needs FE wiring |
| boy_walk | art/characters/boy_walk.png | 64² | 8f @10fps loop, pivot [32, 63]: cautious two-step walk, flashlight held out ahead with a small counter-swing, ~1 px bob, glance back on 5–6; contacts on 0 and 4. **Needs wiring** (`walk` state; `ANIM_SLOTS`) |
| boy_caught | art/characters/boy_caught.png | 64² | 8f @12fps (0.67s), no loop, hold 7, pivot [32, 63]: seized jolt, yanked back, hauled onto his toes, struggles forward, yanked back harder, squirm, terrified freeze, tremble hold. Grip comes from behind him; no puppet baked in. **Needs wiring** (`caught` state; `ANIM_SLOTS`) |
| boy_shaken_off | art/characters/boy_shaken_off.png | 64² | 7f @12fps, no loop, hold 6 until touchdown, pivot [32, 63]: perch jolts (knees buckle), wobble back on one foot, kicked off (pitched forward), airborne flail ×3, brace for the floor, then `boy_land`. Faces the push direction. **Slot name proposed** (no `shaken_off` anim state yet); **needs wiring** on `shaken_off` |
| puppet_calm | art/characters/puppet_calm.png | 64² | 6f @8fps loop, pivot [32, 63]: calm float, finger lag, blink |
| puppet_startle | art/characters/puppet_startle.png | 64² | 7f @14fps, pivot [32, 63]: hero startle: anticipation, flash+smear impact, scream mouth ~½ face height with red inner mouth + big teeth readable at 1×, red glint; hold frame 6 |
| puppet_chase | art/characters/puppet_chase.png | 64² | 12f @16fps loop, pivot [32, 63]: enraged **scuttle** — fingers walk like legs, stronger bob/lean, stronger pose arc on passing + snap, jaws snap on frame 6, red glint every frame, `eye_points` updated. No motion smear (the old smear trails were removed from the strip in the boy-clips PR; poses and eye positions unchanged) |
| puppet_bite | art/characters/puppet_bite.png | 64² | 6f @12fps, no loop, pivot [32, 63]: coil, anticipation squash, lunge (jaws wide), SNAP bite, clamp, settle (no motion smear). `eye_points`. Needs FE/BE wiring |
| puppet_return | art/characters/puppet_return.png | 64² | 8f @8fps loop, pivot [32, 63]: deflated give-up walk (lower body, drooping fingers, tired steps); keeps the chase/bite face: dark eye sockets and a small grimace mouth, no baked glint. `eye_points`. Needs FE/BE wiring (RETURN state) |
| puppet_stunned | art/characters/puppet_stunned.png | 64² | 8f @8fps loop, pivot [32, 63]: **float** form (follows on from `puppet_startle`'s hold): dazed sway ±9°, wilting fingers, slack mouth, dark sockets with rolling pupils, three small amber dizzy sparks circling above the fingers (no white, no halo), warm beam rim. `eye_points` on the sockets (FE draws no glint while STUNNED). **Needs wiring** (`stunned` state) |
| puppet_patrol | art/characters/puppet_patrol.png | 64² | 8f @10fps loop, pivot [32, 63], faces right: **scuttle** form calm walk — unhurried fingertip steps (7 px stride), upright body, gentle bob, mouth shut, sockets glance ahead then back. Between `puppet_return` (slumped) and `puppet_chase` (lunging). `eye_points` on the sockets. **Needs wiring** (`patrol` state) |
| puppet_chase_float | art/characters/puppet_chase_float.png | 64² | 8f @14fps loop, pivot [32, 63]: previous floating snap loop, kept for the stage 4–5 float tier |
| puppet_reach_up | art/characters/puppet_reach_up.png | 64² | 9f @10fps (0.9 s), no loop, pivot [32, 63], **`hit_frame = 6`**, **`reach_height_px = 40`**: walker under a boy perched on 1–2 tile furniture. 0–5 windup telegraph (look up, crouch + red eye glint on 1, coil, stand on thumb + pinky with three fingers stretching straight up, short speed dashes beside the claws on 4–5, max stretch on 5), 6 snap grab = catch frame, 7 clench, 8 settle. Claws carry a 1px light rim on 4–7 for unlit readability over the boy. Claw tips on the catch frame sit 40 px above the pivot (frame y 23; peak 41 px on frame 5): 8 px over a 2-tile (32 px) furniture top, 8 px short of a 3-tile (48 px) top. **No pixel on any frame, FX included, is above 44 px (frame y 19)**: dashes sit beside the claws and the frame 6 impact ticks fan out sideways, so nothing draws over a boy on 3-tile furniture. Code: apply the catch on `hit_frame` (0.60 s in at 10fps, the ~0.6 s reach), so a hop-off during 0–5 escapes. Template: red dotted row = reach line, green dotted row = 2-tile top, catch frame boxed red |
| vfx_creak | art/props/vfx_creak.png | 32x16 | 5f @12fps, no loop, pivot [16, 15]: dust puff + three squiggly creak lines rising, play at the furniture top when the boy steps on (any furniture); free after the last frame. Every frame keeps ≥1 px transparent margin on all four sides (content in cols 1–30, rows 1–14) |
| puppet_rattle | art/characters/puppet_rattle.png | 64² | 6f @12fps (0.5 s), **loops**, pivot [32, 63], `facing = "right"` (art faces right like puppet_chase; flip_h for furniture on its left): the walker braced beside tall furniture, three claws hooked over the near edge at 16 / 22 / 28 px above the floor (`grip_x_px = 26` right of the pivot, all three claws overlap the piece 1–3 px on every frame, wobble included — checked at the exact grip rows; the one exception is furniture_h2_b, see the furniture section; carries `furniture_wobble_px = [-1, 1, -1, 1, -1, 1]`, the single source of the wobble offsets), heaving side to side (pull / shove, dust ticks on the hard beats 2 and 5). Telegraph for the PD rule: unreachable 3 s → rattle (loud), 3 s later the boy is shaken off. Feet on row 63 every frame |
| vfx_rattle | art/props/vfx_rattle.png | 48x16 | 4f @12fps, **loops**, pivot [24, 15] (bottom-centre on the furniture top): shake brackets either side that alternate small/large, dust motes rising off the top, a flat dust puff flipping side each beat. The furniture is **not redrawn** for the shake: the wobble is a code offset – read `furniture_wobble_px` from the **puppet_rattle** slot (it is not stored here) and shift the furniture sprite's visuals (and the boy on it) ±1 px horizontally per puppet_rattle frame (negate when the walker is flipped); collision stays fixed |
| vfx_eye_glint | art/props/vfx_eye_glint.png | 7x7 | 6f @6fps, **loops**, pivot [3, 3] (centre): ONE eye's unlit glow (amber core, red plus, deep-red corners, soft 1-2 px red halo), flicker/blink loop 0 steady, 1 flicker up, 2 dim, 3 steady, 4 near-closed blink, 5 opening. See **Eye glint** below |
| vfx_eye_glint_calm | art/props/vfx_eye_glint_calm.png | 7x7 | 6f @6fps, **loops**, pivot [3, 3] (centre): the CALM counterpart of `vfx_eye_glint`: soft pale amber core + ochre edge, **no red**, lower intensity, gentler flicker; same frame rhythm (0 steady, 1 gentle flicker up, 2 dim, 3 steady, 4 near-closed slit, 5 opening). Used for calm / idle / patrol puppets. See **Eye glint** below |
| vfx_dust_step | art/props/vfx_dust_step.png | 16x8 | 5f @16fps, no loop, pivot [8, 7]: foot-scuff puff. Spawn on run contacts. Needs FE wiring |
| vfx_dust_land | art/props/vfx_dust_land.png | 32x16 | 6f @14fps, no loop, pivot [16, 15]: landing burst. Spawn with `boy_land`. Needs FE wiring |
| vfx_motes | art/props/vfx_motes.png | 64² | 8f @6fps loop, pivot [32, 32]: sparse dust motes for the flashlight cone. Needs FE wiring |
| vfx_candle_flicker | art/props/vfx_candle_flicker.png | 16x16 | 6f @8fps loop, pivot [8, 15]: flame + glow overlay for candelabra / sconce wicks. Needs FE wiring |
| vase_idle | art/props/vase_idle.png | 32² | still, pivot [16, 31]: standing |
| vase_thrown | art/props/vase_thrown.png | 32² | 4f @16fps loop, pivot [16, 16]: spin, centre pivot |
| vase_shatter_enemy | art/props/vase_shatter_enemy.png | 32² | 6f @14fps, pivot [16, 31]: breaks on enemy |
| vase_shatter_wall | art/props/vase_shatter_wall.png | 32² | 6f @14fps, pivot [16, 31]: breaks on wall |
| gold_coin | art/props/gold_coin.png | 16² | 6f @12fps loop, pivot [8, 8]: spin loop, centre pivot |
| gold_pickup_sparkle | art/props/gold_pickup_sparkle.png | 32² | 6f @14fps, pivot [16, 16]: pickup burst, centre pivot |
| vase_gold_burst | art/props/vase_gold_burst.png | 32² | 6f @14fps, pivot [16, 31]: vase breaks, coins spill and land |
| music_box_world | art/props/music_box_world.png | 32² | 6f @8fps loop, pivot [16, 31]: music box lure in the world (also thrown/landed): lid open, ballerina turning, notes drifting up, sound pulse |
| merchant_idle | art/characters/merchant_idle.png | 64² | 6f @8fps loop, pivot [32, 63]: mask merchant, lantern, beckon |
| shop_backdrop | art/ui/shop_backdrop.png | 320x180 | still, pivot [160, 90]: shop interior still |
| game_over_art | art/ui/game_over_art.png | 320x180 | still, pivot [160, 90]: boy caught by hands still; right half free for text |
| win_screen_art | art/ui/win_screen_art.png | 320x180 | still, pivot [160, 90]: boy escapes out the front door into dawn with gold, puppets recoil behind the door leaf; all figures in the left half (x < 160), right half dark ambience only for seed + gold text and the New run button (same layout as game_over_art) |
| item_icon_extra_heart | art/ui/icons/item_icon_extra_heart.png | 32² | still, pivot [16, 16]: +1 heart |
| item_icon_minimap | art/ui/icons/item_icon_minimap.png | 32² | still, pivot [16, 16]: minimap |
| item_icon_bright_bulb | art/ui/icons/item_icon_bright_bulb.png | 32² | still, pivot [16, 16]: light startles faster |
| item_icon_soft_shoes | art/ui/icons/item_icon_soft_shoes.png | 32² | still, pivot [16, 16]: quieter steps |
| item_icon_lucky_coin | art/ui/icons/item_icon_lucky_coin.png | 32² | still, pivot [16, 16]: more gold. spare: not in current pool |
| item_icon_quick_hands | art/ui/icons/item_icon_quick_hands.png | 32² | still, pivot [16, 16], common rim: white glove + speed lines |
| item_icon_dim_filter | art/ui/icons/item_icon_dim_filter.png | 32² | still, pivot [16, 16], common rim: smoky lens filter + moon. spare: not in current pool |
| item_icon_wide_lens | art/ui/icons/item_icon_wide_lens.png | 32² | still, pivot [16, 16], common rim: lens with wide fanned beam. spare: not in current pool |
| item_icon_sneakers | art/ui/icons/item_icon_sneakers.png | 32² | still, pivot [16, 16], common rim: red sneaker + speed lines |
| item_icon_spring_socks | art/ui/icons/item_icon_spring_socks.png | 32² | still, pivot [16, 16], common rim: striped sock on a spring. spare: not in current pool |
| item_icon_banister_gloves | art/ui/icons/item_icon_banister_gloves.png | 32² | still, pivot [16, 16], common rim: glove gripping a banister |
| item_icon_big_pockets | art/ui/icons/item_icon_big_pockets.png | 32² | still, pivot [16, 16], uncommon rim: denim pocket + coin/key, + badge |
| item_icon_strong_arm | art/ui/icons/item_icon_strong_arm.png | 32² | still, pivot [16, 16], uncommon rim: flexed arm + throw arc. spare: not in current pool |
| item_icon_thick_sweater | art/ui/icons/item_icon_thick_sweater.png | 32² | still, pivot [16, 16], uncommon rim: cable-knit sweater + shield |
| item_icon_gold_magnet | art/ui/icons/item_icon_gold_magnet.png | 32² | still, pivot [16, 16], uncommon rim: horseshoe magnet + coins |
| item_icon_night_eyes | art/ui/icons/item_icon_night_eyes.png | 32² | still, pivot [16, 16], rare rim: green night goggles |
| item_icon_ghost_slippers | art/ui/icons/item_icon_ghost_slippers.png | 32² | still, pivot [16, 16], rare rim: ghostly slipper + wisp, −heart |
| item_icon_grandfather_watch | art/ui/icons/item_icon_grandfather_watch.png | 32² | still, pivot [16, 16], rare rim: gold pocket watch |
| item_icon_golden_heart | art/ui/icons/item_icon_golden_heart.png | 32² | still, pivot [16, 16], legendary rim: gold heart + “+2” badge. spare: not in current pool |
| item_icon_shadow_cloak | art/ui/icons/item_icon_shadow_cloak.png | 32² | still, pivot [16, 16], legendary rim: hooded cloak, eyes in the dark |
| item_icon_rabbits_foot | art/ui/icons/item_icon_rabbits_foot.png | 32² | still, pivot [16, 16], rare rim: rabbit's foot on a key ring + heart |
| item_icon_music_box | art/ui/icons/item_icon_music_box.png | 32² | still, pivot [16, 16], uncommon rim: open music box, ballerina, notes |
| item_icon_heavy_vases | art/ui/icons/item_icon_heavy_vases.png | 32² | still, pivot [16, 16], common rim: two chunky vases + stun stars |
| item_icon_flash_bulb | art/ui/icons/item_icon_flash_bulb.png | 32² | still, pivot [16, 16], rare rim: flash reflector + bulb, 1-use pip |
| item_icon_cracked_mirror | art/ui/icons/item_icon_cracked_mirror.png | 32² | still, pivot [16, 16], uncommon rim: cracked hand mirror |
| item_icon_greedy_sack | art/ui/icons/item_icon_greedy_sack.png | 32² | still, pivot [16, 16], legendary rim: coin sack spilling gold |
| exit_door_stage1 | art/props/exit_door_stage1.png | 48x64 | 4f @6fps loop, pivot [24, 63]: stage-1 stone-arch exit, green lamp, glow loop |
| bg_stage1_far | art/backgrounds/bg_stage1_far.png | 320x180 | still, pivot [0, 0]: storm sky, moon, far mansion wing with lit windows, mist + rain, opaque, tiles in x, scroll 0.15 |
| bg_stage1_mid | art/backgrounds/bg_stage1_mid.png | 320x180 | still, pivot [0, 0]: gallery hall (portraits, sconces, columns), arched window glass transparent at x 100–160 / 260–320, tiles in x, scroll 0.45 |
| bg_stage1_near_fog | art/backgrounds/bg_stage1_near_fog.png | 320x180 | still, pivot [0, 0]: semi-transparent fog + low dark silhouettes (bottom 40 px only), tiles in x, scroll 1.2 |
| prop_candelabra | art/props/prop_candelabra.png | 32x64 | 4f @8fps loop, pivot [16, 63]: flame flicker |
| prop_portrait | art/props/prop_portrait.png | 32² | still, pivot [16, 16]: wall-hung portrait |
| prop_grandfather_clock | art/props/prop_grandfather_clock.png | 32x64 | still, pivot [16, 63] |
| prop_cobweb | art/props/prop_cobweb.png | 32² | still, pivot [0, 0]: top-left corner, flip_h for top-right |
| prop_chest_closed | art/props/prop_chest_closed.png | 32² | still, pivot [16, 31] |
| prop_chest_open | art/props/prop_chest_open.png | 32² | still, pivot [16, 31]: same footprint, gold inside |

**Item icon rarity rims** (all `item_icon_<id>` slots are named by the item id in `scripts/items/item_db.gd`): the icons above from `quick_hands` down carry a subtle rim. That covers the 15 from round 8 and the 6 behaviour items `rabbits_foot`…`greedy_sack`. The silhouette outline is mixed 50% toward the rarity colour, plus a faint 1 px outer halo (alpha 70) in that colour: **common `#b9b2c4`** (pewter), **uncommon `#5fd08a`** (green), **rare `#5aa8ff`** (blue), **legendary `#ffb640`** (amber). Keep a 1 px transparent margin so the halo fits in 32×32. The first five icons (`extra_heart`, `minimap`, `bright_bulb`, `soft_shoes`, `lucky_coin`) predate the rims and have none yet. Their slot names already match the item ids. Rows marked **spare: not in current pool** (`dim_filter`, `lucky_coin`, `strong_arm`, `wide_lens`, `spring_socks`, `golden_heart`) were replaced in the pool by the behaviour items. Their art and manifest entries are kept for later use. Contact sheet: `/workspace/qm-style-target/item_icons_4x.png` (not in the repo).

## Stage 1 environment — built to `docs/LEVELGEN.md`
Numbers used (from LEVELGEN on `development`): **tile = 16 px**; a floor band is **10 tiles = 160 px** (floors 160 px apart, floor N surface at `level_origin_y − N·160`), bottom row of the band = floor slab (collision); top floor gets a 1-tile ceiling. Rooms 20–40 tiles wide, kits multiple of 4 wide × exactly 10 tall. **Doorways 3 tiles high in band rows 6–8** (0-based from the top). **Stair (lead decision, round 6; supersedes LEVELGEN's 4-tile stair): diagonal 15 tiles (240 px) rising exactly 160 px (one floor, ≈34°), plus a flat 3-tile (48 px) landing at each end = 21 tiles (336 px) total**; trigger covers both bands (320 px tall). Jump apex ≈ 52 px clears 2-tile props; furniture taller than 2 tiles blocks.

Suggested band dressing (rows 0–8 above the slab): row 0 `ceiling_trim`, rows 1–5 wallpaper, row 6 `wainscot_rail`, row 7 `wainscot_panel`, row 8 `wainscot_skirting`, row 9 `floor_top` (slab; `floor_fill` for the top-floor ceiling / solid fill). Room dividers: `wall_column` with `wall_column_top` in row 0; at a doorway put `door_lintel` in row 5, leave rows 6–8 open and overlay `door_post_left`/`door_post_right` on the tiles either side (`door_head_side`/`door_head_mid` for a wider opening). Where a stair opening cuts the upper slab, end the slab with `slab_end_left`/`slab_end_right`. Mock: `/workspace/qm-style-target/stage1_mock.png` (3 floors, 640×496 at 1×; not in the repo).

### `tiles_stage1` atlas (`art/tiles/tiles_stage1.png`, 336×240, 16 px tiles, 21 columns × 15 rows, index = row·21 + col)
Manifest fields: `tile_size`, `columns`, `rows`, `tile_names` (one name per index), and the stair pieces as `[col, row, w, h]` in atlas tiles: `stair_block`, `stair_stamp`, `landing_bottom`, `landing_top`, `stair_rail_cap`, `stair_gallery_rail` (plus `stair_width_tiles = 21`, `stair_diagonal_tiles = 15`, `stair_landing_tiles = 3`). No `frames` (not an animation). Template: `assets/replace_me/tiles_stage1_template.png` (magenta grid; cyan = stair stamp, orange = landings, violet = rail cap, red = gallery rail; cyan dotted = upper/lower floor surfaces, cyan solid = the walking surface on `floor_top`/`floor_fill`; yellow dotted = the Stair.bottom→top line). Round 12 look (matches the approved foyer mock v2, `docs/previews/stage1_tiles_vs_mock.png`): fleur-de-lis flock damask, recessed square-panel dado under a gilt chair rail, red runner with eye medallions on the slab. Colours are pre-compensated for the stage-1 mood (divided by (ambient × tint)^0.62), so the raw atlas looks bluer than it plays; `docs/previews/tiles_stage1_4x.png` shows both.

Single tiles (rows 0–1; indices unchanged from the 8-column atlas):

| Index | Tile | Index | Tile | Index | Tile |
|---|---|---|---|---|---|
| 0 | floor_top | 8 | wallpaper_damask | 16 | wall_column |
| 1 | floor_top_alt | 9 | wallpaper_stripe | 17 | wall_column_top |
| 2 | floor_fill | 10 | wallpaper_torn | 18 | door_lintel |
| 3 | floor_fill_alt | 11 | wallpaper_stained | 19 | door_post_left |
| 4 | ceiling_trim | 12 | wallpaper_teal | 20 | door_post_right |
| 5 | ceiling_trim_hook | 13 | wainscot_rail | 21 | door_head_side |
| 6 | slab_end_left | 14 | wainscot_panel | 22 | door_head_mid |
| 7 | slab_end_right | 15 | wainscot_skirting | 23 | empty |

Indices 24–41 are `empty`. Rows 2–14 hold the **stair block**: one 21×13-tile picture of a whole stair rising to the **right**, laid out exactly as it is placed in the level (block row 3 = the upper floor's slab row; block top 3 rows = upper band rows 6–8; block bottom edge = lower floor surface). It is cut into five separate pieces so the generator can place them (names are `<piece>_r<row>_c<col>`, row/col within the piece; every other tile in the block is `empty`):

| Piece | `[col, row, w, h]` (atlas) | Indices | Placement (stair x = leftmost tile of the whole stair, rising right) |
|---|---|---|---|
| `landing_bottom` | [0, 12, 3, 3] | 252–254, 273–275, 294–296 | tiles x+0…x+2, lower band rows 6–8 (bottom edge = lower floor surface): flat carpet runner + bottom newel post. Walk it like floor. |
| `stair_stamp` | [3, 5, 15, 10] | 108–122 … 297–311 (row r: (5+r)·21+3 … +17) | tiles x+3…x+17; top row in the upper floor's slab row, bottom edge on the lower floor surface. 40 steps of 6 px run × 4 px rise (≈34°), carpet with brass rods, stringer, banister. |
| `stair_rail_cap` | [15, 3, 3, 2] | 78–80, 99–101 | tiles x+15…x+17, upper band rows 7–8 (directly above the stamp's last 3 columns): the banister where it climbs above the upper floor, plus the gallery rail's last 3 tiles (handrail, balusters, shoe rail) joining the landing rail. |
| `stair_gallery_rail` (`gallery_rail_r*_c*`) | [9, 2, 6, 3] | 51–56, 72–77, 93–98 | tiles x+9…x+14, upper band rows 6–8 (bottom edge = upper floor surface), over the slab opening: level gallery balustrade (handrail, turned balusters every 8 px, shoe rail) with a newel post at the x+9 end; row 0 holds only the newel finial. It continues through `stair_rail_cap` (the sloped banister tucks under its handrail) into the `landing_top` rail, so the visible rail spans x+9…x+17. **Solid** for the boy and walkers, floaters pass through (see collision hint below). |
| `landing_top` | [18, 2, 3, 3] | 60–62, 81–83, 102–104 | tiles x+18…x+20, upper band rows 6–8 (bottom edge = upper floor surface): level rail, balusters, top newel post, carpet end. Walk it like floor. |

Full stair = **3 + 15 + 3 = 21 tiles (336 px)**. Stair node points: `bottom` = (x+3 tile left edge, lower floor surface), `top` = (x+18 tile left edge, upper floor surface), i.e. 240 px right and 160 px up. The straight bottom→top line runs through the middle of every tread, so `boy_climb_stairs` with pivot **[32, 62]** keeps the planted foot on the steps (checked with a frame overlay: `/workspace/qm-style-target/stair_climb_overlay.png`). Upper slab: keep `floor_top` over the stamp's left 6 columns (x+3…x+8; end it with `slab_end_right` on x+8), open it over x+9…x+17 and paint wallpaper there (and over the lower band's row-0 trim below it) so the stair has headroom. **Stairs rising left:** flip_h every tile and mirror the columns (piece column c goes to x + 20 − c), use `slab_end_left`, bottom/top swap sides. **Gallery rail collision hint** (px relative to the stair origin = left edge of tile x, y up from the upper floor surface): rising right, solid x ∈ [144, 288), height 28 px (handrail top; the newel finial reaches 40 px at x 144–149). Rising left (c → x+20−c, tiles x+3…x+11): solid x ∈ [48, 192), newel at x 186–191. Preview: `/workspace/qm-style-target/stage1_mock_stair3x.png` (rail lit by a torch at the newel and unlit beyond, 1× inset top-right). Mock with both directions: `/workspace/qm-style-target/stage1_mock.png` (2× `stage1_mock_2x.png`).

`flashlight_blob` (`art/ui/light_blob.png`, 128², centre pivot [64, 64]) now has a template: `assets/replace_me/flashlight_blob_template.png` (centre cross, 1/8–1/2 radius rings). Keep it white with radial alpha; code tints it.

## Furniture sprites (`furniture_h1_a` … `furniture_h4_b`)
Solid furniture is **8 separate sprites, one manifest slot each** (no atlas, no 9-slice), two per height class so the generator can pick by height class from the seed. Collision never changes: the sprite is only the visual for a `{floor, x, w, h}` piece (collision `Rect2(x*16, surf - h*16, w*16, h*16)`). A slot with no sprite falls back to the flat rect.

| slot | piece | size (w×h px) | tiles | height_class | collision_height_px | width_px |
|---|---|---|---|---|---|---|
| furniture_h1_a | stool | 32×16 | 2×1 | 1 | 16 | 32 |
| furniture_h1_b | low chest | 48×16 | 3×1 | 1 | 16 | 48 |
| furniture_h2_a | table | 32×32 | 2×2 | 2 | 32 | 32 |
| furniture_h2_b | desk | 48×32 | 3×2 | 2 | 32 | 48 |
| furniture_h3_a | dresser | 48×48 | 3×3 | 3 | 48 | 48 |
| furniture_h3_b | bookshelf | 32×48 | 2×3 | 3 | 48 | 32 |
| furniture_h4_a | wardrobe | 48×64 | 3×4 | 4 | 64 | 48 |
| furniture_h4_b | grandfather clock | 32×64 | 2×4 | 4 | 64 | 32 |

Rules: sprite height == `height_class × 16`. **Row 0 is the walkable top surface** (the topmost opaque row, flat, exactly at the collision top); the **last row stands on the floor**. Pivot is **bottom-centre** `[width/2, height−1]`. Place the sprite's top-left at `(x*16, surf − h*16)`. Widths are 1–3 tiles (16/32/48). The rolled `w` is 2 or 3, so every class has both a 32 px and a 48 px piece: prefer `width_px == w*16`, otherwise centre the sprite on the collision box. Manifest fields: `height_class`, `collision_height_px`, `width_px`, `width_tiles`. Templates `assets/replace_me/<slot>_template.png` mark row 0 (green) and every 16 px (red ticks). `furniture_h4_b` is a flat-topped solid clock, separate from the decorative `prop_grandfather_clock`. Rattle: shift the sprite by `furniture_wobble_px` from `puppet_rattle`. Every sprite has a 1–2 px contact shadow drawn inside its bounds (bottom two rows darkened, the gaps between legs in the last row semi-transparent dark); no shadow lies outside the sprite, a code-drawn floor shadow is optional. Rattle grip: from `furniture_h2_a` up, the body reaches both side edges over 12–32 px above the floor (full-width carcass / legs; the clock has a flared lower case), so `puppet_rattle` claws overlap the piece by ≥ 1 px on every frame, either flip (measured at the exact grip rows; h1 pieces are below the 16 px grip and are never rattled). **Exception, furniture_h2_b (desk): the real minimum is 0 px (just touching) at the 22 px grip on frame 2** (≥ 1 px everywhere else); a 2-tile desk is caught by walkers (`puppet_reach_up`) rather than rattled, so the claws do not normally grip it and the art is unchanged. Dark readability: `furniture_h4_a` and `furniture_h3_b` carry a cool moonlight-blue edge highlight on the left/top/right silhouette edge. Value pass: `furniture_h3_a` is a mid-range brown (puppets stay the brightest, most contrasty things); `furniture_h2_b` has a light tan top lip on rows 0–1 and lighter wood so it separates from the wainscot. Preview: `docs/previews/furniture_stages_4x.png`.

## Eye glint (`vfx_eye_glint`, `vfx_eye_glint_calm` + `eye_points`)

Stage 5 is nearly black outside the flashlight cone. FE draws a faint pair of eye glints on each puppet that is **outside the light**, unaffected by lighting, so the player can see them coming.

**Slot**: `vfx_eye_glint` (`art/props/vfx_eye_glint.png`, template in `assets/replace_me/`), status `ai`. 7×7 px per frame, 6 frames @ 6 fps (1.0 s), `loop = true`, pivot `[3, 3]` = the centre of the glow. It is a single eye (one instance per eye), so it works for any eye spacing and for both eyes. Frames: 0 steady, 1 flicker up (halo breathes out), 2 dim (~60%), 3 steady, 4 near-closed blink (thin 3×1 slit), 5 opening (half-lidded). Warm sickly amber core, red plus, deep-red corners, soft 1–2 px red halo. The glint is symmetric: never flip it.

**Two glints, picked by enemy STATE.** In the dark the glint is the only way to tell a calm puppet from a hunting one, so there are two slots with identical geometry (7×7, 6f @ 6 fps, loop, pivot `[3, 3]`, same frame rhythm):

| Enemy state | Glint slot | Look |
|---|---|---|
| CALM, RETURN (`puppet_calm`) | `vfx_eye_glint_calm` | soft pale amber core `(255, 228, 164)`, ochre arms and faint ochre edge `(166, 118, 52)`, **no red**, lower intensity, smaller footprint (5×5 plus faint edge), gentle flicker: a dim warm lamp |
| STARTLED, CHASE, SEARCH, REACH, RATTLE, RECOVER (`puppet_startle`, `puppet_chase*`, `puppet_reach_up`, `puppet_rattle`) | `vfx_eye_glint` | hot amber core, red plus, deep-red corners and a red halo: an ember |
| STUNNED | none | **no glint**: the eyes are shut, draw nothing (even if the animation frame has `eye_points`) |

Swap by state only; the eye positions never change with the glint: `eye_points` always come from the puppet's **current animation slot** (e.g. a chasing puppet uses `puppet_chase`'s `eye_points` with `vfx_eye_glint`; a calm one uses `puppet_calm`'s with `vfx_eye_glint_calm`). The two read apart on near-black even at low alpha: whole-sprite hue ~6° (red-orange) for hunting vs ~37° (amber) for calm, and calm is paler and smaller.

**Where**: every puppet slot (`puppet_calm`, `puppet_startle`, `puppet_chase`, `puppet_chase_float`, `puppet_reach_up`, `puppet_rattle`) carries `eye_points` in the manifest, read with `AnimLibrary.meta(slot).eye_points`:
- One entry per frame (the length equals `frames`); an entry is a list of `[x, y]` eye centres in **frame-pixel coordinates** (0,0 = frame top-left, integer, measured from the art within 0.5 px). Same idea as `hand_points`, but a list of points per frame.
- `[]` = the eyes are closed/hidden on that frame (`puppet_calm` frame 3 blink, `puppet_startle` frame 1 squint): draw nothing. Every other frame has 2 points.
- Coordinates are in the **unflipped** frame (the art as drawn; `puppet_rattle` and the chases face right). If the puppet sprite is flipped (`flip_h`), use `x' = frame_w - 1 - x` (63 − x for the 64 px frames), y unchanged. Flipping is an **exact pixel mirror** on the 64 px frames: `x' = 63 − x` lands on the very same art pixel the point sat on (no rounding, no offset). The ±0.5 px in the measurement above is only how the point was rounded to an integer pixel when it was measured, and it is identical flipped or not.
- The glint is drawn **centred on each point**: sprite top-left = `puppet_pos − pivot + point − [3, 3]` (the puppet's frame top-left is `puppet_pos − pivot_of_the_puppet_slot`, i.e. `[32, 63]` for the 64×64 puppets).

**How FE should use it** (WorldOverlay): for each puppet that is outside the flashlight cone (and not lit by any other light), look up `eye_points[current_frame]` for its current puppet animation, mirror x if flipped, and draw one glint (picked by enemy state, see the table above: `vfx_eye_glint_calm` for CALM/RETURN, `vfx_eye_glint` for STARTLED/CHASE/SEARCH/REACH/RATTLE/RECOVER, none for STUNNED) per point on a layer above the lighting (no light modulate, normal or additive blend). Advance the glint loop at 6 fps with a per-puppet phase offset (e.g. frame `(t * 6 + puppet_index) % 6`) so a crowd does not blink in unison. Hide the glint when `eye_points[frame]` is empty. When the puppet is inside the light, draw nothing: the art's own eyes read there. If a manifest's `eye_points` is missing or its length is not `frames`, draw nothing rather than guess.

**Alpha (QA guidance):** draw the glint at **60–100% alpha**, not 40%. At 40% the calm and hunting glints are hard to tell apart on near-black (the centre pixels are both faint amber and the red surround nearly vanishes); 60–100% keeps the calm/hunting difference readable. The 40% row in the states preview shows the failure case, do not ship that.

Previews: `docs/previews/eye_glint_states_4x.png` shows a calm puppet with the calm glint next to chase and rattle puppets with the hunting glint, plus both strips side by side; `docs/previews/eye_glint_4x.png` shows every puppet slot, all frames, on a near-black stage-5 background with a dim silhouette and the glints placed from `eye_points`, unflipped and flipped, plus the glint strip enlarged.


## New motion and FX slots (Batch 1)

`boy_idle` and `boy_run` were redrawn in place (same slot names, 64×64, bottom-centre pivot `[32, 63]`); frame counts and fps changed (`idle` 8f @8, `run` 12f @14) so FE keeps the existing wiring and just picks up the new strips. `puppet_chase` was redrawn the same way (now 12f @16fps) and its `eye_points` were re-measured.

These slots are in the manifest with templates, but **they will not show in game until FE/BE wire them**:

| Slot | Suggested hook |
|---|---|
| `boy_land` | Play once when the boy touches a floor after `boy_jump` (and after a shake-off landing); then return to idle or run. Spawn `vfx_dust_land` at the feet. |
| `boy_death` | Play once when the boy is caught / reaches 0 HP; hold the last frame under the game-over screen. |
| `puppet_bite` | Play once when a puppet catches the boy (the catch beat). |
| `puppet_return` | Loop while the enemy is in the RETURN / give-up state (today RETURN reuses `puppet_calm`). Use `vfx_eye_glint_calm` on its `eye_points`. |
| `vfx_dust_step` | Spawn at the planted foot on `boy_run` contact frames. |
| `vfx_dust_land` | Spawn with `boy_land`. |
| `vfx_motes` | Loop inside the flashlight cone (and other light volumes), unlit, low alpha, per-instance phase offset. |
| `vfx_candle_flicker` | Loop on top of `prop_candelabra` (and sconces) at the wick, unlit, per-candle phase offset. |

Preview: `docs/previews/batch1_anims_4x.png`. Animated GIFs of `boy_run`, `boy_land`, `boy_death`, `puppet_chase` and `puppet_return` live next to it.

## Boy clips + puppet stunned / patrol (PD art priority, Nov 28)

New strips `boy_walk`, `boy_caught`, `boy_shaken_off`, `puppet_stunned`, `puppet_patrol`; `boy_jump` (7f), `boy_throw` (6f) and `boy_hurt` (6f) redrawn in place at 6+ frames. All 64×64, pivot `[32, 63]`, same boy/puppet builds and shading as Batch 1. Jump/throw/hurt keep working with today's code (jump frames 1/2/3 keep their meaning; throw and hurt fit the existing 0.33 s / 0.4 s timers). The new slots **will not show in game until BE/FE wire them**:

| Slot | Suggested hook |
|---|---|
| `boy_walk` | Add to `PlayerController.ANIM_SLOTS`; the `walk` state already maps to it (falls back to `boy_run` today). |
| `boy_caught` | Add to `ANIM_SLOTS`; the `caught` state already maps to it (falls back to `boy_hurt` today). Play once and hold 7, On a heart-only catch go back to normal recovery; on the run-ending catch play `boy_death` next (PD: caught 0.67s + death 1.0s + fade ≤ 2s). |
| `boy_shaken_off` | Proposed name. Needs an anim state (e.g. `shaken_off` → `boy_shaken_off` in `player.tres`) entered on `shaken_off(dir)`; play once, hold 6 while airborne, `boy_land` on touchdown. |
| `boy_jump` | Optional: show 4–5 looping on a long fall and 6 just before touchdown instead of holding 3. |
| `puppet_stunned` | Enemy `stunned` state (falls back to `puppet_startle`'s hold today), e.g. an `anim_stunned` slot on the walker. |
| `puppet_patrol` | Enemy `patrol` state when moving in CALM (falls back to `puppet_calm` today). RETURN also maps to `patrol` in `_derive_anim_state`; BE can keep `puppet_return` there. |

Preview: `docs/previews/boy_clips_4x.png`; GIFs `boy_walk`, `boy_caught`, `boy_shaken_off`, `boy_jump`, `boy_throw`, `boy_hurt`, `puppet_stunned`, `puppet_patrol`, `puppet_chase` next to it. Generator: `qm-style-target/src/boy_clips.py` + `drive_boy_clips.py` (designer box).

## How to replace an animation
Animated slots (`boy_idle`, `boy_walk`, `boy_run`, `boy_jump`, `boy_land`, `boy_pickup`, `boy_carry`, `boy_throw`, `boy_climb_stairs`, `boy_hurt`, `boy_caught`, `boy_shaken_off`, `boy_death`, `puppet_calm`, `puppet_patrol`, `puppet_startle`, `puppet_stunned`, `puppet_chase`, `puppet_chase_float`, `puppet_bite`, `puppet_return`, `puppet_reach_up`, `puppet_rattle`, `vase_*`, `music_box_world`, `vfx_creak`, `vfx_rattle`, `vfx_eye_glint`, `vfx_eye_glint_calm`, `vfx_dust_step`, `vfx_dust_land`, `vfx_motes`, `vfx_candle_flicker`) are **one horizontal PNG strip** per slot: frames left→right, no padding, transparent background. Frame data lives only in `assets/ASSETS_MANIFEST.toml` (`frame_size`, `frames`, `fps`, `loop`, `pivot`, plus `hand_points` for `boy_pickup`/`boy_carry`/`boy_throw`: one `[x, y]` per frame, frame-local pixels, where held/thrown objects attach; and `hit_frame` + `reach_height_px` for `puppet_reach_up`: the 0-based frame on which the catch lands and how high above the pivot the claws reach on it. If you redraw it, keep the catch on `hit_frame` and the claw tops on the template's red reach line, or update both fields).
1. Open `assets/replace_me/<slot>_template.png` in your editor (same pixel size as the strip) and draw on a new layer over it. Guides: magenta box = one frame; cyan row = feet line (pivot y); dotted cyan column + white dot = pivot (bottom-centre); orange/red cross = that frame's `hand_points` entry (pickup/carry/throw); green dots on `boy_climb_stairs` = stair slope through the pivot (the Stair.bottom→top line). The faint figure underneath is the current AI frame.
2. Keep the same frame size and frame count — or change `frames` (and `fps`/`loop` if needed) in the manifest to match what you drew. Keep feet on the feet line so the pivot still works. For slots with `hand_points`, keep exactly one point per frame: if the hand moves in your drawing, update that frame's `[x, y]`. The same goes for the puppet slots' `eye_points`: one entry per frame, each a list of `[x, y]` eye centres (`[]` when the eyes are closed or hidden); if you redraw the eyes, re-measure them (centre of the eye socket / pupil) and update the entries.
3. Hide the template layer and export over the `path` listed in the manifest (no frame info in filenames).
4. Flip that entry's `status` to `"human"`.

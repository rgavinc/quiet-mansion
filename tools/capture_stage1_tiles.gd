extends SceneTree
## Stage-1 tileset / backdrop screenshot at the game's 3x camera. Not part of the game.
##   godot --fixed-fps 60 --path . -s res://tools/capture_stage1_tiles.gd -- --seed=3 --stage=1 --out=/tmp/x.png
## (needs a display: the headless dummy renderer returns blank images)


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	var out := "/tmp/stage1_tiles.png"
	var at := "spawn"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--at="):
			at = a.get_slice("=", 1)
	change_scene_to_file("res://scenes/main.tscn")
	for i in 30:
		await process_frame
	var player := get_first_node_in_group("player") as Node2D
	var stairs := get_nodes_in_group("stairs")
	if at == "stair" and player and stairs.size() > 0 and stairs[0] is Node2D:
		# frame the first stair foot so wallpaper, wainscot, floor and banister are all in view
		player.global_position = (stairs[0] as Node2D).global_position + Vector2(-40, -8)
		if "velocity" in player:
			player.velocity = Vector2.ZERO
	var cam := player.get_node_or_null("Camera2D") as Camera2D if player else null
	if cam:
		cam.position_smoothing_enabled = false
		cam.reset_smoothing()
		cam.force_update_scroll()
	if player and player.has_method("toggle_light") and player.has_method("light_on"):
		if not player.light_on():
			player.toggle_light()
		if "aim_dir" in player:
			player.aim_dir = Vector2.RIGHT
	for i in 20:
		await process_frame
	RenderingServer.force_draw()
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("CAPTURE_SAVED ", out, " zoom=", cam.zoom if cam else "?")
	quit()

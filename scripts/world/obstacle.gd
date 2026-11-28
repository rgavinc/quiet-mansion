extends WorldObject
## Generic breakable prop (furniture junk). Not pickable. Kept for older scenes.
## Uses a floor-junk sprite when one exists in the manifest; otherwise the same
## 20×20 ColorRect as before. Collision, size and position are unchanged.
## LevelGenerator sets `art_slot` to a seed-picked variant before add_child;
## without that, the default book stack (or first available slot) is used.


func _init() -> void:
	display_name = "Obstacle"
	art_slot = PropVisual.first_slot(PropVisual.OBSTACLE_SLOTS)


func _build_visual() -> void:
	var slot := PropVisual.add_obstacle_visual(self, size, art_slot)
	if slot != "":
		art_slot = slot

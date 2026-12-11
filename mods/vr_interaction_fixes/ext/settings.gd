extends "res://world/ui/settings_menu.gd"

const LAYOUT := preload("res://mods/vr_interaction_fixes/panel_layout.gd")

func _rebuild() -> void:
	if is_instance_valid(panel):
		_card_size = Vector2(LAYOUT.SIZE)
		panel.resize(LAYOUT.SIZE)
	super()
	if is_instance_valid(panel):
		page._scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	if is_instance_valid(panel) and is_instance_valid(keyboard):
		keyboard.position.x = (LAYOUT.SIZE.x - 880.0) * 0.5

func _process(delta: float) -> void:
	var was_open := opened
	super(delta)
	if not was_open or not is_instance_valid(panel): return
	if opened:
		LAYOUT.scroll_pointed_list(panel, ui, delta)
	elif is_instance_valid(pointer):
		# Stock can aim the ray again after a button synchronously closed its panel.
		pointer.hide()

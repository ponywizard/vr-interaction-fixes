extends "res://world/ui/interaction_hints.gd"

# Use locomotion velocity so leaning in to grab something keeps its prompt.
const MOVE_SPEED := 0.15
const REST_DELAY := 0.18
var _quiet_time := 0.0

func _physics_process(delta: float) -> void:
	if xr and is_instance_valid(body) and body is CharacterBody3D:
		var velocity := (body as CharacterBody3D).velocity
		var was_quiet := _quiet_time > 0.0
		if Vector2(velocity.x, velocity.z).length_squared() > MOVE_SPEED * MOVE_SPEED:
			_quiet_time = REST_DELAY
		else:
			_quiet_time = maxf(0.0, _quiet_time - delta)
		if was_quiet != (_quiet_time > 0.0): _elapsed = SELECTION_INTERVAL
	super(delta)

func _available() -> bool:
	if not xr or not is_instance_valid(inventory) or not inventory.case.visible: return super()
	if not is_instance_valid(camera) or not inventory.grab_router.available(): return false
	if is_instance_valid(interactor) and is_instance_valid(interactor.get("held")): return false
	for key: String in ["save_menu", "settings_menu", "pause_menu"]:
		var panel: Node = game.get(key)
		if is_instance_valid(panel) and panel.get("opened") == true: return false
	var focus := get_viewport().gui_get_focus_owner()
	return not (focus is LineEdit or focus is TextEdit)

func selection() -> Dictionary:
	var hint := _case_offer() if xr and is_instance_valid(inventory) and inventory.case.visible else super()
	if not xr or _quiet_time <= 0.0 or hint.is_empty(): return hint
	# Keep other actions (e.g. Trigger · Sit) and the target outline.
	var text := str(hint.get("text", ""))
	if not text.to_lower().contains("grip"): return hint
	var remaining := PackedStringArray()
	for part: String in text.replace(" | ", "   ").split("   ", false):
		if "grip" not in control_icons(part.get_slice(" · ", 0)):
			remaining.append(part)
	var filtered := hint.duplicate()
	filtered.text = "   ".join(remaining)
	return filtered

func _case_offer() -> Dictionary:
	for side: String in ["right", "left"]:
		var offer: Dictionary = inventory.grab_router.offer(side)
		if offer.get("provider") == inventory:
			var target: Node3D = offer.target
			var hint := _item_hint(target, "Grip", target.global_position)
			hint.visible_pick = true
			return hint
	return {}

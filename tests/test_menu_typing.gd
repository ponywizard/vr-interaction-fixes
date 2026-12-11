extends SceneTree

class RoomscaleUI extends Node:
	var _desktop := false
	var sample: Dictionary = {}
	var player_body := {"controls_locked": true}
	func hand_sample(_side: String) -> Dictionary: return sample
	func _claim(_side: String, _claimed: bool) -> void: pass

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("VR_MENU_TYPING ", "PASS " if ok else "FAIL ", label)

func click(panel: Node, control: Control) -> void:
	panel.point_at(control.get_global_rect().get_center())
	panel.press(true)
	panel.press(false)

func hardware(code: Key, character := "") -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.unicode = character.unicode_at(0) if character != "" else 0
	key.pressed = true
	root.push_input(key, true)
	key = key.duplicate()
	key.pressed = false
	root.push_input(key, true)

func button_named(container: Control, caption: String) -> Button:
	for button: Button in container.find_children("*", "Button", true, false):
		if button.text == caption: return button
	return null

func close_with_controller(menu: Node, button: Button, inventory: RoomscaleUI) -> void:
	var target: Vector3 = menu.panel.pixel_to_world(button.get_global_rect().get_center())
	var basis: Basis = menu.panel.global_basis
	inventory.sample = {"active": true, "aim": Transform3D(basis, target + basis.z), "trigger": 0.0}
	menu._process(0.0)
	check(menu.pointer.is_visible_in_tree(), "controller ray visible while aiming at " + button.text)
	inventory.sample.trigger = 1.0
	menu._process(0.0)
	inventory.sample.trigger = 0.0
	menu._process(0.0)
	check(not menu.opened and not menu.panel.is_visible_in_tree(), button.text + " closes the panel")
	check(not menu.pointer.is_visible_in_tree(), button.text + " hides the controller ray on release")
	inventory.sample.clear()

func run() -> void:
	if not OS.get_environment("XDG_DATA_HOME").get_file().begins_with("vr-mod-check-"):
		quit(1); return
	var inventory := RoomscaleUI.new()
	root.add_child(inventory)
	var saves: Node = load("res://world/game_saves.gd").new()
	root.add_child(saves)
	saves.directory = "user://worlds/typing-test/saves"
	var save_menu: Node = load("res://world/ui/save_menu.gd").new()
	root.add_child(save_menu)
	save_menu.setup(saves, inventory)
	var settings: Node = load("res://world/ui/settings_menu.gd").new()
	root.add_child(settings)
	settings.setup(inventory, Node.new())
	settings.add_child(settings.pause)
	settings.opened = true
	settings.panel.show()
	settings.page.show_tab("Debug")
	var pony: LineEdit
	for field: LineEdit in settings.page.find_children("*", "LineEdit", true, false):
		if field.placeholder_text.begins_with("Pony name"): pony = field
	await process_frame
	await process_frame
	settings.page._scroll.ensure_control_visible(pony)
	await process_frame
	click(settings.panel, pony)
	for frame in 4: await process_frame
	check(pony.has_focus() and settings.keyboard.visible, "clicking the debug pony name opens the keyboard")
	check(pony.get_global_rect().end.y < settings.keyboard.position.y, "the focused debug row is visible above the keys")
	if settings.keyboard.visible:
		click(settings.panel, button_named(settings.keyboard, "f"))
		check(pony.has_focus() and pony.text == "f", "controller key inserts text and keeps focus")
	hardware(KEY_L, "l")
	check(pony.text == "fl", "the physical keyboard reaches the same debug field once")
	hardware(KEY_BACKSPACE)
	check(pony.text == "f", "physical Backspace edits the field")
	var guard: Script = load("res://world/ui/typing_guard.gd")
	check(guard.active(), "gameplay bindings are suspended while editing on the panel")
	check(not button_named(settings.keyboard, "Load key file").visible, "pony names use ordinary text keys")
	close_with_controller(settings, button_named(settings.page.footer, "Continue"), inventory)
	await process_frame
	check(not guard.active(), "closing the panel releases typing focus")

	save_menu._build(Vector2(save_menu.panel.PIXELS))
	save_menu.opened = true
	save_menu.panel.show()
	var browser: Control = save_menu.browser
	var path: String = saves.directory.path_join("save_test.json")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(saves.directory))
	var checkpoint := FileAccess.open(path, FileAccess.WRITE)
	checkpoint.store_string(JSON.stringify({"format": 5, "saved_at": 1, "position": [0, 0, 0]}))
	checkpoint.close()
	browser.open()
	browser._show_save(browser._find(path))
	await process_frame
	await process_frame
	var pencil: Button
	for button: Button in browser.find_children("*", "Button", true, false):
		if button.tooltip_text == "Rename this save": pencil = button
	browser._detail_scroll.ensure_control_visible(pencil)
	await process_frame
	click(save_menu.panel, pencil)
	for frame in 4: await process_frame
	var name_field := save_menu.panel.viewport.gui_get_focus_owner() as LineEdit
	check(name_field != null and browser._keyboard.visible, "the save name editor shows its controller keyboard")
	if name_field != null:
		click(save_menu.panel, button_named(browser._keyboard, "a"))
		hardware(KEY_B, "b")
		check(name_field.text == "ab", "controller and desktop keys both edit the save name")
		click(save_menu.panel, button_named(browser._keyboard, "Enter"))
		browser.open()
		check(browser._find(path).get("name") == "ab", "controller Enter saves the new name in the catalogue")
	await process_frame
	close_with_controller(save_menu, button_named(browser, "Close"), inventory)
	settings.free(); save_menu.free(); saves.free(); inventory.free()
	print("VR_MENU_TYPING_DONE checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)

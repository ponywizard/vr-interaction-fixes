extends SceneTree

class RoomUI extends Node:
	var _desktop := false
	var hud_hidden := false
	var player_body: Node
	var camera: Node3D
	var inspector: Node
	var controllers := {}
	func hand_sample(_side: String) -> Dictionary: return {}
	func summon(_open := true) -> void: pass
	func _open_clothes() -> void: pass
	func toggle() -> void: pass

class RigWorld extends Node3D:
	var inventory: Node
	var grabber: Node
	var world_map: Node
	var settings_menu: Node
	var save_menu: Node
	var xr_active := true
	var title_active := false
	var player_sleeping := false

class RigBody extends Node3D:
	var controls_locked := false
	func _on_thruster(_stick: Vector2) -> void: pass

class KissRuntime extends Node:
	var bonds := self
	var welcome := false
	func welcomes(_id: String, _kind: String) -> bool: return welcome
	func affection_allowed(_mare: Node, _kind: String) -> bool: return welcome

class Tracker extends Node3D:
	signal button_pressed(action: StringName)
	signal button_released(action: StringName)
	var tracking := true
	func get_is_active() -> bool: return true
	func get_has_tracking_data() -> bool: return tracking

class CarryHands extends Node:
	var palms := {}
	func set_hand_override(side: String, pose: Variant) -> void: palms[side] = pose

class CarryPose extends RefCounted:
	var cradle_goal := false

class ClosedPanel extends Node3D:
	var opened := false
	func close() -> void: opened = false

class ChestUI extends RoomUI:
	var customizer := ClosedPanel.new()
	var case := ClosedPanel.new()
	var wrist := Node3D.new()
	var map_menu: Node
	var inventory: RefCounted
	var samples := {}
	var hands := {}
	var held := {}
	func hand_sample(side: String) -> Dictionary: return samples.get(side, {})
	func hand_busy(_side: String) -> bool: return false
	func _map_open() -> bool: return false
	func _claim(_side: String, _value: bool) -> void: pass
	func _close_map() -> void: pass
	func _release_case() -> void: pass
	func _haptic(_side: String) -> void: pass

class MixedOffer extends Node3D:
	func grab_offers() -> Array[Dictionary]:
		return [{"target": self, "text": "Grip + trigger · Pick up   Trigger · Sit"}]

class ChestWorld extends RigWorld:
	var world_context: Node
	var seated := false

class ChestContext extends Node:
	var state := {}
	var _read_only := false

class Actor extends Node3D:
	var carry := CarryPose.new()
	var hoof_hold: Node
	func get_grip_transform(_grip: String) -> Transform3D: return global_transform
	func begin_grab(_grip: String, _at: Vector3, _head: Vector3) -> void: pass
	func end_interaction() -> void: carry.cradle_goal = false

var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("VR_FIXES ", "PASS " if ok else "FAIL ", label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_environment("XDG_DATA_HOME").get_file().begins_with("vr-mod-check-"):
		printerr("Use the isolated pack runner.")
		quit(1)
		return
	var mods := root.get_node("Mods")
	var flags := OS.get_cmdline_user_args()
	var enabled := "--disabled" not in flags
	check(mods.is_active("vr_interaction_fixes") == enabled, "fixes pack switch")
	if "--world" in flags:
		await world_check(mods, "--resume" in flags)
	elif enabled:
		await layout_check()
		if mods.is_active("ponyville_overhaul"): await chest_check()
		await bridal_check()
		await briefcase_check()
		await reach_check()
	print("VR_FIXES_DONE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

func world_check(mods: Node, resume: bool) -> void:
	var save_script: Script = load("res://world/game_saves.gd")
	if resume:
		var rows: Array = save_script.catalogue()
		if rows.is_empty() or not save_script.stage(rows[0]):
			check(false, "stage isolated VR checkpoint")
			return
	else:
		save_script.stage_new_game()
	var game: Node = load("res://world/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while not is_instance_valid(game.saves) or not game.saves.ready_to_save: await physics_frame
	check(mods.game == game, "world ready" + (" after resume" if resume else " on fresh start"))
	var active: bool = mods.is_active("vr_interaction_fixes")
	check(game.inventory.grab_router.has_method("_at_case") == active, "open-case pickup follows the fixes pack switch")
	var grabber: Node = load("res://player/pony_grabber.gd").new()
	check(grabber.has_method("wheel_carry") == active, "carry support follows the fixes pack switch")
	grabber.free()
	if not resume:
		check(game.saves.save_slot(0), "request isolated VR checkpoint")
		while game.saves.busy: await physics_frame
		check(not save_script.catalogue().is_empty(), "checkpoint committed and listed")

	if active and resume:
		# A populated playtest checkpoint can exercise the resident on its first frame.
		# The runner's newly created arrival save can legitimately have no ponies yet.
		if "--pickup-startup" in OS.get_cmdline_user_args():
			check_resumed_pickup(game, mods)
			return
		await save_panel_check(game.saves, save_script.catalogue()[0])
		if mods.is_active("ponyville_overhaul"): await hall_clearance_check(game)

# Exercise the already-wired grabber at world-ready, including any restored
# mod state. Only the right controller and its colliding hand are simulated.
func check_resumed_pickup(game: Node, mods: Node) -> void:
	var grabber: Node = game.grabber
	check(is_instance_valid(grabber) and grabber.has_method("wheel_pickup"), "world wired the extended grabber by the first playable frame")
	if not is_instance_valid(grabber) or not grabber.has_method("wheel_pickup"): return
	var dj_expected := "--vinyl_party" in OS.get_cmdline_user_args()
	check(mods.is_active("vinyl_party") == dj_expected, "resumed with the requested DJ mod state")
	if dj_expected and mods.is_active("vinyl_party"):
		var dj: Node = mods.get_node("vinyl_party")
		print("VR_FIXES resumed DJ booth present=", is_instance_valid(dj.get("booth")))
	var actor: Node3D = grabber.pony
	for resident: Node3D in grabber.ponies:
		if is_instance_valid(resident) and resident.name == "StarlightGlimmer":
			actor = resident
			break
	check(is_instance_valid(actor) and actor in grabber.ponies, "resident is registered for pickup at world-ready")
	if not is_instance_valid(actor) or actor not in grabber.ponies: return
	var tracker := Tracker.new()
	var hand := RigidBody3D.new()
	hand.freeze = true
	game.add_child(tracker)
	game.add_child(hand)
	var previous_hand: Node = grabber._hands.get("right")
	var previous_controller: Node = grabber._controllers.get("right")
	grabber._hands.right = hand
	grabber._controllers.right = tracker
	tracker.global_position = actor.get_grip_transform("right_chest").origin
	hand.global_position = tracker.global_position
	var offered: Dictionary = grabber.interaction_hint()
	if not offered.get("pony_pickup", false) or offered.get("target") != actor:
		var hoof: Variant = actor.get("hoof_hold")
		print("RESUMED_PICKUP resident=", actor.name, " hint=", offered,
			" hoof_leg=", hoof.leg_index if hoof != null else -1, " cuddle=", actor.get_meta("cuddle_active", false),
			" spa=", actor.get_meta("spa_care", false), " hand_busy=", grabber.is_holding("right"),
			" controller=", tracker.global_position, " body=", actor.global_position)
	check(offered.get("target") == actor and offered.get("pony_pickup", false), "chest pickup hint is available on resume")
	grabber.set_grip_input("right", true)
	grabber._physics_step(1.0 / Engine.physics_ticks_per_second)
	if grabber.held_pony("right") != actor:
		print("RESUMED_PICKUP torso=", grabber.held_pony("right"), " hoof=", grabber.hoof_grabber.held,
			" regrip=", grabber._regrip_wait, " controller=", tracker.global_position, " hand=", hand.global_position)
	check(grabber.held_pony("right") == actor and actor.is_held(), "first physical squeeze picks up the resident on resume")
	grabber.set_grip_input("right", false)
	grabber._physics_step(1.0 / Engine.physics_ticks_per_second)
	check(not grabber.is_holding("right") and not actor.is_held(), "first physical release clears the resumed hold")
	check(grabber.wheel_pickup("right", false) and grabber.held_pony("right") == actor, "wheel can pick up the same resident on resume")
	grabber.wheel_put_down()
	grabber.set_grip_input("right", null)
	grabber._hands.right = previous_hand
	grabber._controllers.right = previous_controller
	hand.free()
	tracker.free()

func save_panel_check(store: Node, save: Dictionary) -> void:
	var menu: Node = load("res://world/ui/save_menu.gd").new()
	root.add_child(menu)
	var ui := RoomUI.new()
	menu.add_child(ui)
	menu.setup(store, ui)
	menu.panel.show()
	menu._build(Vector2(menu.panel.PIXELS))
	menu.browser.open()
	for tick in 4: await process_frame
	var browser: Control = menu.browser
	var bounds := Rect2(Vector2.ZERO, Vector2(menu.panel.viewport.size))
	check(bounds.encloses(browser.get_global_rect()) and bounds.encloses(browser._new_save.get_global_rect()) and bounds.encloses(browser._close.get_global_rect()), "populated Saved games browser and Close fit the surface")
	browser._search.grab_focus()
	for tick in 5: await process_frame
	check(browser._keyboard.visible and bounds.encloses(browser._keyboard.get_global_rect()), "save search keyboard fits below the list")
	browser._search.release_focus()
	browser._show_save(save)
	for tick in 5: await process_frame
	var load_button: Control = browser.first_focus()
	browser._detail_scroll.ensure_control_visible(load_button)
	for tick in 4: await process_frame
	check(load_button is Button and load_button.text == "Load this save" and bounds.encloses(load_button.get_global_rect()), "actual checkpoint detail has a reachable Load button")
	var actions := load_button.get_parent()
	check(bounds.encloses(actions.get_global_rect()) and browser._detail_scroll.get_global_rect().encloses(actions.get_global_rect()), "all checkpoint actions fit inside their scroll area")
	var pixel := load_button.get_global_rect().get_center()
	var at: Vector3 = menu.panel.pixel_to_world(pixel)
	check(menu.panel.ray_to_pixel(at + Vector3.BACK, Vector3.FORWARD).distance_to(pixel) < 1.0, "ray hits the visible save action")
	menu.free()

func _chest_ui(parent: Node) -> ChestUI:
	var ui := ChestUI.new()
	parent.add_child(ui)
	ui.player_body = RigBody.new()
	ui.camera = Camera3D.new()
	for node: Node in [ui.player_body, ui.camera, ui.case, ui.wrist, ui.customizer]: ui.add_child(node)
	return ui

# Use the bundled chest, lid mesh and pointer on the very first trigger-open.
func chest_check() -> void:
	var game := ChestWorld.new()
	root.add_child(game)
	var ui := _chest_ui(game)
	game.inventory = ui
	game.world_context = ChestContext.new()
	game.add_child(game.world_context)
	ui.inventory = load("res://world/inventory/inventory_store.gd").new()
	ui.inventory.open("user://chest-test-case.json", true)
	var store: Script = load("res://world/props/town_chest/chest_store.gd")
	store.add(game, "apple", 4)
	for i in 24: store.add(game, "test-item-%d" % i, 2)
	var chest: Node3D = load("res://world/props/town_chest/town_chest.gd").new()
	chest.game = game
	chest.transform = Transform3D(Basis(Vector3.UP, 0.82), Vector3(3, -2, -4))
	game.add_child(chest)
	ui.camera.global_position = chest.to_global(Vector3(0, 1.56, 0.65))
	ui.camera.look_at(chest.to_global(Vector3.UP * 0.5))
	await physics_frame
	ui.samples.right = {"active": true, "trigger": 0.0, "tip": chest.to_global(Vector3(0, 0.42, 0.32)), "aim": ui.camera.global_transform}
	chest._physics_process(0.016)
	ui.samples.right.trigger = 1.0
	chest._physics_process(0.016)
	var menu: Node = chest.menu
	check(is_instance_valid(menu) and menu.opened and chest.is_open(), "touch and trigger open the exported Town Hall chest")
	if not is_instance_valid(menu) or not menu.opened: game.free(); return
	for i in 4: await process_frame
	var panel: Node3D = menu.panel
	for list: VBoxContainer in [menu._chest_list, menu._case_list]:
		var scroll := list.get_parent() as ScrollContainer
		var row := list.get_child(0)
		var last: Button = row.get_child(-1)
		var label: Label = row.get_child(1)
		check(last.text == "Discard all" and scroll.get_global_rect().encloses(last.get_global_rect()) and label.size.x > 100, "stack name and all actions fit in " + ("the chest" if list == menu._chest_list else "the briefcase"))
		var pixel := last.get_global_rect().get_center()
		var target: Vector3 = panel.pixel_to_world(pixel)
		check(last.get_global_rect().has_point(panel.ray_to_pixel(ui.camera.global_position, ui.camera.global_position.direction_to(target))), "controller ray reaches the rightmost stack action")
	var chest_scroll: ScrollContainer = menu._chest_list.get_parent()
	chest_scroll.scroll_vertical = 100000
	await process_frame
	check(chest_scroll.get_global_rect().encloses(menu._chest_list.get_child(-1).get_global_rect()), "last chest stack can scroll into view")
	chest_scroll.scroll_vertical = 0
	for eye: Vector3 in [Vector3(0, 1.62, 0.85), Vector3(0, 0.87, 0.56), Vector3(0.82, 1.02, 0.1), Vector3(-0.82, 1.02, 0.1), Vector3(0, 1.32, 0.03)]:
		menu.close()
		ui.camera.global_position = chest.to_global(eye)
		ui.camera.look_at(chest.to_global(Vector3.UP * 0.48))
		chest.access()
		check(_chest_view_clear(chest, panel, ui.camera), "eye and full panel clear the moving lid from " + str(eye))
	# Drive the native aim and trigger path after reopen and after each transfer.
	for tick in 4: await process_frame
	var apples: int = ui.inventory.slots[0].count
	_point_and_click(menu, ui, menu._chest_list.get_child(0).get_child(2))
	for tick in 4: await process_frame
	check(ui.inventory.slots[0].count == apples + 1 and store.entries(game)[0].count == 3, "Take transfers one item from the chest to the case")
	_point_and_click(menu, ui, menu._case_list.get_child(0).get_child(2))
	for tick in 4: await process_frame
	check(ui.inventory.slots[0].count == apples and store.entries(game)[0].count == 4, "Store returns one item from the case")
	_point_and_click(menu, ui, menu._chest_list.get_child(0).get_child(-1))
	for tick in 4: await process_frame
	check(menu._chest_list.get_child(0).get_child(-1).text == "Sure?" and store.entries(game)[0].count == 4, "Discard all still requires confirmation")
	check(menu.pointer.visible, "chest ray visible before closing")
	_point_and_click(menu, ui, menu._page.get_child(0).get_child(-1))
	check(not menu.opened and not menu.pointer.visible, "trigger release on Close leaves no chest ray")
	check(not chest.is_open() and not panel.visible and not ui.player_body.controls_locked, "closing the chest releases the room-scale controls")
	chest.access()
	menu._process(0.016)
	check(menu.opened and menu.pointer.visible, "chest pointer works again after reopening")
	menu.close()
	check(not menu.pointer.visible, "direct close hides the chest pointer")
	game.free()

func hall_clearance_check(game: Node) -> void:
	var chest := get_first_node_in_group("town_chests") as Node3D
	check(is_instance_valid(chest), "Overhaul placed the chest in the loaded town")
	if chest == null: return
	var menu: Node = load("res://world/props/town_chest/chest_menu.gd").new()
	game.add_child(menu)
	var ui := _chest_ui(menu)
	menu.setup(game, ui, chest)
	var space := chest.get_world_3d().direct_space_state
	for eye: Vector3 in [Vector3(0, 1.6, 0.85), Vector3(0, 0.87, 0.56), Vector3(-0.82, 1.02, 0.1), Vector3(0.82, 1.02, 0.1)]:
		ui.camera.global_position = chest.to_global(eye)
		ui.camera.look_at(chest.to_global(Vector3.UP * 0.48))
		menu.open()
		await physics_frame
		var clear := true
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, Vector2(0.5, 0.5)]:
			var at: Vector3 = menu.panel.pixel_to_world(corner * Vector2(menu.panel.viewport.size))
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ui.camera.global_position, at, 1)).is_empty(): clear = false
		check(clear, "panel visible past the actual Town Hall walls and furniture from " + str(eye))
		menu.close()
	menu.free()

func _point_and_click(menu: Node, ui: ChestUI, button: Button) -> void:
	var target: Vector3 = menu.panel.pixel_to_world(button.get_global_rect().get_center())
	var hand: Vector3 = ui.camera.global_position + Vector3(0.13, -0.24, 0.0)
	ui.samples.right.aim = Transform3D(Basis.looking_at(target - hand, Vector3.UP), hand)
	for trigger: float in [0.0, 1.0, 0.0]:
		ui.samples.right.trigger = trigger
		menu._process(0.016)

func _chest_view_clear(chest: Node3D, panel: Node3D, camera: Camera3D) -> bool:
	var lid: MeshInstance3D = chest.lid.get_node("LidMesh")
	var faces := lid.mesh.get_faces()
	var width: float = panel.viewport.size.x
	var height: float = panel.viewport.size.y
	var points: Array[Vector3] = []
	for x: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for y: float in [0.0, 0.5, 1.0]: points.append(panel.pixel_to_world(Vector2(x * width, y * height)))
	var clear := true
	var original: float = chest.lid.rotation.x
	for degrees in range(0, 127, 7):
		chest.lid.rotation.x = -deg_to_rad(degrees)
		var eye := lid.to_local(camera.global_position)
		for point: Vector3 in points:
			var end := lid.to_local(point)
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(eye, end, faces[i], faces[i + 1], faces[i + 2]) != null:
					clear = false
					break
	chest.lid.rotation.x = original
	return clear

func layout_check() -> void:
	var settings: Node = load("res://world/ui/settings_menu.gd").new()
	root.add_child(settings)
	var ui := RoomUI.new()
	settings.add_child(ui)
	var pause := Node.new()
	settings.add_child(pause)
	settings.setup(ui, pause)
	settings.panel.show()
	var bounds := Rect2(Vector2.ZERO, Vector2(settings.panel.viewport.size))
	for tab in ["Audio", "World", "Who lives where", "Mods", "Flowing Manes", "Debug"]:
		for tick in 4: await process_frame
		var tab_button: Button
		for b: Button in settings.page._side_scroll.find_children("*", "Button", true, false):
			if b.text == tab: tab_button = b
		check(is_instance_valid(tab_button), tab + " registered")
		if not is_instance_valid(tab_button): continue
		settings.page._side_scroll.ensure_control_visible(tab_button)
		# Population opens a separate window; test this page and its overlay below.
		if tab == "Who lives where": settings.page.show_tab(tab)
		else: tab_button.pressed.emit()
		for tick in 5: await process_frame
		var page: Control = settings.page
		var scroll: ScrollContainer = page._scroll
		var tab_fits: bool = settings.page._side_scroll.get_global_rect().grow(1).encloses(tab_button.get_global_rect())
		check(tab_fits and bounds.encloses(page.footer.get_global_rect()), tab + " tab and footer fit")
		print("WHEEL_LAYOUT ", tab, " page=", page.size, " viewport=", bounds.size, " rows=", scroll.get_child(0).size, " visible=", scroll.size)
		check(scroll.get_child(0).size.x <= scroll.size.x + 1 or scroll.get_h_scroll_bar().visible, tab + " rows fit or scroll horizontally")
		var local := tab_button.get_global_rect().get_center()
		var point: Vector3 = settings.panel.pixel_to_world(local)
		check(settings.panel.ray_to_pixel(point + Vector3.BACK, Vector3.FORWARD).distance_to(local) < 1, tab + " controller ray matches displayed tab")
	var pop: Node = load("res://world/ui/population/population_window.gd").new()
	# A physical key dispatched at the window reaches the focused subviewport
	# exactly once, whether the host supplies its own bridge or uses the mod's.
	var edit := LineEdit.new()
	settings.panel.content.add_child(edit)
	settings.opened = true
	edit.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.unicode = "w".unicode_at(0)
	key.pressed = true
	root.push_input(key, true)
	check(edit.text == "w", "room-scale physical key reaches the focused field once")
	key.pressed = false
	root.push_input(key, true)
	edit.release_focus()
	settings.opened = false
	edit.free()
	pop._panel = settings.panel
	pop._host = settings.page
	settings.panel.content.add_child(pop)
	pop.size = bounds.size
	pop._build()
	for tick in 4: await process_frame
	check(bounds.encloses(pop._close.get_global_rect()) and bounds.encloses(pop._side.get_global_rect()), "population editor close and destination controls fit")
	pop.free()
	settings.free()
	var title: Node = load("res://world/ui/title_screen.gd").new()
	title.game_scene = ""
	root.add_child(title)
	title.set_process(false)
	title.xr_active = true
	title.seated = false
	title._open_load()
	for tick in 5: await process_frame
	check(title._load_open() and Rect2(Vector2.ZERO, Vector2(title.panel.viewport.size)).encloses(title._browser._close.get_global_rect()) and title.panel.pixels == Vector2i(1536, 840), "room-scale title Load game uses the wide surface")
	title._close_load()
	for tick in 3: await process_frame
	check(title.panel.pixels == title.panel.PIXELS, "closing title Load game restores the home panel")
	title.xr_active = false
	title.free()
	await process_frame

func bridal_check() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var rig := Node3D.new()
	var zone := Node3D.new()
	zone.rotation.y = 0.6
	var pony: Node3D = load("res://world/characters/background/starlight_glimmer.tscn").instantiate()
	scene.add_child(rig)
	scene.add_child(zone)
	zone.add_child(pony)
	var camera := Camera3D.new()
	var left := Tracker.new()
	var right := Tracker.new()
	var avatar := CarryHands.new()
	for node: Node in [camera, left, right, avatar]: rig.add_child(node)
	camera.position.y = 1.6
	camera.fov = 96
	right.global_position = pony.get_grip_transform("right_chest").origin
	left.position = Vector3(-0.19, 1.22, -0.24)
	var grabber: Node = load("res://player/pony_grabber.gd").new()
	grabber.name = "PonyGrabber"
	scene.add_child(grabber)
	grabber.setup(pony, left, right, left, right, camera, avatar)
	check(grabber.wheel_carry(true) and grabber.held_pony("right") == pony, "wheel picks up the exported Glimmer actor into the right hand")
	if not grabber.is_carrying(pony): scene.free(); return
	right.position = Vector3(0.19, 1.22, -0.24)
	for tick in 60: await physics_frame
	var neutral: Vector3 = pony.get_grip_transform("chest").origin
	var ui := _chest_ui(scene)
	ui.case.hide()
	ui.camera.global_transform = camera.global_transform
	var moving_body := CharacterBody3D.new()
	ui.add_child(moving_body)
	ui.player_body = moving_body
	var hints: Node = load("res://world/ui/interaction_hints.gd").new()
	scene.add_child(hints)
	hints.setup(scene, ui)
	hints._physics_process(0.1)
	check(hints.visible and "Put down" in hints._text, "carry release prompt visible at rest")
	moving_body.velocity = Vector3.RIGHT * 2.0
	hints._physics_process(0.1)
	check(not hints.visible and grabber.is_carrying(pony), "walking hides the release prompt without dropping the pony")
	var offer := MixedOffer.new()
	ui.add_child(offer)
	offer.add_to_group("magic_grab_sources")
	check(hints.selection().text == "Trigger · Sit", "walking preserves a separate trigger action beside a grip hint")
	offer.free()
	moving_body.velocity = Vector3.ZERO
	hints._physics_process(0.05)
	check(not hints.visible, "a brief pause between steps does not flash the prompt")
	hints._physics_process(0.2)
	check(hints.visible and "Put down" in hints._text, "release prompt returns on stopping")
	hints.free()
	ui.free()
	var head: Vector3 = pony.skeleton.to_global(pony.skeleton.get_bone_global_pose(pony.skeleton.find_bone("pony_head")).origin)
	check(neutral.distance_to(camera.position + Vector3(0, -0.38, -0.40)) < 0.065 and head.x < neutral.x - 0.15, "relaxed arms put her barrel in front and her head to the left")
	var eye_to_head := camera.to_local(head)
	var azimuth := rad_to_deg(atan2(eye_to_head.x, -eye_to_head.z))
	var elevation := rad_to_deg(atan2(eye_to_head.y, Vector2(eye_to_head.x, eye_to_head.z).length()))
	check(azimuth > -48.0 and azimuth < -5.0 and elevation > -42.0 and elevation < 0.0, "Glimmer's head in the level view (%.1f° across, %.1f° up)" % [azimuth, elevation])
	if "--bridal-preview" in OS.get_cmdline_user_args():
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-45, 35, 0)
		scene.add_child(light)
		var environment := Environment.new()
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = Color(0.29, 0.35, 0.41)
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color.WHITE
		environment.ambient_light_energy = 0.65
		camera.environment = environment
		camera.make_current()
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://bridal-eye-view.png") == OK, "capture the resting cradle from eye height")
		camera.rotation.x = deg_to_rad(-25)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://bridal-look-down.png") == OK, "capture the same cradle looking down")
		camera.rotation.x = 0.0
	check(avatar.palms.get("left") is Transform3D and avatar.palms.get("right") is Transform3D and avatar.palms.left.origin.x < avatar.palms.right.origin.x - 0.1, "both rendered palms support opposite ends of the real skeleton")
	# Drive the native controller signal, face geometry and affection response.
	var body := RigBody.new()
	scene.add_child(body)
	var kisser: Node = load("res://player/pony_kisser.gd").new()
	scene.add_child(kisser)
	kisser.setup(camera, body, left)
	kisser.add_pony(pony)
	pony.arm_boop(left, right, left, right)
	var affection: Node = load("res://world/relationships/pony_affection.gd").new()
	affection.name = "Affection"
	affection.mare = pony
	pony.add_child(affection)
	var runtime := KissRuntime.new()
	scene.add_child(runtime)
	pony.set_meta("relationship_runtime", runtime)
	pony.set_meta("relationship_id", "starlight_glimmer")
	left.button_pressed.emit(&"ax_button")
	for tick in 4: await physics_frame
	check(not pony.carry.kiss_reach_goal.is_finite(), "a bridal reach requires a welcoming bond")
	left.button_released.emit(&"ax_button")
	runtime.welcome = true
	body.controls_locked = true
	left.button_pressed.emit(&"ax_button")
	for tick in 4: await physics_frame
	check(not pony.carry.kiss_reach_goal.is_finite(), "locked gameplay leaves the cradle at rest")
	body.controls_locked = false
	left.button_released.emit(&"ax_button")
	left.button_pressed.emit(&"ax_button")
	for tick in 4: await physics_frame
	check(pony.carry.kiss_reach_goal.is_finite(), "holding left X in the cradle asks her to reach toward the tracked mouth")
	camera.position += Vector3(-0.12, -0.09, -0.12)
	var closest := INF
	for tick in 120:
		await physics_frame
		closest = minf(closest, affection.mouth_point().distance_to(kisser.mouth_world()))
		if kisser.kisses > 0: break
	check(kisser.kisses == 1 and affection.kind == "kiss", "lean and left X start the native bridal kiss (closest lips %.3f m)" % closest)
	left.button_released.emit(&"ax_button")
	for tick in 4: await physics_frame
	check(not pony.carry.kiss_reach_goal.is_finite() and not is_instance_valid(kisser._active), "releasing X settles the reach and clears light contact")
	kisser.free()
	pony.remove_meta("relationship_runtime")
	camera.position = Vector3.UP * 1.6
	for tick in 65: await physics_frame
	camera.position += Vector3(0, -0.09, -0.14)
	camera.rotation = Vector3(-0.65, 0.55, 0)
	right.rotation.y = 1.4
	for tick in 12: await physics_frame
	check(pony.get_grip_transform("chest").origin.distance_to(neutral) < 0.035 and absf(angle_difference(pony.global_rotation.y, PI * 0.5)) < 0.04, "a lean, glance and wrist twist leave Glimmer in place")
	# Physically turn head and both controllers together inside the play space.
	var shoulder_turn := Basis(Vector3.UP, PI / 3.0)
	camera.position = Vector3.UP * 1.6
	camera.rotation = Vector3(0, PI / 3.0, 0)
	left.position = shoulder_turn * left.position
	right.position = shoulder_turn * right.position
	for tick in 50: await physics_frame
	check(absf(angle_difference(pony.global_rotation.y, PI * 0.5 + PI / 3.0)) < 0.04, "turning the shoulders inside the play space turns the cradle")
	left.position = shoulder_turn.inverse() * left.position
	right.position = shoulder_turn.inverse() * right.position
	camera.position = Vector3.UP * 1.6
	camera.rotation = Vector3.ZERO
	left.position.z += 0.14
	right.position.z += 0.14
	for tick in 28: await physics_frame
	check(pony.get_grip_transform("chest").origin.z > neutral.z + 0.08, "drawing the hands inward brings her closer")
	left.position.y = 1.95
	right.position.y = 1.95
	for tick in 32: await physics_frame
	check(pony.get_grip_transform("chest").origin.y > camera.position.y + 0.18, "lifting both hands raises the real pony overhead")
	left.position = Vector3(-0.19, 1.22, -0.48)
	right.position = Vector3(0.19, 1.22, -0.48)
	for tick in 30: await physics_frame
	check(pony.get_grip_transform("chest").origin.z < neutral.z - 0.14, "extending hands moves her farther out")
	left.position = Vector3(-0.78, 1.15, -0.24)
	right.position = Vector3(0.19, 1.22, -0.24)
	for tick in 30: await physics_frame
	check(avatar.palms.get("left") == null and grabber.is_carrying(pony), "withdrawing the free hand releases its visual support")
	# Move the tracking origin 24 metres/second, including vertical velocity.
	var before: Vector3 = rig.to_local(pony.get_grip_transform("chest").origin)
	var drift := 0.0
	for tick in 24:
		rig.position += Vector3(0, 0.24, -0.32)
		await physics_frame
		drift = maxf(drift, before.distance_to(rig.to_local(pony.get_grip_transform("chest").origin)))
	check(drift < 0.055, "carried body stays with a flying rig (maximum drift %.3f m)" % drift)
	rig.rotation.y = PI * 0.5
	for tick in 24: await physics_frame
	check(absf(angle_difference(pony.global_rotation.y, PI)) < 0.04 and rig.to_local(pony.get_grip_transform("chest").origin).distance_to(before) < 0.06, "turning the rig preserves the cradle in torso space")
	left.global_position = pony.get_grip_transform("left_chest").origin
	grabber.set_grip_input("left", true)
	for tick in 3: await physics_frame
	check(grabber.held_pony("left") == pony and grabber.held_pony("right") == pony, "a second physical grip joins the cradle")
	right.tracking = false
	for tick in 3: await physics_frame
	check(not grabber.is_holding("right") and grabber.held_pony("left") == pony and pony.carry.cradle_goal, "tracking loss hands the cradle to the remaining grip")
	check(grabber.wheel_carry(false) and not pony.carry.cradle_goal, "ordinary pickup exits the assisted pose")
	left.position = Vector3(-0.20, 0.82, 0.03)
	for tick in 60: await physics_frame
	check(absf(angle_difference(pony.global_rotation.y, rig.global_rotation.y + PI)) < 0.06, "upright pony faces the player independently of the wrist")
	var closest_face := INF
	var furthest_face := 0.0
	for tick in 60:
		rig.position -= rig.global_basis.z * 0.065
		await physics_frame
		var depth := -camera.to_local(affection.mouth_point()).z
		closest_face = minf(closest_face, depth)
		furthest_face = maxf(furthest_face, depth)
	check(closest_face > 0.27 and furthest_face - closest_face < 0.05, "relaxed ordinary carry while walking: muzzle %.3f to %.3f m ahead" % [closest_face, furthest_face])
	if "--bridal-preview" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://ordinary-eye-view.png") == OK, "capture the upright carry at hip-height controller position")
	check(grabber.wheel_put_down() and not pony._held and avatar.palms.get("left") == null, "put-down clears the real hold and hand override")
	grabber.set_grip_input("left", false)
	for tick in 2: await physics_frame
	left.global_position = pony.get_grip_transform("left_chest").origin
	grabber.set_grip_input("left", true)
	for tick in 3: await physics_frame
	left.position = Vector3(-0.20, 0.82, 0.03)
	for tick in 55: await physics_frame
	check(grabber.held_pony("left") == pony and -camera.to_local(affection.mouth_point()).z > 0.27, "physical grip pickup also settles ahead with the arm at the hip")
	grabber.set_grip_input("left", false)
	for tick in 2: await physics_frame
	check(not pony._held, "opening the physical grip releases the ordinary carry")
	scene.free()
	await process_frame

# Drive the exported inventory's own router and hand handler in physics order.
func hand_tick(gear: Node, side: String, at: Vector3, grip: float) -> void:
	var pose := Transform3D(Basis.IDENTITY, at)
	var sample := {"active": true, "pose": pose, "aim": pose, "tip": at, "palm": Vector3.DOWN, "grip": grip, "trigger": 0.0}
	gear.set_hand_input(side, sample)
	gear.grab_router._physics_process(0.09)
	gear._update_hand(side, sample, 0.09)

func briefcase_check() -> void:
	var rig := RigWorld.new()
	root.add_child(rig)
	var camera := Camera3D.new()
	camera.position.y = 1.6
	var body := RigBody.new()
	var right := XRController3D.new()
	var gear: Node3D = load("res://world/inventory/briefcase_inventory.gd").new()
	for node: Node in [camera, body, right, gear]: rig.add_child(node)
	gear.setup(camera, body, null, null, null, right)
	gear.summon()
	gear.case._process(1.0)
	var router: Node = gear.grab_router
	check(router.available(), "summoned case permits world grabs on the installed inventory")
	if not router.available(): rig.free(); return
	body.controls_locked = true
	check(not router.available(), "locked controls suppress grabs with an open case")
	body.controls_locked = false
	gear._desktop = true
	check(not router.available(), "desktop briefcase keeps mouse ownership")
	gear._desktop = false
	var at: Vector3 = gear.case.to_global(Vector3(0.48, 0.1, 0))
	var item := RigidBody3D.new()
	item.freeze = true
	item.position = at
	rig.add_child(item)
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.025
	item.add_child(shape)
	item.add_to_group("shop_items")
	item.set_meta("item_id", "goods:pillow")
	item.set_meta("for_sale", true)
	var hint: Node = load("res://world/ui/interaction_hints.gd").new()
	rig.add_child(hint)
	hint.setup(rig, gear)
	hand_tick(gear, "right", at, 0.0)
	check(hint._available() and hint.selection().get("target") == item and "Buy" in str(hint.selection().get("text")), "shelf price hint targets the offered good")
	hand_tick(gear, "right", at, 1.0)
	check(gear.held.is_empty() and item.is_in_group("shop_items") and gear.inventory.bits == 0, "insufficient bits leave the item for sale")
	gear.inventory.credit_bits(40)
	var handle: Vector3 = gear.case.handle_world()
	hand_tick(gear, "left", handle, 0.0)
	hand_tick(gear, "left", handle, 1.0)
	check(gear.holding_case == "left", "left grip takes the case handle")
	hand_tick(gear, "right", at, 0.0)
	hand_tick(gear, "right", at, 1.0)
	check(gear.held.get("right") == item and gear.inventory.bits == 25 and gear.inventory.loans.size() == 1, "free hand buys once for 15 bits while the other holds the case")
	if gear.held.get("right") != item: rig.free(); return
	var tray: Vector3 = gear.case.to_global(Vector3(0.16, 0.1, 0))
	for i in 12: hand_tick(gear, "right", tray, 1.0)
	hand_tick(gear, "right", tray, 0.0)
	check(gear.held.is_empty() and gear.inventory.loans.is_empty() and gear.inventory.slots[0].get("id") == "goods:pillow", "releasing over the tray deposits the purchase")
	var slot: Vector3 = gear.case.world_point(gear.case.ui.slot_rect(0).get_center(), 0.04)
	hand_tick(gear, "right", tray.lerp(slot, 0.5), 0.0)
	hand_tick(gear, "right", slot, 0.0)
	hand_tick(gear, "right", slot, 1.0)
	check(gear.held.has("right") and gear.inventory.loans.size() == 1 and gear.case.opened and gear.inventory.bits == 25, "gripping the filled slot retrieves the purchased item without closing or paying again")
	if not gear.held.has("right"): rig.free(); return
	var fifth: Vector3 = gear.case.world_point(gear.case.ui.slot_rect(4).get_center(), 0.04)
	for i in range(1, 13): hand_tick(gear, "right", slot.lerp(fifth, i / 12.0), 1.0)
	hand_tick(gear, "right", fifth, 0.0)
	check(gear.held.is_empty() and gear.inventory.slots[0].is_empty() and gear.inventory.slots[4].get("id") == "goods:pillow", "release over numbered case slot 5 moves one item there")
	hand_tick(gear, "right", fifth, 1.0)
	if not gear.held.has("right"): rig.free(); return
	slot = fifth
	var loose: RigidBody3D = gear.held.right
	# Move out of the tray in steps, as the tracking-loss guard rejects teleports.
	var outside: Vector3 = at + Vector3.RIGHT * 0.2
	for i in range(1, 15): hand_tick(gear, "right", slot.lerp(outside, i / 14.0), 1.0)
	hand_tick(gear, "right", outside, 0.0)
	check(gear.held.is_empty() and loose in gear.loose.values(), "release beside the case leaves the item in the world")
	var loose_pos := loose.global_position
	hand_tick(gear, "right", loose_pos, 0.0)
	check(router.offer("right").get("target") == loose, "loose item beside the case offers a pickup")
	# A displayed offer can be up to 80 ms old. Reach into an empty slot and
	# keep squeezing while moving back to the item; only a fresh grip may take it.
	var empty_slot: Vector3 = gear.case.world_point(gear.case.ui.slot_rect(8).get_center(), 0.04)
	hand_tick(gear, "right", empty_slot, 1.0)
	hand_tick(gear, "right", loose_pos, 1.0)
	check(gear.held.is_empty(), "slot grip and held squeeze cannot commit a stale world pickup")
	hand_tick(gear, "right", loose_pos, 0.0)
	hand_tick(gear, "right", loose_pos, 1.0)
	check(gear.held.get("right") == loose and gear.inventory.bits == 25, "fresh grip picks the loose item back up without charging")
	rig.free()

func reach_check() -> void:
	var game := RigWorld.new()
	root.add_child(game)
	var camera := Camera3D.new()
	game.add_child(camera)
	var actor := Actor.new()
	game.add_child(actor)
	var hand := RigidBody3D.new()
	hand.freeze = true
	var tracker := Tracker.new()
	game.add_child(hand)
	game.add_child(tracker)
	var grabber: Node = load("res://player/pony_grabber.gd").new()
	game.add_child(grabber)
	grabber.setup(actor, hand, null, tracker, null, camera)
	grabber.set_physics_process(false)
	check(grabber.wheel_carry(true) and actor.carry.cradle_goal and grabber._grip_reading("left"), "bridal pickup latches a reachable free hand")
	check(grabber.wheel_carry(false) and not actor.carry.cradle_goal, "held pony can return to the ordinary pose")
	check(grabber.wheel_put_down() and not grabber.is_holding("left"), "put down releases the menu hold")
	actor.position.x = 10
	check(not grabber.wheel_carry(true), "out-of-reach pony cannot be picked up")
	game.free()
	await process_frame

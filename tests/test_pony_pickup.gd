extends SceneTree

class Controller extends Node3D:
	var tracking := true
	func get_is_active() -> bool: return true
	func get_has_tracking_data() -> bool: return tracking

class Hand extends RigidBody3D:
	var held_object: Node

class Pony extends Node3D:
	var hoof_hold: Variant
	var held_grip := ""
	func get_grip_transform(grip: String) -> Transform3D:
		var offset := 0.125 if grip == "right_chest" else -0.125 if grip == "left_chest" else 0.0
		return Transform3D(global_basis, to_global(Vector3.RIGHT * offset))
	func begin_grab(grip: String, _at: Vector3, _head: Vector3) -> void: held_grip = grip
	func update_grab(_at: Vector3, _head: Vector3) -> void: pass
	func set_hold_yaw(_angle: float) -> void: pass
	func end_interaction() -> void: held_grip = ""

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PICKUP_FAIL ", label)

func _initialize() -> void:
	run.call_deferred()

func box_collider(parent: Node3D, x: float, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position.x = x
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var actor := Pony.new()
	world.add_child(actor)
	box_collider(actor, 0.0, Vector3.ONE)
	var hand := Hand.new()
	hand.freeze = true
	hand.position.x = 0.625
	world.add_child(hand)
	var tracker := Controller.new()
	tracker.position.x = 0.125
	world.add_child(tracker)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1, 1)
	world.add_child(camera)
	# Use the script the world preloads when it wires the first pony. Loading
	# the grabber directly could miss a cached, unextended script in the world.
	var wiring: Script = load("res://world/game_mare_wiring.gd")
	var grabber_script: Script = wiring.get_script_constant_map()["GRABBER"]
	var grabber: Node = grabber_script.new()
	world.add_child(grabber)
	grabber.setup(actor, hand, null, tracker, null, camera)
	grabber.set_physics_process(false)
	await physics_frame
	await physics_frame

	var provider_ok := grabber.has_method("interaction_hint") and grabber in get_nodes_in_group("interaction_hint_sources")
	check(provider_ok, "the game's hint system discovers the pony grabber")
	check(grabber._near_grip("left", hand), "controller at chest can take the grip when its physics hand stops outside reach")
	if provider_ok:
		var hint: Dictionary = grabber.interaction_hint()
		check(hint.get("target") == actor and hint.get("point") == tracker.global_position and hint.get("pony_pickup", false), "prompt is on the eligible chest grip")
		check(hint.get("text") == "Grip + trigger · Pick up" and actor.held_grip.is_empty(), "prompt names both controls without starting a hold")

	grabber.set_grip_input("left", true)
	grabber._physics_step(0.016)
	check(grabber.held_pony("left") == actor and actor.held_grip == "right_chest", "physical squeeze takes the advertised chest grip")
	if provider_ok:
		check(grabber.interaction_hint().get("text") == "Release grip + trigger · Put down", "a physical hold offers its release")
	grabber.set_grip_input("left", false)
	grabber._physics_step(0.016)
	check(not grabber.is_carrying(actor) and actor.held_grip.is_empty(), "physical release puts the pony down")

	hand.position.x = 0.875
	check(grabber._near_grip("left", hand), "75 cm controller-to-hand separation is allowed")
	hand.position.x += 0.01
	check(not grabber._near_grip("left", hand), "separation greater than 75 cm is rejected")
	hand.position.x = 0.625
	tracker.position.x = 0.125 + 0.34
	check(grabber._near_grip("left", hand), "controller within 35 cm of the chest grip is eligible")
	tracker.position.x += 0.02
	check(not grabber._near_grip("left", hand), "controller beyond 35 cm of the chest grip is ineligible")
	tracker.position.x = 0.125

	var wall := box_collider(world, 0.375, Vector3(0.0625, 1, 1))
	await physics_frame
	await physics_frame
	check(not grabber._near_grip("left", hand), "an intervening wall blocks pickup through the pony's own hull")
	if provider_ok:
		check(grabber.interaction_hint().is_empty(), "obstructed pickup hides its hint")
	check(not grabber.wheel_pickup("left", false), "wheel pickup respects the same obstruction")
	wall.position.y = 5
	await physics_frame
	await physics_frame
	hand.held_object = wall
	check(not grabber._near_grip("left", hand), "a hand holding an item cannot offer chest pickup")
	hand.held_object = null
	tracker.tracking = false
	check(not grabber._near_grip("left", hand), "missing controller tracking blocks pickup")
	tracker.tracking = true
	for flag: String in ["cuddle_active", "spa_care"]:
		actor.set_meta("spa_client", true)
		actor.set_meta(flag, true)
		check(not grabber._near_grip("left", hand), "interaction retains the pony during " + flag)
		actor.remove_meta(flag)
		actor.remove_meta("spa_client")
	check(grabber.wheel_pickup("left", false) and grabber.is_carrying(actor), "wheel pickup can use the restored tracked-hand offer")
	grabber.wheel_put_down()

	world.queue_free()
	await process_frame
	await process_frame
	print("VR_PICKUP_DONE checks=", checks, " failures=", failures)
	quit(int(failures > 0))

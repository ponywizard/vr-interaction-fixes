extends "res://player/pony_grabber.gd"

# A menu pickup latches only the hand that successfully took the pony.
# Squeezing a real fist transfers the hold back to the ordinary grab controls.
var _menu_holds := {}
const CARRY_POSE := preload("res://mods/vr_interaction_fixes/carry_pose.gd")
# One pose per actor, keyed by the hand that acquired it.
var _poses := {}
var _previous_physics_priority := 0
var _previous_render_priority := 0

func _tracked(side: String) -> bool:
	var tracker: Node3D = _controllers.get(side)
	return is_instance_valid(tracker) and tracker.get_is_active() and tracker.get_has_tracking_data() and tracker.global_transform.is_finite()

func _grip_reading(side: String) -> bool:
	if _assisted_hand(side) and not _tracked(side): return false
	var physical := super(side)
	if not _menu_holds.has(side): return physical
	var hand: Node = _hands.get(side)
	var tracker: Node = _controllers.get(side)
	var tracking := is_instance_valid(tracker) and bool(tracker.get_is_active()) and bool(tracker.get_has_tracking_data())
	var occupied: bool = not is_instance_valid(hand) or hand.get_meta("inventory_busy", false)
	if physical or occupied or not tracking or held_pony(side) != _menu_holds[side].get_ref():
		_menu_holds.erase(side)
		return physical
	return true

func wheel_pickup(side: String, bridal: bool) -> bool:
	# The Overhaul picker accounts for walls, tracking, occupied hands, hoof
	# holds and spa/cuddle ownership. Re-evaluate it on the physics tick.
	if is_holding(side) or _regrip_wait.has(side): return false
	var hand: Node3D = _hands.get(side)
	var ctrl: Node = _controllers.get(side)
	if not is_instance_valid(hand) or not is_instance_valid(ctrl) or not ctrl.get_is_active() or not ctrl.get_has_tracking_data(): return false
	if hand.get_meta("inventory_busy", false) or hand.get_meta("pony_inspection", false) or is_instance_valid(hand.get("held_object")): return false
	var actor: Node
	if has_method("_pick"):
		var offer: Dictionary = call("_pick", side)
		actor = offer.get("target")
	else:
		# The shipped game checks the colliding physics hand's reach directly.
		_retarget(side)
		if is_instance_valid(pony) and _near_grip(side, hand): actor = pony
	if not is_instance_valid(actor): return false
	if bridal and not _can_cradle(actor): return false
	pony = actor
	_grab(side, _camera.global_position)
	if held_pony(side) != actor: return false
	_menu_holds[side] = weakref(actor)
	if bridal: _set_wheel_pose(actor, side, true)
	return true

func _grab(side: String, head: Vector3) -> void:
	super(side, head)
	var actor := held_pony(side)
	if actor == null or not _tracked(side) or get_parent().get("seated") == true: return
	if not _poses.has(_other(side)) or held_pony(_other(side)) != actor:
		_set_wheel_pose(actor, side, false)

func _other(side: String) -> String:
	return "left" if side == "right" else "right"

func _assisted_hand(side: String) -> bool:
	if _poses.has(side): return true
	var other := _other(side)
	return _poses.has(other) and held_pony(side) != null and held_pony(side) == held_pony(other)

func _release(side: String) -> void:
	var actor := held_pony(side)
	if _assisted_hand(side) and not _tracked(side):
		_throw_samples[side].clear()
		_throw_previous.erase(side)
	_menu_holds.erase(side)
	super(side)
	if not _poses.has(side): return
	var pose: CARRY_POSE = _poses[side]
	_poses.erase(side)
	var other := _other(side)
	if actor != null and held_pony(other) == actor:
		_poses[other] = pose
	elif pose.bridal and is_instance_valid(_anon) and not is_holding(other) and pose.supports.has(other):
		_anon.set_hand_override(other, null)
	if _poses.is_empty():
		process_physics_priority = _previous_physics_priority
		process_priority = _previous_render_priority
		set_process(false)

func _set_wheel_pose(actor: Node3D, side: String, bridal: bool) -> void:
	if _poses.is_empty():
		_previous_physics_priority = process_physics_priority
		_previous_render_priority = process_priority
		process_physics_priority = mini(process_physics_priority, -1)
		process_priority = mini(process_priority, -1)
	if held_pony(_other(side)) == actor and _poses.has(_other(side)): side = _other(side)
	if not _poses.has(side): _poses[side] = CARRY_POSE.new()
	var pose: CARRY_POSE = _poses[side]
	pose.bridal = bridal
	if _can_cradle(actor): actor.carry.cradle_goal = bridal
	set_process(true)

func wheel_cradled() -> Node3D:
	for side: String in _poses:
		var actor := held_pony(side)
		if actor != null and _poses[side].bridal and actor.carry.cradle_goal: return actor
	return null

func _support_available(side: String, actor: Node3D) -> bool:
	if not _tracked(side): return false
	if held_pony(side) == actor: return true
	var hand: Node3D = _hands.get(side)
	return is_instance_valid(hand) and not is_holding(side) and not hand.get_meta("inventory_busy", false) \
		and not hand.get_meta("pony_inspection", false) and not hand.has_meta("balloon_control") and not is_instance_valid(hand.get("held_object"))

func _physics_step(delta: float) -> void:
	super(delta)
	if _poses.is_empty() or not is_instance_valid(_camera) or not _camera.global_transform.is_finite(): return
	for side: String in _poses:
		var actor := held_pony(side)
		if actor != null and _tracked(side): _update_pose(actor, side, _poses[side], delta)

func _update_pose(actor: Node3D, primary: String, pose: CARRY_POSE, delta: float) -> void:
	var hands := {}
	for side: String in SIDES:
		if _support_available(side, actor): hands[side] = _controllers[side].global_position
	var chest: Vector3 = actor.get_grip_transform("chest").origin
	# Move the active grip targets together so the native motor keeps ownership of the body.
	var shift := pose.target(_camera, primary, hands, delta, chest, _poses.size() > 1) - chest
	var two_hands := held_pony(_other(primary)) == actor
	for side: String in SIDES:
		if held_pony(side) != actor: continue
		var grip: String = _grip_of[side]
		var at: Vector3 = actor.get_grip_transform(grip).origin + shift
		if two_hands: actor.update_hand_grab(grip, at, _camera.global_position)
		else: actor.update_grab(at, _camera.global_position)
	var facing := Basis(Vector3.UP, pose.aim_yaw)
	var parent := actor.get_parent_node_3d()
	if parent != null: facing = parent.global_basis.inverse() * facing
	actor.set_hold_yaw(CARRY_POSE.flat_yaw(facing))

func _process(_delta: float) -> void:
	if _poses.is_empty():
		set_process(false)
		return
	if not is_instance_valid(_anon): return
	for primary: String in _poses:
		var pose: CARRY_POSE = _poses[primary]
		var actor := held_pony(primary)
		if actor == null or not pose.bridal: continue
		for side: String in SIDES:
			if pose.supports.has(side) and _support_available(side, actor):
				var at := CARRY_POSE.palm_position(actor, side)
				var tracker: Node3D = _controllers[side]
				var contact := 1.0 - smoothstep(0.32, 0.48, tracker.global_position.distance_to(at))
				if contact > 0.0:
					_anon.set_hand_override(side, Transform3D(tracker.global_basis, tracker.global_position.lerp(at, contact)))
				else:
					_anon.set_hand_override(side, null)
			elif held_pony(side) == actor:
				_anon.set_hand_override(side, null)

func _can_cradle(actor: Node) -> bool:
	var carry: Variant = actor.get("carry")
	return carry is RefCounted and "cradle_goal" in carry

func wheel_carry(bridal: bool) -> bool:
	for side: String in ["right", "left"]:
		var actor := held_pony(side)
		if not is_instance_valid(actor): continue
		if not _can_cradle(actor): return false
		_set_wheel_pose(actor, side, bridal)
		return true
	for side: String in ["right", "left"]:
		if wheel_pickup(side, bridal): return true
	return false

func wheel_put_down() -> bool:
	for side: String in ["right", "left"]:
		var actor := held_pony(side)
		if is_instance_valid(actor):
			let_go(actor)
			return true
	return false

extends SceneTree
## Verify the shipped loader compiled the extensions and started each requested pack.

func _initialize() -> void:
	inspect_packs.call_deferred()

func inspect_packs() -> void:
	var mods := root.get_node("Mods")
	var wanted := OS.get_cmdline_user_args()
	var failures := 0
	for id in ["vr_action_wheel", "vr_interaction_fixes"]:
		var expected := wanted.has("--" + id)
		var entry := mods.get_node_or_null(id)
		if mods.is_active(id) != expected or is_instance_valid(entry) != expected:
			printerr("Unexpected mod state for ", id, ", expected active=", expected)
			failures += 1
			continue
		if expected:
			var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/%s/mod.json" % id))
			print("Loaded ", id, " ", manifest.version)
	print("MOD_LOAD_DONE checks=2 failures=", failures)
	quit(int(failures > 0))

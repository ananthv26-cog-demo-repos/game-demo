extends HBoxContainer

const SHORTCUTS := {
	"Camera": [&"camera_toggle_mode"],
	"Zoom": [&"move_forward", &"move_back"],
	"Weather": [&"move_left", &"move_right"],
	"Shake": [&"jump"],
	"Lab": [&"toggle_tuning_lab"],
	"Hide HUD": [&"toggle_hud"],
	"Reset": [&"pause"],
}


func _ready() -> void:
	for shortcut in SHORTCUTS:
		var keys := PackedStringArray()
		for binding in SHORTCUTS[shortcut]:
			keys.append(_key_label(binding))
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override("separation", 8)
		add_child(pair)
		var key := Label.new()
		key.theme_type_variation = &"PhotoKey"
		key.text = "/".join(keys)
		pair.add_child(key)
		var action := Label.new()
		action.text = shortcut
		pair.add_child(action)


func _key_label(binding: StringName) -> String:
	for event in InputMap.action_get_events(binding):
		if event is InputEventKey:
			var code: Key = event.keycode
			if event.physical_keycode != KEY_NONE:
				if DisplayServer.get_name() != "headless":
					code = DisplayServer.keyboard_get_label_from_physical(event.physical_keycode)
				if code == KEY_NONE:
					code = event.physical_keycode
			return "Esc" if code == KEY_ESCAPE else OS.get_keycode_string(code)
	return "—"

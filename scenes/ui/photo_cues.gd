extends HBoxContainer

const SHORTCUTS := {
	"V": "Camera", "W/S": "Zoom", "A/D": "Weather", "Space": "Shake",
	"F9": "Lab", "H": "Hide HUD", "Esc": "Reset",
}


func _ready() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not "hud" in camera:
		get_parent().hide()
		return
	for shortcut in SHORTCUTS:
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override("separation", 8)
		add_child(pair)
		var key := Label.new()
		key.theme_type_variation = &"PhotoKey"
		key.text = shortcut
		pair.add_child(key)
		var action := Label.new()
		action.text = SHORTCUTS[shortcut]
		pair.add_child(action)

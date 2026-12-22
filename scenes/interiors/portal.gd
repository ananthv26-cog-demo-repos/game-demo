extends Node3D

## Origin is the street threshold; local -Z leads indoors.
signal room_loaded(room: Node3D)
signal room_unloading(room: Node3D)

const Fitout := preload("res://scenes/interiors/fitout.gd")
const Layout := preload("res://scenes/interiors/layout.gd")

@export_enum("bar", "shop", "office", "lobby", "apartment") var interior_type := "lobby"
@export var venue_name: String
## Narrow hillside shop: keep its window displays live with the district.
@export var glazed_loft := false
@export var through_shop := false

var room: Node3D
var _opening := 0.0
var _inside := false
var _open := false


func _ready() -> void:
	var shell := Fitout.new(self)
	shell.enclosure(interior_type, glazed_loft, venue_name, through_shop)
	shell.finish()
	for leaf in [$Left, $Right]:
		var panel := Fitout.new(leaf)
		panel.door_panel(signf(leaf.position.x))
		panel.finish()
	for area in [$Approach, $Door, $Inside]:
		area.body_entered.connect(_sync.unbind(1), CONNECT_DEFERRED)
		area.body_exited.connect(_sync.unbind(1), CONNECT_DEFERRED)
	set_physics_process(false)
	if glazed_loft:
		$Inside/Bounds.shape = $Inside/Bounds.shape.duplicate()
		$Inside/Bounds.shape.size.x = 8.52
		_sync()


func _sync() -> void:
	if not is_inside_tree():
		return
	# Jolt can still count a just-freed body in has_overlapping_bodies().
	_inside = not $Inside.get_overlapping_bodies().is_empty()
	var approaching: bool = not $Door.get_overlapping_bodies().is_empty()
	if approaching != _open:
		_open = approaching
		$Slide.pitch_scale = 1.08 if _open else 0.56
		if DisplayServer.get_name() != "headless":
			$Slide.play()
	if glazed_loft or not $Approach.get_overlapping_bodies().is_empty():
		if not room:
			room = Node3D.new()
			room.name = "Room"
			room.add_to_group("interior_room")
			room.set_meta("interior_type", interior_type)
			if through_shop:
				# Turn the sales counter along the side wall, clear of both thresholds.
				room.position = Vector3(4.46, 0, -4.5)
				room.rotation.y = PI / 2
				Layout.new(room).passage(venue_name)
			else:
				Layout.new(room).furnish(interior_type, venue_name, glazed_loft)
			room.visible = glazed_loft or _open or _inside
			add_child(room)
			room_loaded.emit(room)
	elif room:
		room_unloading.emit(room)
		remove_child(room)
		room.queue_free()
		room = null
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var target := 1.0 if _open else 0.0
	_opening = move_toward(_opening, target, delta * (3.5 if _open else 1.6))
	var offset := 0.6 + 1.22 * smoothstep(0.0, 1.0, _opening)
	$Left.position.x = -offset
	$Right.position.x = offset
	if room:
		room.visible = glazed_loft or _opening > 0.0 or _inside
	if _opening == target:
		set_physics_process(false)

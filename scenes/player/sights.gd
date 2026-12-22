extends Control

const ICE := Color("73f6ff")
const INK := Color("08131cef")
const AMBER := Color("ffad62")
var charge := 12
var recharge := 0.0
var _flash := 0.0
var _confirmed := false
var _contact := false
var _point := Vector3.ZERO
var _kick := 0.0
@onready var _muzzle: OmniLight3D = $"../../Flash"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hud"):
		visible = not visible


func shot(point: Vector3, confirmed: bool, contact: bool) -> void:
	_flash = 1.0
	_confirmed = confirmed
	_contact = contact
	_point = point


func reset() -> void:
	_flash = 0.0


func tick(delta: float, kick: float) -> void:
	_kick = kick
	_flash = maxf(0, _flash - delta * 4.8)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var camera := get_viewport().get_camera_3d()
	if _flash > 0 and camera and not camera.is_position_behind(_point):
		var end := camera.unproject_position(_point)
		if _flash > 0.7:
			var muzzle := camera.unproject_position(_muzzle.global_position)
			draw_circle(muzzle, 32 * _kick, Color(ICE, 0.24), true, -1, true)
			draw_circle(muzzle, 13 * _kick, Color.WHITE, true, -1, true)
			draw_line(muzzle, end, Color(ICE, 0.26), 7, true)
			draw_line(muzzle, end, Color.WHITE, 1.5, true)
		if _confirmed:
			for i in 4:
				var arm := Vector2.ONE.rotated(i * PI / 2)
				draw_line(center + arm * 6, center + arm * 13, Color(AMBER, _flash), 3, true)
		elif _contact:
			for i in 10:
				var axis := Vector2.RIGHT.rotated(i * 2.4) * (28 + i * 4)
				var p := end + axis * (1 - _flash) + Vector2.DOWN * 42 * pow(1 - _flash, 2)
				draw_line(p, p + axis * 0.17, Color(AMBER, _flash), 2, true)
	draw_circle(center, 4, INK, true, -1, true)
	draw_circle(center, 2.6, Color.WHITE, true, -1, true)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(PI * i / 2)
		var from := center + axis * (10 + 14 * _kick)
		draw_line(from, from + axis * 7, INK, 4, true)
		draw_line(from, from + axis * 7, ICE, 2, true)
	var origin := size - Vector2(231, 77)
	var tint := ICE if charge > 3 or recharge > 0 else AMBER
	var label := "ARC  /  12" if charge > 3 else "R   RELOAD"
	if recharge > 0:
		label = "CHARGING"
	draw_rect(Rect2(origin - Vector2(15, 41), Vector2(208, 74)), INK)
	draw_string(get_theme_font("font", "LocationTitle"), origin, "%02d" % charge, 0, -1, 40, tint)
	draw_string(get_theme_font("font", "LocationCaption"), origin + Vector2(66, -6), label, 0, -1, 15)
	for i in 12:
		var lit := i < charge if recharge == 0 else i < (1 - recharge) * 12
		draw_rect(Rect2(origin + Vector2(i * 15, 12), Vector2(12, 5)), tint if lit else Color("395263"))

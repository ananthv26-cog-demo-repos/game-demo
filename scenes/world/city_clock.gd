extends Node

signal minute_changed(weekday: int, minute: int)
signal market_changed(open: bool)

enum Day { MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY, SUNDAY }

@export_range(0.0, 3600.0) var seconds_per_second := 60.0
var weekday := Day.FRIDAY
var minute := 18 * 60
var _seconds := 0.0


func _process(delta: float) -> void:
	_seconds += delta * seconds_per_second
	if _seconds >= 60.0:
		var elapsed := floori(_seconds / 60.0)
		var remainder := fmod(_seconds, 60.0)
		set_time(weekday, minute + elapsed)
		_seconds = remainder


func set_time(day: int, minutes: int) -> void:
	var was_open := market_open()
	_seconds = 0.0
	weekday = posmod(day + floori(minutes / 1440.0), 7)
	minute = posmod(minutes, 1440)
	minute_changed.emit(weekday, minute)
	if market_open() != was_open:
		market_changed.emit(market_open())


func market_open() -> bool:
	return weekday == Day.SATURDAY and minute >= 8 * 60 and minute < 12 * 60


func night_fraction() -> float:
	return smoothstep(18 * 60, 20 * 60, minute) + 1.0 - smoothstep(5 * 60, 7 * 60, minute)


func daylight_fraction() -> float:
	return smoothstep(7 * 60, 9 * 60, minute) - smoothstep(16 * 60 + 30, 18 * 60, minute)


func sunset_fraction() -> float:
	return smoothstep(16 * 60 + 30, 18 * 60, minute) - smoothstep(18 * 60, 19 * 60 + 30, minute)


## Gameplay weighting only, independent of NPC identity and housing status.
func risk_at(xz: Vector2) -> float:
	var night := minute >= 20 * 60 or minute < 6 * 60
	var soma := 1.0 - smoothstep(300.0, 1400.0, xz.distance_to(Vector2(-810, 1920)))
	return (0.18 if night else 0.08) + soma * (0.58 if night else 0.22)

extends RefCounted
## One audible exchange near the player. Runs on the crowd's prompt scan.

const Local := preload("res://scripts/npc/resident.gd")
const SONG := ["You know this song?", "Yeah, they played it here last week."]
const COFFEE := ["You still up for coffee?", "Yeah, give me a minute."]
const FERRY := ["Did you catch the last ferry?", "No, I walked home."]
const ALERT := [Local.State.WARN, Local.State.FLEE, Local.State.FIGHT, Local.State.LISTEN]

var _first: Local
var _second: Local
var _answer := ""
var _remaining := 0.0
var _next_ferry := false
var _aside: Local


func interrupt() -> void:
	for person in [_first, _second, _aside]:
		if is_instance_valid(person):
			person.end_chat()
	_first = null
	_second = null
	_aside = null
	_remaining = 0.0


func update(player: Node3D, focus: Node3D, elapsed: float, on_foot: bool) -> void:
	if not player:
		interrupt()
		return
	var residents := player.get_tree().get_nodes_in_group(&"npc")
	var busy := not on_foot or (focus != null and not focus is Local)
	for person in residents:
		if not person is Local:
			continue
		person.track_visit(player)
		if person.state == Local.State.TALK or (person.state in ALERT and _nearby(person, player)):
			busy = true
	if busy:
		interrupt()
		return
	if _remaining > 0:
		_advance(player, elapsed)
		return
	if is_instance_valid(_aside) and _aside.state == Local.State.SOCIAL:
		return
	_aside = null
	if focus is Local and focus.acknowledge(player, elapsed):
		_aside = focus
		return
	_find_pair(residents, player)


func _find_pair(residents: Array[Node], player: Node3D) -> void:
	var partners := {}
	for person in residents:
		if not person is Local or person.exchanged:
			continue
		if not _nearby(person, player) or not person.available_for_chat(player):
			continue
		if person.velocity.length_squared() > 0.01 or not person.is_on_floor():
			continue
		var anchor: Node3D = person.social_anchor()
		if not anchor:
			continue
		if not _same_side(anchor, player):
			continue
		if not partners.has(anchor):
			partners[anchor] = person
			continue
		var friend: Local = partners[anchor]
		if not _together(friend, person) or not friend._clear(player.global_position):
			continue
		if anchor.is_in_group(&"interior_room"):
			if person.role == "friend":
				_start(person, friend, SONG)
			else:
				_start(friend, person, SONG)
		else:
			_start(friend, person, FERRY if _next_ferry else COFFEE)
			_next_ferry = not _next_ferry
		return


func _nearby(person: Local, player: Node3D) -> bool:
	return person.is_visible_in_tree() and person.global_position.distance_squared_to(player.global_position) < 49


func _same_side(anchor: Node3D, player: Node3D) -> bool:
	return anchor and anchor.is_in_group(&"interior_room") == (anchor.to_local(player.global_position).z < 0)


func _together(a: Local, b: Local) -> bool:
	return a.global_position.distance_squared_to(b.global_position) < 9 and a._clear(b.global_position)


func _start(a: Local, b: Local, lines: Array) -> void:
	_first = a
	_second = b
	_answer = lines[1]
	a.exchanged = true
	b.exchanged = true
	# Let the longest question finish before the reply, plus a conversational beat.
	_remaining = a.address(b, lines[0], 2.25, 0.6) + 0.25
	b.address(a, "", _remaining, 0.35)


func _advance(player: Node3D, elapsed: float) -> void:
	for person in [_first, _second]:
		if not is_instance_valid(person) or person.state != Local.State.SOCIAL or not _nearby(person, player):
			interrupt()
			return
	if not _same_side(_first.social_anchor(), player) or not _together(_first, _second) \
			or not _first._clear(player.global_position):
		interrupt()
		return
	_remaining -= elapsed
	if _remaining > 0:
		return
	if _answer.is_empty():
		interrupt()
		return
	_first.address(_second, "", 2.6)
	_remaining = _second.address(_first, _answer, 2.6)
	_answer = ""

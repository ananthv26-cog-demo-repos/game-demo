extends Node3D
## Place one crowd at sidewalk height, with local X along the street.
## Disable street_enabled to populate only streamed bars.

const Local := preload("res://scripts/npc/resident.gd")
const STREET := [
	["June", "unhoused", "steady",
		preload("res://assets/models/characters/resident_june.glb"),
		"I sleep near the pier. Best sunrise in town.", "Still looking for that sunrise?"],
	["Kit", "unhoused", "restless",
		preload("res://assets/models/characters/resident_kit.glb"),
		"No, wait. Did you hear my cart? I keep my whole camp on it.", "There! Oh. Just another trolley."],
	["Vera", "unhoused", "bold",
		preload("res://assets/models/characters/resident_vera.glb"),
		"Lost my apartment. Still got my chess board. You play?", "Next game, you take white."],
	["Dez", "commuter", "restless",
		preload("res://assets/models/characters/resident_dez.glb"),
		"Did the F just go by? I'm late again.", "No time, sorry!"],
	["Lee", "courier", "wary",
		preload("res://assets/models/characters/resident_lee.glb"),
		"Watch the rails. They're slick when it rains.", "Keep your wheels off those tracks."],
]
const BAR := {
	"Staff": ["Sal", "bartender", "steady",
		preload("res://assets/models/characters/resident_sal.glb"),
		"Welcome in. Grab a spot at the rail.", "Back already? How's the night going?"],
	"Patron1": ["Mina", "regular", "bold",
		preload("res://assets/models/characters/resident_mina.glb"),
		"I come for the music. Jo comes for the view.", "Jo's still here. Must be a good view."],
	"Patron2": ["Ren", "patron", "wary",
		preload("res://assets/models/characters/resident_ren.glb"),
		"Sorry, just trying to unwind after work.", "Can we talk later?"],
	"Patron3": ["Jo", "friend", "restless",
		preload("res://assets/models/characters/resident_jo.glb"),
		"Mina knows every band that played here.", "Ask Mina about the blackout show."],
}

@export var street_enabled := true
var _focused: Node3D
var _scan := 0.0
var _regulars := {}
var _social := preload("res://scripts/npc/small_talk.gd").new()


func _ready() -> void:
	if street_enabled:
		spawn_street()
	get_tree().node_added.connect(_watch_room)
	for room in get_tree().get_nodes_in_group(&"interior_room"):
		_watch_room(room)


func spawn_street() -> void:
	if has_node("June"):
		return
	for i in STREET.size():
		var person := Local.new()
		var x := (i - 2) * 4.0
		var lane: float = [0.72, 0.72, 0.72, 0.0, -0.72][i]
		person.position = Vector3(x, 0.08, lane)
		person.rotation.y = PI if i >= 3 else 0.0
		person.configure(STREET[i])
		add_child(person)
		var distance: float = [0.0, 2.0, -0.9, -13.0, -15.0][i]
		person.destination = person.home + global_basis.x * distance


func _watch_room(node: Node) -> void:
	if node is Node3D and node.name == &"Room":
		_populate.call_deferred(weakref(node))


func _populate(ref: WeakRef) -> void:
	var room := ref.get_ref() as Node3D
	if not room or not room.is_inside_tree() or not room.is_in_group(&"interior_room"):
		return
	var kind: String = room.get_meta(&"interior_type", "")
	if kind not in ["bar", "shop"]:
		return
	var cast := BAR
	if kind == "shop":
		# Districts may already have placed their own clerk on room_loaded.
		for child in room.get_children():
			if child is Local:
				return
		var clerk: Array = STREET[2].duplicate()
		clerk[0] = "Val"
		clerk[1] = "clerk"
		clerk[2] = "steady"
		clerk[-2] = "Heading out to the launches? We've got fins."
		clerk[-1] = "How's the water?"
		cast = {"Staff": clerk}
	for marker in cast:
		var spot := room.get_node_or_null(marker) as Node3D
		if not spot or room.has_node(cast[marker][0]):
			continue
		var key := str(room.get_path()) + "/" + str(marker)
		var memory: Dictionary = _regulars.get_or_add(key, {})
		if memory.get(&"defeated", false):
			continue
		var person := Local.new()
		person.memory = memory
		person.position = room.to_local(spot.global_position)
		if marker == "Staff" or marker == "Patron1":
			person.rotation.y = PI
		person.configure(cast[marker])
		room.add_child(person)
		if marker == "Staff":
			person.destination += room.global_basis.x * 1.5
		if marker == "Patron3":
			person.destination -= room.global_basis.z * 1.1
	var deck := room.get_node_or_null("Jukebox")
	if deck:
		deck.host(_regulars.get_or_add(str(deck.get_path()), {}))


func _physics_process(delta: float) -> void:
	_scan -= delta
	if _scan > 0:
		return
	var elapsed := 0.12 - _scan
	_scan = 0.12
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var on_foot := _on_foot(player)
	_focus(_nearest(player) if on_foot else null)
	_social.update(player, _focused, elapsed, on_foot)


func _focus(next: Node3D) -> void:
	if is_instance_valid(_focused) and next != _focused:
		_focused.prompt(false)
	_focused = next
	if _focused:
		_focused.prompt(true)


func _on_foot(player: Node3D) -> bool:
	if not player or not player.is_visible_in_tree() or player.get("controls_enabled") == false:
		return false
	return not player.has_method("is_swimming") or not player.is_swimming()


func _nearest(player: Node3D) -> Node3D:
	if not player:
		return null
	for prompt in get_tree().get_nodes_in_group(&"exclusive_interact_prompt"):
		if prompt.is_visible_in_tree():
			return null
	var best: Node3D
	var distance := 2.6
	for counter in get_tree().get_nodes_in_group(&"shop_counter"):
		if counter is Node3D:
			var gap := player.global_position.distance_to(counter.global_position)
			if gap <= 2.0:
				distance = minf(distance, gap)
	# A passing pedestrian must not take the prompt at an attended hatch.
	for staff in get_tree().get_nodes_in_group(&"counter_staff"):
		if staff is Local and player.global_position.distance_to(staff.global_position) < distance and staff.can_talk(player):
			return staff
	for fixture: Node3D in get_tree().get_nodes_in_group(&"street_activity"):
		var gap := player.global_position.distance_to(fixture.global_position)
		if gap < distance and fixture.can_interact(player):
			distance = gap
			best = fixture
	if best:
		return best
	for npc in get_tree().get_nodes_in_group(&"npc"):
		if npc is Local:
			var d := player.global_position.distance_to(npc.global_position)
			if d < distance and npc.can_talk(player):
				distance = d
				best = npc
	for activity: Node3D in get_tree().get_nodes_in_group(&"room_activity"):
		var d := player.global_position.distance_to(activity.global_position)
		if d < distance and activity.can_interact(player):
			distance = d
			best = activity
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact"):
		var player := get_tree().get_first_node_in_group(&"player") as Node3D
		var target := _nearest(player) if _on_foot(player) else null
		_focus(target)
		if target:
			_social.interrupt()
			target.interact(player)
			get_viewport().set_input_as_handled()

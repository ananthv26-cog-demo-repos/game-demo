extends "res://scenes/interiors/fitout.gd"

const Resident := preload("res://scripts/npc/resident.gd")
const MarketLocal := preload("market_local.gd")
const Crowd := preload("res://scripts/npc/crowd.gd")
const StreetTree := preload("res://scenes/props/street_tree.gd")
const CAST := [
	Crowd.STREET[3], Crowd.BAR["Patron1"], Crowd.STREET[4], Crowd.BAR["Staff"],
	Crowd.STREET[2], Crowd.BAR["Patron2"], Crowd.STREET[0], Crowd.BAR["Patron3"], Crowd.STREET[1],
]
# Packed scenes stay resident only while this streamed district uses the kit.
const PROPS := {
	"bay_transit_bench": preload("res://assets/models/props/bay_transit_bench.glb"),
	"coastal_pocket_planter": preload("res://assets/models/props/coastal_pocket_planter.glb"),
	"coastal_transit_shelter": preload("res://assets/models/props/coastal_transit_shelter.glb"),
	"coastal_wayfinder_lamp": preload("res://assets/models/props/coastal_wayfinder_lamp.glb"),
	"curbside_bike_dock": preload("res://assets/models/props/curbside_bike_dock.glb"),
	"ferry_plaza_market_kiosk": preload("res://assets/models/props/ferry_plaza_market_kiosk.glb"),
	"neighborhood_newsrack": preload("res://assets/models/props/neighborhood_newsrack.glb"),
	"san_francisco_street_signal": preload("res://assets/models/props/san_francisco_street_signal.glb"),
	"three_stream_recycling_station": preload("res://assets/models/props/three_stream_recycling_station.glb"),
	"waterfront_ferry_wayfinding": preload("res://assets/models/props/waterfront_ferry_wayfinding.glb"),
	"waterfront_mooring_bollard": preload("res://assets/models/props/waterfront_mooring_bollard.glb"),
}

const CYAN := "56faff"
const AMBER := "ffad56"

var nursery: StreetTree


func street_tree(profile: StringName, pos: Vector3, yaw: float, size: float) -> void:
	if not nursery:
		nursery = StreetTree.new()
	var tree := nursery.create(profile)
	tree.name = "StreetTree"
	tree.position = pos
	tree.rotation.y = yaw
	tree.scale *= size
	tree.visibility_range_end = 190
	parent.add_child(tree, true)


func beam(a: Vector3, b: Vector3, width: float, tint := INK, key := METAL) -> void:
	var angles := Basis(Quaternion(Vector3.UP, a.direction_to(b))).get_euler()
	part(key, (a + b) / 2, Vector3(width, a.distance_to(b), width), tint, "box", angles)


func lettering(words: String, pos: Vector3, width: float, tint := IVORY, yaw := 0.0) -> MeshInstance3D:
	var text := TextMesh.new()
	text.font_size = 128
	text.depth = 0.024
	text.pixel_size = 0.01
	text.curve_step = 1.0
	text.text = words
	var sign_mesh := MeshInstance3D.new()
	sign_mesh.mesh = text
	sign_mesh.position = pos
	sign_mesh.scale *= width / maxf(0.01, text.get_aabb().size.x)
	sign_mesh.rotation.y = yaw
	var mat := _finish_material(LIGHT + "/" + tint)
	mat.albedo_color = Color(tint)
	mat.emission_energy_multiplier = 1.15
	sign_mesh.material_override = mat
	sign_mesh.visibility_range_end = maxf(90, width * 45)
	parent.add_child(sign_mesh)
	return sign_mesh


func prop(id: String, pos: Vector3, yaw := 0.0, distance := 120.0) -> Node3D:
	var scene: PackedScene = PROPS[id]
	var node := scene.instantiate() as Node3D
	node.position = pos
	node.rotation.y = yaw
	for child: MeshInstance3D in node.find_children("*", "MeshInstance3D"):
		child.visibility_range_end = distance
	parent.add_child(node)
	return node


func lamp(pos: Vector3, radius: float, tint := AMBER, reach := 85.0) -> void:
	var glow := OmniLight3D.new()
	glow.position = pos
	glow.light_color = Color(tint)
	glow.omni_range = radius
	glow.light_energy = 8.0 if radius >= 15 else 2.4
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = reach
	parent.add_child(glow)


func resident(index: int, who: String, role: String, greeting: String, follow_up: String,
		pos: Vector3, travel: Vector3, yaw := 0.0) -> Resident:
	# Keep the shared cast's appearance fields and give each local their own dialogue.
	var profile: Array = CAST[index % CAST.size()].duplicate()
	profile[0] = who
	profile[1] = role
	profile[2] = "steady"
	profile[-2] = greeting
	profile[-1] = follow_up
	var person := MarketLocal.new() if role in ["farmer", "shopper"] else Resident.new()
	person.configure(profile)
	person.position = pos
	person.rotation.y = yaw
	parent.add_child(person)
	person.destination = person.home + parent.global_basis * travel
	var contact := Decal.new()
	contact.texture_albedo = preload("res://assets/textures/downtown/contact.png")
	contact.size = Vector3(1.08, 0.44, 0.92)
	contact.normal_fade = 0.75
	contact.distance_fade_enabled = true
	contact.distance_fade_begin = 28
	person.add_child(contact)
	return person


func room(kind: String, pos: Vector3, yaw := 0.0) -> Node3D:
	var scene := load("res://scenes/interiors/%s.tscn" % kind) as PackedScene
	var venue := scene.instantiate() as Node3D
	venue.position = pos
	venue.rotation.y = yaw
	parent.add_child(venue)
	return venue


func hologram(pos: Vector3, yaw: float, width: float, flowers: bool) -> void:
	var display := MeshInstance3D.new()
	var panel := QuadMesh.new()
	panel.size = Vector2(width, width * 2)
	var material := ShaderMaterial.new()
	material.shader = preload("projection.gdshader")
	var art := "flower" if flowers else "line"
	material.set_shader_parameter("poster", load("res://assets/textures/downtown/" + art + ".png"))
	material.set_shader_parameter("emboss", preload("res://assets/textures/concrete/nor_gl.png"))
	material.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	panel.material = material
	display.mesh = panel
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.position = pos + Vector3.UP * width
	display.rotation.y = yaw
	parent.add_child(display)
	var tint := "ff5683" if flowers else CYAN
	part(METAL, pos, Vector3(width, 0.32, 0.8), INK, "box", Vector3(0, yaw, 0))
	part(LIGHT, pos + Vector3.UP * 0.17, Vector3(width, 0.06, 0.5), tint, "box", Vector3(0, yaw, 0))
	lamp(pos, minf(16, width * 2.5), tint)

extends Node3D
## Gull Express: four ducted fans, a slung insulated case and a lit cargo rail.

const Parts := preload("res://scenes/interiors/fitout.gd")
const Finish := preload("res://scripts/water/launch_model.gd")
const INK := "202f3b"
const ENAMEL := "ff5621"
const ICE := "45faff"
var fans: Array[Node3D] = []


func _ready() -> void:
	var frame := Parts.new(self)
	frame.part(Parts.METAL, Vector3(0, 0.88, 0), Vector3(1.04, 0.42, 1.88), "e1e4d9", "oval")
	frame.part(Parts.METAL, Vector3(0, 0.75, 0), Vector3(0.88, 0.25, 1.49), INK)
	var case_mesh := BoxMesh.new()
	case_mesh.size = Vector3(0.81, 0.45, 1.27)
	var enamel := Finish.finish(Color(ENAMEL), true)
	enamel.emission_energy_multiplier = 0.55
	case_mesh.material = enamel
	var cargo := MeshInstance3D.new()
	cargo.mesh = case_mesh
	cargo.position.y = 0.45
	add_child(cargo)
	frame.part(Parts.METAL, Vector3(0, 0.21, 0), Vector3(0.86, 0.07, 1.32), INK)
	frame.part(Parts.LIGHT, Vector3.ZERO, Vector3(0.052, 0.88, 0.052), ICE, "round", Vector3(0, 0, PI / 2))
	var rail_light := OmniLight3D.new()
	rail_light.light_color = Color(ICE)
	rail_light.light_energy = 0.6
	rail_light.omni_range = 1.55
	rail_light.position = Vector3(0, -0.12, -0.32)
	add_child(rail_light)
	for side in [-1.0, 1.0]:
		frame.part(Parts.METAL, Vector3(side * 0.4, 0.09, 0), Vector3(0.075, 0.26, 0.08), INK)
		for i in 3:
			frame.part(Parts.LIGHT, Vector3(side * 0.41, 0.46, 0.12 * (i - 1)),
				Vector3(0.016, 0.19, 0.065), "fff5ca", "box", Vector3(-0.42, 0, 0))
		frame.part(Parts.METAL, Vector3(0, 0.46, side * 0.47), Vector3(0.84, 0.49, 0.085), INK)
		frame.part(Parts.METAL, Vector3(0, 0.87, side * 0.62), Vector3(2.16, 0.12, 0.21), INK)
		frame.part(Parts.LIGHT, Vector3(0, 0.83, side * 0.87), Vector3(0.56, 0.058, 0.08),
			"ff3612" if side > 0 else "ffefbe")
		for wing in [-1.0, 1.0]:
			var center := Vector3(wing * 1.09, 0.9, side * 0.62)
			frame.part(Parts.METAL, center, Vector3(0.24, 0.32, 0.24), ENAMEL, "round")
			_duct(center, 0.42, 0.56, Color(INK))
			_duct(center + Vector3.UP * 0.05, 0.43, 0.54, Color(ENAMEL))
			_duct(center - Vector3.UP * 0.055, 0.45, 0.49, Color(ICE), true)
			var fan := Node3D.new()
			fan.position = center + Vector3.UP * 0.087
			add_child(fan)
			fans.append(fan)
			var blades := Parts.new(fan)
			for blade in 4:
				blades.part(Parts.METAL, Vector3.ZERO, Vector3(0.86, 0.025, 0.085),
					"737e89", "oval", Vector3(0, blade * PI / 4, 0.12))
			blades.finish()
	frame.finish()


func _duct(at: Vector3, inner: float, outer: float, tint: Color, glow := false) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = 36
	ring.ring_segments = 12
	var shell := MeshInstance3D.new()
	shell.mesh = ring
	shell.position = at
	shell.material_override = Finish.finish(tint, glow)
	add_child(shell)


func spin(time: float, bank: float) -> void:
	rotation.z = bank
	for fan in fans:
		fan.rotation.y = signf(fan.position.x * fan.position.z) * time * 32

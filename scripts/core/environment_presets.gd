class_name EnvironmentPresets
extends RefCounted

const ORIGINAL_SKY := &"_sf_preset_original_sky"
const SUNLIGHT := {
	&"sf_dusk_rain": [Color("#99b8ff"), 0.58, Vector3(-0.47, -0.78, -0.13)],
	&"sf_midnight_neon": [Color("#8ba4ff"), 0.31, Vector3(-0.47, -0.78, -0.13)],
	&"sf_coastal_fog": [Color("#acc7ec"), 0.52, Vector3(-0.39, -0.78, -0.13)],
	&"sf_golden_optimism": [Color("#ffb970"), 1.16, Vector3(-0.16, -2.83, 0.0)],
}
const PRESETS := {
	&"sf_dusk_rain": {
		"tonemap_exposure": 1.1,
		"ambient_light_energy": 0.66,
		"ambient_light_color": Color(0.37, 0.48, 0.7),
		"glow_bloom": 0.07,
		"volumetric_fog_density": 0.021,
		"volumetric_fog_emission_energy": 0.055,
		"volumetric_fog_emission": Color(0.12, 0.2, 0.39),
		"volumetric_fog_albedo": Color(0.4, 0.51, 0.72),
	},
	&"sf_midnight_neon": {
		"tonemap_exposure": 0.87,
		"ambient_light_energy": 0.39,
		"ambient_light_color": Color(0.31, 0.35, 0.64),
		"glow_bloom": 0.19,
		"volumetric_fog_density": 0.014,
		"volumetric_fog_emission_energy": 0.035,
		"volumetric_fog_emission": Color(0.12, 0.2, 0.39),
		"volumetric_fog_albedo": Color(0.38, 0.4, 0.66),
	},
	&"sf_coastal_fog": {
		"tonemap_exposure": 1.03,
		"ambient_light_energy": 0.73,
		"ambient_light_color": Color(0.46, 0.58, 0.7),
		"glow_bloom": 0.1,
		"volumetric_fog_density": 0.043,
		"volumetric_fog_emission_energy": 0.085,
		"volumetric_fog_emission": Color(0.12, 0.2, 0.39),
		"volumetric_fog_albedo": Color(0.53, 0.64, 0.72),
	},
	&"sf_golden_optimism": {
		"tonemap_exposure": 1.19,
		"ambient_light_energy": 0.91,
		"ambient_light_color": Color(0.74, 0.71, 0.87),
		"glow_bloom": 0.12,
		"volumetric_fog_density": 0.016,
		"volumetric_fog_emission_energy": 0.17,
		"volumetric_fog_emission": Color(0.84, 0.61, 0.52),
		"volumetric_fog_albedo": Color(0.92, 0.80, 0.74),
	},
}


static func apply(
	world: WorldEnvironment, preset: StringName, sun: DirectionalLight3D = null
) -> bool:
	if not is_instance_valid(world) or world.environment == null or not PRESETS.has(preset):
		return false
	var environment := world.environment.duplicate() as Environment
	for property in PRESETS[preset]:
		environment.set(property, PRESETS[preset][property])
	if environment.has_meta(ORIGINAL_SKY):
		environment.sky = environment.get_meta(ORIGINAL_SKY)[0]
		environment.remove_meta(ORIGINAL_SKY)
	if preset == &"sf_golden_optimism":
		var colors := ProceduralSkyMaterial.new()
		colors.sky_top_color = Color("#47719a")
		colors.sky_horizon_color = Color("#efb08e")
		colors.ground_horizon_color = Color("#d18e72")
		colors.ground_bottom_color = Color("#293449")
		var sky := Sky.new()
		sky.sky_material = colors
		environment.set_meta(ORIGINAL_SKY, [environment.sky])
		environment.sky = sky
	world.environment = environment
	if is_instance_valid(sun):
		var lighting: Array = SUNLIGHT[preset]
		sun.light_color = lighting[0]
		sun.light_energy = lighting[1]
		sun.rotation = lighting[2]
	return true

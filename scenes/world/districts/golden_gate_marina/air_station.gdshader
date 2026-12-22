shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/grass_steps.gdshaderinc"
uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal;
uniform sampler2D rough;
uniform sampler2D enamel : source_color;
uniform sampler2D relief : hint_normal;
uniform sampler2D arm;
uniform sampler2D lettering : source_color, filter_linear_mipmap_anisotropic;
uniform float playback = -1.0;
varying vec3 local;
varying flat float finish;

void vertex() {
	local = VERTEX;
	finish = round(UV2.x);
	if (finish >= 5.) {
		vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
		float gust = sin(dot(p.xz,vec2(.61,.33))-TIME*2.)+.4*sin(p.z*4.-TIME*3.7);
		VERTEX.xz += max(VERTEX.y,0.)*VERTEX.y*.077*gust*vec2(1.,.36);
		VERTEX = bend_grass(VERTEX, MODEL_MATRIX, .36);
	}
}

void fragment() {
	bool wood = finish == 0. || finish >= 5.;
	vec3 albedo = texture(enamel,UV).rgb;
	vec3 orm = texture(arm,UV).rgb;
	vec3 normal = texture(relief,UV).rgb;
	if (wood) {
		albedo = texture(timber,UV).rgb;
		normal = texture(grain,UV).rgb;
		orm.g = texture(rough,UV).r;
	}
	ALBEDO = COLOR.rgb * mix(vec3(.41), albedo*2.1, .62);
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = wood ? .76 : .27;
	AO = orm.r;
	METALLIC = wood ? orm.b : max(.24,orm.b);
	ROUGHNESS = orm.g*(wood ? 1. : .69);
	if (finish == 3.) {
		ALBEDO = texture(lettering,UV).rgb * (.58+albedo*.48);
		EMISSION = ALBEDO*.58;
	} else if (finish == 2.) {
		EMISSION = COLOR.rgb*1.9;
	} else if (finish == 4.) {
		float phase = local.y<.1 ? length(local.xz)*12. : local.z*7.;
		float pulse = playback<0. ? .0 : pow(.5+.5*cos(playback*5.-phase),3.);
		EMISSION = COLOR.rgb*(1.6+12.*pulse);
	} else if (finish >= 5.) {
		if (!FRONT_FACING) NORMAL = -NORMAL;
		if (finish == 6.) {
			NORMAL = normalize(mix(NORMAL, VIEW_MATRIX[1].xyz, .76));
			NORMAL_MAP_DEPTH = .2;
		}
		ALBEDO *= vec3(.48,.81,.60) * (.48+smoothstep(0.,.89,local.y));
		SPECULAR = .14;
		ROUGHNESS = max(ROUGHNESS, .81);
		BACKLIGHT = ALBEDO*.37;
	}
}

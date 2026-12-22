shader_type spatial;
#include "res://shaders/grass_steps.gdshaderinc"
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n : hint_normal;
uniform sampler2D meadow_arm;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : hint_normal;
uniform sampler2D sand_arm;
uniform sampler2D cover : repeat_disable;
varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float trail(vec2 a, vec2 b) {
	vec2 v = b-a;
	return length(p.xz-a-v*clamp(dot(p.xz-a,v)/dot(v,v),0.,1.));
}

void fragment() {
	vec2 uv = p.xz / 3.6;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	float north = -1086.41 - (p.x+5017.16)*0.163 - p.z;
	float road = texture(cover, (p.xz+vec2(8192.,4096.))/9216.).r;
	float drift = texture(sand,uv*.11).g;
	float patch = texture(meadow,uv*.27).g;
	if (abs(north)<8.0 || road>0.32 || (north<0. && p.x>-4840.)) discard;
	float d = min(trail(vec2(-5072,-1081),vec2(-5072,-1093)),
		min(trail(vec2(-5072,-1093),vec2(-5082,-1108)),trail(vec2(-5082,-1108),vec2(-5105,-1120))));
	float spur = abs(p.x+5128.+7.*sin((p.z+1120.)*.051));
	d = min(d,max(spur,p.z+1120.));
	float path = 1.-smoothstep(1.48,2.03,d + 1.4*(patch-.3));
	float dunes = smoothstep(45.,65.,north+drift*16.) + smoothstep(137.,178.,north);
	float dry = smoothstep(.25,.62,drift+.45*patch+.19*dunes);
	float mud = 1.-smoothstep(-1.88,-1.12,p.y+patch*.52);
	float sand_mix = max(max(path,dry),mud);
	vec3 turf = textureGrad(meadow,uv*.71,dx*.71,dy*.71).rgb * vec3(.64,.89,.45);
	vec3 beach = textureGrad(sand,uv,dx,dy).rgb * mix(vec3(1.25,1.10,.84),vec3(.26,.24,.18),mud);
	vec3 arm = mix(textureGrad(meadow_arm,uv*.71,dx*.71,dy*.71).rgb, textureGrad(sand_arm,uv,dx,dy).rgb, sand_mix);
	ALBEDO = mix(turf,beach,sand_mix)*(.59+.92*drift+.34*patch);
	NORMAL_MAP = mix(textureGrad(meadow_n,uv*.71,dx*.71,dy*.71).rgb, textureGrad(sand_n,uv,dx,dy).rgb,sand_mix);
	press_turf(p, 1. - sand_mix, ALBEDO, NORMAL_MAP);
	ROUGHNESS = arm.g*(1.-mud*.68);
	AO = arm.r;
	METALLIC = arm.b;
}

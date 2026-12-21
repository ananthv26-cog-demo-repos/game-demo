shader_type spatial;

uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal;
uniform sampler2D rough;
uniform sampler2D paving : source_color;
uniform sampler2D arm;

void fragment() {
	vec2 uv = UV / 8.0;
	float path = min(abs(UV.x-sin(UV.y*0.025)*19.0),abs(UV.y+UV.x*0.6));
	float lawn = smoothstep(1.7,2.1,path);
	vec3 soil = texture(grass,uv).rgb * vec3(0.76,1.48,0.72);
	vec3 finish = texture(arm,uv).rgb;
	ALBEDO = mix(texture(paving,uv).rgb*vec3(1.24,1.07,0.78),soil,lawn);
	NORMAL_MAP = texture(relief,uv).rgb;
	NORMAL_MAP_DEPTH = 0.16 + lawn;
	METALLIC = finish.b;
	ROUGHNESS = mix(finish.g,texture(rough,uv).r,lawn);
}

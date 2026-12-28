shader_type spatial;

global uniform float apex_wetness;

uniform sampler2D weave_normal : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 obj_pos;
varying vec3 obj_normal;

void vertex() {
	obj_pos = VERTEX;
	obj_normal = NORMAL;
}

void fragment() {
	vec3 w = abs(obj_normal);
	vec2 uv = w.y > max(w.x, w.z) ? obj_pos.xz : (w.x > w.z ? obj_pos.zy : obj_pos.xy);
	uv *= 7.0;
	vec2 cell = floor(uv * 8.0);
	float weave = step(2.0, mod(cell.x + cell.y, 4.0));
	ALBEDO = vec3(mix(0.012, 0.035, weave));
	NORMAL_MAP = texture(weave_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.5;
	METALLIC = 0.35;
	ROUGHNESS = mix(0.36, 0.16, apex_wetness);
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.1;
}

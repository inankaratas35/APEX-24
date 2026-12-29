shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// Water thrown up by the rear tyres: soft turned puffs, thinned where they meet solid things
// or the lens, and dyed red close to the rain lamp.

uniform sampler2D puff : source_color, filter_linear_mipmap;
uniform vec3 mist : source_color = vec3(0.57, 0.60, 0.66);
uniform vec3 lamp_world = vec3(0.0, -1000.0, 0.0);
uniform float lamp = 0.0;
uniform float thickness = 1.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 world;

void vertex() {
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x;
	float size = length(MODEL_MATRIX[0].xyz);
	facing = facing * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	world = (facing * vec4(VERTEX * size, 1.0)).xyz;
	VERTEX *= size;
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}

void fragment() {
	float a = texture(puff, UV).a * COLOR.a * thickness;
	// Never a white wall across the lens.
	a *= smoothstep(1.2, 7.0, -VERTEX.z);
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	a *= clamp((VERTEX.z - behind.z / behind.w) / 0.7, 0.0, 1.0);
	float red = lamp * (1.0 - smoothstep(0.2, 2.2, distance(world, lamp_world)));
	ALBEDO = mix(mist, vec3(1.5, 0.07, 0.035), red);
	ALPHA = clamp(a * (1.0 + red), 0.0, 1.0);
}

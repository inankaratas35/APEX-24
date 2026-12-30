shader_type spatial;

global uniform float apex_wetness;

// R,G: tangent-space normal, B: ambient occlusion, baked from the model.
uniform sampler2D car_maps : filter_linear_mipmap_anisotropic;

varying vec3 obj_pos;
varying vec3 obj_normal;

void vertex() {
	obj_pos = VERTEX;
	obj_normal = NORMAL;
}

void fragment() {
	vec3 w = abs(obj_normal);
	vec2 at = (w.y > max(w.x, w.z) ? obj_pos.xz : (w.x > w.z ? obj_pos.zy : obj_pos.xy)) * 260.0;
	// 2x2 twill at its real size.  Once a tow is smaller than a pixel it becomes its own
	// average, so from any distance the part reads as dark satin and never as a chequerboard.
	float blur = clamp(fwidth(at.x) + fwidth(at.y) - 0.35, 0.0, 1.0);
	vec2 cell = floor(at);
	float weave = mix(step(2.0, mod(cell.x + cell.y, 4.0)), 0.5, blur);
	ALBEDO = vec3(mix(0.016, 0.027, weave));
	vec3 maps = texture(car_maps, UV).rgb;
	vec2 tilt = (weave > 0.5 ? vec2(0.035, -0.035) : vec2(-0.035, 0.035)) * (1.0 - blur);
	NORMAL_MAP = vec3(maps.rg + tilt, 1.0);
	AO = mix(0.4, 1.0, maps.b);
	AO_LIGHT_AFFECT = 0.3;
	METALLIC = 0.3;
	ROUGHNESS = mix(0.4, 0.16, apex_wetness);
	CLEARCOAT = 0.55;
	CLEARCOAT_ROUGHNESS = 0.14;
}

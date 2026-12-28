shader_type spatial;
render_mode cull_back;

global uniform float apex_wetness;

uniform vec3 primary : source_color = vec3(0.7, 0.05, 0.05);
uniform vec3 secondary : source_color = vec3(1.0, 0.8, 0.0);
uniform vec3 accent : source_color = vec3(1.0);
uniform float style = 0.0;
uniform float scratch = 0.0;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

float band(float v, float lo, float hi) {
	return smoothstep(lo - 0.006, lo + 0.006, v) * (1.0 - smoothstep(hi - 0.006, hi + 0.006, v));
}

void fragment() {
	vec3 col = primary;
	float ax = abs(obj_pos.x);
	// Sweeping side flash, centre stripe and lower band.  "style" varies the layout per team.
	float sweep = obj_pos.y - 0.34 - (obj_pos.z * (0.07 + 0.02 * style));
	col = mix(col, secondary, band(sweep, -0.5, -0.06));
	col = mix(col, accent, band(sweep, -0.06, -0.01));
	float centre = band(ax, 0.0, 0.045 + 0.015 * style) * step(0.4, obj_pos.y);
	col = mix(col, secondary, centre);
	col = mix(col, accent, band(ax, 0.075 + 0.015 * style, 0.095 + 0.015 * style) * step(0.4, obj_pos.y));
	col = mix(col, accent, band(obj_pos.z, -2.6, -2.35));
	float flake = fract(sin(dot(floor(obj_pos * 900.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALBEDO = col * (0.97 + 0.06 * flake);
	METALLIC = 0.45;
	ROUGHNESS = mix(0.28, 0.12, apex_wetness);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = mix(0.08, 0.02, apex_wetness);
	if (scratch > 0.01) {
		// Long thin gouges down to the carbon, denser with damage.
		float lane = floor(obj_pos.y * 70.0 + obj_pos.x * 23.0);
		float run = floor(obj_pos.z * 6.0 + fract(sin(lane) * 91.7) * 8.0);
		float mark = step(1.0 - 0.28 * scratch, fract(sin(lane * 12.99 + run * 78.23) * 43758.5453)) * step(0.35, abs(obj_pos.x) + max(-obj_pos.z - 2.0, 0.0));
		ALBEDO = mix(ALBEDO, vec3(0.09, 0.09, 0.10), mark);
		ROUGHNESS = mix(ROUGHNESS, 0.6, mark);
		CLEARCOAT = 1.0 - mark;
	}
}

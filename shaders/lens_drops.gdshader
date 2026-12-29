shader_type canvas_item;
// A few soft drops of water on the lens, each bending the picture behind it.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 grid = UV * aspect * 6.0;
	vec2 cell = floor(grid);
	float age = TIME * 0.11 + hash(cell + 7.3);
	vec2 id = cell + floor(age) * 17.0;
	vec2 centre = 0.2 + 0.6 * vec2(hash(id + 1.7), hash(id + 3.1));
	vec2 d = fract(grid) - centre;
	d.y *= 0.85;
	float radius = 0.07 + 0.10 * hash(id + 5.5);
	float life = fract(age);
	float drop = (1.0 - smoothstep(radius * 0.45, radius, length(d))) * step(0.84, hash(id))
		* smoothstep(0.0, 0.03, life) * (1.0 - smoothstep(0.55, 1.0, life));
	vec3 bent = textureLod(screen, SCREEN_UV - d * 0.09 / aspect, 1.6).rgb;
	float rim = smoothstep(radius * 0.5, radius * 0.9, length(d));
	COLOR = vec4(bent * (1.12 - 0.3 * rim), drop * 0.85 * amount);
}

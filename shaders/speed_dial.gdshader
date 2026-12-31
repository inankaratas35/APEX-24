shader_type canvas_item;
// The shapes of the speed dial: plates, rev and pedal arcs, ERS bar, DRS tag and limiter
// badge, all in one draw.  Coordinates are the dial's own units; the lettering is drawn over
// it by SpeedCluster.

uniform vec2 extent = vec2(420.0, 146.0);
uniform vec2 centre = vec2(210.0, 78.0);
uniform vec4 plate : source_color = vec4(0.03, 0.04, 0.06, 0.66);
uniform vec4 accent : source_color = vec4(1.0);
uniform float revs = 0.0;
uniform int flash = 0;        // change-up warning: 0 off, 1 white, 2 purple
uniform float brake = 0.0;
uniform float throttle = 0.0;
uniform float ers = 0.0;
uniform int ers_mode = 0;     // 0 idle, 1 spending, 2 filling
uniform int drs = 0;          // 0 off, 1 ready, 2 open
uniform int badge = 0;        // pit limiter: 0 none, 1 lit, 2 between blinks

const vec3 GREEN = vec3(0.16, 0.93, 0.42);
const vec3 RED = vec3(1.0, 0.20, 0.16);
const vec3 YELLOW = vec3(1.0, 0.86, 0.12);
const vec3 PURPLE = vec3(0.68, 0.34, 1.0);
const vec3 AMBER = vec3(1.0, 0.72, 0.08);
const vec3 BLUE = vec3(0.20, 0.72, 1.0);

vec3 rev_colour(float t) {
	if (t < 0.6) {
		return mix(GREEN, YELLOW, smoothstep(0.42, 0.6, t));
	}
	if (t < 0.76) {
		return mix(YELLOW, RED, smoothstep(0.62, 0.76, t));
	}
	return mix(RED, PURPLE, smoothstep(0.78, 0.92, t));
}

// Distance outside a round-ended arc, and how far along it (0..1).  Angles run clockwise
// from the right, in degrees; a negative sweep runs the other way.
vec2 arc(vec2 q, float radius, float from, float sweep, float width) {
	float span = abs(sweep);
	float rel = mod((degrees(atan(q.y, q.x)) - from) * sign(sweep), 360.0);
	if (rel <= span) {
		return vec2(abs(length(q) - radius) - width * 0.5, rel / max(span, 0.001));
	}
	float a = radians(from);
	float b = radians(from + sweep);
	float da = distance(q, vec2(cos(a), sin(a)) * radius);
	float db = distance(q, vec2(cos(b), sin(b)) * radius);
	return vec2(min(da, db) - width * 0.5, da < db ? 0.0 : 1.0);
}

// A leaning plate, as UiKit.slab draws one.
float slab(vec2 p, vec2 at, vec2 size, float lean) {
	float down = (p.y - at.y) / size.y;
	float left = at.x + lean * (1.0 - down);
	float right = at.x + size.x - lean * down;
	return max(max(at.y - p.y, p.y - at.y - size.y), max(left - p.x, p.x - right));
}

void lay(inout vec4 under, vec3 colour, float alpha) {
	under = vec4(colour * alpha, alpha) + under * (1.0 - alpha);
}

float cover(float d, float px) {
	return clamp(0.5 - d / px, 0.0, 1.0);
}

void fragment() {
	vec4 tint = COLOR;
	vec2 p = UV * extent;
	float px = max(fwidth(p.x), 0.01);
	vec4 c = vec4(0.0);

	lay(c, plate.rgb, plate.a * cover(slab(p, vec2(0.0, 52.0), vec2(160.0, 88.0), 14.0), px));
	lay(c, plate.rgb, plate.a * cover(slab(p, vec2(260.0, 52.0), vec2(160.0, 88.0), 14.0), px));

	vec2 q = p - centre;
	float r = length(q);
	lay(c, accent.rgb, 0.55 * cover(r - 67.5, px));
	lay(c, vec3(0.035, 0.042, 0.062), 0.92 * cover(r - 66.0, px));

	// Revs.
	vec2 track = arc(q, 58.0, 150.0, 240.0, 8.0);
	lay(c, vec3(0.17, 0.18, 0.23), cover(track.x, px));
	if (flash > 0) {
		lay(c, flash == 1 ? vec3(1.0) : PURPLE, cover(track.x - 0.5, px));
	} else if (revs > 0.01) {
		vec2 fill = arc(q, 58.0, 150.0, 240.0 * revs, 8.0);
		lay(c, rev_colour(fill.y * revs), cover(fill.x, px));
	}
	float turn = mod(degrees(atan(q.y, q.x)) - 150.0, 360.0);
	float mark = floor(turn / 24.0 + 0.5);
	if (mark >= 1.0 && mark <= 9.0 && abs(r - 58.0) < 4.5) {
		float off = abs(sin(radians(turn - mark * 24.0))) * r - 0.75;
		lay(c, vec3(0.035, 0.042, 0.062), 0.9 * cover(off, px));
	}

	// Brake on the left, throttle on the right, both filling from the bottom up.
	lay(c, vec3(0.05, 0.06, 0.08), 0.8 * cover(arc(q, 76.0, 142.0, 90.0, 7.0).x, px));
	lay(c, vec3(0.05, 0.06, 0.08), 0.8 * cover(arc(q, 76.0, 38.0, -90.0, 7.0).x, px));
	if (brake > 0.01) {
		lay(c, RED, cover(arc(q, 76.0, 142.0, 90.0 * brake, 7.0).x, px));
	}
	if (throttle > 0.01) {
		lay(c, GREEN, cover(arc(q, 76.0, 38.0, -90.0 * throttle, 7.0).x, px));
	}

	// The ERS store; stripes run out of it when it is spent, into it when it fills.
	vec2 bar = p - vec2(20.0, 90.0);
	float inside = cover(max(max(-bar.x, bar.x - 100.0), max(-bar.y, bar.y - 12.0)), px);
	vec3 store = ers_mode == 1 ? AMBER : (ers_mode == 2 ? mix(GREEN, BLUE, 0.35) : BLUE);
	lay(c, vec3(1.0), 0.13 * inside);
	float filled = inside * cover(bar.x - 100.0 * ers, px);
	lay(c, store, filled);
	if (ers_mode > 0) {
		float run = mod(bar.x + bar.y / 12.0 * 5.0 + TIME * (ers_mode == 1 ? 42.0 : -42.0), 14.0);
		lay(c, vec3(1.0), 0.45 * filled * cover(abs(run - 3.0) - 3.0, px));
	}

	// DRS: faint when unavailable, a beating amber rim when on offer, solid green when open.
	float tag = slab(p, vec2(302.0, 66.0), vec2(92.0, 32.0), 8.0);
	if (drs == 2) {
		lay(c, GREEN, 0.35 * cover(tag - 3.0, px));
		lay(c, GREEN, cover(tag, px));
	} else if (drs == 1) {
		lay(c, AMBER, (0.65 + 0.35 * sin(TIME * 9.0)) * cover(tag, px));
		lay(c, vec3(0.07, 0.07, 0.05), cover(tag + 3.0, px));
	} else {
		lay(c, vec3(1.0), 0.13 * cover(tag, px));
	}

	if (badge > 0) {
		lay(c, badge == 1 ? AMBER : vec3(0.35, 0.26, 0.05), cover(slab(p, vec2(298.0, 106.0), vec2(98.0, 26.0), 7.0), px));
	}

	COLOR = vec4(c.rgb / max(c.a, 0.0001), c.a) * tint;
}

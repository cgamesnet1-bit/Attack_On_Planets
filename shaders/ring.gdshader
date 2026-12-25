// Half of a tilted planet ring (the back half goes under the planet, the front half over it):
// bands with gaps and grain, and the planet's shadow. Drawn on a square around the planet.
shader_type canvas_item;

uniform float squash = 0.3;       // how flat the ring looks
uniform int front = 0;            // 0 = the far half, 1 = the near half
uniform int style = 1;            // 1 thin, 2 wide, 3 double, 4 dust, 5 ice, 6 rocks
uniform vec3 col = vec3(0.9, 0.8, 0.6);
uniform float rainbow = 0.0;
uniform vec2 light_dir = vec2(1.0, 0.0);

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float band(float r, float a, float b, float soft) {
	return smoothstep(a, a + soft, r) * smoothstep(b, b - soft, r);
}

void fragment() {
	vec2 e = vec2(lp.x, lp.y / squash);
	float r = length(e);
	if (r < 1.2 || r > 2.3 || (front == 1) != (e.y >= 0.0)) {
		discard;
	}
	float ang = atan(e.y, e.x) + TIME * 0.02;
	float px = fwidth(r) + 0.004;
	// fine grooves, softened when they get smaller than a pixel
	float row = floor(r * 70.0);
	float groove = mix(0.7, 0.45 + 0.55 * hash(vec2(row, 3.0)), clamp(1.2 - px * 35.0, 0.0, 1.0));
	float broad = 0.75 + 0.25 * sin(r * 23.0) * sin(r * 9.0 + 1.0);
	float a = 0.0;
	vec3 c = col;
	if (style == 1) {
		a = band(r, 1.56, 1.70, px) * 0.85 + band(r, 1.75, 1.78, px) * 0.45;
	} else if (style == 2) {
		a = band(r, 1.34, 2.12, 0.03) * broad * 0.85;
		a *= 1.0 - 0.8 * band(r, 1.80, 1.85, px);
	} else if (style == 3) {
		a = band(r, 1.36, 1.60, px) * 0.8 + band(r, 1.78, 2.10, px) * 0.7 * broad;
	} else if (style == 4) {
		groove = 0.75 + 0.25 * hash(floor(vec2(ang * 60.0, r * 50.0)));
		a = band(r, 1.25, 2.28, 0.4) * 0.5;
	} else {
		// separate pieces: ice glitters, rocks are bigger and rough
		vec2 cells = style == 5 ? vec2(190.0, 26.0) : vec2(90.0, 14.0);
		vec2 g = vec2((ang / 6.2831853 + 1.0) * cells.x, r * cells.y);
		vec2 id = vec2(mod(floor(g.x), cells.x), floor(g.y));
		vec2 off = vec2(hash(id + 1.7), hash(id + 9.2)) * 0.4 + 0.3;
		vec2 d = (fract(g) - off) * vec2(1.0, 1.0);
		float big = (style == 5 ? 0.26 : 0.36) * (0.5 + 0.7 * hash(id + 4.0));
		float piece = smoothstep(big, big * 0.55, length(d)) * step(0.35, hash(id + 6.6));
		float area = band(r, 1.36, 2.12, 0.1);
		groove = 1.0;
		a = area * (piece * 0.95 + 0.16 * broad);
		c *= 0.65 + 0.5 * hash(id + 2.0);
		if (style == 5) {
			c += vec3(0.6) * piece * pow(0.5 + 0.5 * sin(TIME * 2.5 + hash(id) * 40.0), 6.0);
		} else {
			c = mix(c, vec3(0.45, 0.4, 0.36), 0.45) * (1.0 - 0.6 * dot(d, light_dir) * -1.0);
		}
	}
	if (rainbow > 0.5) {
		float h = (r - 1.3) / 0.85;
		c *= clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0) * 0.8 + 0.2;
	}
	// the planet's shadow falls across the ring on the side away from the sun
	vec2 l = normalize(light_dir);
	float side = abs(e.x * l.y - e.y * l.x);
	float dark = step(dot(e, l), 0.0) * smoothstep(1.05, 0.88, side);
	c *= (0.55 + 0.45 * groove) * (1.0 - 0.8 * dark);
	COLOR = vec4(c, clamp(a * (0.5 + 0.5 * groove), 0.0, 1.0) * COLOR.a);
}

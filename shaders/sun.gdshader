// The sun: boiling granulated surface, slow sunspots, darker edges, flickering prominences
// and a wide corona with streaming rays.
shader_type canvas_item;

uniform float core = 0.3; // sun radius as a fraction of half the quad

uniform int quality = 2;           // 0 low, 1 medium, 2 high (Settings > Graphics)

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	int layers = quality == 2 ? 6 : (quality == 1 ? 4 : 2);
	for (int i = 0; i < layers; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(5.3, 1.7);
		a *= 0.5;
	}
	// the layers that were left out, at their average, so land and clouds stay in the same places
	return v + (a - 0.0078125);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float r = d / core;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (r < 1.0) {
		float z = sqrt(1.0 - r * r);
		vec2 sp = (p / core) / (z * 0.7 + 0.3);
		float g1 = fbm(sp * 3.5 + vec2(TIME * 0.04, -TIME * 0.025));
		float g2 = fbm(sp * 11.0 - vec2(TIME * 0.09, TIME * 0.05));
		float cells = noise(sp * 26.0 + TIME * 0.2);
		float gran = g1 * 0.55 + g2 * 0.3 + cells * 0.15;
		vec3 hot = vec3(1.0, 0.97, 0.82);
		vec3 mid = vec3(1.0, 0.70, 0.20);
		vec3 dark = vec3(0.80, 0.28, 0.03);
		vec3 c = mix(dark, mid, smoothstep(0.30, 0.55, gran));
		c = mix(c, hot, smoothstep(0.55, 0.80, gran));
		float spots = smoothstep(0.70, 0.76, fbm(sp * 1.6 + 20.0 + TIME * 0.006));
		float penumbra = smoothstep(0.64, 0.70, fbm(sp * 1.6 + 20.0 + TIME * 0.006));
		c = mix(c, vec3(0.55, 0.20, 0.02), penumbra * 0.6);
		c = mix(c, vec3(0.18, 0.05, 0.0), spots * 0.85);
		c *= 0.5 + 0.5 * pow(z, 0.45);
		c += vec3(1.0, 0.75, 0.40) * pow(1.0 - z, 4.0) * 0.5;
		col = c * 1.15;
		a = smoothstep(1.0, 0.99, r);
	}
	if (r >= 0.99) {
		vec2 dir = p / max(d, 0.0001);
		float rays = fbm(dir * 2.5 + vec2(r * 0.9 - TIME * 0.08, r * 0.4));
		float rays2 = fbm(dir * 7.0 + vec2(-TIME * 0.05, r * 1.4));
		float corona = exp(-(r - 1.0) * 2.6) * (0.45 + 0.7 * rays * rays2 * 1.6);
		float glow = exp(-(r - 1.0) * 0.9) * 0.28;
		float prom = smoothstep(0.6, 0.82, fbm(dir * 5.0 + TIME * 0.05)) * exp(-(r - 1.0) * 10.0);
		vec3 cc = vec3(1.0, 0.62, 0.22) * corona + vec3(1.0, 0.42, 0.10) * glow + vec3(1.0, 0.30, 0.12) * prom * 1.6;
		float ca = clamp(corona * 0.85 + glow + prom, 0.0, 1.0);
		float edge = smoothstep(1.0 / core, 1.0 / core - 0.6, r);
		ca *= edge;
		if (r < 1.0) {
			col = mix(cc, col, a);
			a = max(a, ca);
		} else {
			col = cc;
			a = ca;
		}
	}
	COLOR = vec4(col, a);
}

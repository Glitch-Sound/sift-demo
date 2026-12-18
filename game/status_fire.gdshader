shader_type canvas_item;
render_mode unshaded;

uniform float age;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), t.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), t.x), t.y);
}

float turbulence(vec2 p) {
	return noise2(p) * 0.56 + noise2(p * 2.13 + 7.4) * 0.29
		+ noise2(p * 4.39 - 3.1) * 0.15;
}

void fragment() {
	float height = clamp((0.70 - UV.y) / 0.67, 0.0, 1.0);
	float bottom = 1.0 - smoothstep(0.67, 0.706, UV.y);
	vec2 rise = vec2((UV.x - 0.5) * 9.0, UV.y * 10.0 + mod(age, 400.0) * 3.5);
	float drift = (noise2(rise * 0.46 + 13.2) - 0.5) * smoothstep(0.0, 0.23, height) * (0.08 + height * 0.29);
	float x = abs(UV.x - 0.5 + drift);
	float spread = smoothstep(0.005, 0.30, height);
	float edge = mix(0.020, mix(0.18, 0.055, height), spread);
	float n = turbulence(rise + vec2(noise2(rise * 0.69) * 1.8, 0.0));
	float body = 1.0 - x / edge - height * 0.81 + (n - 0.52) * 1.52;
	float flame = smoothstep(0.0, 0.44, body) * bottom * (1.0 - smoothstep(0.51, 1.0, height));
	float lit = clamp(body * (0.98 - height * 0.88), 0.0, 1.0);
	vec3 c = mix(vec3(0.80, 0.105, 0.025), vec3(1.0, 0.40, 0.055), smoothstep(0.07, 0.45, lit));
	c = mix(c, vec3(1.0, 0.91, 0.56), smoothstep(0.44, 0.91, lit));
	float halo = (1.0 - smoothstep(0.03, 0.11 + spread * 0.22, x)) * bottom
		* (1.0 - smoothstep(0.08, 0.76, height)) * 0.20;
	COLOR = vec4(mix(vec3(0.83, 0.15, 0.045), c, clamp(flame * 1.5, 0.0, 1.0)),
		clamp(flame * 0.62 + halo * 0.72, 0.0, 0.69));
}

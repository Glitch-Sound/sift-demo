shader_type canvas_item;
render_mode unshaded;

uniform vec2 crest_extent = vec2(42.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
varying vec2 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	vec2 p = clamp(local_point / crest_extent, vec2(0.0), vec2(0.999));
	vec2 cell = floor(p * 17.0);
	float jitter = fract(sin(dot(cell,vec2(12.9898,78.233))) * 43758.5453);
	float order = dot(p,vec2(0.24,0.24)) + jitter * 0.52;
	float fragments = smoothstep(progress - 0.035, progress + 0.02, order);
	COLOR.a *= fragments * (1.0 - smoothstep(0.66, 1.0, progress));
}

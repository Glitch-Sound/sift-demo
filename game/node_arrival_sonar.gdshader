shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent;
uniform vec2 origin;
uniform float wave_radius;
uniform float power;
void fragment() {
	vec2 p = UV * extent;
	float distance_from_frame = min(min(p.x,extent.x-p.x),min(p.y,extent.y-p.y));
	float margin = clamp(min(extent.x,extent.y)*0.15, 35.0, 88.0);
	float mask = smoothstep(13.0, margin, distance_from_frame);
	float d = abs(length(p - origin) - wave_radius);
	float narrow = exp(-pow(d / 1.20, 2.0));
	float halo = exp(-pow(d / 4.0, 2.0));
	float spill = exp(-pow(d / 10.0, 2.0));
	COLOR = vec4(vec3(0.627,0.863,0.855), (narrow*0.60 + halo*0.20 + spill*0.10) * power * mask);
}

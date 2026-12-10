shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent;
uniform vec2 origin;
uniform vec2 wave_radii;
uniform vec2 wave_powers;

float ring(float distance_to_center, float radius, float width) {
	float delta = abs(distance_to_center - radius) / width;
	float core = exp(-pow(delta, 2.0));
	float halo = exp(-pow(delta / 3.2, 2.0));
	float spill = exp(-pow(delta / 7.0, 2.0));
	return core*0.77 + halo*0.23 + spill*0.10;
}

void fragment() {
	vec2 p = UV * extent;
	float distance_from_frame = min(min(p.x,extent.x-p.x),min(p.y,extent.y-p.y));
	float margin = clamp(min(extent.x,extent.y)*0.15, 35.0, 88.0);
	float mask = smoothstep(13.0, margin, distance_from_frame);
	float radial = length(p - origin);
	float lead = ring(radial,wave_radii.x,1.52) * wave_powers.x;
	float echo = ring(radial,wave_radii.y,1.16) * wave_powers.y * 0.72;
	float ratio = echo / max(lead+echo,0.0001);
	vec3 ink = mix(vec3(0.68,0.95,0.91),vec3(0.45,0.80,0.84),ratio);
	COLOR = vec4(ink, min(lead+echo,1.0)*mask);
}

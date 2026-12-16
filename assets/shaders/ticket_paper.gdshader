shader_type spatial;
render_mode specular_disabled;

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform float bow = 0.0;
uniform bool is_edge = false;
uniform float shade_progress = 0.0;
uniform bool single_window = false;

void vertex() {
	// The same cylindrical camber is applied to the core, print layers and tabs.
	float y = VERTEX.y / 0.065;
	VERTEX.z += bow * y * y;
	NORMAL.y -= NORMAL.z * 2.0 * bow * y / 0.065;
	NORMAL = normalize(NORMAL);
}

float grain(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z) - 0.5;
}

void fragment() {
	vec3 paper = texture(albedo_texture, UV).rgb;
	if (is_edge) {
		paper = mix(vec3(0.57,0.51,0.44), vec3(0.87,0.84,0.78), step(0.46, UV.y));
	} else {
		float fiber = grain(floor(UV * vec2(880.,1440.))) * 0.022;
		fiber += grain(floor(UV * vec2(170.,560.))) * 0.012;
		paper *= 0.99 + fiber - 0.055 * UV.y + 0.024 * sin(5.0 * UV.x);
		if (single_window) {
			float x = mix(0.869, 0.131, shade_progress);
			float band = smoothstep(0.073,0.106,UV.y) * (1.0 - smoothstep(0.916,0.948,UV.y));
			float d = abs(UV.x - x);
			paper *= 1.0 - 0.32 * band * exp(-d * 28.0) * smoothstep(0.,0.08,shade_progress);
		}
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	ALBEDO = paper * 0.23;
	EMISSION = paper * (0.846 + 0.065 * rim);
	ROUGHNESS = 0.93;
}

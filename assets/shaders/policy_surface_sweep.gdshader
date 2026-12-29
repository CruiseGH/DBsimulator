shader_type spatial;
render_mode specular_disabled;

uniform sampler2D parchment : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 paper_tint : source_color;
uniform float sweep_position = 0.0;
uniform float sweep_strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 print_color = texture(parchment, UV).rgb * paper_tint.rgb;
	ALBEDO = print_color;
	ROUGHNESS = 1.0;
	float d = UV.x + 0.16 * (UV.y - 0.5) - mix(-0.22, 1.22, sweep_position);
	float edge = 1.0 - smoothstep(0.0, 0.025, abs(d));
	float glow = 1.0 - smoothstep(0.0, 0.15, abs(d + 0.043));
	EMISSION = sweep_strength * (0.22 + print_color) *
		(vec3(1.35, 0.94, 0.36) * edge + vec3(0.82, 0.37, 0.06) * glow);
}

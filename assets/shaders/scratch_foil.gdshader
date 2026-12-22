shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D foil_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_texture : hint_default_white, filter_linear;
uniform vec4 foil_tint : source_color = vec4(0.86, 0.89, 0.92, 1.0);
uniform float metallic_strength : hint_range(0.0, 1.0) = 0.84;
uniform float roughness_base : hint_range(0.05, 0.95) = 0.26;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	float mask_val = texture(mask_texture, UV).r;
	if (mask_val < 0.08) {
		discard;
	}

	vec4 foil_print = texture(foil_texture, UV);

	// 金属箔微拉丝各向异性纹理与轻微箔片颗粒感
	float brush_x = sin(UV.y * 520.0 + sin(UV.x * 35.0) * 1.4) * 0.032;
	float brush_diag = sin((UV.x * 0.72 + UV.y * 0.69) * 280.0) * 0.024;
	float micro_sparkle = (hash21(floor(UV * vec2(320.0, 480.0))) - 0.5) * 0.045;

	// 视角相关的高光带（模拟真实银箔/金箔在台灯下的金属反光）
	vec3 n_vec = normalize(NORMAL);
	vec3 v_vec = normalize(VIEW);
	float ndv = clamp(dot(n_vec, v_vec), 0.0, 1.0);
	float sheen_band = exp(-pow((UV.x * 0.85 - UV.y * 0.42 - (0.35 - ndv * 0.28)) * 5.2, 2.0)) * 0.24;
	float rim_shine = pow(1.0 - ndv, 2.6) * 0.16;

	// 刮开边缘的轻微金属翻边高光
	float edge_burr = smoothstep(0.08, 0.28, mask_val) * (1.0 - smoothstep(0.28, 0.62, mask_val)) * 0.28;

	vec3 base_foil = foil_print.rgb * foil_tint.rgb;
	base_foil *= (0.96 + brush_x + brush_diag + micro_sparkle);
	base_foil += vec3(0.95, 0.97, 1.0) * (sheen_band + rim_shine + edge_burr);

	ALBEDO = clamp(base_foil, vec3(0.0), vec3(1.0));
	METALLIC = metallic_strength;
	ROUGHNESS = clamp(roughness_base - sheen_band * 0.35 + abs(micro_sparkle) * 0.8, 0.10, 0.65);
	SPECULAR = 0.78;
	EMISSION = base_foil * (0.16 + sheen_band * 0.35 + edge_burr * 0.42);
	ALPHA = smoothstep(0.08, 0.24, mask_val);
}

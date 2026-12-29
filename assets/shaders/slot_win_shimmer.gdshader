shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 tint_color : source_color = vec4(1.0, 0.25, 0.52, 1.0);
uniform float sweep_progress : hint_range(-0.8, 1.8) = -0.6;
uniform float sweep_width : hint_range(0.06, 0.60) = 0.24;
uniform float intensity : hint_range(0.0, 3.0) = 0.95;
uniform float border_glow : hint_range(0.0, 2.0) = 0.42;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	vec2 uv = UV;
	vec2 d = abs(uv - vec2(0.5)) * 2.0;
	vec2 q = max(d - vec2(0.76), vec2(0.0));
	float rdist = length(q) / 0.24;
	float edge_fade = 1.0 - smoothstep(0.84, 1.0, rdist);

	float diag = uv.x * 0.72 + (1.0 - uv.y) * 0.42;
	float dist_main = abs(diag - sweep_progress);
	float beam = exp(-pow(dist_main / max(0.02, sweep_width * 0.44), 2.0));
	float core = exp(-pow(dist_main / max(0.01, sweep_width * 0.14), 2.0));
	float trail = exp(-pow((diag - (sweep_progress - 0.15)) / max(0.02, sweep_width * 0.20), 2.0)) * 0.48;

	float box_d = max(d.x, d.y);
	float rim = smoothstep(0.62, 0.90, box_d) * (1.0 - smoothstep(0.92, 1.0, box_d));

	float scan = 1.0 - scanline_strength * (0.5 + 0.5 * sin(uv.y * 130.0));

	vec3 col = tint_color.rgb * (beam * 0.88 + trail + rim * border_glow) + vec3(1.0, 0.96, 0.92) * (core * 0.58);
	float alpha = clamp((beam * 0.74 + core * 0.34 + trail * 0.44 + rim * border_glow * 0.82) * edge_fade * scan * intensity, 0.0, 1.0);
	ALBEDO = col * alpha;
	ALPHA = alpha;
}

shader_type spatial;
render_mode specular_disabled;

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform float bow = 0.0;
uniform bool is_edge = false;
uniform int shadow_window_count = 0;
uniform vec4 shadow_rects[5];
uniform vec4 shadow_states[5];

void vertex() {
	// The same cylindrical camber is applied to the core, print layers and tabs.
	float y = VERTEX.y / 0.065;
	VERTEX.z += bow * y * y;
	NORMAL.y -= NORMAL.z * 2.0 * bow * y / 0.065;
	NORMAL = normalize(NORMAL);
}

float grain(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z) - 0.5;
}

void fragment() {
	vec3 paper = texture(albedo_texture, UV).rgb;
	if (is_edge) {
		float skin = step(0.36, abs(UV.y - 0.5));
		float pulp = grain(floor(UV * vec2(6.0, 13.0)));
		paper = mix(vec3(0.68, 0.55, 0.43) + pulp * 0.15, vec3(0.98, 0.93, 0.82), skin);
		paper *= 1.0 - 0.25 * (1.0 - smoothstep(0.01, 0.055, abs(UV.y - 0.2)));
	} else {
		float fiber = grain(floor(UV * vec2(880.0, 1440.0))) * 0.022;
		fiber += grain(floor(UV * vec2(170.0, 560.0))) * 0.012;
		vec2 margin = min(UV, 1.0 - UV) * vec2(80.0, 135.0);
		float bevel = min(margin.x, margin.y);
		fiber += grain(floor(UV * vec2(95.0, 420.0) + UV.yx * 11.0)) * 0.048;
		paper *= 0.99 + fiber - 0.055 * UV.y + 0.024 * sin(5.0 * UV.x);
		paper *= 0.73 + 0.27 * smoothstep(0.0, 0.85, bevel);
		paper += vec3(0.10, 0.09, 0.08) * (1.0 - smoothstep(0.0, 0.34, abs(bevel - 0.94)));

		if (shadow_window_count > 0) {
			float total_shadow = 0.0;
			for (int i = 0; i < 5; i++) {
				if (i >= shadow_window_count) {
					break;
				}
				vec4 rect = shadow_rects[i];
				vec4 st = shadow_states[i];
				float prog = st.x;
				if (prog <= 0.002) {
					continue;
				}

				float u_min = rect.x;
				float u_max = rect.y;
				float v_min = rect.z;
				float v_max = rect.w;
				float u_span = max(u_max - u_min, 0.001);
				float v_span = max(v_max - v_min, 0.001);
				bool is_right = st.y > 0.0;
				float grab_y = st.z;
				float flat_amt = st.w;

				float y_pad = min(0.014, v_span * 0.14);
				float y_mask = smoothstep(v_min - y_pad, v_min + y_pad * 0.8, UV.y)
					* (1.0 - smoothstep(v_max - y_pad * 0.8, v_max + y_pad, UV.y));
				float x_mask = smoothstep(u_min - 0.022, u_min + 0.008, UV.x)
					* (1.0 - smoothstep(u_max - 0.008, u_max + 0.022, UV.x));
				float win_mask = y_mask * x_mask;
				if (win_mask <= 0.001) {
					continue;
				}

				// Match the peeling strip's grab_y diagonal crease skew.
				float v_local = clamp((UV.y - v_min) / v_span, 0.0, 1.0);
				float grab_bias = (0.5 - grab_y) * 2.0;
				float aspect = clamp((v_span / u_span) * 1.65, 0.25, 1.8);
				float skew_scale = mix(0.09, 0.165, clamp((aspect - 0.25) / 1.05, 0.0, 1.0));
				float skew_env = sin(3.141593 * prog) * (1.0 - 0.30 * smoothstep(0.62, 1.0, prog)) * (1.0 - flat_amt);
				float skew = grab_bias * (0.5 - v_local) * skew_scale * skew_env;
				float crease_p = clamp(prog + skew, 0.0, 1.0);

				float crease_u = is_right ? mix(u_max, u_min, crease_p) : mix(u_min, u_max, crease_p);
				// Positive sd lies on the uncovered/revealed side where numbers emerge from shadow.
				float sd_norm = (is_right ? (UV.x - crease_u) : (crease_u - UV.x)) / u_span;

				// 撕裂时留在纸底的纤维，沿揭开的距离增长。
				float seam = min(abs(UV.y - v_min), abs(UV.y - v_max)) * 135.0;
				float whisker = grain(vec2(floor(UV.x * 370.0), float(i)));
				float torn = 1.0 - smoothstep(0.11, 0.58 + whisker * 0.65, seam);
				paper = mix(paper, vec3(0.91, 0.83, 0.70), torn * smoothstep(0.0, 0.02, sd_norm) * x_mask);

				float lift_in = smoothstep(0.0, 0.10, prog);
				float settle_out = mix(1.0, 0.25, smoothstep(0.72, 1.0, prog));
				float arch_h = lift_in * settle_out * (1.0 - 0.65 * flat_amt);

				float shadow_profile = 0.0;
				if (sd_norm >= 0.0) {
					float penumbra_w = mix(0.042, 0.148, arch_h);
					float cast_shift = 0.016 * arch_h;
					float d_cast = max(0.0, sd_norm - cast_shift);
					float penumbra = exp(-pow(d_cast / penumbra_w, 1.35));
					float contact = exp(-sd_norm / mix(0.022, 0.036, arch_h));
					shadow_profile = max(penumbra * 0.82, contact);
				} else {
					shadow_profile = exp(sd_norm / 0.024) * 0.72;
				}

				float strength = mix(0.15, 0.38, arch_h) * smoothstep(0.0, 0.05, prog);
				total_shadow = max(total_shadow, win_mask * shadow_profile * strength);
			}

			if (total_shadow > 0.001) {
				paper *= vec3(
					1.0 - total_shadow * 1.04,
					1.0 - total_shadow * 1.01,
					1.0 - total_shadow * 0.94
				);
			}
		}
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	ALBEDO = paper * 0.48;
	EMISSION = paper * (0.56 + 0.065 * rim);
	ROUGHNESS = 0.93;
}

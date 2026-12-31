shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform float peel_progress : hint_range(0.0, 1.0) = 0.0;
uniform float hover_lift : hint_range(0.0, 1.0) = 0.0;
uniform float strip_width = 0.068;
uniform float strip_height = 0.017;
uniform float curl_radius = 0.0075;
uniform float bow = 0.0;
uniform float center_y = 0.0;
uniform bool right_grip = false;
uniform float flatten = 0.0;
uniform float grab_y : hint_range(0.0, 1.0) = 0.5;
uniform float pull_velocity = 0.0;
uniform float flutter_amp = 0.0;
uniform float flutter_phase = 0.0;
uniform sampler2D front_texture : source_color, filter_linear_mipmap_anisotropic;

varying float v_fold;
varying float v_lifted;
varying float v_theta;
varying float v_s_mm;
varying float v_tail_norm;

float hash21(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	float dir = right_grip ? -1.0 : 1.0;
	float w = max(strip_width, 0.001);
	float y = (VERTEX.y + center_y) / 0.065;
	float p = peel_progress;

	// Dynamic skew driven by actual vertical pinch point; squares up as peel reaches 1.0.
	float grab_bias = (0.5 - grab_y) * 2.0;
	float aspect = clamp(strip_height / w, 0.25, 1.8);
	float skew_scale = mix(0.09, 0.165, clamp((aspect - 0.25) / 1.05, 0.0, 1.0));
	float skew_env = sin(3.141593 * p) * (1.0 - 0.30 * smoothstep(0.62, 1.0, p)) * (1.0 - flatten);
	float skew = grab_bias * (0.5 - UV.y) * skew_scale * skew_env;

	float hover_travel = hover_lift * 0.066 * (1.0 + 0.16 * grab_bias * (0.5 - UV.y)) * (1.0 - flatten);
	float travel = max(clamp(p + skew, 0.0, 1.02), hover_travel);
	float hinge = (travel - 0.5) * w;
	float s = hinge - dir * VERTEX.x;

	// Velocity-coupled tension widens the curl slightly during fast pulls, then tightens on settle.
	float vel_norm = clamp(pull_velocity / 4.5, 0.0, 1.0);
	float vel_tension = vel_norm * (1.0 - smoothstep(0.84, 1.0, p)) * (1.0 - flatten);
	float base_r = curl_radius * mix(1.0, 0.34, smoothstep(0.58, 1.0, p));
	float r = base_r * (1.0 + 0.28 * vel_tension);
	float turn = mix(2.45, 2.98, smoothstep(0.52, 1.0, p)) - 0.15 * vel_tension;

	float theta = clamp(s / r, 0.0, turn);
	float tail = max(0.0, s - r * turn);
	float tail_norm = clamp(tail / w, 0.0, 1.0);
	float flutter_slope = 0.0;

	if (s > 0.0) {
		// Damped cantilever micro-flutter on the folded hanging flap when settling at p = 1.0.
		float beam_mode = tail_norm * tail_norm;
		float wave_phase = flutter_phase - tail_norm * 1.85 + grab_bias * (0.5 - UV.y) * 0.42;
		float flutter = sin(wave_phase) * flutter_amp * beam_mode * (1.0 - flatten);
		float flutter_z = flutter * 0.0042;
		float flutter_x = -dir * abs(flutter) * 0.00085;
		flutter_slope = (2.0 * tail_norm * sin(wave_phase) - 1.85 * beam_mode * cos(wave_phase))
			* flutter_amp * (0.0042 / w) * (1.0 - flatten);

		VERTEX.x = dir * (hinge - r * sin(theta) - cos(turn) * tail) + flutter_x;
		float rise = r * (1.0 - cos(theta)) + sin(turn) * tail + flutter_z;
		// An overhanging flap droops by at most one thickness, clear of the felt.
		float overhang = smoothstep(0.014, 0.052, tail);
		float settled = 0.000055 * (1.0 - cos(theta)) - 0.00137 * overhang;
		VERTEX.z += mix(rise, settled, flatten);
		float fray = (hash21(vec2(floor(UV.x * 152.0), UV.y)) - 0.5)
			* smoothstep(0.44, 0.5, abs(UV.y - 0.5)) * smoothstep(0.0, 0.004, s);
		VERTEX.y += fray * 0.00076;
		VERTEX.z += fray * 0.00042 * (1.0 - flatten);
	}

	VERTEX.z += bow * y * y;
	NORMAL = normalize(vec3(
		dir * sin(theta) - dir * flutter_slope * 0.55,
		-2.0 * bow * y * cos(theta) / 0.065,
		cos(theta)
	));
	v_fold = sin(theta);
	v_lifted = smoothstep(0.0, 0.003, s);
	v_theta = theta;
	v_s_mm = max(0.0, s) * 1000.0;
	v_tail_norm = tail_norm;
}

void fragment() {
	vec2 mm = UV * vec2(strip_width, strip_height) * 1000.0;
	float grain_fine = hash21(floor(mm * 6.5)) - 0.5;
	float grain_micro = hash21(floor(mm * 14.0)) - 0.5;
	float side = right_grip ? 1.0 - UV.x : UV.x;
	float dx = side * strip_width * 1000.0;
	float dy = min(UV.y, 1.0 - UV.y) * strip_height * 1000.0;

	// Die-cut outer corners and fuzzy exposed fibers along torn top/bottom perforations.
	float radius = right_grip ? 3.2 : 1.1;
	float edge = radius - length(max(vec2(0.0), radius - vec2(dx, dy)));
	float is_perf_edge = 1.0 - smoothstep(0.18, 0.95, dy / max(dx + 0.25, 0.25));
	float perf_tooth = 0.5 + 0.5 * sin(mm.x * 3.4 + vnoise(mm * 1.05) * 2.1);
	float notch = 1.0 - smoothstep(0.09, 0.23, abs(fract(mm.x / 3.2) - 0.5));
	float cut_jitter = (grain_fine * 0.26 + grain_micro * 0.13 + notch * 0.48 + perf_tooth * 0.18) * is_perf_edge * v_lifted;
	if (edge < 0.02 + cut_jitter) {
		discard;
	}

	vec3 paper = texture(front_texture, UV).rgb;
	if (!FRONT_FACING) {
		// Recycled gray chipboard backing with multi-frequency fibers, arch sheen, and crease AO.
		float pulp_cloud = vnoise(mm * 0.18) - 0.5;
		float pulp_streak = vnoise(vec2(mm.x * 0.42, mm.y * 2.55)) - 0.5;
		float dark_fleck = smoothstep(0.966, 0.996, hash21(floor(mm * 3.1 + 19.3)));
		float kraft_fleck = smoothstep(0.960, 0.995, hash21(floor(mm * 2.3 + 71.7)));

		vec3 chipboard = vec3(0.68, 0.65, 0.60);
		chipboard += vec3(0.045, 0.040, 0.032) * pulp_cloud;
		chipboard += vec3(0.048, 0.045, 0.042) * pulp_streak;
		chipboard += vec3(0.046 * grain_fine + 0.024 * grain_micro);
		chipboard -= vec3(0.135, 0.132, 0.126) * dark_fleck;
		chipboard += vec3(0.042, 0.026, 0.004) * kraft_fleck;

		// Soft ambient gradient across the flap.
		chipboard *= (0.93 + 0.085 * side - 0.045 * UV.y - 0.035 * v_tail_norm);

		// Soft warm light catch across the convex curl arch crest.
		float arch_band = exp(-pow(abs(v_theta - 1.82) / 0.68, 2.0)) * (1.0 - flatten);
		float view_face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		chipboard += vec3(0.97, 0.94, 0.89) * arch_band * (0.145 + 0.085 * view_face);

		// Deep soft crease ambient occlusion hugging the tight inner fold.
		float inner_bend_ao = (1.0 - smoothstep(0.35, 1.65, v_theta)) * smoothstep(0.0, 0.25, v_lifted);
		float hinge_pocket_ao = exp(-v_s_mm * 0.30) * smoothstep(0.15, 0.85, peel_progress);
		float crease_ao = clamp(inner_bend_ao * 0.34 + hinge_pocket_ao * 0.24, 0.0, 0.48);
		chipboard *= (1.0 - crease_ao) * (1.0 - 0.14 * flatten);
		paper = chipboard;
	} else {
		paper *= 0.988 - 0.052 * UV.y + 0.036 * grain_fine + 0.020 * sin(5.0 * UV.x);
		paper *= 1.0 - 0.36 * v_fold - 0.16 * flatten;
		// 模切短缝和纸面压痕，拉起时变成粗糙的断口。
		float score = 1.0 - smoothstep(0.20, 0.59, abs(dy - 0.62));
		float closed = (1.0 - v_lifted) * smoothstep(0.4, 2.5, dx);
		paper *= 1.0 - score * (0.16 + 0.48 * notch) * closed;
		paper += vec3(0.12, 0.105, 0.08) * closed * (1.0 - smoothstep(0.02, 0.44, abs(dy - 1.1)));
	}

	// Exposed white-cream torn paper fiber fringe along the perforation border.
	float fringe_w = mix(0.22, 0.70 + 0.38 * perf_tooth + 0.37 * notch, is_perf_edge * v_lifted);
	float fringe_blend = smoothstep(0.0, fringe_w, edge + grain_fine * 0.12 * v_lifted);
	vec3 fringe_col = FRONT_FACING ? vec3(0.89, 0.87, 0.81) : vec3(0.77, 0.75, 0.70);
	paper = mix(fringe_col, paper, fringe_blend);

	ALBEDO = paper * 0.48;
	EMISSION = paper * 0.56;
	ROUGHNESS = 0.93;
}

shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform float peel_progress : hint_range(0.0, 1.0) = 0.0;
uniform float hover_lift : hint_range(0.0, 1.0) = 0.0;
uniform float strip_width = 0.068;
uniform float curl_radius = 0.0075;
uniform sampler2D front_texture : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 back_color : source_color = vec4(0.80, 0.74, 0.62, 1.0);
uniform vec4 edge_color : source_color = vec4(0.58, 0.52, 0.42, 1.0);

varying float v_crease;
varying float v_bend_highlight;

float paper_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void vertex() {
	float w = max(strip_width, 0.001);
	float x_from_left = VERTEX.x + w * 0.5;
	float p = clamp(peel_progress, 0.0, 1.0);
	float effective_p = max(p, clamp(hover_lift, 0.0, 1.0) * 0.065);

	v_crease = 0.0;
	v_bend_highlight = 0.0;

	if (effective_p > 0.0005) {
		float hinge_x = effective_p * w;
		float s = hinge_x - x_from_left;
		if (s > 0.0) {
			// Tighten the curl radius near full peel so the fold sits crisply at the right hinge.
			float r = mix(curl_radius, curl_radius * 0.36, smoothstep(0.72, 1.0, p));
			r = max(r, 0.0018);

			// Curl angle transitions from ~164 deg mid-peel to ~174 deg folded back.
			float max_angle = mix(2.86, 3.04, smoothstep(0.65, 1.0, p));
			float theta = min(s / r, max_angle);
			float rem = max(0.0, s - r * max_angle);

			float cx = hinge_x - r * sin(theta);
			float cz = r * (1.0 - cos(theta));

			float tx = -cos(max_angle);
			float tz = sin(max_angle);

			float tail_x = cx + tx * rem;
			float tail_z = cz + tz * rem;

			VERTEX.x = tail_x - w * 0.5;
			VERTEX.z += tail_z;

			NORMAL = normalize(vec3(sin(theta), 0.0, cos(theta)));
			v_crease = exp(-s / (r * 0.85));
			v_bend_highlight = sin(clamp(theta, 0.0, 3.14159));
		} else {
			v_crease = exp(s / 0.0045) * smoothstep(0.0, 0.08, effective_p) * 0.42;
		}
	}
}

void fragment() {
	float grain = (paper_hash(floor(UV * vec2(180.0, 64.0))) - 0.5) * 0.065;
	float border_y = smoothstep(0.0, 0.09, UV.y) * smoothstep(0.0, 0.09, 1.0 - UV.y);

	if (FRONT_FACING) {
		vec4 tex = texture(front_texture, UV);
		vec3 col = tex.rgb + vec3(grain * 0.45);
		col *= (1.0 - v_crease * 0.22);
		ALBEDO = clamp(col, 0.0, 1.0);
		ROUGHNESS = 0.86;
		SPECULAR = 0.14;
	} else {
		// Uncoated kraft cardstock underside revealed as the strip folds back.
		float stripe = sin(UV.x * 130.0) * 0.018;
		vec3 col = mix(edge_color.rgb, back_color.rgb, border_y);
		col += vec3(grain + stripe);
		// Deepen shadow near the hinge crease and add soft highlight along the rolled ridge.
		col *= (1.0 - v_crease * 0.34 + v_bend_highlight * 0.14);
		ALBEDO = clamp(col, 0.0, 1.0);
		ROUGHNESS = 0.92;
		SPECULAR = 0.10;
	}
}

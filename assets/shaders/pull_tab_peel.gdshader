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
uniform sampler2D front_texture : source_color, filter_linear_mipmap_anisotropic;
varying float fold;
varying float lifted;

void vertex() {
	float dir = right_grip ? -1.0 : 1.0;
	float w = strip_width;
	float y = (VERTEX.y + center_y) / 0.065;
	float p = peel_progress;
	// The tear advances slightly sooner at the pinched corner, then squares up.
	float skew = right_grip ? 0.105 * (UV.y - 0.42) * sin(3.141593 * p) : 0.0;
	float travel = max(p + skew, hover_lift * 0.062);
	float hinge = (travel - 0.5) * w;
	float s = hinge - dir * VERTEX.x;
	float r = curl_radius * mix(1.0, 0.34, smoothstep(0.60,1.0,p));
	float turn = mix(2.45, 2.98, smoothstep(0.52, 1.0, p));
	float theta = clamp(s/r, 0.0, turn);
	float tail = max(0.0, s - r * turn);
	if (s > 0.0) {
		VERTEX.x = dir * (hinge - r * sin(theta) - cos(turn) * tail);
		float rise = r * (1.0 - cos(theta)) + sin(turn) * tail;
		// An overhanging flap droops by at most one thickness, clear of the felt.
		float overhang = smoothstep(0.014, 0.052, tail);
		float settled = 0.000055 * (1.0 - cos(theta)) - 0.00137 * overhang;
		VERTEX.z += mix(rise, settled, flatten);
	}
	VERTEX.z += bow * y * y;
	NORMAL = normalize(vec3(dir * sin(theta), -2.0 * bow * y * cos(theta) / 0.065, cos(theta)));
	fold = sin(theta);
	lifted = smoothstep(0.0, 0.003, s);
}

void fragment() {
	vec2 mm = UV * vec2(strip_width, strip_height) * 1000.0;
	float grain = fract(52.982 * fract(dot(floor(mm * 6.0), vec2(.06711, .00584)))) - .5;
	float side = right_grip ? 1.0 - UV.x : UV.x;
	float dx = side * strip_width * 1000.0;
	float dy = min(UV.y, 1.0 - UV.y) * strip_height * 1000.0;
	// Die-cut outer corners and short, exposed fibers on the perforations.
	float radius = right_grip ? 3.2 : 1.1;
	float edge = radius - length(max(vec2(0.0), radius - vec2(dx,dy)));
	if (edge < 0.02 + grain * 0.23 * lifted) discard;
	vec3 paper = texture(front_texture, UV).rgb;
	if (!FRONT_FACING) {
		paper = vec3(0.30, 0.318, 0.35) * (0.82 + 0.21 * side);
		paper += 0.014 * sin(UV.x * 7.0) + 0.03 * grain;
	}
	paper *= 0.987 - 0.055 * UV.y + 0.04 * grain + 0.024 * sin(5.0*UV.x);
	paper *= 1.0 - 0.41 * fold - 0.18 * flatten;
	paper = mix(vec3(0.82,0.80,0.74), paper, smoothstep(0.0,0.24,edge));
	ALBEDO = paper * 0.23;
	EMISSION = paper * 0.846;
	ROUGHNESS = 0.93;
}

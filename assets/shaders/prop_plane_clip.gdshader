shader_type spatial;
render_mode depth_prepass_alpha, cull_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform bool use_albedo_texture = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.94;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.04;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy = 0.0;
uniform bool use_emission_texture = false;

uniform bool clip_enabled = false;
uniform bool clip_world_space = false;
uniform vec3 clip_normal = vec3(0.0, 1.0, 0.0);
uniform float clip_offset = 0.0;

varying vec3 v_clip_pos;

void vertex() {
	if (clip_world_space) {
		v_clip_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	} else {
		v_clip_pos = VERTEX;
	}
}

void fragment() {
	if (clip_enabled && dot(v_clip_pos, clip_normal) > clip_offset) {
		discard;
	}
	vec4 tex = use_albedo_texture ? texture(albedo_texture, UV) : vec4(1.0);
	float final_alpha = albedo_color.a * tex.a;
	if (final_alpha <= 0.003) {
		discard;
	}
	ALBEDO = albedo_color.rgb * tex.rgb;
	ALPHA = final_alpha;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	if (emission_energy > 0.0001) {
		vec3 em = use_emission_texture ? (emission_color * tex.rgb) : emission_color;
		EMISSION = em * emission_energy;
	}
}

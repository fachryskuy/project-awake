shader_type canvas_item;

uniform float shadow_strength : hint_range(0.0, 1.0) = 1;
uniform float fade_distance : hint_range(0.1, 0.5) = 0.36;

void fragment() {
	float distance_to_edge = min(UV.y, 1.0 - UV.y);
	float edge_shadow = 1.0 - smoothstep(0.0, fade_distance, distance_to_edge);
	COLOR = vec4(0.0, 0.0, 0.0, edge_shadow * shadow_strength);
}

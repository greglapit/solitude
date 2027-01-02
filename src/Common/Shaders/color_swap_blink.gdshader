shader_type canvas_item;

uniform vec4 target_color : source_color = vec4(0.180392, 0.133333, 0.184314, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float color_tolerance : hint_range(0.0, 1.0) = 0.05;
uniform float interval : hint_range(0.05, 5.0) = 0.5;
uniform bool enabled = false;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	bool show_highlight = enabled && mod(TIME, interval * 2.0) < interval;
	if (show_highlight && tex.a > 0.0 && distance(tex.rgb, target_color.rgb) <= color_tolerance) {
		COLOR = vec4(highlight_color.rgb, COLOR.a * highlight_color.a);
	}
}

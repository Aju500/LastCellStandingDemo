shader_type canvas_item;

// Murk everywhere outside the cell's sensory range. Radii are in units of the
// rect's height; x is aspect-corrected so the falloff stays circular.

uniform vec2 focus = vec2(0.5, 0.5);
uniform float inner = 0.35;
uniform float outer = 0.58;
uniform float aspect = 1.777;
uniform vec4 fog : source_color = vec4(0.72, 0.85, 0.93, 1.0);

void fragment() {
	vec2 d = (UV - focus) * vec2(aspect, 1.0);
	float a = smoothstep(inner, outer, length(d));
	COLOR = vec4(fog.rgb, fog.a * a);
}

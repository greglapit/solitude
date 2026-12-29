shader_type canvas_item;

uniform float radius = 1.0;
uniform float speed : hint_range(0.0, 100.0) = 0.0;
uniform vec4 effect_color : source_color = vec4(0.251, 0.0, 0.0, 1.0);
uniform float threshold : hint_range(-1.0, 2.0) = 0.5;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float pixel_size : hint_range(1.0, 64.0, 1.0) = 2;
uniform bool inverse = false;

varying vec2 local_pos;
varying vec4 modulate_color;

float snoise(vec3 uv, float res)
{
	const vec3 s = vec3(1e0, 1e2, 1e3);
	uv *= res;

	vec3 uv0 = floor(mod(uv, res)) * s;
	vec3 uv1 = floor(mod(uv + vec3(1.0), res)) * s;

	vec3 f = fract(uv);
	f = f * f * (3.0 - 2.0 * f);

	vec4 v = vec4(uv0.x + uv0.y + uv0.z, uv1.x + uv0.y + uv0.z,
				  uv0.x + uv1.y + uv0.z, uv1.x + uv1.y + uv0.z);

	vec4 r = fract(sin(v * 1e-1) * 1e3);
	float r0 = mix(mix(r.x, r.y, f.x), mix(r.z, r.w, f.x), f.y);

	r = fract(sin((v + uv1.z - uv0.z) * 1e-1) * 1e3);
	float r1 = mix(mix(r.x, r.y, f.x), mix(r.z, r.w, f.x), f.y);

	return mix(r0, r1, f.z) * 2.0 - 1.0;
}


// Pixelation
uniform sampler2D TextureMap;
uniform int NumDivisions = 32;

void vertex()
{
	local_pos = VERTEX;
	modulate_color = COLOR;
}


void fragment()
{
	// Pixelate UV using exact game-pixel block size (resolution-independent)
	vec2 pixel_uv = UV;
	if (pixel_size > 1.0)
	{
		vec2 rect_size = vec2(
			abs(dFdx(local_pos.x)) / max(abs(dFdx(UV.x)), 1e-6),
			abs(dFdy(local_pos.y)) / max(abs(dFdy(UV.y)), 1e-6)
		);
		vec2 grid_size = rect_size / pixel_size;
		pixel_uv = (floor(UV * grid_size) + 0.5) / grid_size;
	}

	// Fog
	vec2 p = (pixel_uv - 0.5) * radius; // Normalizar a [-1, 1]

	float color = 3.0 - (3.0 * length(2.0 * p));

	vec3 coord = vec3(atan(p.x, p.y) / 6.2832 + 0.5, length(p) * 0.4, 0.5);

	float time = TIME * speed;
	for (int i = 1; i <= 7; i++)
	{
		float power = pow(2.0, float(i));
		color += (1.5 / power) * snoise(coord + vec3(0.0, -time * 0.05, time * 0.01), power * 16.0);
	}

	// Hard cutoff: normal keeps fog <= threshold, inverse keeps fog >= threshold
	float fog_mask = inverse ? step(threshold, color) : step(color, threshold);

	COLOR = vec4(effect_color.rgb * modulate_color.rgb, fog_mask * effect_color.a * opacity * modulate_color.a);
}

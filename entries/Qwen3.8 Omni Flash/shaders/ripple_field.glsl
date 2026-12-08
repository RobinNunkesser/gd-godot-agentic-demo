#[compute]
#version 450

// GPU compute field for SIGNAL // DER LETZTE KANAL.
//
// One 256x256 RGBA16F texel per ground patch. RGB carry the act-tinted emission
// the puddles reflect, A carries the normalised height the tarmac shader
// displaces along +Y. Wetness is derived analytically in the tarmac shader. Shockwaves are launched from the analysed
// kick/snare/onset envelopes, so the whole field is a physical echo of the track.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform writeonly image2D output_image;

layout(push_constant, std430) uniform Params {
	float time;
	float kick;
	float snare;
	float rms;
	float onset;
	float act;
	float glitch;
	float pad;
} params;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void main() {
	ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(output_image);
	if (gid.x >= size.x || gid.y >= size.y) {
		return;
	}

	// uv in [-1, 1], mapped onto the ground plane extent
	vec2 uv = (vec2(gid) + 0.5) / vec2(size) * 2.0 - 1.0;
	float r = length(uv);
	float ang = atan(uv.y, uv.x);
	float t = params.time;

	// Expanding shockwave fronts. fract() keeps a train of rings leaving the
	// transmitter; the envelope scales their amplitude and the falloff kills
	// them at the rim so the field never clips into a hard edge.
	float train = fract(t * 0.62 - r * 1.15);
	float front = exp(-train * 7.0) * exp(-r * 1.35);
	float ring2 = sin(r * 26.0 - t * 4.1 + params.snare * 3.0) * exp(-r * 2.1);
	float shear = sin(ang * 5.0 + t * 1.3) * cos(r * 12.0 - t * 2.2) * exp(-r * 2.6);

	float height = front * (0.55 + params.kick * 1.9)
				 + ring2 * (0.18 + params.snare * 0.85)
				 + shear * (0.12 + params.rms * 0.55);

	// Onset transients punch a sharp local spike near the mast base.
	float strike = exp(-pow(r - fract(t * 1.31) * 0.85, 2.0) * 90.0) * params.onset;
	height += strike * 1.25;

	// Glitch tears the field into quantised terraces while the carrier is lost.
	if (params.glitch > 0.01) {
		float cell = hash12(floor(uv * 14.0) + floor(t * 9.0));
		height = mix(height, floor(height * 6.0) / 6.0 + (cell - 0.5) * 0.5, params.glitch * 0.65);
	}

	height = clamp(height, -1.6, 1.6);

	// Act palette, interpolated the same way the phosphor shader blends its acts.
	vec3 c0 = vec3(0.06, 0.30, 0.24);
	vec3 c1 = vec3(0.10, 0.52, 0.78);
	vec3 c2 = vec3(0.72, 0.20, 0.52);
	vec3 c3 = vec3(0.92, 0.90, 0.84);
	vec3 tint = mix(c0, c1, clamp(params.act, 0.0, 1.0));
	tint = mix(tint, c2, clamp(params.act - 1.0, 0.0, 1.0));
	tint = mix(tint, c3, clamp(params.act - 2.0, 0.0, 1.0));

	float energy = clamp(abs(height) * 0.7 + strike * 1.4, 0.0, 2.2);
	vec3 glow = tint * energy * (0.35 + params.rms * 0.85);
	glow += vec3(0.85, 0.95, 1.0) * strike * 0.6;

	imageStore(output_image, gid, vec4(glow, height * 0.5 + 0.5));
}

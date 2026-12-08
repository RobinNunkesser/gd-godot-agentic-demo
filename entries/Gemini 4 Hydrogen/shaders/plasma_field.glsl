#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform writeonly image2D output_image;

layout(push_constant, std430) uniform Params {
	float time;
	float kick;
	float snare;
	float rms;
	float act_f;
	float pad0;
	float pad1;
	float pad2;
} params;

void main() {
	ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(output_image);
	if (gid.x >= size.x || gid.y >= size.y) {
		return;
	}

	vec2 uv = (vec2(gid) + 0.5) / vec2(size) * 2.0 - 1.0;
	float r = length(uv);
	float angle = atan(uv.y, uv.x);

	float t = params.time;
	float k = params.kick;
	float s = params.snare;
	float act = params.act_f;

	// Concentric shockwaves + spiral interference
	float wave1 = sin(r * (14.0 + act * 4.0) - t * 5.5 + k * 2.5);
	float wave2 = cos(angle * (6.0 + floor(act) * 2.0) + t * 2.0 + sin(r * 8.0 - t * 3.0));
	float grid = sin(uv.x * 18.0 + t * 1.5) * cos(uv.y * 18.0 - t * 1.5);

	float intensity = (wave1 * 0.5 + wave2 * 0.35 + grid * 0.15);
	float pulse = exp(-abs(r - fract(t * 0.55)) * 8.0) * (0.4 + k * 0.9);
	float energy = clamp(abs(intensity) * (0.45 + params.rms * 0.85) + pulse, 0.0, 2.0);

	// Act-dependent palette
	vec3 col_a = mix(vec3(0.05, 0.65, 1.0), vec3(1.0, 0.2, 0.55), clamp(act * 0.5, 0.0, 1.0));
	vec3 col_b = mix(vec3(0.45, 0.15, 1.0), vec3(1.0, 0.85, 0.3), clamp((act - 1.5) * 0.6, 0.0, 1.0));
	vec3 color = mix(col_a, col_b, 0.5 + 0.5 * wave2) * energy;
	color += vec3(1.0, 0.95, 0.9) * s * 0.35 * exp(-r * 2.2);

	imageStore(output_image, gid, vec4(color, energy));
}

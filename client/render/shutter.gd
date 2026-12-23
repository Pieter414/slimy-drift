extends CompositorEffect
## One shutter per race camera. Forward+ writes motion for both camera and
## object transforms. Work in scene-linear HDR, before TAA, glow and the HUD.

# Keep the compute program out of Godot's .glsl importer. The project also
# imports and exports with GL Compatibility, which has no RenderingDevice.
const COMPUTE := """
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform image2D output_image;
layout(set = 0, binding = 1) uniform sampler2D source;
layout(set = 0, binding = 2) uniform sampler2D motion;
layout(set = 0, binding = 3) uniform sampler2D depth;
layout(push_constant, std430) uniform Params {
	vec2 size;
	float radius;
	float snapshot;
} params;

void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(p, ivec2(params.size)))) return;
	if (params.snapshot > 0.5) {
		// Independent workgroups must never sample pixels already blurred
		// by a neighbour. Cache depth alongside RGB for the bilateral taps.
		vec3 color = texelFetch(source, p, 0).rgb;
		imageStore(output_image, p, vec4(color, texelFetch(depth, p, 0).r));
		return;
	}
	vec2 velocity = texelFetch(motion, p, 0).xy;
	float pixels = length(velocity * params.size);
	// Ignore subpixel drift and implausible jumps from respawns or seeks.
	if (!(pixels > 1.5 && dot(velocity, velocity) < 0.0625)) return;
	vec4 center = texelFetch(source, p, 0);
	if (center.a <= 0.0) return;

	// A 144 degree shutter, centred on the current pose. Cap the span so
	// even a close pass leaves road markings legible at a low frame rate.
	vec2 step_uv = velocity * min(0.2, params.radius / pixels) / 3.0;
	vec2 uv = (vec2(p) + 0.5) / params.size;
	vec3 sum = center.rgb;
	float total = 1.0;
	for (int i = -3; i <= 3; ++i) {
		if (i == 0) continue;
		vec4 tap = textureLod(source, uv + step_uv * float(i), 0.0);
		// Relative reverse-Z differences reject other depth layers at
		// silhouettes, including a passing car against a distant road.
		float gap = abs(tap.a - center.a) / max(center.a, 0.000001);
		float weight = (1.0 - smoothstep(0.035, 0.13, gap)) * (1.0 - 0.12 * abs(float(i)));
		sum += tap.rgb * weight;
		total += weight;
	}
	vec3 color = mix(center.rgb, sum / total, smoothstep(1.5, 4.0, pixels));
	imageStore(output_image, p, vec4(color, imageLoad(output_image, p).a));
}
"""

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _nearest: RID
var _linear: RID
var _scratch: RID
var _color: RID
var _motion: RID
var _depth: RID
var _snapshot: RID
var _blur: RID
var _copy_params: PackedByteArray
var _blur_params: PackedByteArray
var _size := Vector2i.ZERO
var _previous := Transform3D.IDENTITY


static func make() -> Compositor:
	if not OS.has_feature("pc") or RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	if not RenderingServer.get_rendering_device():
		return null
	var compositor := Compositor.new()
	compositor.compositor_effects = [new()]
	return compositor


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	needs_motion_vectors = true
	RenderingServer.call_on_render_thread(_prepare)


func _prepare() -> void:
	_rd = RenderingServer.get_rendering_device()
	if not _rd:
		return
	var source := RDShaderSource.new()
	source.source_compute = COMPUTE
	var code := _rd.shader_compile_spirv_from_source(source)
	if not code.compile_error_compute.is_empty():
		push_warning("Motion blur unavailable. " + code.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(code)
	if not _shader.is_valid():
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	var sampler := RDSamplerState.new()
	_nearest = _rd.sampler_create(sampler)
	sampler.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _rd.sampler_create(sampler)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		# Freeing the shader also releases the pipeline and cached sets.
		for rid: RID in [_shader, _nearest, _linear, _scratch]:
			if rid.is_valid():
				RenderingServer.call_on_render_thread(_rd.free_rid.bind(rid))


func _resize(size: Vector2i) -> void:
	if _scratch.is_valid():
		_rd.free_rid(_scratch)
	_size = size
	_color = RID()
	var radius := clampf(_size.y / 144.0, 2.0, 7.0)
	_copy_params = PackedFloat32Array([_size.x, _size.y, radius, 1.0]).to_byte_array()
	_blur_params = PackedFloat32Array([_size.x, _size.y, radius, 0.0]).to_byte_array()
	var format := RDTextureFormat.new()
	format.width = size.x
	format.height = size.y
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_scratch = _rd.texture_create(format, RDTextureView.new())


func _render_callback(stage: int, data: RenderData) -> void:
	if stage != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT or not _pipeline.is_valid():
		return
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers:
		return
	var size := buffers.get_internal_size()
	if size.x <= 0 or size.y <= 0:
		return
	var pose := data.get_render_scene_data().get_cam_transform()
	var cut := pose.origin.distance_squared_to(_previous.origin) > 25.0 or pose.basis.z.dot(_previous.basis.z) < 0.92
	_previous = pose
	if size != _size:
		_resize(size)
		return
	if cut or not _scratch.is_valid():
		return
	for view in buffers.get_view_count():
		var color := buffers.get_color_layer(view)
		var motion := buffers.get_velocity_layer(view)
		var depth := buffers.get_depth_layer(view)
		if not (color.is_valid() and motion.is_valid() and depth.is_valid()):
			continue
		# Rebuild only when the viewport replaces an attachment, including
		# on an AA change at constant size. UniformSetCacheRD owns the sets.
		if color != _color or motion != _motion or depth != _depth:
			_color = color
			_motion = motion
			_depth = depth
			_snapshot = _bindings(_scratch, color)
			_blur = _bindings(color, _scratch)
		_dispatch(_snapshot, _copy_params)
		_dispatch(_blur, _blur_params)


func _bindings(target: RID, source: RID) -> RID:
	var image := RDUniform.new()
	image.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	image.binding = 0
	image.add_id(target)
	var uniforms: Array[RDUniform] = [image]
	for texture: RID in [source, _motion, _depth]:
		var input := RDUniform.new()
		input.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		input.binding = uniforms.size()
		input.add_id(_linear if texture == source else _nearest)
		input.add_id(texture)
		uniforms.append(input)
	return UniformSetCacheRD.get_cache(_shader, 0, uniforms)


func _dispatch(bindings: RID, params: PackedByteArray) -> void:
	# Separate lists let the device transition the scratch image from
	# storage to sampled access between the two dispatches.
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, bindings, 0)
	_rd.compute_list_set_push_constant(list, params, params.size())
	_rd.compute_list_dispatch(list, (_size.x + 7) >> 3, (_size.y + 7) >> 3, 1)
	_rd.compute_list_end()

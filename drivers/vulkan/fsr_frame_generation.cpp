#include "fsr_frame_generation.h"
#ifdef WINDOWS_ENABLED
#include "fsr_render_bridge.h"

#include "core/os/os.h"
#include "core/string/print_string.h"
#include "core/string/ustring.h"
#include "servers/rendering/renderer_rd/effects/copy_effects.h"
#include "servers/rendering/renderer_rd/effects/dlss.h"
#include "servers/rendering/renderer_rd/framebuffer_cache_rd.h"
#include "servers/rendering/renderer_rd/storage_rd/render_data_rd.h"
#include "servers/rendering/renderer_rd/storage_rd/texture_storage.h"
#include "servers/rendering/rendering_device.h"
#include "servers/rendering/rendering_server_default.h"

#ifdef STREAMLINE_ENABLED
#include "drivers/streamline/streamline_context.h"
#endif

#include <windows.h>

static std::atomic<bool> available{ false };
static std::atomic<bool> requested{ false };
static std::atomic<uint64_t> generated{ 0 };
bool fsr_fg_is_available() {
	return available.load();
}
void fsr_fg_set_enabled(bool value) {
	requested.store(value);
}
bool fsr_fg_is_enabled() {
	return available.load() && requested.load();
}
uint64_t fsr_fg_dispatch_count() {
	return generated.load();
}

static std::atomic<uint64_t> presents{ 0 };
uint64_t fsr_fg_present_count() {
	return presents.load();
}

static FsrFrameGeneration *main_presenter = nullptr;

bool fsr_fg_uses_view(const RenderDataRD *data) {
	return fsr_fg_is_enabled() && main_presenter && !data->reflection_probe.is_valid() && data->render_buffers->get_view_count() == 1 &&
			data->viewport.is_valid() && data->viewport == RSG::viewport->viewport_find_from_screen_attachment();
}

static FfxApiResource get_fsr_texture(RID rid) {
	auto *rd = RD::get_singleton();
	auto fmt = rd->texture_get_format(rid);
	auto image = (VkImage)rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE, rid);
	VkImageCreateInfo info{ VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO };
	info.format = (VkFormat)rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE_DATA_FORMAT, rid);
	info.usage = (VkImageUsageFlags)rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE_USAGE_FLAGS, rid);
	info.imageType = VK_IMAGE_TYPE_2D;
	info.extent = { fmt.width, fmt.height, 1 };
	info.mipLevels = fmt.mipmaps;
	info.arrayLayers = fmt.array_layers;
	auto description = ffxApiGetImageResourceDescriptionVK(image, info, 0);
	return ffxApiGetResourceVK((void *)image, description, FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
}

struct FrameInputs {
	ffxDispatchDescFrameGenerationPrepareV2 prepare{};
	FfxApiResource hudless{};
	FfxApiRect2D rect{};
};

void fsr_fg_schedule(const RenderDataRD *data, double delta, RendererRD::DLSSEffect *decoder) {
	if (!fsr_fg_uses_view(data)) {
		return;
	}
	auto rb = data->render_buffers;
	Size2i size = rb->get_internal_size();
	if (!rb->has_velocity_buffer(false)) {
		return;
	}
	RID depth = rb->get_depth_texture();
	RID velocity = rb->get_velocity_buffer(false);
	Projection correction;
	correction.set_depth_correction(true, true, false);
	auto *camera = data->scene_data;
	Projection reprojection = (correction * camera->prev_cam_projection) * camera->prev_cam_transform.affine_inverse() * camera->cam_transform * (correction * camera->cam_projection).inverse();
	decoder->decode_motion_vectors(rb->get_velocity_buffer(false, 0), rb->get_depth_texture(0), reprojection);
	auto *rd = RD::get_singleton();
	RID scene_color = RendererRD::TextureStorage::get_singleton()->render_target_get_rd_texture(rb->get_render_target());
	const RD::TextureFormat color_format = rd->texture_get_format(scene_color);
	if (color_format.format != RD::DATA_FORMAT_R8G8B8A8_UNORM) {
		return;
	}
	const StringName scope("amd_fsr_frame_generation");
	const StringName name = (rd->get_frames_drawn() & 1) ? SNAME("hudless_odd") : SNAME("hudless_even");
	VkExtent2D extent = main_presenter->get_extent();
	Size2i back_size(extent.width, extent.height);
	Rect2i screen_rect = RSG::viewport->viewport_get_screen_rect(data->viewport);
	if (!Rect2i(Point2i(), back_size).encloses(screen_rect) || !screen_rect.has_area()) {
		return;
	}
	if (rb->has_texture(scope, name)) {
		auto existing = rb->get_texture_format(scope, name);
		if (existing.width != extent.width || existing.height != extent.height) {
			rb->clear_context(scope);
		}
	}
	RID hudless = rb->create_texture(scope, name, color_format.format,
			RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT | RD::TEXTURE_USAGE_COLOR_ATTACHMENT_BIT,
			RD::TEXTURE_SAMPLES_1, back_size, 1, 1);
	if (screen_rect != Rect2i(Point2i(), back_size)) {
		rd->texture_clear(hudless, Color(0, 0, 0, 1), 0, 1, 0, 1);
	}
	if (screen_rect.size == Size2i(color_format.width, color_format.height)) {
		if (rd->texture_copy(scene_color, hudless, Vector3(), Vector3(screen_rect.position.x, screen_rect.position.y, 0),
					Vector3(color_format.width, color_format.height, 1), 0, 0, 0, 0) != OK) {
			return;
		}
	} else {
		RID fb = FramebufferCacheRD::get_singleton()->get_cache(hudless);
		RendererRD::CopyEffects::get_singleton()->copy_to_fb_rect(scene_color, fb, screen_rect);
	}
	auto *frame = memnew(FrameInputs);
	frame->hudless = get_fsr_texture(hudless);
	frame->rect = { screen_rect.position.x, screen_rect.position.y, screen_rect.size.x, screen_rect.size.y };
	auto *input = &frame->prepare;
	input->renderSize = { (uint32_t)size.x, (uint32_t)size.y };
	input->depth = get_fsr_texture(depth);
	input->motionVectors = get_fsr_texture(velocity);
	input->motionVectorScale = { float(size.x), float(size.y) };
	auto *scene = data->scene_data;
	Vector2 jitter = scene->taa_jitter * Vector2(size) * 0.5;
	input->jitterOffset = { float(jitter.x), float(jitter.y) };
	input->cameraNear = scene->z_near;
	input->cameraFar = scene->z_far;
	input->cameraFovAngleVertical = Math::deg_to_rad(Projection::get_fovy(scene->cam_projection.get_fov(), scene->cam_projection.get_aspect()));
	input->frameTimeDelta = float(delta * 1000.0);
	input->viewSpaceToMetersFactor = 1.0f;
	auto transform = scene->cam_transform;
	for (int i = 0; i < 3; i++) {
		input->cameraPosition[i] = transform.origin[i];
		input->cameraUp[i] = transform.basis.get_column(1)[i];
		input->cameraRight[i] = transform.basis.get_column(0)[i];
		input->cameraForward[i] = -transform.basis.get_column(2)[i];
	}
	RD::CallbackResource textures[3];
	textures[2].rid = hudless;
	textures[0].rid = depth;
	textures[1].rid = velocity;
	for (auto &texture : textures) {
		texture.usage = RD::CALLBACK_RESOURCE_USAGE_TEXTURE_SAMPLE;
	}
	auto callback = [](RDD *driver, RDD::CommandBufferID cmd, void *userdata) {
		auto *params = static_cast<FrameInputs *>(userdata);
		if (main_presenter) {
			main_presenter->prepare((VkCommandBuffer)driver->command_buffer_get_native_handle(cmd), params->prepare, params->hudless, params->rect);
		}
		memdelete(params);
	};
	if (RD::get_singleton()->driver_callback_add(callback, frame, VectorView<RD::CallbackResource>(textures, 3)) != OK) {
		memdelete(frame);
	}
}

bool FsrFrameGeneration::start(VkPhysicalDevice physical, VkDevice logical, PFN_vkGetDeviceProcAddr get_proc, const VkSwapchainCreateInfoKHR &info, uint32_t family, VkQueue game, VkQueue compute, VkQueue present, VkQueue acquire) {
	const String path = OS::get_singleton()->get_executable_path().get_base_dir().path_join("amd_fidelityfx_loader_vk.dll");
	HMODULE dll = LoadLibraryExW((LPCWSTR)path.utf16().get_data(), nullptr, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
	if (!dll) {
		return false;
	}
	library = dll;
	create_context = (PfnFfxCreateContext)GetProcAddress(dll, "ffxCreateContext");
	destroy_context = (PfnFfxDestroyContext)GetProcAddress(dll, "ffxDestroyContext");
	query = (PfnFfxQuery)GetProcAddress(dll, "ffxQuery");
	configure = (PfnFfxConfigure)GetProcAddress(dll, "ffxConfigure");
	dispatch = (PfnFfxDispatch)GetProcAddress(dll, "ffxDispatch");
	if (!create_context || !destroy_context || !query || !configure || !dispatch) {
		return false;
	}
#ifdef STREAMLINE_ENABLED
	auto &streamline = StreamlineContext::get();
	if (streamline.slGetFeatureFunction && streamline.slDLSSGetOptimalSettings) {
		streamline.slGetFeatureFunction(sl::kFeatureCommon, "slHookVkPresent", (void *&)streamline_present);
		streamline.slGetFeatureFunction(sl::kFeatureCommon, "slHookVkAfterPresent", (void *&)streamline_after_present);
		if (!streamline_present || !streamline_after_present) {
			WARN_PRINT("Streamline present hooks unavailable for AMD swapchain. Using native presentation.");
			return false;
		}
	}
#endif
	device = logical;
	extent = info.imageExtent;
	ffxCreateBackendVKDesc backend{};
	backend.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK;
	backend.deviceContext = { device, physical, get_proc };
	ffxCreateContextDescFrameGeneration fg{};
	ffxCreateContextDescFrameGenerationHudless hudless{};
	hudless.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION_HUDLESS;
	hudless.hudlessBackBufferFormat = FFX_API_SURFACE_FORMAT_R8G8B8A8_UNORM;
	backend.header.pNext = &hudless.header;
	fg.header = { FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION, &backend.header };
	fg.flags = FFX_FRAMEGENERATION_ENABLE_DEPTH_INVERTED;
	fg.displaySize = { extent.width, extent.height };
	fg.maxRenderSize = fg.displaySize;
	fg.backBufferFormat = ffxApiGetSurfaceFormatVK(info.imageFormat);
	auto status = create_context(&effect, &fg.header, nullptr);
	if (status != FFX_API_RETURN_OK) {
		WARN_PRINT(vformat("FSR frame generation context returned %d", status));
		return false;
	}
	ffxCreateContextDescFrameGenerationSwapChainVK swap{};
	swap.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_FGSWAPCHAIN_VK;
	swap.physicalDevice = physical;
	swap.device = logical;
	swap.swapchain = &handle;
	swap.createInfo = info;
	swap.gameQueue = { game, family, nullptr };
	swap.asyncComputeQueue = { compute, family, nullptr };
	swap.presentQueue = { present, family, nullptr };
	swap.imageAcquireQueue = { acquire, family, nullptr };
	status = create_context(&presenter, &swap.header, nullptr);
	if (status != FFX_API_RETURN_OK) {
		WARN_PRINT(vformat("FSR Vulkan swapchain returned %d", status));
		return false;
	}
	functions.header.type = FFX_API_QUERY_DESC_TYPE_FGSWAPCHAIN_FUNCTIONS_VK;
	status = query(&presenter, &functions.header);
	if (status != FFX_API_RETURN_OK || !functions.pOutQueuePresentKHR || !functions.pOutGetSwapchainImagesKHR || !functions.pOutAcquireNextImageKHR || !functions.pOutDestroySwapchainFFXAPI) {
		return false;
	}
	main_presenter = this;
	available.store(true);
	print_verbose(vformat("Created AMD FSR Vulkan frame generation swapchain at %dx%d.", extent.width, extent.height));
	return true;
}

ffxReturnCode_t FsrFrameGeneration::interpolate(ffxDispatchDescFrameGeneration *params, void *owner) {
	auto *self = static_cast<FsrFrameGeneration *>(owner);
	auto status = self->dispatch(&self->effect, &params->header);
	if (status == FFX_API_RETURN_OK && params->numGeneratedFrames) {
		generated.fetch_add(1);
	} else if (status != FFX_API_RETURN_OK) {
		available.store(false);
	}
	return status;
}

void FsrFrameGeneration::prepare(VkCommandBuffer cmd, const ffxDispatchDescFrameGenerationPrepareV2 &input, const FfxApiResource &hudless, FfxApiRect2D rect) {
	if (failed || prepared || input.renderSize.width > extent.width || input.renderSize.height > extent.height) {
		return;
	}
	auto desc = input;
	desc.header.type = FFX_API_DISPATCH_DESC_TYPE_FRAMEGENERATION_PREPARE_V2;
	desc.commandList = cmd;
	desc.frameID = ++frame_id;
	desc.reset = !enabled;
	ffxConfigureDescFrameGeneration config{};
	config.header.type = FFX_API_CONFIGURE_DESC_TYPE_FRAMEGENERATION;
	config.frameGenerationCallback = interpolate;
	config.frameGenerationCallbackUserContext = this;
	config.swapChain = handle;
	config.generationRect = rect;
	config.HUDLessColor = hudless;
	config.frameGenerationEnabled = true;
	config.frameID = frame_id;
	auto status = configure(&effect, &config.header);
	if (status == FFX_API_RETURN_OK) {
		enabled = true;
		status = dispatch(&effect, &desc.header);
	}
	prepared = status == FFX_API_RETURN_OK;
	if (!prepared) {
		failed = true;
		available.store(false);
		WARN_PRINT(vformat("FSR frame preparation failed (%d), disabling interpolation.", status));
	}
}

VkResult FsrFrameGeneration::present(VkQueue queue, const VkPresentInfoKHR *info) {
	// AMD presents on its own threads through the native loader. Notify Streamline
	// exactly once per application frame so it retires tagged resources.
	before_present();
	bool skip = false;
	if (streamline_present) {
		streamline_present(queue, info, skip);
	}
	VkResult result = functions.pOutQueuePresentKHR(queue, info);
	if (streamline_after_present) {
		streamline_after_present();
	}
	return result;
}

void FsrFrameGeneration::before_present() {
	if (functions.pOutGetLastPresentCountFFXAPI) {
		uint64_t current = functions.pOutGetLastPresentCountFFXAPI(handle);
		presents.fetch_add(current - last_present_count);
		last_present_count = current;
	}
	if (enabled && !prepared) {
		ffxConfigureDescFrameGeneration config{};
		config.header.type = FFX_API_CONFIGURE_DESC_TYPE_FRAMEGENERATION;
		config.swapChain = handle;
		config.frameID = ++frame_id;
		configure(&effect, &config.header);
		enabled = false;
	}
	prepared = false;
}

FsrFrameGeneration::~FsrFrameGeneration() {
	if (main_presenter == this) {
		main_presenter = nullptr;
		available.store(false);
	}
	if (presenter) {
		prepared = false;
		before_present();
		ffxDispatchDescFrameGenerationSwapChainWaitForPresentsVK wait{};
		wait.header.type = FFX_API_DISPATCH_DESC_TYPE_FGSWAPCHAIN_WAIT_FOR_PRESENTS_VK;
		dispatch(&presenter, &wait.header);
		vkDeviceWaitIdle(device);
	}
	if (effect) {
		destroy_context(&effect, nullptr);
	}
	if (presenter) {
		destroy_context(&presenter, nullptr);
		if (functions.pOutDestroySwapchainFFXAPI && handle) {
			functions.pOutDestroySwapchainFFXAPI(device, handle, nullptr, handle);
		}
		print_verbose(vformat("AMD FSR interpolation dispatches: %d", generated.load()));
	}
	if (library) {
		FreeLibrary((HMODULE)library);
	}
}
#endif

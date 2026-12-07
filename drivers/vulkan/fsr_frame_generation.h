#pragma once

#ifdef WINDOWS_ENABLED
// Vulkan declarations must use the same dispatch table as the engine.
#include "drivers/vulkan/godot_vulkan.h"

#include "thirdparty/amd_fsr_sdk/framegeneration/include/ffx_framegeneration.h"
#include "thirdparty/amd_fsr_sdk/framegeneration/include/vk/ffx_api_framegeneration_vk.h"

class FsrFrameGeneration {
	void *library = nullptr;
	PfnFfxCreateContext create_context = nullptr;
	PfnFfxDestroyContext destroy_context = nullptr;
	PfnFfxQuery query = nullptr;
	PfnFfxConfigure configure = nullptr;
	PfnFfxDispatch dispatch = nullptr;
	ffxContext effect = nullptr;
	ffxContext presenter = nullptr;
	VkDevice device = VK_NULL_HANDLE;
	VkExtent2D extent{};
	uint64_t frame_id = 0;
	uint64_t last_present_count = 0;
	VkResult (*streamline_present)(VkQueue, const VkPresentInfoKHR *, bool &) = nullptr;
	VkResult (*streamline_after_present)() = nullptr;
	bool prepared = false;
	bool enabled = false;
	bool failed = false;

	static ffxReturnCode_t interpolate(ffxDispatchDescFrameGeneration *params, void *owner);

public:
	VkSwapchainKHR handle = VK_NULL_HANDLE;
	ffxQueryDescSwapchainReplacementFunctionsVK functions{};
	bool start(VkPhysicalDevice physical, VkDevice logical, PFN_vkGetDeviceProcAddr get_proc, const VkSwapchainCreateInfoKHR &info, uint32_t family, VkQueue game, VkQueue compute, VkQueue present, VkQueue acquire);
	void prepare(VkCommandBuffer cmd, const ffxDispatchDescFrameGenerationPrepareV2 &input, const FfxApiResource &hudless, FfxApiRect2D rect);
	VkExtent2D get_extent() const { return extent; }
	void before_present();
	VkResult present(VkQueue queue, const VkPresentInfoKHR *info);
	~FsrFrameGeneration();
};
#endif

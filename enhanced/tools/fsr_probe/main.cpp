#include "volk.h"
#include "framegeneration/include/ffx_framegeneration.h"
#include "api/include/ffx_api_loader.h"
#include "api/include/vk/ffx_api_vk.h"

#include <cstdio>
#include <vector>

// Probe provider discovery on a real adapter without replacing a game swapchain.
static int query_provider(VkPhysicalDevice physical, VkDevice device) {
	auto module = LoadLibraryW(L"amd_fidelityfx_loader_vk.dll");
	if (!module) {
		std::fprintf(stderr, "Loader failed: %lu\n", GetLastError());
		return 1;
	}
	ffxFunctions api{};
	ffxLoadFunctions(&api, module);
	if (!api.Query || !api.CreateContext || !api.DestroyContext) {
		FreeLibrary(module);
		return 2;
	}
	VkDeviceContext vk_context{device, physical, vkGetDeviceProcAddr};
	uint64_t count = 0;
	ffxQueryDescGetVersions query{};
	query.header.type = FFX_API_QUERY_DESC_TYPE_GET_VERSIONS;
	query.createDescType = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION;
	query.device = &vk_context;
	query.outputCount = &count;
	auto status = api.Query(nullptr, &query.header);
	std::printf("ffxQuery status=%u count=%llu\n", status, static_cast<unsigned long long>(count));
	if (status != FFX_API_RETURN_OK || count == 0 || count > 1024) {
		FreeLibrary(module);
		return 3;
	}
	std::vector<const char *> names(count);
	std::vector<uint64_t> ids(count);
	query.versionNames = names.data();
	query.versionIds = ids.data();
	status = api.Query(nullptr, &query.header);
	if (status == FFX_API_RETURN_OK) {
		for (size_t i = 0; i < count; ++i) {
			std::printf("provider=%s id=%llx\n", names[i], static_cast<unsigned long long>(ids[i]));
		}
	}
	if (status == FFX_API_RETURN_OK) {
		ffxCreateBackendVKDesc backend{};
		backend.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_VK;
		backend.deviceContext = vk_context;
		ffxCreateContextDescFrameGeneration fg{};
		fg.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION;
		fg.header.pNext = &backend.header;
		fg.flags = FFX_FRAMEGENERATION_ENABLE_DEPTH_INVERTED;
		fg.displaySize = {960, 540};
		fg.maxRenderSize = fg.displaySize;
		fg.backBufferFormat = FFX_API_SURFACE_FORMAT_B8G8R8A8_UNORM;
		ffxContext context{};
		status = api.CreateContext(&context, &fg.header, nullptr);
		std::printf("ffxCreateContext status=%u\n", status);
		if (status == FFX_API_RETURN_OK) {
			status = api.DestroyContext(&context, nullptr);
			std::printf("ffxDestroyContext status=%u\n", status);
		}
	}
	FreeLibrary(module);
	return status == FFX_API_RETURN_OK ? 0 : 4;
}

int main() {
	if (volkInitialize() != VK_SUCCESS) {
		return 5;
	}
	VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
	app.apiVersion = VK_API_VERSION_1_2;
	VkInstanceCreateInfo info{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
	info.pApplicationInfo = &app;
	VkInstance instance{};
	if (vkCreateInstance(&info, nullptr, &instance) != VK_SUCCESS) {
		return 6;
	}
	volkLoadInstance(instance);
	uint32_t count = 0;
	vkEnumeratePhysicalDevices(instance, &count, nullptr);
	std::vector<VkPhysicalDevice> adapters(count);
	vkEnumeratePhysicalDevices(instance, &count, adapters.data());
	int result = 7;
	for (auto adapter : adapters) {
		VkPhysicalDeviceProperties props{};
		vkGetPhysicalDeviceProperties(adapter, &props);
		std::printf("GPU: %s\n", props.deviceName);
		uint32_t families = 0;
		vkGetPhysicalDeviceQueueFamilyProperties(adapter, &families, nullptr);
		std::vector<VkQueueFamilyProperties> queues(families);
		vkGetPhysicalDeviceQueueFamilyProperties(adapter, &families, queues.data());
		for (uint32_t i = 0; i < families; ++i) {
			if (!(queues[i].queueFlags & VK_QUEUE_GRAPHICS_BIT)) {
				continue;
			}
			float priority = 1.0f;
			VkDeviceQueueCreateInfo queue{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
			queue.queueFamilyIndex = i;
			queue.queueCount = 1;
			queue.pQueuePriorities = &priority;
			VkDeviceCreateInfo create{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
			VkPhysicalDeviceVulkan12Features features12{VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES};
			VkPhysicalDeviceFeatures2 features{VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2};
			features.pNext = &features12;
			vkGetPhysicalDeviceFeatures2(adapter, &features);
			create.pNext = &features;
			create.queueCreateInfoCount = 1;
			create.pQueueCreateInfos = &queue;
			VkDevice device{};
			if (vkCreateDevice(adapter, &create, nullptr, &device) == VK_SUCCESS) {
				volkLoadDevice(device);
				result = query_provider(adapter, device);
				vkDestroyDevice(device, nullptr);
			}
			break;
		}
		if (result == 0) {
			break;
		}
	}
	vkDestroyInstance(instance, nullptr);
	return result;
}

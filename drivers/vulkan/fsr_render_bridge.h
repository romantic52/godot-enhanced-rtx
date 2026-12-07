#pragma once
#include <cstdint>
class RenderDataRD;
namespace RendererRD {
class DLSSEffect;
}
#if defined(WINDOWS_ENABLED) && defined(VULKAN_ENABLED)
bool fsr_fg_is_available();
void fsr_fg_set_enabled(bool enabled);
bool fsr_fg_is_enabled();
uint64_t fsr_fg_dispatch_count();
uint64_t fsr_fg_present_count();
bool fsr_fg_uses_view(const RenderDataRD *data);
void fsr_fg_schedule(const RenderDataRD *data, double delta, RendererRD::DLSSEffect *decoder);
#else
inline bool fsr_fg_is_available() {
	return false;
}
inline void fsr_fg_set_enabled(bool) {}
inline bool fsr_fg_is_enabled() {
	return false;
}
inline uint64_t fsr_fg_present_count() {
	return 0;
}
inline uint64_t fsr_fg_dispatch_count() {
	return 0;
}
inline bool fsr_fg_uses_view(const RenderDataRD *) {
	return false;
}
inline void fsr_fg_schedule(const RenderDataRD *, double, RendererRD::DLSSEffect *) {}
#endif

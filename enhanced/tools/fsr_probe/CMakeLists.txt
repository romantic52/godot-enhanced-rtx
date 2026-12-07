cmake_minimum_required(VERSION 3.20)
project(godot_fsr_probe LANGUAGES C CXX)
set(FSR_SDK "" CACHE PATH "Path to AMD FSR SDK v2.4.0 checkout")
get_filename_component(GODOT_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
add_executable(fsr_probe main.cpp "${GODOT_ROOT}/thirdparty/volk/volk.c")
target_compile_features(fsr_probe PRIVATE cxx_std_17)
target_compile_definitions(fsr_probe PRIVATE _WINDOWS)
target_include_directories(fsr_probe PRIVATE "${FSR_SDK}/Kits/FidelityFX"
    "${GODOT_ROOT}/thirdparty/volk" "${GODOT_ROOT}/thirdparty/vulkan/include")
foreach(component IN ITEMS loader framegeneration)
    add_custom_command(TARGET fsr_probe POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${FSR_SDK}/Kits/FidelityFX/signedbin/amd_fidelityfx_${component}_vk.dll"
        "$<TARGET_FILE_DIR:fsr_probe>")
endforeach()

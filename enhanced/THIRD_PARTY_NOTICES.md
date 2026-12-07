# Third-party notices

Godot source is subject to LICENSE.txt and the component-specific notices in COPYRIGHT.txt at the engine root.

Streamline v2.10.0 is obtained from NVIDIA. The local staging tool copies the archive license, third-party notices and the individual DLSS, NIS and Reflex terms alongside the selected production libraries. The NVIDIA RTX SDK license contains additional application distribution conditions. The Git repository contains the staging tool. Review the applicable application terms before packaging these binaries for distribution.

The Windows runtime uses AMD FSR SDK v2.4.0. Its docs/license.md enumerates the files with source licenses and specifies conditions on binary redistribution. The scope of the MIT grant varies by file.

GPU Cloth Sim at bd917afd15a8389370c7e12ec9c074555834cf68 carries the MIT license, copyright 2026 alien-life. The addon source and its license are included with the demo.

Stocking Tears is a visual reference. No assets or source from the Patreon package are included.

## Integrated components

This software contains source code provided by NVIDIA Corporation. NVIDIA runtime components retain their individual terms. The accompanying application bundles the production libraries together with Streamline-license.txt, Streamline-3rd-party-licenses.md, nvngx_dlss.license.txt, nis.license.txt and reflex.license.txt. Those terms apply to the respective components.

AMD Vulkan API headers are in thirdparty/amd_fsr_sdk. The signed AMD binaries are accompanied by AMD-FSR-LICENSE.md and AMD-FSR-THIRD-PARTY.md. The staging tool pins their SHA-256 digests.

The included and modified GPU Cloth Sim addon retains the original MIT notice at enhanced/demo/addons/godot_gpu_cloth/LICENSE. The procedural garment patterns, mannequin and fabric profiles are part of the demo. RTX Character Rendering was consulted as a reference for hair and skin. The demo uses its own cloth shaders. Stocking Tears was consulted through its public project description.

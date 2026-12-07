# Рендерер и точки интеграции

В NVIDIA-форке параметры Environment.pathtracing_enabled, pathtracing_denoiser, pathtracing_samples_per_pixel и pathtracing_max_bounces передаются через RenderingServer в Forward+. RenderForwardClustered выполняет проход трассировки в servers/rendering/renderer_rd/forward_clustered/render_forward_clustered_pt.cpp. render_raytracing.cpp отвечает в том числе за подготовку геометрии и бюджета обновления BLAS. Параметр Viewport.use_pathtracing позволяет выключить проход отдельно для конкретного viewport.

Драйвер в drivers/streamline динамически загружает sl.interposer.dll и запрашивает возможности отдельно по каждой функции. В игре запрашиваются также Reflex и PCL. В редакторе и менеджере проектов набор функций меньше. DLSS в servers/rendering/renderer_rd/effects/dlss.cpp потребляет входные ресурсы рендера. Значение scaling_3d_scale влияет на внутреннее разрешение viewport.

## Выбор SDK для проверки генерации кадров

Обе проверенные версии AMD имеют собственную Vulkan-реализацию swapchain с pacing и композицией UI. В v1.1.4 она находится в sdk/src/backends/vk/FrameInterpolationSwapchain. В SDK v2.4.0, commit 7539ae8b6568ad29ed78a753404351daf3b5cca7, доступны отдельный Vulkan-пример, подписанные loader и framegeneration DLL, FSR 3.1.6 и swapchain 3.1.7. Для первого прототипа выбран именно этот путь через API и поставляемые DLL. Он позволяет проверить провайдер FSR 3 отдельно от апскейлера без включения компилятора шейдеров AMD в SCons. Пригодность на RTX 3070 должна подтверждаться выполнением полного кадра.

Godot централизует получение указателей CreateSwapchainKHR, DestroySwapchainKHR, GetSwapchainImagesKHR, AcquireNextImageKHR и QueuePresentKHR в drivers/vulkan/rendering_device_driver_vulkan.cpp. Подмена должна быть привязана к конкретному swapchain окна игры. swap_chain_resize и swap_chain_free управляют временем жизни изображений и framebuffer. command_queue_execute_and_present обрабатывает массив swapchain и граф semaphore. Его семантику следует сохранить для окон редактора и дополнительных окон игры.

Потребуются раздельные входы для цвета сцены до HUD, глубины и движения, привязанные к одному viewport и одному frame ID. Release и resize должны дождаться завершения использования ресурсов провайдером. AMD отдельно сообщает о сбоях некоторых взаимодействий UI на NVIDIA в своём примере v2.4.0. Переключение HUD и полноэкранного режима входит в критерии приёмки.

Исходники для сравнения: [FidelityFX 1.1.4](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v1.1.4), [AMD FSR SDK 2.4.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v2.4.0).

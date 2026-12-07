# Godot Enhanced RTX

Рабочая ветка enhanced-rtx основана на Godot 4.8.dev из NVIDIA nvidia-pt-dlss, commit 49a825dc52c0f1892ff5ce5cdbbe7572c638d41a. Тестовое приложение находится в enhanced/demo.

## Сборка Windows x64

Требуются Visual Studio 2022 Build Tools с MSVC x64 и Windows SDK, Python 3.11+ и SCons. Для исходной сборки использованы Python 3.14 и SCons 4.11.1. Выполните в корне checkout:

~~~powershell
python -m venv ../.venv
../.venv/Scripts/python -m pip install scons==4.11.1
./enhanced/tools/build.ps1 -Python (Resolve-Path ../.venv/Scripts/python.exe).Path
~~~

Скрипт последовательно собирает editor, template_debug и template_release в bin. Все цели включают Vulkan, GDScript и Streamline. Для данной конфигурации D3D12 отключён.

## Проверка на GPU

Скачайте архив streamline-sdk-v2.10.0.zip из [выпуска NVIDIA](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0). Для локальной проверки положите его рядом с checkout. Из корня checkout выполните:

~~~powershell
python enhanced/tools/stage_streamline.py ../streamline.zip bin
python enhanced/tools/test_baseline.py ../baseline-results
python enhanced/tools/test_baseline.py ../baseline-results --exports --runtime-archive ../streamline.zip
~~~

Тест запускает редактор и четыре режима комнаты в отдельном процессе для каждого режима, сохраняет журнал и изображение после 90 кадров. Режим экспорта использует локальные шаблоны через export_presets.cfg. Наличие картинки подтверждает завершение рендеринга. Для установления фактического исполнения DLSS или RR требуются дополнительные данные исполнения. Время работы процесса включает инициализацию и не является измерением FPS.

## Запуск подготовленной сборки

Из корня checkout откройте проект командой `bin/godot.windows.editor.x86_64.exe --editor --path enhanced/demo`. Для запуска демонстрации без редактора откройте `enhanced/demo/build/room-release.exe`. Сохраните рядом одноимённый PCK, библиотеки и лицензии. В главном окне кнопка «Сцены» открывает все семь демонстраций. F2 открывает настройки, левая кнопка мыши в гардеробе захватывает ткань. Сцена «Генерация X2» выполняет четыре проверки размеров и завершает процесс с кодом результата.

Для новой сборки AMD-компонент устанавливается из checkout FSR SDK v2.4.0. Скачивание и упаковка DLL отделены от SCons. Для повторяемого экспорта на Windows из корня checkout:

~~~powershell
python enhanced/tools/stage_amd.py ../fidelityfx bin
python enhanced/tools/stage_streamline.py ../streamline.zip bin
python enhanced/tools/test_baseline.py ../results
python enhanced/tools/test_baseline.py ../results --exports --amd-sdk ../fidelityfx --runtime-archive ../streamline.zip
python enhanced/tools/pack_templates.py ../dist/Godot-Enhanced-RTX-Windows-x64.tpz
~~~

В новом проекте включите Forward+ и `rendering/fsr_frame_generation/allow_vulkan_swapchain`, перезапустите игру и проверьте `RenderingServer.is_fsr_frame_generation_available()`. Оба каталога из `enhanced/demo/addons` можно переносить в другой проект. Добавьте узел GraphicsManager, назначьте его Environment и при необходимости ресурс GraphicsProfile в инспекторе. Менеджер считывает `user://graphics.cfg` при входе в дерево. Из GDScript:

~~~gdscript
var graphics: GraphicsManager = $GraphicsManager
graphics.profile.upscaler = GraphicsProfile.Upscaler.NATIVE
graphics.profile.frame_generation_x2 = graphics.can_generate()
graphics.apply()
graphics.save_settings()
~~~

Для настройки одежды включите плагин GPU Cloth Sim и выберите меш в дереве сцены. В панели «Одежда» назначьте профиль. В инспекторе решателя укажите pinned_vertices или задайте веса цветами вершин, назначьте коллайдеры, настройте дистанцию LOD. В FabricMaterial редактируются жёсткость, изгиб, предел раскрытия стежка, цвет, вязка и прозрачность. Для раскрывающегося шва у панелей должны совпадать координаты вершин вдоль стыка и различаться UV. Для межслойных коллизий укажите внутренний решатель в peer_cloth_solvers внешнего и общий shared_reference для мешей без скелета.

## Поставка и проверка

Переносной архив сохраняет структуру checkout. После распаковки откройте Open-Editor.cmd или Run-Demo.cmd. Отдельный TPZ устанавливается из меню управления шаблонами экспорта редактора. Он содержит только платформу Windows x64. Для нового экспортируемого проекта поместите подписанные DLL и лицензионные файлы рядом с EXE, как в каталоге демонстрации.

~~~powershell
python enhanced/tools/test_enhanced.py enhanced/demo/build/room-release.exe ../acceptance
python enhanced/tools/measure_windows.py enhanced/demo/build/room-release.exe ../metrics --mode dlss --fg
python enhanced/tools/measure_windows.py enhanced/demo/build/room-release.exe ../metrics --scene stress
python enhanced/tools/package_windows.py ../dist/Godot-Enhanced-RTX-win64.zip
~~~

Описание архитектуры находится в ARCHITECTURE.md, измерения и условия — в TESTING.md, ограничения — в KNOWN_ISSUES.md, лицензии — в THIRD_PARTY_NOTICES.md.

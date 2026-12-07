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

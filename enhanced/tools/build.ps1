param(
    [ValidateSet('editor','template_debug','template_release')]
    [string[]]$Targets = @('editor','template_debug','template_release'),
    [string]$Python = 'python',
    [int]$Jobs = 10
)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    foreach ($target in $Targets) {
        & $Python -m SCons platform=windows arch=x86_64 target=$target vulkan=yes d3d12=no use_streamline=yes module_gdscript_enabled=yes "-j$Jobs"
        if ($LASTEXITCODE) { throw "SCons $target failed with $LASTEXITCODE" }
    }
} finally { Pop-Location }

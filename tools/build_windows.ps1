param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [string]$Version = '0.3.0'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$stagePath = Join-Path $projectRoot "build/windows-project-$Version"
$outputPath = Join-Path $projectRoot "dist/shop-keeper-$Version-windows-x64"
$templatePath = Join-Path $projectRoot 'build/templates/windows_release_x86_64.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path -LiteralPath $Godot)) { throw "Godot executable not found: $Godot" }
if (-not (Test-Path -LiteralPath $templatePath)) {
    & python (Join-Path $PSScriptRoot 'download_windows_template.py') --output $templatePath
    if ($LASTEXITCODE -ne 0) { throw 'Template download failed' }
}
New-Item -ItemType Directory -Force -Path $stagePath, $outputPath | Out-Null
[IO.File]::WriteAllText((Join-Path $projectRoot 'build/.gdignore'), '', $utf8)
foreach ($folder in @('scripts', 'scenes', 'assets')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot $folder) -Destination $stagePath -Recurse -Force
}
Copy-Item -LiteralPath (Join-Path $projectRoot 'icon.svg') -Destination $stagePath -Force
# The runtime uses GDScript only. Keep the editor's C# MCP plugin out of the distribution.
$projectConfig = @"
config_version=5

[application]
config/name="shop-keeper"
config/version="$Version"
run/main_scene="res://scenes/main.tscn"
config/features=PackedStringArray("4.7", "GL Compatibility")
config/icon="res://icon.svg"

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"

[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
"@
[IO.File]::WriteAllText((Join-Path $stagePath 'project.godot'), $projectConfig, $utf8)
$templateForward = $templatePath.Replace('\', '/')
$exportConfig = @"
[preset.0]
name="Windows Desktop"
platform="Windows Desktop"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="*.json"
exclude_filter=""
export_path=""
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]
custom_template/debug=""
custom_template/release="$templateForward"
debug/export_console_wrapper=0
binary_format/embed_pck=true
binary_format/architecture="x86_64"
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
codesign/enable=false
application/modify_resources=false
"@
[IO.File]::WriteAllText((Join-Path $stagePath 'export_presets.cfg'), $exportConfig, $utf8)

& $Godot --headless --path $stagePath --editor --import
if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
& $Godot --headless --path $stagePath --export-release 'Windows Desktop' (Join-Path $outputPath 'ShopKeeper.exe')
if ($LASTEXITCODE -ne 0) { throw 'Windows export failed' }

$instructions = @"
УГОЛЬ И СЛАВА / Shop Keeper $Version

Запустите ShopKeeper.exe. Установка Godot и .NET не требуется.
Windows x64, OpenGL 3.3.

WASD — ходьба, мышь — обзор. Подойдите к верстаку и нажмите E, чтобы начать работу.

Godot Engine (MIT): https://godotengine.org/license/
Source: https://github.com/Vexrina/shop-keeper
"@
[IO.File]::WriteAllText((Join-Path $outputPath 'README.txt'), $instructions, $utf8)
$zipPath = "$outputPath.zip"
Compress-Archive -Path (Join-Path $outputPath '*') -DestinationPath $zipPath -Force
Get-FileHash -LiteralPath $zipPath -Algorithm SHA256
Write-Output "Windows build: $zipPath"

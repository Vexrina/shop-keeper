param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [string]$Version = '0.2.0'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$stagePath = Join-Path $projectRoot 'build/windows-project'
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
foreach ($folder in @('scripts', 'scenes')) {
    New-Item -ItemType Directory -Force -Path (Join-Path $stagePath $folder) | Out-Null
}
foreach ($scriptName in @('main.gd', 'game_state.gd', 'campaign_state.gd', 'location_art.gd', 'ledger.gd', 'craft_bench.gd', 'weapon_art.gd')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot "scripts/$scriptName") -Destination (Join-Path $stagePath 'scripts') -Force
}
Copy-Item -LiteralPath (Join-Path $projectRoot 'scenes/main.tscn') -Destination (Join-Path $stagePath 'scenes') -Force
Copy-Item -LiteralPath (Join-Path $projectRoot 'icon.svg') -Destination $stagePath -Force
New-Item -ItemType Directory -Force -Path (Join-Path $stagePath 'assets/art') | Out-Null
foreach ($imageName in @('workshop.png','shop.png','workbench.png','sword.png','axe.png','staff.png')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot "assets/art/$imageName") -Destination (Join-Path $stagePath 'assets/art') -Force
}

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
include_filter=""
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

Нажмите на стол в мастерской. Перетащите три детали на контур предмета.
Молотом нажмите дважды на каждую отметку, затем зажмите левую кнопку
и проведите по тёмным следам, чтобы отшлифовать поверхность.
Заберите изделие, отойдите от стола и перейдите через правую арку в зал.
Доска заказов находится слева, витрина по центру, покупатель справа.
Изделия в нижней полосе можно осматривать и перетаскивать на покупателя.
Пробел показывает активные объекты; Escape закрывает приближение.
Репутация 4 и 40 золота открывают лицензию на экспедиции.
Репутация 8 и 60 золота открывают собственный отряд.
Дальнейшие цели показаны на странице «Кампания».

Действия расходуют часы. Походы и фронт движутся одновременно.
Донесения останавливают время; после решения продолжите прерванное дело.
Голод, жажда и поражение могут навсегда убить бойцов и уничтожить их оружие.

Сохранение: %APPDATA%\Godot\app_userdata\shop-keeper\shop_keeper_v2.json
Новая игра: «Письма» -> «Открыть летопись». Сохранения 0.1 не изменяются.

Короткая кампания: ремесло, экспедиции, наступление, осада и исход.
Бои рассчитываются автоматически, баланс предварительный.

Godot Engine (MIT): https://godotengine.org/license/
Source: https://github.com/Vexrina/shop-keeper
"@
[IO.File]::WriteAllText((Join-Path $outputPath 'README.txt'), $instructions, $utf8)
$zipPath = "$outputPath.zip"
Compress-Archive -Path (Join-Path $outputPath '*') -DestinationPath $zipPath -Force
Get-FileHash -LiteralPath $zipPath -Algorithm SHA256
Write-Output "Windows build: $zipPath"

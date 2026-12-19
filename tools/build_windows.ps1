param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [string]$Version = '0.6.0',
    [string]$TemplatePath
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$stagePath = Join-Path $projectRoot "build/windows-project-$Version"
$outputPath = Join-Path $projectRoot "dist/shop-keeper-$Version-windows-x64"
$exePath = Join-Path $outputPath 'ShopKeeper.exe'
$instructionsPath = Join-Path $outputPath 'README.txt'
$utf8 = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path -LiteralPath $Godot)) { throw "Godot executable not found: $Godot" }
if (-not $TemplatePath) {
    $TemplatePath = Join-Path $projectRoot 'build/templates/windows_release_x86_64.exe'
    if (-not (Test-Path -LiteralPath $TemplatePath)) {
        $python = if (Get-Command python -ErrorAction SilentlyContinue) { 'python' } else { 'python3' }
        & $python (Join-Path $PSScriptRoot 'download_windows_template.py') --output $TemplatePath
        if ($LASTEXITCODE -ne 0) { throw 'Template download failed' }
    }
}
if (-not (Test-Path -LiteralPath $TemplatePath -PathType Leaf)) { throw "Windows template not found: $TemplatePath" }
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
$templateForward = (Resolve-Path -LiteralPath $TemplatePath).ProviderPath.Replace('\', '/')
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
& $Godot --headless --path $stagePath --export-release 'Windows Desktop' $exePath
if ($LASTEXITCODE -ne 0) { throw 'Windows export failed' }

$instructions = @"
УГОЛЬ И СЛАВА / Shop Keeper $Version · Крыша течёт

Запустите ShopKeeper.exe на Windows x64 с поддержкой OpenGL 3.3.
Устанавливать Godot, .NET и MCP не нужно.

WASD — ходьба, Shift — бег, мышь — обзор. H покажет, где начать работу.
Подойдите к инструментам, точильному камню и печи по очереди и нажмите E.
J — заказы, ремонт и склад. P — карта походов, обозов и донесений. Esc — назад.

После обустройства двора можно ковать топоры. Для мечей нужны кузнечные меха,
для посохов — стол чар. Днём нажмите K → «Оснащение на рынке».
Выберите покупку, вернитесь к ящику во дворе и нажмите E для установки.
В меню K также доступны мастерство, бронный верстак для щитов и подмастерье.

B в лавке — пробный бой у парома. Он не меняет кампанию и сохранение.
ПКМ — поворот и наклон, колесо — масштаб, WASD — сдвиг, Home — исходный вид.
Нажмите на цель, подтвердите вторым щелчком или Enter. Пробел — конец хода.
Tab — прогноз, Esc — отменить выбор или открыть меню боя.

До войны установите бронный верстак у печи и сделайте щит.
Нажмите J, выберите «Люди у переправы» и передайте щит перевозчице.
Во второй визит примите поручение и откройте «Разведка и спасение».
Для похода нужна лицензия гильдии. В бою защитите путь троих к парому.
Когда все на борту, подведите бойца к канату и нажмите «Отчалить».
После возвращения отряда поговорите с перевозчицей о судьбе людей и настила.
При осаде нажмите J и выберите «Оборона города». После третьего рубежа
защитите семьи у парома. Без сына перевозчицы оставьте бойца у каната.

Esc → «Сохранить бой» запишет текущий ход. Игра продолжится при следующем запуске.
Игра читает сохранения v2–v11 и записывает v11. Перед первым запуском
сделайте копию старого сохранения для возврата к предыдущей версии.
%APPDATA%\Godot\app_userdata\shop-keeper\shop_keeper_v2.json

Godot Engine (MIT): https://godotengine.org/license/
Source: https://github.com/Vexrina/shop-keeper
"@
[IO.File]::WriteAllText($instructionsPath, $instructions, $utf8)
$zipPath = "$outputPath.zip"
Compress-Archive -LiteralPath $exePath, $instructionsPath -DestinationPath $zipPath -Force
Get-FileHash -LiteralPath $exePath, $zipPath -Algorithm SHA256 | ForEach-Object {
    Write-Output "SHA-256 $($_.Hash)  $($_.Path)"
}
Write-Output "Windows build: $zipPath"

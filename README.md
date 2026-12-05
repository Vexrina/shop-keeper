# Уголь и слава

Альфа 0.3.0. Вы играете за оружейника в приграничье. Куйте оружие и щиты, выполняйте заказы жителей и снаряжайте отряды. Пока вы работаете у верстака, походы и война на фронте продолжаются.

## Запуск на Windows

Скачайте архив для Windows x64, распакуйте его и запустите `ShopKeeper.exe`. Для игры достаточно видеокарты с поддержкой OpenGL 3.3. [Скачать сборку 0.3.0](https://github.com/Vexrina/shop-keeper/releases/download/v0.3.0/shop-keeper-0.3.0-windows-x64.zip)

Ходьба — WASD, обзор — мышью, взаимодействие — E. Для первого изделия подойдите к верстаку под навесом. В соседней лавке можно взять заказ и найти покупателя.

Игра сохраняется автоматически в `%APPDATA%\Godot\app_userdata\shop-keeper\shop_keeper_v2.json`. Версия 0.3.0 читает схемы сохранений v2–v6.

## Разработка

Откройте `project.godot` в Godot 4.7.2 .NET и нажмите F5. Для проверки карты, тактического боя и подмастерья вместе запустите:

```powershell
Godot_console.exe --headless --path . --script res://tests/slices_joint.gd
```

Сборка Windows создаёт EXE и ZIP в `dist/`:

```powershell
./tools/build_windows.ps1 -Godot 'C:/путь/Godot_console.exe'
```

[Изменения с 0.2.0 и задачи до беты](.github/RELEASE_NOTES.md)

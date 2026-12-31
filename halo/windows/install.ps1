# Включает обновление Halo на этом компьютере. Права администратора не нужны.
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Folder "C:\путь\к\папке Halo"
# Выключить: Unregister-ScheduledTask -TaskName 'Halo update'
param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference = 'Stop'

$Folder = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')
$base = Join-Path $env:LOCALAPPDATA 'Halo'
New-Item -ItemType Directory -Path $base -Force | Out-Null
$script = Join-Path $base 'update.ps1'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'update.ps1') -Destination $script -Force

# conhost --headless: иначе каждые полчаса мелькает чёрное окно.
$run = "--headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$script`" -Folder `"$Folder`""
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\conhost.exe" -Argument $run
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 30)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
Register-ScheduledTask -TaskName 'Halo update' -Description 'Скачивает новые версии Halo' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName 'Halo update'
Write-Output "Готово. Итог последней проверки: $(Join-Path $base 'update.log')"

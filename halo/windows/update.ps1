# Забирает новую версию Halo в папку, из которой расширение загружено в браузер.
# Ставится в планировщик заданий файлом install.ps1. Почему так: docs/adr/0006-updates.md
param(
    [Parameter(Mandatory)][string]$Folder,
    [string]$From = 'https://raw.githubusercontent.com/d15aro/updates/main/halo/',
    # Открытый ключ. Закрытый лежит у владельца, в репозитории его нет.
    [string]$Key = '<RSAKeyValue><Modulus>wW7HKS7cKFqhGUOFWOWM4wvfAP0kIT5yDDKXniY7E/6ckgm60Mc1TCfGaFMV6L/ir/s0ZdUYVBqVpT9f3yTR8oj2QUvxZWnD7z++zKpKRElgMLKSAH9qCwNGpTkjQGxl5+i+kzcKfhtgBUDd6g2+FKJOeC2khhiZC9JAei+PhN9rimKC9e0QkcxqyzoMS6FBpBnyBtBTSA12gfNjcwGbyyH6EjWGJNcBo3h9coEd7bZ9KW9kTTkU1j7hz10VHBT5TLH4qsv8LmEo3ou3HLSc6auIOUVl+nZgo4nAmDiJo5IaucLQqVLkv7bNwBEMUAfliYxQS3KhWEYncgL4Okqk2Omkc8obSqrI3RcaDJeDY+jbIJtujqDQyBnep/tLfIkMjQo0VtiVX4QtnmTMznXx6DBIrDWKgPHxrOQgbBYeUlD2RAy/WN9jin2MEFXQWF+JJ7Clms9uw2KNh7hScWSKIGLTFSkRl3ZPN0H8Zh6RbYQOeZCI5RKwZ2RxEE3ajjjd</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$log = Join-Path $PSScriptRoot 'update.log'
function Finish($text, $code) {
    [IO.File]::WriteAllText($log, "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $text`r`n", [Text.Encoding]::UTF8)
    exit $code
}
function Sha256($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }

$new = Join-Path $PSScriptRoot 'new'
try {
    # Чужую папку не трогаем.
    $manifest = Join-Path $Folder 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifest)) { throw "В папке $Folder нет Halo" }
    $have = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
    if ($have.name -ne 'Halo') { throw "В папке $Folder не Halo" }

    if (Test-Path -LiteralPath $new) { Remove-Item -LiteralPath $new -Recurse -Force }
    New-Item -ItemType Directory -Path $new | Out-Null
    $answer = Join-Path $new 'update.json'
    Invoke-WebRequest -UseBasicParsing -Uri ($From + 'update.json') -OutFile $answer
    $signed = [IO.File]::ReadAllText($answer) | ConvertFrom-Json

    $rsa = New-Object Security.Cryptography.RSACryptoServiceProvider
    $rsa.PersistKeyInCsp = $false
    $rsa.FromXmlString($Key)
    $body = [Text.Encoding]::UTF8.GetBytes($signed.body)
    if (-not $rsa.VerifyData($body, 'SHA256', [Convert]::FromBase64String($signed.signature))) { throw 'Подпись не подошла, обновление отклонено' }

    # Дальше описание подписано, верим ему.
    $next = ($signed.body | ConvertFrom-Json).chromium
    if ([version]$next.version -lt [version]$have.version) { Finish "Стоит $($have.version), она новее выданной $($next.version)" 0 }

    # Сверяем каждый файл: так чинится и папка, на которой прошлое обновление прервалось.
    $changed = @($next.files.PSObject.Properties | Where-Object {
        $path = Join-Path $Folder $_.Name
        -not (Test-Path -LiteralPath $path) -or (Sha256 $path) -ne $_.Value
    })
    if ($changed.Count -eq 0) { Finish "Стоит последняя версия $($next.version)" 0 }

    foreach ($file in $changed) {
        $path = Join-Path $new $file.Name
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Invoke-WebRequest -UseBasicParsing -Uri ($From + "chromium/$($next.version)/" + $file.Name) -OutFile $path
        if ((Sha256 $path) -ne $file.Value) { throw "Файл $($file.Name) не совпал с подписанным" }
    }

    # Halo перезапускается, когда видит новый ui.js, поэтому он последний, а перед ним manifest.json.
    $last = 'manifest.json', 'ui.js'
    foreach ($file in ($changed | Sort-Object { [array]::IndexOf($last, $_.Name) })) {
        $path = Join-Path $Folder $file.Name
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $new $file.Name) -Destination $path -Force
    }
    # Файлы прежних версий больше не нужны. Кроме прошлой: старый фон работает, пока Halo не откроют.
    Get-ChildItem -LiteralPath $Folder -File | Where-Object {
        $_.Name -match '^(background|core)(-[\d.]+)?\.(js|wasm)$' -and
        $_.Name -notlike "*-$($have.version).*" -and -not $next.files.PSObject.Properties[$_.Name]
    } | Remove-Item -Force
    Remove-Item -LiteralPath $new -Recurse -Force
    Finish "Обновлено с $($have.version) до $($next.version)" 0
} catch {
    Finish "Ошибка: $($_.Exception.Message)" 1
}

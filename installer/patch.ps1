<#
  Fear & Hunger — беларускі пераклад: усталёўшчык / Belarusian translation installer.

  powershell -NoProfile -ExecutionPolicy Bypass -File patch.ps1 -Action Install|Reapply|Remove|Check [-GamePath "<папка гульні>"] [-Quiet]

  Што мяняецца ў папцы гульні / What changes in the game folder:
    www\js\plugins\FH1_Belarusian.js   (дадаецца / added)
    www\fonts\fh1_be\                  (шрыфт PT Serif, OFL / font)
    www\js\plugins.js                  (адзін радок у пачатку спіса / one line at the top of the list)
  Копія plugins.js і журнал — у %LOCALAPPDATA%\FH1-Belarusian.
  Ярлык «Fear & Hunger (беларуская)» на працоўным стале перад запускам правярае,
  ці не злятаў пераклад пасля абнаўлення Steam, і вяртае яго.
#>
param(
    [ValidateSet('Install','Reapply','Remove','Check')][string]$Action = 'Install',
    [string]$GamePath = '',
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'
$AppId = '1002300'
$GameDirName = 'Fear & Hunger'
$Kit = $PSScriptRoot
$Home2 = Join-Path $env:LOCALAPPDATA 'FH1-Belarusian'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$Entry = '{"name":"FH1_Belarusian","status":true,"description":"Belarusian translation / Беларуская мова","parameters":{}},'
$ShortcutName = 'Fear & Hunger (беларуская).lnk'

function Say([string]$be, [string]$en) { if (-not $Quiet) { Write-Host $be; if ($en) { Write-Host ('  ' + $en) -ForegroundColor DarkGray } } }
function Log([string]$m) {
    New-Item -ItemType Directory -Force -Path $Home2 | Out-Null
    Add-Content -LiteralPath (Join-Path $Home2 'log.txt') -Encoding UTF8 -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}  {2}" -f (Get-Date), $Action, $m)
}
function IsGame([string]$p) { return $p -and (Test-Path -LiteralPath (Join-Path $p 'Game.exe')) -and (Test-Path -LiteralPath (Join-Path $p 'www\js\plugins.js')) -and (Test-Path -LiteralPath (Join-Path $p 'www\data\System.json')) }

function FindGame {
    # 1) пакет распакаваны ў папку гульні
    $d = $Kit
    while ($d) { if (IsGame $d) { return $d }; $p = Split-Path -Parent $d; if (-not $p -or $p -eq $d) { break }; $d = $p }
    # 2) апошняя вядомая ўсталёўка
    $saved = Join-Path $Home2 'game-path.txt'
    if (Test-Path -LiteralPath $saved) { $g = (Get-Content -LiteralPath $saved -Raw -Encoding UTF8).Trim(); if (IsGame $g) { return $g } }
    # 3) бібліятэкі Steam
    $libs = @()
    foreach ($key in 'HKCU:\Software\Valve\Steam','HKLM:\SOFTWARE\WOW6432Node\Valve\Steam','HKLM:\SOFTWARE\Valve\Steam') {
        try { $v = Get-ItemProperty -Path $key -ErrorAction Stop; foreach ($n in 'SteamPath','InstallPath') { if ($v.$n) { $libs += ($v.$n -replace '/','\') } } } catch {}
    }
    foreach ($s in @($libs)) {
        $vdf = Join-Path $s 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\','\') }
        }
    }
    foreach ($l in ($libs | Select-Object -Unique)) {
        $acf = Join-Path $l "steamapps\appmanifest_$AppId.acf"
        $dir = $GameDirName
        if (Test-Path -LiteralPath $acf) { $m = [regex]::Match((Get-Content -LiteralPath $acf -Raw), '"installdir"\s+"([^"]+)"'); if ($m.Success) { $dir = $m.Groups[1].Value } }
        $c = Join-Path $l "steamapps\common\$dir"
        if (IsGame $c) { return $c }
    }
    # 4) тыповыя месцы на ўсіх дысках
    foreach ($drv in (Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Root })) {
        foreach ($sub in 'SteamLibrary\steamapps\common','Steam\steamapps\common','Program Files (x86)\Steam\steamapps\common','Games\Steam\steamapps\common') {
            $c = Join-Path $drv (Join-Path $sub $GameDirName); if (IsGame $c) { return $c }
        }
    }
    return $null
}
function AskFolder {
    if ($Quiet) { return $null }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Пакажыце папку гульні Fear & Hunger (дзе ляжыць Game.exe)'
        if ($dlg.ShowDialog() -eq 'OK') { return $dlg.SelectedPath }
    } catch {}
    return (Read-Host 'Папка гульні (дзе ляжыць Game.exe)')
}

if (-not $GamePath) { $GamePath = FindGame }
if (-not $GamePath -or -not (IsGame $GamePath)) {
    if ($Action -ne 'Check') { Say 'Не знайшоў гульню аўтаматычна.' 'Game folder not found automatically.'; $GamePath = AskFolder }
}
if (-not $GamePath -or -not (IsGame $GamePath.Trim('"'))) {
    Say 'Папка гульні не знойдзена. Нічога не зменена.' 'Game folder not found. Nothing was changed.'; Log 'game not found'; exit 2
}
$Game = [IO.Path]::GetFullPath($GamePath.Trim('"')).TrimEnd('\')
New-Item -ItemType Directory -Force -Path $Home2 | Out-Null
[IO.File]::WriteAllText((Join-Path $Home2 'game-path.txt'), $Game, $Utf8)

$PluginsJs = Join-Path $Game 'www\js\plugins.js'
$PluginDst = Join-Path $Game 'www\js\plugins\FH1_Belarusian.js'
$FontDst = Join-Path $Game 'www\fonts\fh1_be'

function IsPatched { return ([IO.File]::ReadAllText($PluginsJs, $Utf8)).Contains('"FH1_Belarusian"') }
function Patch {
    $t = [IO.File]::ReadAllText($PluginsJs, $Utf8)
    if ($t.Contains('"FH1_Belarusian"')) { return $false }
    $m = [regex]::Match($t, '\$plugins\s*=\s*\[')
    if (-not $m.Success) { throw 'plugins.js: незнаёмы фармат / unknown format' }
    $nl = if ($t.Contains("`r`n")) { "`r`n" } else { "`n" }
    $bak = Join-Path $Home2 'plugins.js.backup'
    [IO.File]::WriteAllText($bak, $t, $Utf8)
    $t2 = $t.Insert($m.Index + $m.Length, $nl + $Entry)
    [IO.File]::WriteAllText($PluginsJs, $t2, $Utf8)
    return $true
}
function Unpatch {
    $t = [IO.File]::ReadAllText($PluginsJs, $Utf8)
    $rx = New-Object System.Text.RegularExpressions.Regex('\r?\n\{"name":"FH1_Belarusian"[^\r\n]*\},')
    $t2 = $rx.Replace($t, '', 1)
    if ($t2 -ne $t) { [IO.File]::WriteAllText($PluginsJs, $t2, $Utf8); return $true }
    return $false
}
function SameFile([string]$a, [string]$b) {
    if (-not (Test-Path -LiteralPath $a) -or -not (Test-Path -LiteralPath $b)) { return $false }
    return (Get-FileHash -LiteralPath $a -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $b -Algorithm SHA256).Hash
}
function CopyFiles([string]$src) {
    $changed = $false
    if (-not (SameFile (Join-Path $src 'www\js\plugins\FH1_Belarusian.js') $PluginDst)) {
        Copy-Item -LiteralPath (Join-Path $src 'www\js\plugins\FH1_Belarusian.js') -Destination $PluginDst -Force; $changed = $true
    }
    New-Item -ItemType Directory -Force -Path $FontDst | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $src 'www\fonts\fh1_be') -File | ForEach-Object {
        $d = Join-Path $FontDst $_.Name
        if (-not (SameFile $_.FullName $d)) { Copy-Item -LiteralPath $_.FullName -Destination $d -Force; $changed = $true }
    }
    return $changed
}
function GameRunning {
    return [bool](Get-Process -Name Game -ErrorAction SilentlyContinue | Where-Object { $_.Path -and ($_.Path -ieq (Join-Path $Game 'Game.exe')) })
}
function SaveKit {
    # копія пакета для аўтаматычнага аднаўлення пасля абнаўленняў Steam
    $kitDst = Join-Path $Home2 'kit'
    if ([IO.Path]::GetFullPath($Kit).TrimEnd('\') -ieq [IO.Path]::GetFullPath($kitDst).TrimEnd('\')) { return }
    if (Test-Path -LiteralPath $kitDst) { Remove-Item -LiteralPath $kitDst -Recurse -Force }
    New-Item -ItemType Directory -Force -Path (Join-Path $kitDst 'www\js\plugins') | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $kitDst 'www\fonts') | Out-Null
    Copy-Item -LiteralPath (Join-Path $Kit 'www\js\plugins\FH1_Belarusian.js') -Destination (Join-Path $kitDst 'www\js\plugins')
    Copy-Item -LiteralPath (Join-Path $Kit 'www\fonts\fh1_be') -Destination (Join-Path $kitDst 'www\fonts') -Recurse
    foreach ($f in 'patch.ps1','launch.vbs') { Copy-Item -LiteralPath (Join-Path $Kit $f) -Destination $kitDst }
}
function MakeShortcut {
    try {
        $desk = [Environment]::GetFolderPath('Desktop')
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Join-Path $desk $ShortcutName))
        $lnk.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
        $lnk.Arguments = '"' + (Join-Path $Home2 'kit\launch.vbs') + '"'
        $lnk.WorkingDirectory = Join-Path $Home2 'kit'
        $lnk.IconLocation = (Join-Path $Game 'Game.exe') + ',0'
        $lnk.Description = 'Fear & Hunger па-беларуску (вяртае пераклад пасля абнаўленняў Steam)'
        $lnk.Save()
        return $true
    } catch { return $false }
}

switch ($Action) {
'Check' {
    $p = IsPatched; $f = Test-Path -LiteralPath $PluginDst
    Say ("Гульня: $Game") ("Game: $Game")
    if ($p -and $f) { Say 'Пераклад УСТАЛЯВАНЫ.' 'Translation is INSTALLED.'; exit 0 }
    Say 'Пераклад не ўсталяваны (або злятаў пасля абнаўлення).' 'Translation is not installed (or was reset by an update).'; exit 1
}
'Remove' {
    if (GameRunning) { Say 'Спачатку закрыйце гульню.' 'Close the game first.'; exit 3 }
    $u = Unpatch
    if (Test-Path -LiteralPath $PluginDst) { Remove-Item -LiteralPath $PluginDst -Force }
    if (Test-Path -LiteralPath $FontDst) { Remove-Item -LiteralPath $FontDst -Recurse -Force }
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) $ShortcutName
    if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force }
    $kitDst = Join-Path $Home2 'kit'
    if ((Test-Path -LiteralPath $kitDst) -and -not ([IO.Path]::GetFullPath($Kit).TrimEnd('\') -ieq [IO.Path]::GetFullPath($kitDst).TrimEnd('\'))) { Remove-Item -LiteralPath $kitDst -Recurse -Force }
    Log "removed (plugins.js restored: $u)"
    Say 'Пераклад выдалены. Гульня вернута да арыгінала.' 'Translation removed. The game is back to the original.'
    exit 0
}
default {  # Install / Reapply
    if (GameRunning) { Say 'Спачатку закрыйце гульню.' 'Close the game first.'; exit 3 }
    $src = $Kit
    if (-not (Test-Path -LiteralPath (Join-Path $src 'www\js\plugins\FH1_Belarusian.js'))) { throw 'Пакет пашкоджаны: няма FH1_Belarusian.js / Package is damaged' }
    $c = CopyFiles $src
    $p = Patch
    if ($Action -eq 'Install') {
        SaveKit
        $s = MakeShortcut
        Log "installed to $Game (files changed: $c, plugins.js patched now: $p, shortcut: $s)"
        Say ''
        Say 'Гатова! Беларуская мова ўсталявана.' 'Done! Belarusian is installed.'
        Say 'Запускайце гульню праз ярлык «Fear & Hunger (беларуская)» на працоўным стале:' 'Start the game with the desktop shortcut:'
        Say 'ён сам верне пераклад, калі Steam абновіць ці праверыць файлы гульні.' 'it restores the translation automatically after Steam updates.'
        Say 'Мова пераключаецца ў «Налады → Мова / Language».' 'Switch language in Options -> "Мова / Language".'
    } else {
        if ($c -or $p) { Log "reapplied (files: $c, plugins.js: $p)" }
        Say 'Пераклад на месцы.' 'Translation is in place.'
    }
    exit 0
}
}

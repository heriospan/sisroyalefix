#Requires -Version 5.1
<#
  Sisters Royale FPS Fix 2.0.2 - PowerShell installer
  Source: https://github.com/heriospan/sisroyalefix

  Run: right-click this file > Run with PowerShell
   or: powershell -ExecutionPolicy Bypass -File .\SistersRoyaleFPSFix-Setup.ps1

  What it does (nothing else):
    1. Finds the game in your Steam libraries (or asks for the folder)
    2. Downloads BepInEx 5 from its official GitHub and the plugin from the
       sisroyalefix GitHub release, and checks both against the SHA256 below
       (or uses those files if you put them next to this script)
    3. Copies them into the game folder and writes the settings file
  It only writes inside the game folder. No registry, no services, no startup entries.

  Options:
    -GameDir "path"   -Limit Auto|Unlimited|<20-1000>   -VSync on|off   -FpsCounter on|off
    -Uninstall   -RemoveBepInEx   -Silent
#>
param(
    [string]$GameDir,
    [string]$Limit,
    [ValidateSet('on', 'off')][string]$VSync,
    [ValidateSet('on', 'off')][string]$FpsCounter,
    [switch]$Uninstall,
    [switch]$RemoveBepInEx,
    [switch]$Silent
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Version    = '2.0.2'
$AppId      = '1133300'
$ExeName    = 'SistersRoyale.exe'
$Guid       = 'yuuta.sistersroyale.truefpsfix'
$PluginDir  = 'SistersRoyaleFpsFix'
$PluginFile = 'SistersRoyaleFpsFix.dll'
$BepVersion = [version]'5.4.23.5'

$Files = @{
    x86    = @{ Name = 'BepInEx_win_x86_5.4.23.5.zip'; Sha = '37651C79E40D6F909572A4F461AC25350BB3EF8FE7FBD29F1AA8791A33B84C82'
                Url = 'https://github.com/BepInEx/BepInEx/releases/download/v5.4.23.5/BepInEx_win_x86_5.4.23.5.zip' }
    x64    = @{ Name = 'BepInEx_win_x64_5.4.23.5.zip'; Sha = '82F9878551030F54657792C0740D9D51A09500EEAE1FBA21106B0C441E6732C4'
                Url = 'https://github.com/BepInEx/BepInEx/releases/download/v5.4.23.5/BepInEx_win_x64_5.4.23.5.zip' }
    plugin = @{ Name = $PluginFile; Sha = '95357E29487147DEA015C64A1E90403B70205604D71E2A019794877DE4A88F56'
                Url = "https://github.com/heriospan/sisroyalefix/releases/download/v$Version/$PluginFile" }
}

$Here = $(if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path })
$LegacyMarkers = @('yuuta.sistersroyale.truefpsfix', 'sr.highfps.true', 'sisroyal.truehighfps.fix')
$BepRootFiles  = @('winhttp.dll', 'doorstop_config.ini', '.doorstop_version', 'changelog.txt')

function Say([string]$m, [string]$c = 'Gray') { Write-Host $m -ForegroundColor $c }

function Done([int]$code) {
    if (-not $Silent) { Write-Host ''; [void](Read-Host 'Press Enter to close') }
    exit $code
}

function Fail([string]$m) { Say ''; Say "ERROR: $m" 'Red'; Done 1 }

function Test-Game([string]$d) { return ($d -and (Test-Path -LiteralPath (Join-Path $d $ExeName))) }

function Get-SteamLibraries {
    $roots = New-Object System.Collections.Generic.List[string]
    $cands = @()
    foreach ($k in @(@('HKCU:\Software\Valve\Steam', 'SteamPath'),
                     @('HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'InstallPath'),
                     @('HKLM:\SOFTWARE\Valve\Steam', 'InstallPath'))) {
        try { $cands += (Get-ItemProperty -Path $k[0] -Name $k[1] -ErrorAction Stop).($k[1]) } catch { }
    }
    $cands += "${env:ProgramFiles(x86)}\Steam", "$env:ProgramFiles\Steam"
    foreach ($c in $cands) {
        if (-not $c) { continue }
        $p = $c.Replace('/', '\').TrimEnd('\')
        if ((Test-Path -LiteralPath $p) -and -not $roots.Contains($p)) { $roots.Add($p) }
    }
    $libs = New-Object System.Collections.Generic.List[string]
    foreach ($r in $roots) {
        if (-not $libs.Contains($r)) { $libs.Add($r) }
        $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
        if (-not (Test-Path -LiteralPath $vdf)) { continue }
        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"(?:path|\d+)"\s+"([^"]+)"')) {
            $p = $m.Groups[1].Value.Replace('\\', '\').TrimEnd('\')
            if ($p -match '[\\/]' -and (Test-Path -LiteralPath $p) -and -not $libs.Contains($p)) { $libs.Add($p) }
        }
    }
    return $libs
}

function Find-Game {
    if (Test-Game $Here) { return $Here }
    foreach ($lib in Get-SteamLibraries) {
        $acf = Join-Path $lib "steamapps\appmanifest_$AppId.acf"
        if (Test-Path -LiteralPath $acf) {
            $m = [regex]::Match((Get-Content -LiteralPath $acf -Raw), '"installdir"\s+"([^"]+)"')
            if ($m.Success) {
                $d = Join-Path $lib ('steamapps\common\' + $m.Groups[1].Value)
                if (Test-Game $d) { return $d }
            }
        }
        $d = Join-Path $lib 'steamapps\common\Sisters Royale'
        if (Test-Game $d) { return $d }
    }
    return $null
}

function Select-GameFolder {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Select the Sisters Royale folder (the one with SistersRoyale.exe)'
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.SelectedPath }
    } catch {
        return (Read-Host 'Path to the Sisters Royale folder')
    }
    return $null
}

function Test-64Bit([string]$exe) {
    $b = [IO.File]::ReadAllBytes($exe)
    $pe = [BitConverter]::ToInt32($b, 0x3C)
    return ([BitConverter]::ToUInt16($b, $pe + 4) -eq 0x8664)
}

function Get-VerifiedFile($f) {
    $local = Join-Path $Here $f.Name
    if (Test-Path -LiteralPath $local) {
        if ((Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash -eq $f.Sha) { Say "Using local file: $($f.Name)"; return $local }
        Say "Local $($f.Name) is a different version, downloading the right one instead." 'Yellow'
    }
    $path = Join-Path $env:TEMP ("srfix_" + $f.Name)
    Say "Downloading $($f.Name)..."
    try { Invoke-WebRequest -Uri $f.Url -OutFile $path -UseBasicParsing }
    catch { Fail "Download failed: $($f.Url)`n$($_.Exception.Message)`nYou can download it yourself and put it next to this script." }
    $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if ($hash -ne $f.Sha) {
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        Fail "$($f.Name) does not match the expected checksum. Not installing it.`nExpected $($f.Sha)`nGot      $hash"
    }
    return $path
}

function Remove-IfExists([string]$p) {
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction Stop }
}

function Get-Settings([string]$game) {
    $s = @{ FrameLimit = 'Auto'; VSync = 'false'; ShowFPS = 'false' }
    $cfg = Join-Path $game "BepInEx\config\$Guid.cfg"
    if (Test-Path -LiteralPath $cfg) {
        foreach ($line in Get-Content -LiteralPath $cfg) {
            if ($line -match '^\s*(FrameLimit|VSync|ShowFPS)\s*=\s*(.*?)\s*$') { $s[$Matches[1]] = $Matches[2] }
        }
    }
    return $s
}

function Write-Settings([string]$game, [string]$limit, [string]$vs, [string]$fps) {
    $path = Join-Path $game "BepInEx\config\$Guid.cfg"
    New-Item -ItemType Directory -Force -Path (Split-Path $path) | Out-Null
    $want = [ordered]@{ FrameLimit = @('Frame Rate', $limit); VSync = @('Frame Rate', $vs); ShowFPS = @('Overlay', $fps) }
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $path) { foreach ($l in [IO.File]::ReadAllLines($path)) { $lines.Add($l) } }
    $done = @{}
    $section = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($t -match '^\[(.+)\]$') { $section = $Matches[1]; continue }
        if ($t -match '^([^#=][^=]*?)\s*=' -and $want.Contains($Matches[1]) -and $want[$Matches[1]][0] -eq $section) {
            $k = $Matches[1]
            $lines[$i] = "$k = " + $want[$k][1]
            $done[$k] = $true
        }
    }
    foreach ($sec in @('Frame Rate', 'Overlay')) {
        $missing = @($want.Keys | Where-Object { $want[$_][0] -eq $sec -and -not $done[$_] })
        if ($missing.Count -eq 0) { continue }
        $idx = -1
        for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq "[$sec]") { $idx = $i; break } }
        if ($idx -lt 0) {
            if ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim()) { $lines.Add('') }
            $lines.Add("[$sec]")
            $idx = $lines.Count - 1
        }
        foreach ($k in $missing) { $idx++; $lines.Insert($idx, "$k = " + $want[$k][1]) }
    }
    [IO.File]::WriteAllText($path, ($lines -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding $false))
}

function Remove-Legacy([string]$game) {
    $plugins = Join-Path $game 'BepInEx\plugins'
    if (-not (Test-Path -LiteralPath $plugins)) { return }
    $ours = [IO.Path]::GetFullPath((Join-Path $plugins "$PluginDir\$PluginFile"))
    foreach ($f in Get-ChildItem -LiteralPath $plugins -Filter *.dll -Recurse -File) {
        if ($f.FullName -ieq $ours) { continue }
        $text = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($f.FullName))
        foreach ($m in $LegacyMarkers) {
            if ($text.Contains($m)) {
                Remove-Item -LiteralPath $f.FullName -Force
                Say ("Removed old FPS fix: " + $f.FullName.Substring($game.Length).TrimStart('\'))
                break
            }
        }
    }
}

function Install-BepInEx([string]$game, [bool]$x64) {
    $dll = Join-Path $game 'BepInEx\core\BepInEx.dll'
    $have = $null
    if (Test-Path -LiteralPath $dll) {
        try { $v = (Get-Item -LiteralPath $dll).VersionInfo; $have = New-Object Version $v.FileMajorPart, $v.FileMinorPart, $v.FileBuildPart, $v.FilePrivatePart }
        catch { $have = [version]'0.0' }
    }
    if ($have -and $have.Major -ge 6) { Fail "BepInEx $have is installed. This fix needs BepInEx 5." }
    $needCore = (-not $have) -or ($have -lt $BepVersion)
    $loader = Test-Path -LiteralPath (Join-Path $game 'winhttp.dll')
    if (-not $needCore -and $loader) { Say "BepInEx $have already installed."; return }

    $zipPath = Get-VerifiedFile $(if ($x64) { $Files.x64 } else { $Files.x86 })
    Say $(if (-not $have) { 'Installing BepInEx...' } elseif ($needCore) { "Updating BepInEx $have -> $BepVersion..." } else { 'Repairing BepInEx loader...' })
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        foreach ($e in $zip.Entries) {
            if (-not $e.Name) { continue }
            $dest = Join-Path $game ($e.FullName.Replace('/', '\'))
            $exists = Test-Path -LiteralPath $dest
            if ($exists -and $e.Name -ieq 'doorstop_config.ini') { continue }
            if ($exists -and -not $needCore -and $e.Name -ine 'winhttp.dll') { continue }
            New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
        }
    } finally { $zip.Dispose() }
    New-Item -ItemType Directory -Force -Path (Join-Path $game 'BepInEx\plugins') | Out-Null
}

function Get-MonitorHz {
    try {
        $r = Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { $_.CurrentRefreshRate -gt 1 } | Select-Object -First 1
        if ($r) { return [int]$r.CurrentRefreshRate }
    } catch { }
    return 60
}

function Ask-YesNo([string]$q, [bool]$default) {
    $d = $(if ($default) { 'Y/n' } else { 'y/N' })
    $a = Read-Host "$q [$d]"
    if (-not $a) { return $default }
    return ($a -match '^[YySs]')
}

function Restart-Elevated {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-GameDir', "`"$game`"")
    if ($Uninstall) { $argList += '-Uninstall'; if ($script:removeBep) { $argList += '-RemoveBepInEx' } }
    else {
        $argList += @('-Limit', $script:limitVal,
                      '-VSync', $(if ($script:vsVal -eq 'true') { 'on' } else { 'off' }),
                      '-FpsCounter', $(if ($script:fpsVal -eq 'true') { 'on' } else { 'off' }))
    }
    Say 'Windows blocked writing to the game folder. Asking for administrator rights...' 'Yellow'
    try { $p = Start-Process powershell.exe -Verb RunAs -ArgumentList $argList -Wait -PassThru; Done $p.ExitCode }
    catch { Fail 'Administrator rights were not granted.' }
}

# ---------------------------------------------------------------- main

Write-Host ''
Say "Sisters Royale FPS Fix $Version" 'Cyan'
Say 'https://github.com/heriospan/sisroyalefix'
Write-Host ''

$game = $GameDir
if (-not $game) { $game = Find-Game }
if (-not (Test-Game $game)) {
    if ($Silent) { Fail 'Sisters Royale not found. Use -GameDir "path".' }
    Say "Couldn't find the game automatically. Pick the game folder." 'Yellow'
    $game = Select-GameFolder
    if (-not (Test-Game $game)) { Fail "$ExeName is not in: $game" }
}
$game = $game.TrimEnd('\')
Say "Game: $game" 'Green'

if (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($ExeName)) -ErrorAction SilentlyContinue) { Fail 'Close Sisters Royale first, then run this again.' }

$installed = Test-Path -LiteralPath (Join-Path $game "BepInEx\plugins\$PluginDir\$PluginFile")
$doUninstall = [bool]$Uninstall
if ($installed -and -not $Silent -and -not $Uninstall -and -not $Limit) {
    $c = Read-Host 'The fix is already installed. [U]pdate / change settings, or [R]emove?'
    if ($c -match '^[Rr]') { $doUninstall = $true }
}

try {
    if ($doUninstall) {
        $script:removeBep = [bool]$RemoveBepInEx
        $plugins = Join-Path $game 'BepInEx\plugins'
        $others = (Test-Path -LiteralPath $plugins) -and @(Get-ChildItem -LiteralPath $plugins -Filter *.dll -Recurse -File |
                  Where-Object { $_.FullName -notlike (Join-Path $plugins "$PluginDir\*") }).Count -gt 0
        if (-not $Silent -and -not $RemoveBepInEx -and -not $others) {
            $script:removeBep = Ask-YesNo 'No other mods found. Remove BepInEx too (game back to stock)?' $false
        }
        Remove-Legacy $game
        Remove-IfExists (Join-Path $plugins $PluginDir)
        Remove-IfExists (Join-Path $game "BepInEx\config\$Guid.cfg")
        Say 'Removed the fix.'
        if ($script:removeBep) {
            foreach ($f in $BepRootFiles) { Remove-IfExists (Join-Path $game $f) }
            Remove-IfExists (Join-Path $game 'BepInEx')
            Say 'Removed BepInEx. The game is back to stock.'
        }
        Say 'Done.' 'Green'
        Done 0
    }

    $cur = Get-Settings $game
    $script:limitVal = $cur.FrameLimit
    $script:vsVal = $cur.VSync
    $script:fpsVal = $cur.ShowFPS
    if ($Limit) { $script:limitVal = $Limit }
    if ($VSync) { $script:vsVal = $(if ($VSync -eq 'on') { 'true' } else { 'false' }) }
    if ($FpsCounter) { $script:fpsVal = $(if ($FpsCounter -eq 'on') { 'true' } else { 'false' }) }

    if (-not $Silent -and -not $Limit) {
        $hz = Get-MonitorHz
        Write-Host ''
        Say 'Frame rate limit (you can change it in game with F9):' 'Cyan'
        Say "  1) Match my monitor ($hz Hz) - recommended"
        Say '  2) Unlimited'
        Say '  3) Custom number'
        Say "  Current: $($script:limitVal)"
        switch (Read-Host 'Choose [1]') {
            '2' { $script:limitVal = 'Unlimited' }
            '3' { $script:limitVal = Read-Host 'FPS (20-1000)' }
            default { $script:limitVal = 'Auto' }
        }
        $script:vsVal = $(if (Ask-YesNo 'VSync? (no tearing, slightly more input lag; leave off with G-Sync/FreeSync)' ($script:vsVal -eq 'true')) { 'true' } else { 'false' })
        $script:fpsVal = $(if (Ask-YesNo 'Show FPS counter?' ($script:fpsVal -eq 'true')) { 'true' } else { 'false' })
    }

    if ($script:limitVal -notmatch '^(?i:auto|unlimited)$') {
        $n = 0
        if (-not [int]::TryParse($script:limitVal, [ref]$n) -or $n -lt 20 -or $n -gt 1000) { Fail 'Frame limit must be Auto, Unlimited or a number between 20 and 1000.' }
    }

    Write-Host ''
    $x64 = Test-64Bit (Join-Path $game $ExeName)
    Say ("Game is " + $(if ($x64) { '64-bit' } else { '32-bit' }))
    Install-BepInEx $game $x64
    Remove-Legacy $game
    $dll = Get-VerifiedFile $Files.plugin
    New-Item -ItemType Directory -Force -Path (Join-Path $game "BepInEx\plugins\$PluginDir") | Out-Null
    Copy-Item -LiteralPath $dll -Destination (Join-Path $game "BepInEx\plugins\$PluginDir\$PluginFile") -Force
    Say "Installed plugin to BepInEx\plugins\$PluginDir"
    Write-Settings $game $script:limitVal $script:vsVal $script:fpsVal
    Say ("Settings: limit $($script:limitVal), VSync " + $(if ($script:vsVal -eq 'true') { 'on' } else { 'off' }) + ', FPS counter ' + $(if ($script:fpsVal -eq 'true') { 'on' } else { 'off' }))
    Write-Host ''
    Say 'Done! Start the game from Steam as usual.' 'Green'
    Say 'In game: F9 settings menu, F10 cycle frame limit, F8 FPS counter.'
    Done 0
}
catch [System.UnauthorizedAccessException] { Restart-Elevated }
catch {
    if ($_.Exception -is [System.UnauthorizedAccessException] -or $_.Exception.InnerException -is [System.UnauthorizedAccessException]) { Restart-Elevated }
    Fail $_.Exception.Message
}

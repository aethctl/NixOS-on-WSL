<#
    NixOS on WSL - one command, start to finish.

        irm https://raw.githubusercontent.com/aethctl/NixOS-on-WSL/main/install.ps1 | iex

    Installs WSL if it is missing, downloads NixOS-WSL, builds this repository's configuration
    for your user, and themes Windows Terminal. Run it again to update an install.

    With options:

        & ([scriptblock]::Create((irm https://raw.githubusercontent.com/aethctl/NixOS-on-WSL/main/install.ps1))) -Name NixOS-dev -Yes

    This file is ASCII on purpose: Windows PowerShell 5.1 reads a saved script as ANSI.
#>
param(
    [string]$Name = 'NixOS',        # the WSL distribution's name
    [string]$User,                  # Linux user (default: your Windows user name)
    [string]$Hostname = 'nixos',
    [string]$Location,              # where its disk lives (default: %LOCALAPPDATA%\WSL\<Name>)
    [string]$WslFile,               # a nixos.wsl you already have
    [string]$Source,                # a local checkout of this repository, instead of GitHub
    [string]$Repo = 'aethctl/NixOS-on-WSL',
    [string]$Ref = 'main',
    [int]$SshPort = 2222,
    [switch]$Yes,                   # take every default and ask nothing
    [switch]$NoSsh,
    [switch]$NoDev,
    [switch]$NoTerminal,            # leave Windows Terminal and fonts alone
    [switch]$NoDefault,             # do not make NixOS Terminal's default profile
    [switch]$KeepAlive              # keep NixOS running in the background after sign-in
)

$self = $PSCommandPath

# Everything runs inside this block, so nothing is left behind in your PowerShell session.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$oldUtf8 = $env:WSL_UTF8
$env:WSL_UTF8 = '1'
$oldEncoding = $null
try { $oldEncoding = [Console]::OutputEncoding; [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
try {

$started = Get-Date
$home_ = $env:USERPROFILE
$data = Join-Path $env:LOCALAPPDATA 'NixOS-on-WSL'
New-Item -ItemType Directory -Force -Path $data, "$data\logs", "$data\cache" | Out-Null
$log = Join-Path $data ("logs\install-{0:yyyyMMdd-HHmmss}.log" -f $started)

# ---------------------------------------------------------------------------------------------
# Look

$installerVersion = '1.1.0'

# Unicode glyphs where the console can draw them: Windows Terminal (WT_SESSION is missing when it is
# only the default terminal, as for an admin PowerShell), VS Code, and Windows 11's console (Cascadia)
$fancy = [bool]$env:WT_SESSION -or $env:TERM_PROGRAM -eq 'vscode' -or
         ($Host.UI.SupportsVirtualTerminal -and [Environment]::OSVersion.Version.Build -ge 22000)
$vt = $fancy -or $Host.UI.SupportsVirtualTerminal
$esc = [char]27
function Paint([string]$code, [string]$text) { if ($vt) { "$esc[${code}m$text$esc[0m" } else { $text } }
function Bright($t) { Paint '1;97' $t }
function Soft($t) { Paint '37' $t }
function Dim($t) { Paint '90' $t }

if ($fancy) {
    $G = @{ ok = [char]0x2713; bad = [char]0x2717; dot = [char]0x00B7; arrow = [char]0x203A; line = [char]0x2500
            full = [char]0x2501; empty = [char]0x2501; spin = @(0x280B,0x2819,0x2839,0x2838,0x283C,0x2834,0x2826,0x2827,0x2807,0x280F | ForEach-Object { [char]$_ }) }
} else {
    $G = @{ ok = '+'; bad = 'x'; dot = '.'; arrow = '>'; line = '-'; full = '#'; empty = '-'; spin = @('|','/','-','\') }
}

function Width { try { [Math]::Max(60, [Console]::WindowWidth) } catch { 100 } }
function Out([string]$text = '') { [Console]::WriteLine($text) }
function Line([string]$text) {
    # rewrite the current console line
    $w = (Width) - 1
    $plain = $text -replace "$esc\[[0-9;]*m", ''
    $pad = [Math]::Max(0, $w - $plain.Length)
    [Console]::Write("`r$text" + (' ' * $pad))
}
function Fit([string]$text, [int]$max) {
    $text = ($text -replace "$esc\[[0-9;]*m", '' -replace '\s+', ' ').Trim()
    if ($text.Length -le $max) { return $text }
    if ($max -le 1) { return '' }
    $text.Substring(0, $max - 1) + [char]0x2026
}

$ui = @{ title = ''; spin = 0 }
function Begin-Step([string]$title) {
    $ui.title = $title
    Line ("  " + (Dim $G.spin[0]) + "  " + (Soft $title))
    Add-Content -Path $log -Value "== $title"
}
function Tick-Step([string]$detail = '') {
    $ui.spin = ($ui.spin + 1) % $G.spin.Count
    $room = (Width) - $ui.title.Length - 10
    $tail = if ($detail -and $room -gt 8) { '  ' + (Dim (Fit $detail $room)) } else { '' }
    Line ("  " + (Bright $G.spin[$ui.spin]) + "  " + (Soft $ui.title) + $tail)
}
function End-Step([string]$detail = '') {
    $tail = if ($detail) { '  ' + (Dim $detail) } else { '' }
    Line ("  " + (Bright $G.ok) + "  " + (Bright $ui.title) + $tail)
    Out
}
function Skip-Step([string]$title, [string]$why) {
    Out ("  " + (Dim $G.dot) + "  " + (Dim $title) + "  " + (Dim $why))
}
function Fail([string]$message, [string[]]$tail) {
    Line ("  " + (Paint '1;37' $G.bad) + "  " + (Bright $ui.title))
    Out
    throw [Exception]::new("NOWSL::$message`n" + ($tail -join "`n"))
}

function Info([int]$room) {
    # what fastfetch would say about this PC, as far as setting up NixOS goes
    $os = try { Get-CimInstance Win32_OperatingSystem } catch { $null }
    $cs = try { Get-CimInstance Win32_ComputerSystem } catch { $null }
    $cpu = try { Get-CimInstance Win32_Processor | Select-Object -First 1 } catch { $null }
    $gpu = try { @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Basic|Remote|Virtual|Parsec|Meta|Indirect' } |
                   ForEach-Object { $_.Name.Trim() }) -join ', ' } catch { '' }
    $v = Wsl @('--version')
    $rows = [ordered]@{}
    $rows['version'] = "installer $installerVersion"
    if ($os) { $rows['windows'] = ($os.Caption -replace '^Microsoft\s+', '') + " $($G.dot) build $($os.BuildNumber)" }
    $rows['wsl'] = if ($v.Code -eq 0 -and $v.Out -match '(\d+\.\d+\.\d+)') { $Matches[1] + $(if ($v.Out -match 'Kernel version:\s*(\S+)') { " $($G.dot) kernel $($Matches[1])" }) } else { 'not installed yet' }
    if ($cpu) { $rows['cpu'] = ($cpu.Name -replace '\((R|TM)\)', '' -replace '\s+', ' ').Trim() + " ($($cpu.NumberOfLogicalProcessors) threads)" }
    if ($gpu) { $rows['gpu'] = $gpu }
    if ($os) {
        $total = $os.TotalVisibleMemorySize / 1MB; $used = $total - $os.FreePhysicalMemory / 1MB
        $rows['memory'] = '{0:N1} GiB / {1:N1} GiB ({2}%)' -f $used, $total, [int](100 * $used / $total)
    }
    try {
        $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($(if ($Location) { $Location } else { $env:LOCALAPPDATA })))
        $rows['disk'] = '{0} {1:N0} GiB free of {2:N0} GiB' -f $drive.Name.TrimEnd('\'), ($drive.AvailableFreeSpace / 1GB), ($drive.TotalSize / 1GB)
    } catch { }
    if ($cs) {
        $rows['virt'] = if ($cs.HypervisorPresent) { 'hypervisor running' }
                        elseif ($cpu -and $cpu.VirtualizationFirmwareEnabled) { 'on in firmware' } else { 'off in firmware (needed for WSL 2)' }
    }
    $rows['shell'] = "PowerShell $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"

    $title = 'NixOS on WSL Installer'
    $lines = @((Bright $title), (Dim "github.com/$Repo"), (Dim ([string]$G.line * $title.Length)))
    foreach ($k in $rows.Keys) { $lines += (Dim $k.PadRight(9)) + (Soft (Fit $rows[$k] ($room - 9))) }
    $lines += ''
    # fastfetch's colour row, in the theme's greys
    $lines += (@(236, 239, 242, 245, 248, 251, 254, 15 | ForEach-Object { if ($vt) { "$esc[38;5;${_}m$([char]0x25CF)$esc[0m" } else { 'o' } }) -join ' ')
    $lines
}

function Banner {
    $beside = (Width) -ge 96
    $text = @(Info $(if ($beside) { (Width) - 52 } else { (Width) - 4 }))
    Out
    if (-not $fancy) {
        foreach ($l in @('    \\  \\ //', '   ==\\__\\/ //', '     //   \\//', '  ==//     //==', '   //\\___//', '  // /\\  \\==', '    // \\  \\')) { Out "  $l" }
        Out; foreach ($t in $text) { Out "  $t" }; Out
        return
    }
    # fastfetch's NixOS logo. Kept ASCII here (PowerShell 5.1 reads saved scripts as ANSI): letters stand
    # for the block characters and a digit names the lambda that follows, each lambda in one of two tones.
    $logo = @(
        '1           1qooo       2qoooo    ooop',
        '           1J###L       2J###L  F###T',
        '            1J###L       2J###LF###T',
        '             1J###L       2J######T',
        '      1F#################L 2J####T     3FL',
        '     1F###################L 2J###L    3F##L',
        '            5oooop           2J###L  3F###T',
        '           5F###T             2J##T 3F###T',
        '          5F###T               2JT 3F###T',
        ' 5F###########T                  3F##########L',
        ' 5J##########T                  3F###########T',
        '       5F###T 6FL               3F###T',
        '      5F###T 6F##L             3F###T',
        '     5F###T  6J###L           3b^^^^',
        '     5J##T    6J###L 4J##################T',
        '      5JT     6F####L 4J################T',
        '            6F######L         4J###L',
        '           6F###TJ###L         4J###L',
        '          6F###T  J###L         4J###L',
        '          6b^^^    ^^^^d         4^^^d'
    )
    $glyph = @{ '^' = 0x2580; 'o' = 0x2584; '#' = 0x2588; 'p' = 0x2596; 'q' = 0x2597; 'd' = 0x2598
                'L' = 0x2599; 'T' = 0x259B; 'J' = 0x259C; 'b' = 0x259D; 'F' = 0x259F }
    $tone = @{ '1' = '97'; '3' = '97'; '6' = '97'; '2' = '90'; '4' = '90'; '5' = '90' }
    $top = [Math]::Max(0, [int][Math]::Floor(($logo.Count - $text.Count) / 2))
    for ($i = 0; $i -lt $logo.Count; $i++) {
        $sb = New-Object Text.StringBuilder
        $width = 0
        foreach ($ch in $logo[$i].ToCharArray()) {
            $c = [string]$ch
            if ($tone.ContainsKey($c)) { if ($vt) { [void]$sb.Append("$esc[$($tone[$c])m") } }
            elseif ($glyph.ContainsKey($c)) { [void]$sb.Append([char]$glyph[$c]); $width++ }
            else { [void]$sb.Append($c); $width++ }
        }
        if ($vt) { [void]$sb.Append("$esc[0m") }
        $line = '  ' + $sb.ToString()
        if ($beside -and $i -ge $top -and $i -lt $top + $text.Count) { $line += (' ' * (48 - $width)) + $text[$i - $top] }
        Out $line
    }
    Out
    if (-not $beside) { foreach ($t in $text) { Out "  $t" }; Out }
}

function Ask([string]$label, [string]$default, [scriptblock]$valid) {
    while ($true) {
        $hint = if ($default) { ' ' + (Dim "($default)") } else { '' }
        [Console]::Write("  " + (Bright $G.arrow) + "  " + (Soft $label) + $hint + "  ")
        $a = [Console]::ReadLine()
        if ($null -eq $a) { $a = '' }
        $a = $a.Trim()
        if (-not $a) { $a = $default }
        if (-not $valid -or (& $valid $a)) { return $a }
        Out ("     " + (Dim "That will not work here; try again."))
    }
}
function Confirm([string]$label, [bool]$default = $true) {
    if ($Yes) { return $default }
    $d = if ($default) { 'Y/n' } else { 'y/N' }
    $a = Ask $label $d { param($x) $x -match '^(y|yes|n|no|Y/n|y/N)$' }
    if ($a -eq $d) { return $default }
    return $a -match '^y'
}

# ---------------------------------------------------------------------------------------------
# Windows helpers

function Native([string]$file, [string[]]$arguments) {
    # run a program, return its output and exit code without PowerShell turning stderr into errors
    if (-not (Get-Command $file -ErrorAction SilentlyContinue)) { return [pscustomobject]@{ Out = ''; Code = -1 } }
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & $file @arguments 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $eap }
    Add-Content -Path $log -Value ("$ $file $($arguments -join ' ')`n" + ($out -join "`n") + "`n(exit $code)")
    [pscustomobject]@{ Out = (($out -join "`n") -replace "`0", ''); Code = $code }
}

function Wsl([string[]]$arguments) { Native 'wsl.exe' $arguments }

function Distros {
    $r = Wsl @('--list', '--quiet')
    if ($r.Code -ne 0) { return @() }
    @($r.Out -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function LinuxPath([string]$path) {
    $full = [IO.Path]::GetFullPath($path)
    '/mnt/' + $full.Substring(0, 1).ToLower() + ($full.Substring(2) -replace '\\', '/')
}

function Download([string]$url, [string]$dest) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'NixOS-on-WSL'
    $res = $req.GetResponse()
    $total = $res.ContentLength
    $in = $res.GetResponseStream()
    $out = [IO.File]::Create("$dest.part")
    try {
        $buf = New-Object byte[] (1MB)
        $done = 0L; $clock = [Diagnostics.Stopwatch]::StartNew(); $shown = -1000
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $out.Write($buf, 0, $n); $done += $n
            if ($clock.ElapsedMilliseconds - $shown -ge 120) {
                $shown = $clock.ElapsedMilliseconds
                $mb = [Math]::Round($done / 1MB)
                $rate = [Math]::Round(($done / 1MB) / [Math]::Max(0.1, $clock.Elapsed.TotalSeconds), 1)
                if ($total -gt 0) {
                    $bar = 24; $fill = [int]($bar * $done / $total)
                    $meter = (Bright ([string]$G.full * $fill)) + (Dim ([string]$G.empty * ($bar - $fill)))
                    $pct = [int](100 * $done / $total)
                    $ui.spin = ($ui.spin + 1) % $G.spin.Count
                    Line ("  " + (Bright $G.spin[$ui.spin]) + "  " + (Soft $ui.title) + "  " + $meter + "  " +
                          (Soft "$pct%") + "  " + (Dim "$mb / $([Math]::Round($total / 1MB)) MB  $rate MB/s"))
                } else { Tick-Step "$mb MB  $rate MB/s" }
            }
        }
    } finally { $out.Close(); $in.Close(); $res.Close() }
    Move-Item -Force "$dest.part" $dest
}

function Run-Live([string]$file, [string]$arguments) {
    # run a long command, showing its latest output line beside the spinner; "::step" lines rename the step
    $outFile = "$log.out"; $errFile = "$log.err"
    Set-Content -Path $outFile -Value $null; Set-Content -Path $errFile -Value $null
    $p = Start-Process -FilePath $file -ArgumentList $arguments -NoNewWindow -PassThru `
         -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $null = $p.Handle  # keeps the exit code readable
    $pos = 0L; $first = $true; $partial = ''; $last = ''; $lines = New-Object Collections.Generic.List[string]
    $read = {
        $fs = $null
        try { $fs = [IO.File]::Open($outFile, 'Open', 'Read', 'ReadWrite') } catch { return }
        try {
            if ($fs.Length -gt $pos) {
                $fs.Seek($pos, 'Begin') | Out-Null
                $bytes = New-Object byte[] ($fs.Length - $pos)
                $got = $fs.Read($bytes, 0, $bytes.Length); $pos = $pos + $got
                $text = $partial + [Text.Encoding]::UTF8.GetString($bytes, 0, $got)
                $parts = $text -split "`r?`n"
                $partial = $parts[-1]
                $complete = if ($parts.Count -gt 1) { $parts[0..($parts.Count - 2)] } else { @() }
                foreach ($l in $complete) {
                    $lines.Add($l)
                    if ($l -like '::step *') {
                        if (-not $first) { End-Step }; $first = $false
                        Begin-Step $l.Substring(7)
                    } elseif ($l -notlike '::*' -and $l.Trim()) { $last = $l }
                }
            }
        } finally { $fs.Close() }
    }
    while (-not $p.HasExited) {
        . $read
        Tick-Step $last
        Start-Sleep -Milliseconds 120
    }
    $p.WaitForExit()
    . $read
    if ($partial) { $lines.Add($partial) }
    $err = Get-Content $errFile -ErrorAction SilentlyContinue
    Add-Content -Path $log -Value ($lines + $err)
    Remove-Item $outFile, $errFile -ErrorAction SilentlyContinue
    [pscustomobject]@{ Code = $p.ExitCode; Lines = $lines; Err = $err }
}

function NixString([string]$s) { '"' + ($s -replace '\\', '\\' -replace '"', '\"' -replace '\$\{', '\${') + '"' }

# ---------------------------------------------------------------------------------------------
# 1. Windows and WSL

Banner

$build = [Environment]::OSVersion.Version.Build
$arm = $env:PROCESSOR_ARCHITECTURE -eq 'ARM64'
$asset = if ($arm) { 'nixos.aarch64.wsl' } else { 'nixos.wsl' }
$platform = if ($arm) { 'aarch64-linux' } else { 'x86_64-linux' }

Begin-Step 'Checking Windows'
if ($build -lt 19041) { Fail "WSL 2 needs Windows 10 version 2004 (build 19041) or newer; this is build $build." }
$v = Wsl @('--version')
$wslVersion = if ($v.Code -eq 0 -and $v.Out -match '(\d+\.\d+\.\d+)') { [version]$Matches[1] } else { $null }
# WSL 2 runs on the Virtual Machine Platform, whose service is vmcompute. The WSL app can be
# installed without it (from the Store), and then every distribution fails to start.
$vmp = [bool](Get-Service vmcompute -ErrorAction SilentlyContinue)

if (-not $wslVersion -or -not $vmp) {
    End-Step ("build $build, " + $(if (-not $wslVersion) { 'WSL not installed' } else { 'Virtual Machine Platform off' }))
    Begin-Step $(if (-not $wslVersion) { 'Installing WSL' } else { 'Turning on the Virtual Machine Platform' })
    Tick-Step 'Windows will ask for permission'
    $elevated = 'wsl.exe --install --no-distribution; dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart'
    try { Start-Process powershell.exe -ArgumentList "-NoProfile -WindowStyle Hidden -Command `"$elevated`"" -Verb RunAs -Wait }
    catch { Fail 'WSL needs your permission to install. Run the command again and choose Yes.' }
    $v = Wsl @('--version')
    $vmp = [bool](Get-Service vmcompute -ErrorAction SilentlyContinue)
    if ($v.Code -eq 0 -and $v.Out -match '(\d+\.\d+\.\d+)' -and $vmp) {
        $wslVersion = [version]$Matches[1]
        End-Step "WSL $wslVersion"
    } else {
        # the Virtual Machine Platform turns on at the next start
        $again = if ($self) { "& '$self'" } else { "irm https://raw.githubusercontent.com/$Repo/$Ref/install.ps1 | iex" }
        $runOnce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
        if (-not (Test-Path $runOnce)) { New-Item -Path $runOnce -Force | Out-Null }  # absent on a fresh profile
        Set-ItemProperty -Path $runOnce -Name 'NixOS-on-WSL' `
            -Value "powershell.exe -NoExit -ExecutionPolicy Bypass -Command `"$again`""
        End-Step 'restart needed'
        Out
        Out ("  " + (Bright 'Restart Windows to finish installing WSL.'))
        Out ("  " + (Soft 'Setup carries on by itself after you sign in again.'))
        Out
        if (Confirm 'Restart now?' $false) { Restart-Computer }
        return
    }
} else {
    if ($wslVersion -lt [version]'2.4.4') {
        Tick-Step "updating WSL $wslVersion"
        Wsl @('--update') | Out-Null
        $v = Wsl @('--version')
        if ($v.Out -match '(\d+\.\d+\.\d+)') { $wslVersion = [version]$Matches[1] }
    }
    End-Step "build $build $($G.dot) WSL $wslVersion"
}

# ---------------------------------------------------------------------------------------------
# 2. What to set up

if ($Name -notmatch '^[A-Za-z0-9._-]+$') { throw "NOWSL::'$Name' is not a WSL distribution name (letters, digits, . _ -)." }
$mode = 'install'
if ((Distros) -contains $Name) {
    Out
    Out ("  " + (Bright $Name) + (Soft ' is already installed.'))
    if ($Yes -or (Confirm "Update it with the latest configuration?" $true)) { $mode = 'update' }
    else { Out ("  " + (Dim "Nothing changed. To install beside it:  -Name NixOS-2")); return }
}

$userDefault = ($env:USERNAME.ToLower() -replace '[^a-z0-9_-]', '')
if ($userDefault -notmatch '^[a-z_]') { $userDefault = 'nixos' }
if (-not $User) { $User = $userDefault }
$gitExe = Get-Command git.exe -ErrorAction SilentlyContinue
$gitName = if ($gitExe) { (Native 'git.exe' @('config', '--global', 'user.name')).Out.Trim() } else { '' }
$gitEmail = if ($gitExe) { (Native 'git.exe' @('config', '--global', 'user.email')).Out.Trim() } else { '' }
$ssh = -not $NoSsh; $dev = -not $NoDev; $terminal = -not $NoTerminal; $keep = [bool]$KeepAlive
if (-not $Location) { $Location = Join-Path $env:LOCALAPPDATA "WSL\$Name" }

$okUser = { param($x) $x -match '^[a-z_][a-z0-9_-]{0,31}$' -and $x -ne 'root' }
$okHost = { param($x) $x -match '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$' }
$okAny = { param($x) $true }
$okYesNo = { param($x) $x -match '^(y|yes|n|no)$' }

$existingLocal = $null
if ($mode -eq 'update') {
    $r = Wsl @('-d', $Name, '-u', 'root', '--exec', '/bin/sh', '-c', 'cat /etc/nixos/local.nix 2>/dev/null')
    if ($r.Code -eq 0 -and $r.Out -match 'user\s*=') { $existingLocal = $r.Out }
}

if (-not $existingLocal -and -not $Yes) {
    Out
    Out ("  " + (Soft 'A few questions; Enter keeps the suggestion.'))
    Out
    $User = Ask 'Linux user name' $User $okUser
    $Hostname = Ask 'Hostname' $Hostname $okHost
    $gitName = Ask 'Name for git commits' $gitName $okAny
    $gitEmail = Ask 'Email for git commits' $gitEmail $okAny
}

# keys from Windows: who may SSH in, and which key signs commits
$sshDir = Join-Path $home_ '.ssh'
$pubKeys = @()
if (Test-Path $sshDir) {
    $pubKeys = @(Get-ChildItem $sshDir -Filter '*.pub' | ForEach-Object { (Get-Content $_.FullName -Raw).Trim() } |
                 Where-Object { $_ -match '^(ssh-|ecdsa-|sk-)' })
}
if (-not $existingLocal -and $ssh -and -not $pubKeys -and -not $Yes -and (Get-Command ssh-keygen.exe -ErrorAction SilentlyContinue)) {
    Out
    Out ("  " + (Soft 'You have no SSH key in ') + (Bright "$sshDir") + (Soft ' yet.'))
    if (Confirm 'Create one now? You choose its passphrase.' $true) {
        New-Item -ItemType Directory -Force -Path $sshDir | Out-Null
        & ssh-keygen.exe -t ed25519 -f (Join-Path $sshDir 'id_ed25519') -C "$User@windows"
        $pubKeys = @((Get-Content (Join-Path $sshDir 'id_ed25519.pub') -Raw).Trim())
    }
}
$signingKey = $null
$agent = Get-Service ssh-agent -ErrorAction SilentlyContinue
if ($agent -and $agent.Status -eq 'Running') {
    $held = @((Native "$env:WINDIR\System32\OpenSSH\ssh-add.exe" @('-L')).Out -split "`r?`n" | Where-Object { $_ -match '^(ssh-|ecdsa-|sk-)' })
    $signingKey = ($held | Where-Object { $_ -like 'ssh-ed25519 *' } | Select-Object -First 1)
    if (-not $signingKey) { $signingKey = $held | Select-Object -First 1 }
    if ($signingKey) { $signingKey = $signingKey.Trim() }
}

# a summary, then go
$fontInstalled = [bool](@('HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts') |
    ForEach-Object { Get-ItemProperty $_ -ErrorAction SilentlyContinue } | ForEach-Object { $_.PSObject.Properties.Name } |
    Where-Object { $_ -like 'JetBrainsMono Nerd Font*' } | Select-Object -First 1)
$wtDir = @(Get-ChildItem "$env:LOCALAPPDATA\Packages" -Directory -Filter 'Microsoft.WindowsTerminal*' -ErrorAction SilentlyContinue) +
         @(Get-Item "$env:LOCALAPPDATA\Microsoft\Windows Terminal" -ErrorAction SilentlyContinue) | Select-Object -First 1
if (-not $wtDir -and -not (Get-Command wt.exe -ErrorAction SilentlyContinue)) { $terminal = $false }

function Summary {
    Out
    $rows = [ordered]@{}
    $rows['distro'] = "$Name  " + (Dim $Location)
    if ($existingLocal) {
        $rows['settings'] = 'kept from /etc/nixos/local.nix'
    } else {
        $rows['user'] = $User
        $rows['hostname'] = $Hostname
        $rows['git'] = if ($gitName -or $gitEmail) { "$gitName <$gitEmail>" } else { Dim 'not set' }
        $rows['ssh'] = if ($ssh) { "ssh $Hostname  " + (Dim "port $SshPort, $($pubKeys.Count) Windows key(s)") } else { Dim 'off' }
        $rows['signing'] = if ($signingKey) { 'every commit, with the Windows ssh-agent key' } else { Dim 'off (no key in the Windows ssh-agent)' }
        $rows['dev tools'] = if ($dev) { 'direnv, podman, distrobox, act, gh' } else { Dim 'off' }
    }
    $rows['terminal'] = if ($terminal) { 'Windows Terminal profile' + $(if (-not $NoDefault) { ', as default' }) + $(if (-not $fontInstalled) { ' + Nerd Font' }) } else { Dim 'left alone' }
    $rows['background'] = if ($keep) { 'keep running after sign-in' } else { Dim 'starts when opened' }
    foreach ($k in $rows.Keys) { Out ("    " + (Dim $k.PadRight(11)) + (Soft $rows[$k])) }
    Out
}

if ($mode -eq 'install' -or -not $existingLocal) {
    while ($true) {
        Summary
        if ($Yes) { break }
        $a = Ask ((Bright 'Enter') + (Soft ' to start, ') + (Bright 'e') + (Soft ' to change, ') + (Bright 'q') + (Soft ' to quit')) '' $okAny
        if ($a -match '^q') { Out ("  " + (Dim 'Nothing changed.')); return }
        if ($a -match '^e') {
            Out
            $User = Ask 'Linux user name' $User $okUser
            $Hostname = Ask 'Hostname' $Hostname $okHost
            $gitName = Ask 'Name for git commits' $gitName $okAny
            $gitEmail = Ask 'Email for git commits' $gitEmail $okAny
            $ssh = (Ask 'SSH server (y/n)' $(if ($ssh) { 'y' } else { 'n' }) $okYesNo) -match '^y'
            $dev = (Ask 'Dev tools (y/n)' $(if ($dev) { 'y' } else { 'n' }) $okYesNo) -match '^y'
            $terminal = (Ask 'Theme Windows Terminal (y/n)' $(if ($terminal) { 'y' } else { 'n' }) $okYesNo) -match '^y'
            $keep = (Ask 'Keep running in the background (y/n)' $(if ($keep) { 'y' } else { 'n' }) $okYesNo) -match '^y'
            continue
        }
        break
    }
} else { Summary }

# ---------------------------------------------------------------------------------------------
# 3. NixOS

$stage = Join-Path $env:TEMP ("nixos-on-wsl-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $stage | Out-Null

try {
    Begin-Step 'Fetching the configuration'
    if ($Source) {
        $src = (Resolve-Path $Source).Path
        Get-ChildItem $src -Force | Where-Object { $_.Name -notin '.git', 'local.nix', 'result' } |
            Copy-Item -Destination $stage -Recurse -Force
        End-Step (Dim $src)
    } else {
        $tgz = Join-Path $stage 'repo.tar.gz'
        Download "https://github.com/$Repo/archive/$Ref.tar.gz" $tgz
        $r = Native 'tar.exe' @('-xzf', $tgz, '-C', $stage, '--strip-components=1')
        Remove-Item $tgz
        if ($r.Code -ne 0) { Fail 'Could not unpack the configuration.' @($r.Out) }
        End-Step "$Repo@$Ref"
    }

    if ($mode -eq 'install') {
        if ($WslFile) {
            $image = (Resolve-Path $WslFile).Path
            Begin-Step 'Using NixOS-WSL'; End-Step $image
        } else {
            Begin-Step 'Downloading NixOS-WSL'
            $rel = Invoke-RestMethod 'https://api.github.com/repos/nix-community/NixOS-WSL/releases/latest' -Headers @{ 'User-Agent' = 'NixOS-on-WSL' }
            $dir = Join-Path $data "cache\$($rel.tag_name)"
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            $image = Join-Path $dir $asset
            $sumAsset = $rel.assets | Where-Object { $_.name -eq "$asset.sha256" }
            $want = if ($sumAsset) { ((Invoke-RestMethod $sumAsset.browser_download_url -Headers @{ 'User-Agent' = 'NixOS-on-WSL' }) -split '\s+')[0].ToLower() } else { $null }
            $have = if (Test-Path $image) { (Get-FileHash $image -Algorithm SHA256).Hash.ToLower() } else { $null }
            if (-not $have -or ($want -and $have -ne $want)) {
                $url = ($rel.assets | Where-Object { $_.name -eq $asset }).browser_download_url
                Download $url $image
                Tick-Step 'checking'
                $have = (Get-FileHash $image -Algorithm SHA256).Hash.ToLower()
                if ($want -and $have -ne $want) { Remove-Item $image; Fail "The download is damaged (SHA-256 mismatch); run the installer again." }
            }
            End-Step "$($rel.tag_name)  $([Math]::Round((Get-Item $image).Length / 1MB)) MB, verified"
        }

        Begin-Step "Installing $Name"
        $r = Wsl @('--install', '--from-file', $image, '--name', $Name, '--location', $Location, '--no-launch')
        if ($r.Code -ne 0) {
            Tick-Step 'importing'
            New-Item -ItemType Directory -Force -Path $Location | Out-Null
            $r = Wsl @('--import', $Name, $Location, $image, '--version', '2')
            if ($r.Code -ne 0) {
                $hint = if ($r.Out -match 'HYPERV_NOT_INSTALLED|virtuali[sz]ation') {
                    'Turn on SVM (AMD) or VT-x (Intel) in your firmware settings, then run the command again.'
                } elseif ($r.Out -match 'HCS_E_SERVICE_NOT_AVAILABLE|required feature') {
                    'The Virtual Machine Platform is off. Restart Windows and run the command again.'
                } else { "WSL said:" }
                Fail "WSL could not install $Name." (@($hint) + @($r.Out -split "`n" | Where-Object { $_ -notmatch '^(Installing:|If this error)' }))
            }
        }
        Tick-Step 'first start'
        $r = Wsl @('-d', $Name, '-u', 'root', '--exec', '/bin/sh', '-c', 'true')
        if ($r.Code -ne 0) { Fail "$Name does not start." @($r.Out) }
        End-Step $Location
    }

    # local.nix: what makes this machine yours
    $lsrc = LinuxPath $stage
    $boot = "PATH=/run/current-system/sw/bin; tr -d '\r' < '$lsrc/scripts/bootstrap.sh' > /tmp/nixos-on-wsl.sh; sh /tmp/nixos-on-wsl.sh"
    if ($existingLocal) {
        [IO.File]::WriteAllText((Join-Path $stage 'local.nix'), ($existingLocal -replace "`r", ''))
    } else {
        $stateVersion = (Wsl @('-d', $Name, '-u', 'root', '--exec', '/bin/sh', '-c', "$boot state-version")).Out.Trim()
        if ($stateVersion -notmatch '^\d\d\.\d\d$') { $stateVersion = '26.05' }
        $nl = "`n"
        $keys = ($pubKeys | ForEach-Object { "    " + (NixString $_) }) -join $nl
        $text = "# Written by install.ps1 on $(Get-Date -Format 'yyyy-MM-dd'). Yours to edit; then run ``rebuild``.$nl" +
                "# Every setting and its default: settings.nix$nl{$nl" +
                "  user = $(NixString $User);$nl" +
                "  hostname = $(NixString $Hostname);$nl" +
                "  stateVersion = $(NixString $stateVersion);$nl" +
                "  platform = $(NixString $platform);$nl$nl" +
                "  git = {$nl    name = $(if ($gitName) { NixString $gitName } else { 'null' });$nl" +
                "    email = $(if ($gitEmail) { NixString $gitEmail } else { 'null' });$nl  };$nl$nl" +
                "  sshKeys = [$nl$keys$nl  ];$nl" +
                "  signingKey = $(if ($signingKey) { NixString $signingKey } else { 'null' });$nl$nl" +
                "  ssh = {$nl    enable = $($ssh.ToString().ToLower());$nl    port = $SshPort;$nl  };$nl" +
                "  dev = $($dev.ToString().ToLower());$nl$nl" +
                "  packages = [ ];$nl}$nl"
        [IO.File]::WriteAllText((Join-Path $stage 'local.nix'), $text)
    }
    if ($existingLocal -and $existingLocal -match 'hostname\s*=\s*"([^"]+)"') { $Hostname = $Matches[1] }
    if ($existingLocal -and $existingLocal -match 'user\s*=\s*"([^"]+)"') { $User = $Matches[1] }

    Begin-Step 'Building NixOS'
    $repoUrl = "https://github.com/$Repo.git"
    $r = Run-Live 'wsl.exe' "-d $Name -u root --exec /bin/sh -c `"$boot $mode '$lsrc' $Hostname $repoUrl $Ref`""
    if ($r.Code -ne 0 -or -not ($r.Lines -contains '::done')) {
        $why = ($r.Lines | Where-Object { $_ -like '::error *' } | Select-Object -Last 1)
        $why = if ($why) { $why.Substring(8) } else { 'The build stopped.' }
        Fail $why (@($r.Lines | Where-Object { $_ -notlike '::*' } | Select-Object -Last 12) + @($r.Err | Select-Object -Last 4))
    }
    End-Step

    if ($mode -eq 'install') {
        # The new system starts with the next boot; the user and wsl.conf come with it.
        Begin-Step 'Starting the new system'
        Wsl @('--terminate', $Name) | Out-Null
        Wsl @('-d', $Name, '-u', 'root', '--exec', '/bin/sh', '-c', 'true') | Out-Null
        Wsl @('--terminate', $Name) | Out-Null
        Wsl @('--manage', $Name, '--set-sparse', 'true') | Out-Null  # disk space goes back to Windows
        $who = (Wsl @('-d', $Name, '--exec', '/run/current-system/sw/bin/id', '-un')).Out.Trim()
        if ($who -ne $User) { Fail "NixOS started as '$who' instead of '$User'." }
        End-Step "signed in as $who"
    }
} catch {
    Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
    throw
}
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue

# ---------------------------------------------------------------------------------------------
# 4. Windows around it

if ($terminal) {
    if (-not $fontInstalled) {
        Begin-Step 'Installing JetBrainsMono Nerd Font'
        $tmp = Join-Path $env:TEMP 'nixos-on-wsl-font'
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        Download 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz' "$tmp\font.tar.xz"
        $faces = 'Regular', 'Medium', 'Bold', 'Italic', 'BoldItalic'
        $files = $faces | ForEach-Object { "JetBrainsMonoNerdFont-$_.ttf" }
        Native 'tar.exe' (@('-xf', "$tmp\font.tar.xz", '-C', $tmp) + $files) | Out-Null
        $fonts = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
        New-Item -ItemType Directory -Force -Path $fonts | Out-Null
        $reg = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
        if (-not (Test-Path $reg)) { New-Item -Path $reg -Force | Out-Null }
        foreach ($f in $faces) {
            $file = "JetBrainsMonoNerdFont-$f.ttf"
            # a font Windows already has open cannot be replaced, and need not be
            if (-not (Test-Path (Join-Path $fonts $file))) { Copy-Item "$tmp\$file" $fonts }
            $label = if ($f -eq 'BoldItalic') { 'Bold Italic' } else { $f }
            Set-ItemProperty -Path $reg -Name "JetBrainsMono Nerd Font $label (TrueType)" -Value (Join-Path $fonts $file)
        }
        Remove-Item -Recurse -Force $tmp
        $fontInstalled = $true
        End-Step 'for this user'
    }

    Begin-Step 'Theming Windows Terminal'
    # WSL writes a profile fragment for the distribution; ours themes it without touching your settings.
    $frags = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\Fragments'
    $guid = $null
    foreach ($f in Get-ChildItem (Join-Path $frags 'Microsoft.WSL') -Filter '*.json' -ErrorAction SilentlyContinue) {
        $p = (Get-Content $f.FullName -Raw | ConvertFrom-Json).profiles | Where-Object { $_.name -eq $Name -and $_.guid }
        if ($p) { $guid = $p.guid; break }
    }
    $look = [ordered]@{
        colorScheme = 'NixOS Mono'; cursorShape = 'bar'; opacity = 85; useAcrylic = $true
        padding = '18, 14, 18, 14'; scrollbarState = 'hidden'; startingDirectory = '~'; tabTitle = $Hostname
        font = [ordered]@{ face = 'JetBrainsMono Nerd Font'; size = 11; cellHeight = '1.3' }
    }
    if ($guid) {
        $profile_ = [ordered]@{ updates = $guid }
    } else {
        $md5 = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes("NixOS-on-WSL/$Name"))
        $guid = '{' + ([Guid]::new($md5)).ToString() + '}'
        $profile_ = [ordered]@{ guid = $guid; name = $Name; commandline = "wsl.exe -d $Name --cd ~" }
    }
    foreach ($k in $look.Keys) { $profile_[$k] = $look[$k] }
    $scheme = [ordered]@{
        name = 'NixOS Mono'; background = '#09090B'; foreground = '#D4D4D8'; cursorColor = '#FAFAFA'; selectionBackground = '#3F3F46'
        black = '#18181B'; red = '#A1A1AA'; green = '#D4D4D8'; yellow = '#BDBDC4'; blue = '#8E8E96'; purple = '#B4B4BB'; cyan = '#C8C8CE'; white = '#D4D4D8'
        brightBlack = '#52525B'; brightRed = '#E4E4E7'; brightGreen = '#F4F4F5'; brightYellow = '#ECECEF'; brightBlue = '#C4C4CC'
        brightPurple = '#DADADF'; brightCyan = '#E8E8EC'; brightWhite = '#FFFFFF'
    }
    $mine = Join-Path $frags 'NixOS-on-WSL'
    New-Item -ItemType Directory -Force -Path $mine | Out-Null
    $json = [ordered]@{ profiles = @($profile_); schemes = @($scheme) } | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText((Join-Path $mine "$Name.json"), $json)

    $detail = 'NixOS Mono'
    if (-not $NoDefault) {
        $settings = @(Get-ChildItem "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal*\LocalState\settings.json", "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json" -ErrorAction SilentlyContinue)
        foreach ($s in $settings) {
            $text = [IO.File]::ReadAllText($s.FullName)
            $new = [regex]::Replace($text, '("defaultProfile"\s*:\s*)"[^"]*"', ('${1}"' + $guid + '"'))
            if ($new -ne $text) {
                Copy-Item $s.FullName "$($s.FullName).before-nixos-on-wsl" -Force
                [IO.File]::WriteAllText($s.FullName, $new)
                $detail += ", default profile"
            }
        }
    }
    End-Step $detail
} else {
    Skip-Step 'Windows Terminal' 'left alone'
}

if ($ssh -and -not $existingLocal) {
    Begin-Step 'Adding ssh config'
    New-Item -ItemType Directory -Force -Path $sshDir | Out-Null
    $cfg = Join-Path $sshDir 'config'
    $have = if (Test-Path $cfg) { Get-Content $cfg -Raw } else { '' }
    if ($have -match "(?im)^\s*Host\s+(.*\s)?$([regex]::Escape($Hostname))(\s|$)") {
        End-Step "Host $Hostname already there"
    } else {
        $block = "`r`n# NixOS on WSL ($Name)`r`nHost $Hostname`r`n    HostName localhost`r`n    Port $SshPort`r`n    User $User`r`n"
        [IO.File]::AppendAllText($cfg, $block)
        End-Step "ssh $Hostname"
    }
}

$startup = Join-Path ([Environment]::GetFolderPath('Startup')) "$Name (keep running).lnk"
if ($keep) {
    Begin-Step 'Keeping NixOS running after sign-in'
    $sh = (New-Object -ComObject WScript.Shell).CreateShortcut($startup)
    $sh.TargetPath = "$env:WINDIR\System32\conhost.exe"
    $sh.Arguments = "--headless wsl.exe -d $Name --exec /run/current-system/sw/bin/sleep infinity"
    $sh.WindowStyle = 7
    $sh.Save()
    Start-Process -FilePath $sh.TargetPath -ArgumentList $sh.Arguments -WindowStyle Hidden
    End-Step 'Startup folder'
}

# hand unused memory back to Windows (only added when .wslconfig does not say otherwise)
$wslconfig = Join-Path $home_ '.wslconfig'
$cfgText = if (Test-Path $wslconfig) { Get-Content $wslconfig -Raw } else { '' }
if ($cfgText -notmatch '(?im)^\s*autoMemoryReclaim\s*=') {
    $add = if ($cfgText -match '(?im)^\s*\[experimental\]') { $null } else { "`r`n[experimental]`r`n" }
    if ($add) { [IO.File]::AppendAllText($wslconfig, "$add# NixOS on WSL: give unused memory back to Windows`r`nautoMemoryReclaim=gradual`r`n") }
    else { [IO.File]::WriteAllText($wslconfig, ([regex]::Replace($cfgText, '(?im)^(\s*\[experimental\]\s*\r?\n)', "`$1autoMemoryReclaim=gradual`r`n"))) }
}

# ---------------------------------------------------------------------------------------------
# 5. Done

$took = (Get-Date) - $started
Out
Out ("  " + (Bright $G.ok) + "  " + (Bright 'NixOS is ready') + "   " + (Dim ("{0}m {1:00}s" -f [int][Math]::Floor($took.TotalMinutes), $took.Seconds)))
Out
$tips = [ordered]@{
    'open'      = if ($terminal) { "Windows Terminal $($G.arrow) $Name" + (Dim "   or  wsl -d $Name") } else { "wsl -d $Name" }
    'configure' = '/etc/nixos' + (Dim '   edit, then  rebuild')
    'update'    = 'update' + (Dim '  packages   ') + 'upgrade' + (Dim '  this configuration')
}
if ($ssh) { $tips['ssh'] = "ssh $Hostname" }
foreach ($k in $tips.Keys) { Out ("    " + (Dim $k.PadRight(11)) + (Soft $tips[$k])) }
Out
if ($signingKey -and $mode -eq 'install') {
    Out ("  " + (Soft 'Commits are signed. Add your key to GitHub as a ') + (Bright 'Signing key') + (Soft ':'))
    Out ("  " + (Dim 'https://github.com/settings/ssh/new'))
    Out
}
if ($terminal -and $mode -eq 'install') { Out ("  " + (Dim 'Open a new Windows Terminal window to see the theme and font.')); Out }
Out ("  " + (Dim "log: $log"))
Out

if (-not $Yes -and $mode -eq 'install' -and (Confirm "Open $Name here?" $true)) {
    & wsl.exe -d $Name --cd '~'
}

} catch {
    $m = $_.Exception.Message
    Out
    if ($m -like 'NOWSL::*') {
        $parts = $m.Substring(7) -split "`n"
        Out ("  " + (Bright $parts[0]))
        foreach ($l in ($parts | Select-Object -Skip 1 | Where-Object { $_.Trim() })) { Out ("    " + (Dim (Fit $l ((Width) - 6)))) }
    } else {
        Out ("  " + (Bright 'Setup stopped: ') + (Soft $m))
        Add-Content -Path $log -Value ($_ | Out-String) -ErrorAction SilentlyContinue
    }
    Out
    Out ("  " + (Dim "Nothing is lost: run the same command again to carry on.  log: $log"))
    Out
} finally {
    $env:WSL_UTF8 = $oldUtf8
    if ($oldEncoding) { try { [Console]::OutputEncoding = $oldEncoding } catch { } }
}
}

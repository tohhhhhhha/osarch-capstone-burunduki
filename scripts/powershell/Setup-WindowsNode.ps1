# Setup-WindowsNode.ps1 - prepares the Windows node (ws01) of the lab.
#
# What it does, in order (every step checks first, so it is safe to re-run):
#   1. static address 192.168.60.21/24 on the lab adapter, network profile Private
#   2. lab block in the hosts file (srv01, ws01)
#   3. firewall rule: allow ping (ICMPv4 echo) from the lab network only
#   4. local groups Employees and ITAdmins
#   5. C:\CompanyData\{Users,IT,Logs} with group-based NTFS permissions
#   6. C:\CompanyTools (scripts run by SYSTEM; only admins may change them)
#   7. scheduled task \Company\DiskSpaceCheck (at startup + hourly, as SYSTEM)
#   8. checks that the OpenSSH client exists
#   9. renames the computer to ws01 (reboot needed once)
# Built-in groups and accounts are addressed by SID, not by name, so the
# script also works on Russian- or Kazakh-language Windows.
#
# Author: Ayaulym Amangeldi 
# Usage:   in an elevated PowerShell (Run as administrator):
#            Set-ExecutionPolicy -Scope Process Bypass
#            .\Setup-WindowsNode.ps1 -InterfaceAlias Ethernet
#          Find the adapter name with:  Get-NetAdapter
# Exit:    0 success, 1 failure, 2 wrong usage.

param(
    [string]$InterfaceAlias,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---- Lab constants: these must match docs/architecture.md ------------------
$WinName      = 'ws01'
$WinIP        = '192.168.60.21'
$LinuxName    = 'srv01'
$LinuxIP      = '192.168.60.10'
$PrefixLength = 24
$LabNet       = '192.168.60.0/24'
$Domain       = 'lab.internal'
$DataRoot     = 'C:\CompanyData'
$ToolsRoot    = 'C:\CompanyTools'
$DiskThreshold = 80

# Well-known SIDs (language-independent)
$SidSystem = '*S-1-5-18'
$SidAdmins = '*S-1-5-32-544'
$SidUsers  = '*S-1-5-32-545'

function Show-Usage {
    [Console]::Error.WriteLine(@"
Usage: .\Setup-WindowsNode.ps1 -InterfaceAlias <adapter-name>

Prepares this Windows 10/11 machine as $WinName ($WinIP/$PrefixLength).
<adapter-name> is the host-only adapter, usually 'Ethernet'. List with: Get-NetAdapter
Run from an elevated PowerShell.
"@)
}

function Write-Step([string]$Message) { Write-Host "[setup] $Message" }
function Write-Warn([string]$Message) { Write-Host "[setup] WARNING: $Message" -ForegroundColor Yellow }
function Stop-WithError([string]$Message) {
    [Console]::Error.WriteLine("[setup] ERROR: $Message")
    exit 1
}

function Invoke-Icacls([string[]]$Arguments) {
    $output = & icacls.exe @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "icacls $($Arguments -join ' ') failed: $output" }
}

# ---- Arguments and preconditions --------------------------------------------
if ($Help) { Show-Usage; exit 0 }
if ([string]::IsNullOrWhiteSpace($InterfaceAlias)) { Show-Usage; exit 2 }

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Stop-WithError 'must be run from an elevated PowerShell (Run as administrator)'
}

$adapter = Get-NetAdapter -Name $InterfaceAlias -ErrorAction SilentlyContinue
if (-not $adapter) {
    $names = (Get-NetAdapter | Select-Object -ExpandProperty Name) -join ', '
    Stop-WithError "adapter '$InterfaceAlias' not found. Available: $names"
}

foreach ($f in 'Test-DiskSpace.ps1', 'Get-Inventory.ps1', 'Onboard-User.ps1') {
    if (-not (Test-Path (Join-Path $PSScriptRoot $f))) { Stop-WithError "$f must be next to this script ($PSScriptRoot)" }
}

try {
    # ---- 1. Static address ----------------------------------------------------
    $ipInterface = Get-NetIPInterface -InterfaceAlias $InterfaceAlias -AddressFamily IPv4
    if ([string]$ipInterface.Dhcp -ne 'Disabled') {
        Set-NetIPInterface -InterfaceAlias $InterfaceAlias -AddressFamily IPv4 -Dhcp Disabled
        Write-Step "DHCP disabled on '$InterfaceAlias'"
    }
    $current = @(Get-NetIPAddress -InterfaceAlias $InterfaceAlias -AddressFamily IPv4 -ErrorAction SilentlyContinue)
    $wanted = @($current | Where-Object { $_.IPAddress -eq $WinIP -and $_.PrefixLength -eq $PrefixLength })
    # Remove anything else on this adapter (old DHCP/APIPA or a wrong static address).
    $current | Where-Object { -not ($_.IPAddress -eq $WinIP -and $_.PrefixLength -eq $PrefixLength) } |
        Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
    if ($wanted.Count -eq 0) {
        New-NetIPAddress -InterfaceAlias $InterfaceAlias -IPAddress $WinIP -PrefixLength $PrefixLength | Out-Null
        Write-Step "static address $WinIP/$PrefixLength set on '$InterfaceAlias'"
    } else {
        Write-Step "address $WinIP/$PrefixLength already set"
    }
    # No gateway and no DNS server: the lab is isolated, names come from hosts.
    Set-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -ResetServerAddresses

    try {
        Set-NetConnectionProfile -InterfaceAlias $InterfaceAlias -NetworkCategory Private
        Write-Step 'network profile set to Private'
    } catch {
        Write-Warn "could not set the network profile to Private: $($_.Exception.Message)"
    }

    # ---- 2. hosts file ---------------------------------------------------------
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $lines = @(Get-Content -Path $hostsPath -ErrorAction SilentlyContinue)
    $kept = New-Object System.Collections.Generic.List[string]
    $inBlock = $false
    foreach ($l in $lines) {
        if ($l -like '# BEGIN lab hosts*') { $inBlock = $true; continue }
        if ($l -like '# END lab hosts*')   { $inBlock = $false; continue }
        if (-not $inBlock) { $kept.Add($l) }
    }
    $kept.Add('# BEGIN lab hosts (managed by Setup-WindowsNode.ps1)')
    $kept.Add("$LinuxIP $LinuxName.$Domain $LinuxName")
    $kept.Add("$WinIP $WinName.$Domain $WinName")
    $kept.Add('# END lab hosts')
    Set-Content -Path $hostsPath -Value $kept -Encoding ASCII
    Write-Step 'hosts file lab block written'

    # ---- 3. Firewall: ping from the lab ---------------------------------------
    if (-not (Get-NetFirewallRule -Name 'LAB-ICMPv4-In' -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -Name 'LAB-ICMPv4-In' -DisplayName 'Lab: allow ping from lab network' `
            -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -RemoteAddress $LabNet `
            -Action Allow -Profile Any | Out-Null
        Write-Step "firewall rule LAB-ICMPv4-In created (ping from $LabNet)"
    } else {
        Write-Step 'firewall rule LAB-ICMPv4-In exists'
    }

    # ---- 4. Groups ----------------------------------------------------------------
    $groups = @{
        'Employees' = 'All company staff (created by setup script)'
        'ITAdmins'  = 'IT administrators (created by setup script)'
    }
    foreach ($g in $groups.Keys) {
        if (Get-LocalGroup -Name $g -ErrorAction SilentlyContinue) {
            Write-Step "group $g exists"
        } else {
            New-LocalGroup -Name $g -Description $groups[$g] | Out-Null
            Write-Step "group $g created"
        }
    }

    # ---- 5. Company data folders ---------------------------------------------------
    foreach ($d in $DataRoot, "$DataRoot\Users", "$DataRoot\IT", "$DataRoot\Logs") {
        if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null }
    }
    # Root: inheritance from C:\ removed (it gives Authenticated Users Modify).
    # SYSTEM, Administrators, ITAdmins: full control, inherited by everything below.
    # Employees: may open the root folder itself, nothing inherited.
    Invoke-Icacls @($DataRoot, '/inheritance:r', '/grant:r',
        "${SidSystem}:(OI)(CI)F", "${SidAdmins}:(OI)(CI)F", 'ITAdmins:(OI)(CI)F', 'Employees:(RX)')
    # Users: Employees may open it to reach their own folder (Onboard-User.ps1 adds per-user rights).
    Invoke-Icacls @("$DataRoot\Users", '/grant:r', 'Employees:(RX)')
    # IT and Logs: only what they inherit from the root, i.e. no access for Employees.
    Write-Step "$DataRoot permissions set (Employees cannot open $DataRoot\IT)"

    # ---- 6. Tools folder: scripts that SYSTEM runs ----------------------------------
    # If ordinary users could edit these, they could make SYSTEM run their code.
    if (-not (Test-Path $ToolsRoot)) { New-Item -ItemType Directory -Path $ToolsRoot | Out-Null }
    Invoke-Icacls @($ToolsRoot, '/inheritance:r', '/grant:r',
        "${SidSystem}:(OI)(CI)F", "${SidAdmins}:(OI)(CI)F", "${SidUsers}:(OI)(CI)RX")
    foreach ($f in 'Test-DiskSpace.ps1', 'Get-Inventory.ps1') {
        Copy-Item -Path (Join-Path $PSScriptRoot $f) -Destination $ToolsRoot -Force
    }
    Write-Step "scripts copied to $ToolsRoot (Users: read only)"

    # ---- 7. Scheduled task: disk-space check ---------------------------------------
    $systemAccount = ([Security.Principal.SecurityIdentifier]'S-1-5-18').Translate([Security.Principal.NTAccount]).Value
    $taskArgs = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$ToolsRoot\Test-DiskSpace.ps1`" " +
                "-ThresholdPercent $DiskThreshold -LogPath `"$DataRoot\Logs\disk-check.log`""
    $action    = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $taskArgs
    $triggers  = @(
        (New-ScheduledTaskTrigger -AtStartup),
        (New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) -RepetitionInterval (New-TimeSpan -Hours 1))
    )
    $taskUser  = New-ScheduledTaskPrincipal -UserId $systemAccount -LogonType ServiceAccount -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    Register-ScheduledTask -TaskPath '\Company\' -TaskName 'DiskSpaceCheck' -Action $action `
        -Trigger $triggers -Principal $taskUser -Settings $settings `
        -Description "Disk usage check, warns above $DiskThreshold%. Log: $DataRoot\Logs\disk-check.log" -Force | Out-Null
    Write-Step "scheduled task \Company\DiskSpaceCheck registered (at startup + hourly)"

    # ---- 8. OpenSSH client ------------------------------------------------------------
    if (Get-Command ssh.exe -ErrorAction SilentlyContinue) {
        Write-Step 'OpenSSH client present'
    } else {
        Write-Warn 'ssh.exe not found. Install it: Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0'
    }

    # ---- 9. Computer name ---------------------------------------------------------------
    $rebootNeeded = $false
    if ($env:COMPUTERNAME -ne $WinName.ToUpper()) {
        Rename-Computer -NewName $WinName -Force
        $rebootNeeded = $true
        Write-Step "computer renamed to $WinName (takes effect after reboot)"
    } else {
        Write-Step "computer name already $WinName"
    }
}
catch {
    Stop-WithError $_.Exception.Message
}

Write-Host ''
Write-Host '[setup] Done. Check:'
Write-Host "  ping $LinuxName                      -> replies from $LinuxIP"
Write-Host "  ssh admin@$LinuxName                 -> Linux shell"
Write-Host "  Test-NetConnection $LinuxName -Port 445 -> TcpTestSucceeded : True"
Write-Host '  Get-ScheduledTaskInfo -TaskPath \Company\ -TaskName DiskSpaceCheck'
if ($rebootNeeded) { Write-Host '  >>> Reboot now: Restart-Computer' -ForegroundColor Yellow }
exit 0

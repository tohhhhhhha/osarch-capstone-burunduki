# Onboard-User.ps1 - creates a company user on the Windows node (ws01).
#
# For -Username with -Role it:
#   - creates the local account (if it does not exist yet)
#   - adds it to Users (so it can sign in) and Employees; role admin is also
#     added to ITAdmins and Administrators (so UAC elevation works)
#   - creates C:\CompanyData\Users\<username>: the user can modify, other
#     employees cannot open it, SYSTEM/Administrators/ITAdmins have full control
#   - sets a random temporary password that must be changed at first sign-in
# Run twice with the same user: nothing is duplicated, the password is NOT
# reset, missing group memberships and folder permissions are repaired.
#
# Author:  Ayaulym Amangeldi
# Usage:   in an elevated PowerShell:
#            .\Onboard-User.ps1 -Username aliya -Role developer
#          Role is one of: developer | sales | management | admin
# Exit:    0 success, 1 failure, 2 wrong usage.
# Needs:   Setup-WindowsNode.ps1 has been run (groups and C:\CompanyData exist).

param(
    [string]$Username,
    [string]$Role,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$UsersRoot = 'C:\CompanyData\Users'
$SidSystem = 'S-1-5-18'
$SidAdmins = 'S-1-5-32-544'
$SidUsers  = 'S-1-5-32-545'

function Show-Usage {
    [Console]::Error.WriteLine(@"
Usage: .\Onboard-User.ps1 -Username <username> -Role <role>

  username  lowercase letter first, then letters/digits/_/-, 2-20 characters
  role      developer | sales | management | admin

Example: .\Onboard-User.ps1 -Username aliya -Role developer
"@)
}

function Write-Step([string]$Message) { Write-Host "[onboard] $Message" }
function Stop-WithError([string]$Message) {
    [Console]::Error.WriteLine("[onboard] ERROR: $Message")
    exit 1
}

# 12 random characters from an unambiguous alphabet, shown as xxxx-xxxx-xxxx.
# Uses the OS cryptographic generator, not Get-Random.
function New-TempPassword {
    $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'.ToCharArray()
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        do {
            $bytes = New-Object byte[] 12
            $rng.GetBytes($bytes)
            $p = -join ($bytes | ForEach-Object { $alphabet[$_ % $alphabet.Length] })
        } until ($p -cmatch '[A-Z]' -and $p -cmatch '[a-z]' -and $p -match '[0-9]')
    } finally {
        $rng.Dispose()
    }
    '{0}-{1}-{2}' -f $p.Substring(0, 4), $p.Substring(4, 4), $p.Substring(8, 4)
}

# Add-LocalGroupMember throws MemberExists if already a member: that is fine.
function Add-Membership {
    param([string]$Group, [string]$Sid)
    try {
        if ($Sid) { Add-LocalGroupMember -SID $Sid -Member $Username -ErrorAction Stop }
        else      { Add-LocalGroupMember -Group $Group -Member $Username -ErrorAction Stop }
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'MemberExists*') { throw }
        # already a member: nothing to do
    }
}

# ---- Arguments ------------------------------------------------------------
if ($Help) { Show-Usage; exit 0 }
if ([string]::IsNullOrWhiteSpace($Username) -or [string]::IsNullOrWhiteSpace($Role)) { Show-Usage; exit 2 }

if ($Username -cnotmatch '^[a-z][a-z0-9_-]{1,19}$') { Show-Usage; Stop-WithError "invalid username '$Username'" }
$Role = $Role.ToLower()
if ($Role -notin @('developer', 'sales', 'management', 'admin')) { Show-Usage; Stop-WithError "invalid role '$Role'" }

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Stop-WithError 'must be run from an elevated PowerShell (Run as administrator)'
}
foreach ($g in 'Employees', 'ITAdmins') {
    if (-not (Get-LocalGroup -Name $g -ErrorAction SilentlyContinue)) { Stop-WithError "group '$g' missing - run Setup-WindowsNode.ps1 first" }
}
if (-not (Test-Path $UsersRoot)) { Stop-WithError "$UsersRoot missing - run Setup-WindowsNode.ps1 first" }

try {
    # ---- Account ---------------------------------------------------------------
    $created = $false
    $tempPassword = $null
    $existing = Get-LocalUser -Name $Username -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Step "user $Username already exists - password left unchanged"
        if ($existing.Description -notlike "role=$Role*") {
            Write-Step "note: description is '$($existing.Description)', requested role=$Role (access is only ever added, never removed)"
        }
    } else {
        $tempPassword = New-TempPassword
        $secure = ConvertTo-SecureString -String $tempPassword -AsPlainText -Force
        New-LocalUser -Name $Username -Password $secure -FullName $Username `
            -Description "role=$Role, onboarded $(Get-Date -Format 'yyyy-MM-dd')" | Out-Null
        # "User must change password at next logon" is not a New-LocalUser option;
        # the WinNT provider exposes it as PasswordExpired.
        $adsi = [ADSI]"WinNT://$env:COMPUTERNAME/$Username,user"
        $adsi.PasswordExpired = 1
        $adsi.SetInfo()
        $created = $true
        Write-Step "user $Username created (must change password at first sign-in)"
    }

    # ---- Groups -------------------------------------------------------------------
    Add-Membership -Sid $SidUsers
    Add-Membership -Group 'Employees'
    if ($Role -eq 'admin') {
        Add-Membership -Group 'ITAdmins'
        Add-Membership -Sid $SidAdmins
    }
    # Listing via ADSI: Get-LocalGroupMember can fail on groups that contain
    # orphaned SIDs, and a display step must not abort the onboarding.
    try {
        $memberOf = @(([ADSI]"WinNT://$env:COMPUTERNAME/$Username,user").psbase.Invoke('Groups') |
            ForEach-Object { $_.GetType().InvokeMember('Name', 'GetProperty', $null, $_, $null) })
        Write-Step "groups: $($memberOf -join ', ')"
    } catch {
        Write-Step 'groups: (could not list; check with: net user <username>)'
    }

    # ---- Personal folder ---------------------------------------------------------
    $folder = Join-Path $UsersRoot $Username
    if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    $icaclsArgs = @($folder, '/inheritance:r', '/grant:r',
        "*${SidSystem}:(OI)(CI)F", "*${SidAdmins}:(OI)(CI)F", 'ITAdmins:(OI)(CI)F', "${Username}:(OI)(CI)M")
    $out = & icacls.exe @icaclsArgs 2>&1
    if ($LASTEXITCODE -ne 0) { throw "icacls failed on ${folder}: $out" }
    Write-Step "folder $folder (Modify for $Username only)"
}
catch {
    Stop-WithError $_.Exception.Message
}

if ($created) {
    Write-Host ''
    Write-Host "  Give this to $Username in person, it is shown only once:  $tempPassword"
    Write-Host ''
    $tempPassword = $null
}
Write-Step 'done'
exit 0

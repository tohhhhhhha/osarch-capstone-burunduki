# Get-Inventory.ps1 - appends one line describing this Windows machine to a CSV file.
#
# Columns (identical to scripts/bash/inventory.sh, see docs/architecture.md
# "Inventory format"):
#   timestamp,hostname,os,os_version,cpu_model,cpu_logical,ram_total_mib,
#   disk_total_gib,disk_free_gib,ip,mac,uptime_seconds
# The header is written if the file is new or empty. If the file exists with
# different columns the script refuses to append (exit 1).
# ip/mac: the address on the lab network ($env:LAB_PREFIX, default 192.168.60.),
# otherwise the first non-loopback, non-APIPA IPv4 address. Disk: the system drive.
# Numbers use '.' as decimal separator and lines end in LF, whatever the
# Windows language, so both nodes produce byte-compatible files.
#
# Author: Ayaulym Amangeldi   
# Usage:   .\Get-Inventory.ps1 -OutputPath <file.csv>
#          e.g. .\Get-Inventory.ps1 -OutputPath C:\CompanyData\IT\ws01.csv
# Exit:    0 success, 1 failure, 2 wrong usage. Administrator is not required.

param(
    [string]$OutputPath,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Header    = 'timestamp,hostname,os,os_version,cpu_model,cpu_logical,ram_total_mib,disk_total_gib,disk_free_gib,ip,mac,uptime_seconds'
$LabPrefix = if ($env:LAB_PREFIX) { $env:LAB_PREFIX } else { '192.168.60.' }
$Inv       = [Globalization.CultureInfo]::InvariantCulture

function Show-Usage {
    [Console]::Error.WriteLine(@"
Usage: .\Get-Inventory.ps1 -OutputPath <file.csv>

Appends one inventory line for this machine to <file.csv>.
Example: .\Get-Inventory.ps1 -OutputPath .\inventory-ws01.csv
"@)
}

function Stop-WithError([string]$Message) {
    [Console]::Error.WriteLine("[inventory] ERROR: $Message")
    exit 1
}

# Every field is quoted; quotes inside a value are doubled (RFC 4180).
function ConvertTo-CsvField([string]$Value) { '"' + ($Value -replace '"', '""') + '"' }

if ($Help) { Show-Usage; exit 0 }
if ([string]::IsNullOrWhiteSpace($OutputPath)) { Show-Usage; exit 2 }

try {
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    $dir = Split-Path -Parent $full
    if (-not (Test-Path -PathType Container $dir)) { Stop-WithError "directory '$dir' does not exist" }

    # ---- Collect ----------------------------------------------------------------
    $os   = Get-CimInstance -ClassName Win32_OperatingSystem
    $cs   = Get-CimInstance -ClassName Win32_ComputerSystem
    $cpu  = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
    $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'"

    $timestamp = (Get-Date).ToString("yyyy-MM-dd'T'HH:mm:sszzz", $Inv)
    $hostname  = $env:COMPUTERNAME.ToLower()
    $osName    = $os.Caption.Trim()
    $osVersion = $os.Version
    $cpuModel  = $cpu.Name.Trim()
    $cpuLogical = [string]$cs.NumberOfLogicalProcessors
    $ramMiB    = [string][math]::Floor($cs.TotalPhysicalMemory / 1MB)
    $diskTotal = ($disk.Size / 1GB).ToString('F1', $Inv)
    $diskFree  = ($disk.FreeSpace / 1GB).ToString('F1', $Inv)

    $addresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' })
    $pick = $addresses | Where-Object { $_.IPAddress.StartsWith($LabPrefix) } | Select-Object -First 1
    if (-not $pick) { $pick = $addresses | Select-Object -First 1 }
    if ($pick) {
        $ip  = $pick.IPAddress
        $mac = (Get-NetAdapter -InterfaceIndex $pick.InterfaceIndex).MacAddress.Replace('-', ':').ToLower()
    } else {
        $ip  = 'none'
        $mac = 'none'
    }

    $uptime = [string][int64]((Get-Date) - $os.LastBootUpTime).TotalSeconds

    $fields = @($timestamp, $hostname, $osName, $osVersion, $cpuModel, $cpuLogical,
                $ramMiB, $diskTotal, $diskFree, $ip, $mac, $uptime)
    $line = ($fields | ForEach-Object { ConvertTo-CsvField $_ }) -join ','

    # ---- Write --------------------------------------------------------------------
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    if (-not (Test-Path $full) -or (Get-Item $full).Length -eq 0) {
        [IO.File]::WriteAllText($full, "$Header`n", $utf8NoBom)
    } else {
        $first = (Get-Content -Path $full -TotalCount 1).TrimEnd("`r")
        if ($first -ne $Header) { Stop-WithError "'$full' has different columns; refusing to mix formats" }
    }
    [IO.File]::AppendAllText($full, "$line`n", $utf8NoBom)
}
catch {
    Stop-WithError $_.Exception.Message
}

Write-Host "[inventory] appended to ${full}:"
Write-Host $line
exit 0

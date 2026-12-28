# Test-DiskSpace.ps1 - extra maintenance task on the Windows node: checks
# every fixed disk and writes WARNING to a log when usage is above a threshold.
#
# One line per disk per run is appended to the log, OK lines included, so the
# log itself proves that the scheduled task ran on its own.
# Scheduled by Setup-WindowsNode.ps1 as \Company\DiskSpaceCheck (SYSTEM,
# at startup + hourly).
#
# Author: Ayaulym Amangeldi 
# Usage:   .\Test-DiskSpace.ps1 -ThresholdPercent <1-99> -LogPath <file.log>
#          e.g. .\Test-DiskSpace.ps1 -ThresholdPercent 80 -LogPath C:\CompanyData\Logs\disk-check.log
# Exit:    0 when the check ran (warnings included), 1 when it could not run,
#          2 wrong usage.

param(
    [int]$ThresholdPercent,
    [string]$LogPath,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Inv = [Globalization.CultureInfo]::InvariantCulture

function Show-Usage {
    [Console]::Error.WriteLine(@"
Usage: .\Test-DiskSpace.ps1 -ThresholdPercent <1-99> -LogPath <file.log>

Example: .\Test-DiskSpace.ps1 -ThresholdPercent 80 -LogPath C:\CompanyData\Logs\disk-check.log
"@)
}

if ($Help) { Show-Usage; exit 0 }
if ($ThresholdPercent -lt 1 -or $ThresholdPercent -gt 99 -or [string]::IsNullOrWhiteSpace($LogPath)) { Show-Usage; exit 2 }

try {
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
    $dir = Split-Path -Parent $full
    if (-not (Test-Path -PathType Container $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }

    $stamp = (Get-Date).ToString("yyyy-MM-dd'T'HH:mm:sszzz", $Inv)
    $hostname = $env:COMPUTERNAME.ToLower()
    $lines = New-Object System.Collections.Generic.List[string]
    $warnings = 0

    foreach ($d in Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3') {
        if (-not $d.Size) { continue }
        $usedPct = 100.0 * ($d.Size - $d.FreeSpace) / $d.Size
        $status = if ($usedPct -gt $ThresholdPercent) { 'WARNING'; $warnings++ } else { 'OK' }
        $lines.Add(('{0} {1} {2} used={3}% free={4}GiB threshold={5}% {6}' -f
            $stamp, $hostname, $d.DeviceID,
            $usedPct.ToString('F1', $Inv), ($d.FreeSpace / 1GB).ToString('F1', $Inv),
            $ThresholdPercent, $status))
    }
    if ($lines.Count -eq 0) { $lines.Add("$stamp $hostname no fixed disks found ERROR"); }

    [IO.File]::AppendAllText($full, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding $false))
    $lines | ForEach-Object { Write-Host $_ }
    if ($warnings -gt 0) { Write-Warning "$warnings disk(s) above $ThresholdPercent% - see $full" }
}
catch {
    [Console]::Error.WriteLine("[disk-check] ERROR: $($_.Exception.Message)")
    exit 1
}
exit 0

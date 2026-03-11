<#
SYNOPSIS
    Collects Windows Autopilot hardware hashes (HWIDs) offline using a locally stored script
    and saves both raw and parsed CSV output while logging all actions.

DESCRIPTION
    This script validates and runs a pre-staged Autopilot export script, processes the HWID CSV,
    logs all activity, outputs serial/HWID info to the console, optionally updates a Ninja 
    property with the HWID, and cleans up temporary files.

AUTHOR
    Isaac Cooper

DATE
    02-17-26
#>

# Enforce TLS for any future web calls (not used in offline mode but safe)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Paths
$OutputFile      = "C:\ProgramData\$(hostname)_HWID.csv"
$ParsedFile      = "C:\ProgramData\$(hostname)_HWID_Parsed.csv"
$LogFile         = "C:\ProgramData\HWID_Log.txt"
$LocalScriptPath = "C:\ProgramData\Scripts\Get-WindowsAutoPilotInfo.ps1"
$TempZipPath     = "C:\ProgramData\Scripts\Get-WindowsAutopilotInfo.zip"
$ExtractPath     = "C:\ProgramData\Scripts\AutopilotModule"

# Logging function
function Write-Log {
    param([string]$Message)
    $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    Add-Content -Path $LogFile -Value "$timestamp - $Message"
}

Write-Log "Starting offline Autopilot HWID export process..."

try {
    # Validate local script availability
    if (-not (Test-Path $LocalScriptPath)) {
        Write-Log "FATAL ERROR: Local Autopilot script not found at $LocalScriptPath"
        throw "Local Autopilot script not found."
    }

    Write-Log "Using local script: $LocalScriptPath"

    # Run Autopilot export
    Start-Process powershell -ArgumentList "-ExecutionPolicy Bypass -File `"$LocalScriptPath`" -OutputFile `"$OutputFile`"" -Wait -NoNewWindow

    # Validate HWID export
    if (-not (Test-Path $OutputFile)) {
        Write-Log "FATAL ERROR: HWID export failed. Output file not found."
        throw "HWID export failed."
    }

    Write-Log "HWID export completed. Parsing CSV..."

    # Parse CSV
    $data = Import-Csv -Path $OutputFile
    if (-not $data) {
        Write-Log "FATAL ERROR: CSV parsing failed."
        throw "CSV parsing failed."
    }

    # Save parsed file
    $data | Export-Csv -Path $ParsedFile -NoTypeInformation
    Write-Log "Parsed CSV saved to $ParsedFile"

    # Display and process HWID
    foreach ($device in $data) {
        $Serial = $device.SerialNumber
        $HWID   = $device.HardwareHash
        Write-Host "Device Serial: $Serial"
        Write-Host "HWID: $HWID"
        if ($HWID) {
            Write-Log "Setting Ninja property for device $Serial"
            Ninja-property-set autopilothwid $HWID
        }
    }

    Write-Log "Process completed successfully."

    # Cleanup temporary files if they exist
    if (Test-Path $TempZipPath) { Remove-Item $TempZipPath -Force }
    if (Test-Path $ExtractPath) { Remove-Item $ExtractPath -Recurse -Force }
    Write-Log "Cleanup completed."
}
catch {
    Write-Log "FATAL ERROR: $_"
    Write-Host "An error occurred: $_"
}
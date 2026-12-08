#Requires -Modules PnpDevice
<#
.SYNOPSIS
  Lists the USB mass storage devices connected to this computer right now, with their serial
  numbers and device instance IDs. Makes no changes.

.DESCRIPTION
  Intended to be run by hand on a device, for example to record the IDs of approved drives
  for a device control allow list. It waits for Enter before closing so the window stays open
  when started by double-clicking, so do not deploy it through Intune.

  When a drive does not report a serial number, Windows generates an ID in its place. That ID
  is not stable and does not identify the drive, so the script shows "None reported" instead.

.EXAMPLE
  .\Get-USB.ps1
#>
[CmdletBinding()]
param()

function Get-UsbSerialNumber {
    # The last segment of a USB instance ID is the device's serial number. When the device
    # reports none, Windows builds one that has '&' as its second character, such as
    # 7&2b9c1e0&0&1. That value can change between ports and computers, so hide it.
    param([Parameter(Mandatory)][string]$InstanceId)
    $lastSegment = ($InstanceId -split '\\')[-1]
    if ($lastSegment.Length -ge 2 -and $lastSegment[1] -eq '&') { return 'None reported (Windows-generated ID)' }
    return $lastSegment
}

# Get-PnpDevice -PresentOnly reflects what is plugged in right now; Win32_PnPSignedDriver
# can return stale entries for devices that were removed and miss newly attached ones.
# Match on the USB\ instance ID rather than device class: UASP drives (most external HDDs/SSDs)
# load the "USB Attached SCSI (UAS)" driver, which registers as SCSIAdapter instead of USB.
$devices = Get-PnpDevice -PresentOnly |
    Where-Object { $_.InstanceId -like "USB\*" -and $_.FriendlyName -match "Mass Storage" } |
    Select-Object @{Name="Device Name"; Expression={$_.FriendlyName}},
                  @{Name="Serial Number"; Expression={Get-UsbSerialNumber -InstanceId $_.InstanceId}},
                  @{Name="Instance Path ID"; Expression={$_.InstanceId}}

if ($devices) {
    $devices | Format-List
} else {
    Write-Host "No USB mass storage devices currently detected."
}

Write-Host ""
Read-Host "Press Enter to close this window"

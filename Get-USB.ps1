# Get-PnpDevice -PresentOnly reflects what is plugged in right now; Win32_PnPSignedDriver
# can return stale entries for devices that were removed and miss newly attached ones.
# Match on the USB\ instance ID rather than device class: UASP drives (most external HDDs/SSDs)
# load the "USB Attached SCSI (UAS)" driver, which registers as SCSIAdapter instead of USB.
$devices = Get-PnpDevice -PresentOnly |
    Where-Object { $_.InstanceId -like "USB\*" -and $_.FriendlyName -match "Mass Storage" } |
    Select-Object @{Name="Device Name"; Expression={$_.FriendlyName}},
                  @{Name="Serial Number"; Expression={($_.InstanceId -split '\\')[-1]}},
                  @{Name="Instance Path ID"; Expression={$_.InstanceId}}

if ($devices) {
    $devices | Format-List
} else {
    Write-Host "No USB mass storage devices currently detected."
}

Write-Host ""
Read-Host "Press Enter to close this window"

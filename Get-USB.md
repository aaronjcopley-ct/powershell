# Get-USB.ps1

Lists the USB mass storage devices plugged into the computer right now, with the name, serial number and full device instance ID of each. A typical use is recording the IDs of approved drives so they can be added to a device control allow list. It makes no changes.

It is an interactive tool: it waits for Enter before closing, so it is meant to be run by a person at the device, not through Intune or Company Portal.

## Requirements

- Windows 10 or later, or Windows Server 2016 or later, which include the `PnpDevice` module.
- No elevation, modules or parameters.

## What it does

1. Gets the devices that are present now with `Get-PnpDevice -PresentOnly`. The script's comments explain why it does not use `Win32_PnPSignedDriver`, which can return devices that were removed and miss ones just attached.
2. Keeps devices whose instance ID starts with `USB\` and whose name contains `Mass Storage`. It matches on the instance ID rather than the device class because UASP drives, which covers most external hard drives and SSDs, register as `SCSIAdapter` rather than `USB`.
3. Prints each device as a list, or `No USB mass storage devices currently detected.` if there are none.
4. Waits for Enter so the window stays open when the script is started by double-clicking or from a shortcut.

## Outputs

Console only. For each device:

| Field | Source |
|---|---|
| `Device Name` | The device's friendly name, for example `USB Mass Storage Device` |
| `Serial Number` | The last segment of the instance ID |
| `Instance Path ID` | The full instance ID, for example `USB\VID_0781&PID_5581\<serial>` |

It sets no custom exit code.

## Review notes

- When a drive does not report a serial number, Windows makes one up and the last segment looks like `7&2b9c1e0&0&1`, with `&` as its second character. That value is not a real serial number and can change if the drive is moved to another port or computer. Do not use it to identify the drive.
- USB serial numbers and vendor and product IDs are reported by the device itself and can be spoofed. An allow list based on them limits accidents, not a determined attacker.
- Only devices named `Mass Storage` are listed. Phones connected over MTP, some SD card readers and other storage that uses a different driver name are not shown.
- `Read-Host` at the end makes the script wait for input. Run under Intune as SYSTEM, it would either fail or wait until Intune times it out, so do not deploy it that way.
- The script has no comment-based help block, unlike the other scripts in this repository, so `Get-Help .\Get-USB.ps1` shows nothing useful.

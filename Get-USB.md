# Get-USB.ps1

Lists the USB mass storage devices plugged into the computer right now, with the name, serial number and full device instance ID of each. A typical use is recording the IDs of approved drives so they can be added to a device control allow list. It makes no changes.

It is an interactive tool: it waits for Enter before closing, so it is meant to be run by a person at the device, not through Intune or Company Portal.

## Requirements

- Windows 10 or later, or Windows Server 2016 or later, which include the `PnpDevice` module. A `#Requires -Modules PnpDevice` line stops the script before it runs if the module is missing.
- No elevation or parameters.

## What it does

1. Gets the devices that are present now with `Get-PnpDevice -PresentOnly`. The script's comments explain why it does not use `Win32_PnPSignedDriver`, which can return devices that were removed and miss ones just attached.
2. Keeps devices whose instance ID starts with `USB\` and whose name contains `Mass Storage`. It matches on the instance ID rather than the device class because UASP drives, which covers most external hard drives and SSDs, register as `SCSIAdapter` rather than `USB`.
3. Takes the serial number from the last segment of the instance ID. If that segment has `&` as its second character, Windows generated it because the drive reports no serial number, and the script shows `None reported (Windows-generated ID)` instead.
4. Prints each device as a list, or `No USB mass storage devices currently detected.` if there are none.
5. Waits for Enter so the window stays open when the script is started by double-clicking or from a shortcut.

`Get-Help .\Get-USB.ps1` shows the synopsis, description and example from the script's comment-based help block.

## Outputs

Console only. For each device:

| Field | Source |
|---|---|
| `Device Name` | The device's friendly name, for example `USB Mass Storage Device` |
| `Serial Number` | The last segment of the instance ID, or `None reported (Windows-generated ID)` |
| `Instance Path ID` | The full instance ID, for example `USB\VID_0781&PID_5581\<serial>` |

It sets no custom exit code.

## Review notes

- `Instance Path ID` is always shown in full, including a Windows-generated segment, because it is the exact value Windows uses for the device right now. For a drive with no serial number that value can change if the drive is moved to another port or computer, so an allow list entry built from it may stop matching.
- USB serial numbers and vendor and product IDs are reported by the device itself and can be spoofed. An allow list based on them limits accidents, not a determined attacker.
- Only devices named `Mass Storage` are listed. Phones connected over MTP, some SD card readers and other storage that uses a different driver name are not shown.
- `Read-Host` at the end makes the script wait for input. Run under Intune as SYSTEM, it would either fail or wait until Intune times it out, so do not deploy it that way.

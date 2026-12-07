<#
.SYNOPSIS
  Report-only list of enabled Entra ID member accounts that exceed an inactivity threshold.
  Makes no changes to any account.

.EXAMPLE
  .\Get-InactiveAccountReport.ps1 -InactiveDays 90 -ExcludeUpn "breakglass1@contoso.onmicrosoft.us"

.EXAMPLE
  .\Get-InactiveAccountReport.ps1 -UseDeviceCode
  Signs in with a code entered in a browser instead of the Windows sign-in window.
#>
[CmdletBinding()]
param(
    [int]$InactiveDays = 90,
    [string[]]$ExcludeUpn = @(),
    [string]$OutputPath = ".\inactive-accounts-$(Get-Date -Format yyyyMMdd-HHmm).csv",
    [switch]$UseDeviceCode
)

$ErrorActionPreference = 'Stop'
$cutoff = (Get-Date).AddDays(-$InactiveDays)

# Read-only scopes only
$connectParams = @{
    Environment = 'USGov'
    Scopes      = 'User.Read.All', 'AuditLog.Read.All'
    NoWelcome   = $true
}
if ($UseDeviceCode) { $connectParams.UseDeviceCode = $true }

try {
    Connect-MgGraph @connectParams
} catch {
    throw "Sign-in to Microsoft Graph failed; no report was written. $($_.Exception.Message)"
}

$props = "Id,UserPrincipalName,DisplayName,AccountEnabled,UserType,CreatedDateTime,SignInActivity"
try {
    $allEnabled = Get-MgUser -All -Filter "accountEnabled eq true" -Property $props
} catch {
    throw "Reading users from Microsoft Graph failed; no report was written. Sign-in activity requires an Entra ID P1/P2 license and a role that can read sign-in logs. $($_.Exception.Message)"
}

if (-not $allEnabled) {
    throw "Microsoft Graph returned no enabled accounts, which suggests the wrong tenant or cloud. No report was written."
}

$users = $allEnabled |
    Where-Object { $_.UserType -eq 'Member' -and $_.UserPrincipalName -notin $ExcludeUpn }

$report = foreach ($u in $users) {
    $interactive    = $u.SignInActivity.LastSignInDateTime
    $nonInteractive = $u.SignInActivity.LastNonInteractiveSignInDateTime
    $lastActivity   = @($interactive, $nonInteractive) | Where-Object { $_ } | Sort-Object -Descending | Select-Object -First 1

    # Skip accounts newer than the threshold so new hires are not flagged
    if ($u.CreatedDateTime -ge $cutoff) { continue }

    if (-not $lastActivity -or $lastActivity -lt $cutoff) {
        [pscustomobject]@{
            UserPrincipalName    = $u.UserPrincipalName
            DisplayName          = $u.DisplayName
            Created              = $u.CreatedDateTime
            LastInteractive      = $interactive
            LastNonInteractive   = $nonInteractive
            LastActivity         = $lastActivity
            DaysInactive         = if ($lastActivity) { [int]((Get-Date) - $lastActivity).TotalDays } else { $null }
            NeverSignedIn        = -not $lastActivity
        }
    }
}

$report = $report | Sort-Object NeverSignedIn, LastActivity
$report | Export-Csv -Path $OutputPath -NoTypeInformation -WarningAction SilentlyContinue

Write-Host ("Checked {0} enabled member accounts. {1} exceed {2} days of inactivity." -f $users.Count, @($report).Count, $InactiveDays)
Write-Host "Report written to $OutputPath"
$report | Format-Table UserPrincipalName, LastActivity, DaysInactive, NeverSignedIn -AutoSize

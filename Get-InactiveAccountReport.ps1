#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Users
<#
.SYNOPSIS
  Report-only list of enabled Entra ID member accounts that exceed an inactivity threshold.
  Makes no changes to any account.

.DESCRIPTION
  Signs in to Microsoft Graph in the US Government cloud with read-only delegated scopes, lists
  enabled member accounts whose last sign-in is older than -InactiveDays, and prints them.
  The sign-in is limited to this PowerShell process and is removed when the script ends, even
  if it fails.

  Nothing is written to disk unless -ExportCsv is given, because the list of dormant accounts
  is sensitive.

.PARAMETER InactiveDays
  Days without a sign-in before an account is reported. Accounts created more recently than
  this are skipped.

.PARAMETER ExcludeUpn
  User principal names to leave out of the report, such as break-glass accounts.

.PARAMETER ExportCsv
  Also write the report to a CSV file at -OutputPath. Off by default.

.PARAMETER OutputPath
  Path of the CSV file. Used only with -ExportCsv.

.EXAMPLE
  .\Get-InactiveAccountReport.ps1 -InactiveDays 90 -ExcludeUpn "breakglass1@contoso.onmicrosoft.us"
  Prints the report to the console only.

.EXAMPLE
  .\Get-InactiveAccountReport.ps1 -ExportCsv -OutputPath "D:\Secure\inactive.csv"
  Prints the report and also writes it to a CSV file.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 3650)]
    [int]$InactiveDays = 90,
    [string[]]$ExcludeUpn = @(),
    [switch]$ExportCsv,
    [string]$OutputPath = ".\inactive-accounts-$(Get-Date -Format yyyyMMdd-HHmm).csv"
)

$ErrorActionPreference = 'Stop'
$cutoff = (Get-Date).AddDays(-$InactiveDays)

function ConvertTo-CsvSafeText {
    # Spreadsheet programs treat a cell that starts with one of these characters as a formula.
    # A leading single quote makes Excel show the value as plain text.
    param([AllowNull()][string]$Text)
    if ($Text -match '^[=+\-@\t\r]') { return "'$Text" }
    return $Text
}

if ($PSBoundParameters.ContainsKey('OutputPath') -and -not $ExportCsv) {
    Write-Warning "-OutputPath is ignored without -ExportCsv. No file will be written."
}

# Read-only scopes only. Directory.Read.All lets Graph confirm the tenant's Entra ID P1/P2
# license, without which sign-in activity requests can fail intermittently.
# ContextScope Process keeps the token in memory for this process only, instead of the
# default CurrentUser scope, which caches it on disk across PowerShell sessions.
$connectParams = @{
    Environment  = 'USGov'
    Scopes       = 'User.Read.All', 'AuditLog.Read.All', 'Directory.Read.All'
    ContextScope = 'Process'
    NoWelcome    = $true
}

try {
    Connect-MgGraph @connectParams
} catch {
    throw "Sign-in to Microsoft Graph failed; no report was written. $($_.Exception.Message)"
}

try {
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

    Write-Host ("Checked {0} enabled member accounts. {1} exceed {2} days of inactivity." -f @($users).Count, @($report).Count, $InactiveDays)

    if ($ExportCsv -and @($report).Count -eq 0) {
        Write-Host "No accounts to report, so no file was written."
    } elseif ($ExportCsv) {
        # Escape the text fields that come from the directory before they reach a spreadsheet.
        # UTF8 keeps non-ASCII names intact; Windows PowerShell 5.1 defaults to ASCII.
        $report |
            Select-Object @{ Name = 'UserPrincipalName'; Expression = { ConvertTo-CsvSafeText $_.UserPrincipalName } },
                          @{ Name = 'DisplayName';       Expression = { ConvertTo-CsvSafeText $_.DisplayName } },
                          Created, LastInteractive, LastNonInteractive, LastActivity, DaysInactive, NeverSignedIn |
            Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8 -WarningAction SilentlyContinue
        Write-Host "Report written to $OutputPath. It lists likely-unmonitored accounts: store it securely and delete it after review."
    } else {
        Write-Host "No file written. Add -ExportCsv to save the report."
    }

    $report | Format-Table UserPrincipalName, LastActivity, DaysInactive, NeverSignedIn -AutoSize
} finally {
    # Runs on success and on any error above, so the Graph token never outlives the script.
    Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null
}

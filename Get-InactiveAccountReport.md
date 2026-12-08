# Get-InactiveAccountReport.ps1

Lists enabled Entra ID member accounts that have not signed in for longer than a threshold, 90 days by default, and writes them to a CSV. It is report-only and changes no account. It supports CMMC IA.L2-3.5.6, which requires identifiers to be disabled after a defined period of inactivity, by producing the list a reviewer works from.

It runs from an admin workstation against Microsoft Graph, not on endpoints, so it is not meant for Intune or Company Portal deployment.

## Requirements

- The Microsoft Graph PowerShell SDK, at least the `Microsoft.Graph.Authentication` and `Microsoft.Graph.Users` modules. The script does not check for them or install them.
- A tenant in the US Government cloud. `Connect-MgGraph` is called with `-Environment USGov`, so it targets GCC High. It fails against a commercial tenant.
- An Entra ID P1 or P2 license in the tenant. Without one, Graph does not return sign-in activity.
- An account in a role that can read sign-in logs, such as Global Reader, Reports Reader or Security Reader, and consent to the delegated scopes `User.Read.All` and `AuditLog.Read.All`. Both are read-only.
- No local administrator rights are needed.

## Parameters

| Parameter | Default | Purpose |
|---|---|---|
| `-InactiveDays` | `90` | Days without a sign-in before an account is reported |
| `-ExcludeUpn` | none | UPNs to leave out of the report, such as break-glass accounts |
| `-OutputPath` | `.\inactive-accounts-<yyyyMMdd-HHmm>.csv` | CSV file, in the current folder by default |
| `-UseDeviceCode` | off | Sign in with a code entered in a browser instead of the Windows sign-in window |

## How a run works

1. Signs in to Microsoft Graph. If sign-in fails it stops and writes no report.
2. Reads every enabled user with its sign-in activity. If none come back it stops, since that suggests the wrong tenant or cloud.
3. Keeps only `Member` accounts, so guests are not reported, and drops any UPN in `-ExcludeUpn`.
4. Skips accounts created within the threshold, so new hires who have not signed in yet are not flagged.
5. Takes the later of the last interactive and last non-interactive sign-in as the last activity. An account is reported if that date is older than the threshold, or if it has no sign-in at all.

## Outputs

- A CSV with one row per reported account: `UserPrincipalName`, `DisplayName`, `Created`, `LastInteractive`, `LastNonInteractive`, `LastActivity`, `DaysInactive` and `NeverSignedIn`. Rows are sorted with accounts that have signed in first, oldest activity at the top, then accounts that never signed in.
- A console line with the number of accounts checked and the number reported, the report path, and a table of the reported accounts.

Errors stop the script with a message that says no report was written. It sets no custom exit code.

## Review notes

- The CSV holds user names and activity dates for accounts that are likely unmonitored, which is useful to an attacker. Store it somewhere access-controlled and delete it when the review is done, rather than leaving it in whatever folder the script ran from.
- The script never calls `Disconnect-MgGraph`. With the default `CurrentUser` context scope, the Graph SDK caches the sign-in on disk and stays signed in across PowerShell sessions. Run `Disconnect-MgGraph` afterward, or add `-ContextScope Process` to the connection settings, especially on a shared machine.
- Device code sign-in (`-UseDeviceCode`) is a common phishing target, and many tenants block it with Conditional Access. Prefer the default sign-in window.
- Graph does not return sign-in activity for users who last signed in before April 2020, so those accounts show as `NeverSignedIn`.
- Microsoft notes that requesting sign-in activity with only `AuditLog.Read.All` can fail intermittently when Graph needs `Directory.Read.All` to check the tenant license. If you see a "tenant doesn't have premium license" error on a licensed tenant, that is the likely cause.
- `DisplayName` values are written to the CSV as they are. A name that begins with `=`, `+`, `-` or `@` is treated as a formula if the file is opened in Excel.
- Service accounts are members too, and many sign in rarely. Review the list before disabling anything.

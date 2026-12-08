# Get-InactiveAccountReport.ps1

Lists enabled Entra ID member accounts that have not signed in for longer than a threshold, 90 days by default. It is report-only and changes no account. By default it prints the list and writes nothing to disk. With `-ExportCsv` it also saves a CSV. It supports CMMC IA.L2-3.5.6, which requires identifiers to be disabled after a defined period of inactivity, by producing the list a reviewer works from.

It runs from an admin workstation against Microsoft Graph, not on endpoints, so it is not meant for Intune or Company Portal deployment.

## Requirements

- Windows PowerShell 5.1 or later, and the Microsoft Graph PowerShell SDK modules `Microsoft.Graph.Authentication` and `Microsoft.Graph.Users`. `#Requires` lines stop the script before it runs if any of these are missing. It does not install them.
- A tenant in the US Government cloud. `Connect-MgGraph` is called with `-Environment USGov`, so it targets GCC High. It fails against a commercial tenant.
- An Entra ID P1 or P2 license in the tenant. Without one, Graph does not return sign-in activity.
- An account in a role that can read sign-in logs, such as Global Reader, Reports Reader or Security Reader, and consent to the delegated scopes `User.Read.All`, `AuditLog.Read.All` and `Directory.Read.All`. All three are read-only.
- No local administrator rights are needed.

## Parameters

| Parameter | Default | Purpose |
|---|---|---|
| `-InactiveDays` | `90` | Days without a sign-in before an account is reported. Accepts 1 to 3650 |
| `-ExcludeUpn` | none | UPNs to leave out of the report, such as break-glass accounts |
| `-ExportCsv` | off | Also write the report to a CSV file |
| `-OutputPath` | `.\inactive-accounts-<yyyyMMdd-HHmm>.csv` | CSV file. Used only with `-ExportCsv`. If given without it, the script warns and writes nothing |

## How a run works

1. Signs in to Microsoft Graph with the sign-in window. The sign-in is held in memory for this PowerShell process only. If sign-in fails it stops and writes no report.
2. Reads every enabled user with its sign-in activity. If none come back it stops, since that suggests the wrong tenant or cloud.
3. Keeps only `Member` accounts, so guests are not reported, and drops any UPN in `-ExcludeUpn`.
4. Skips accounts created within the threshold, so new hires who have not signed in yet are not flagged.
5. Takes the later of the last interactive and last non-interactive sign-in as the last activity. An account is reported if that date is older than the threshold, or if it has no sign-in at all.
6. Prints the result, writes the CSV if `-ExportCsv` was given and there is at least one account to report, then signs out of Graph. The sign-out runs even when an earlier step fails.

## Outputs

- A console line with the number of accounts checked and the number reported, then a table of the reported accounts.
- With `-ExportCsv`, a UTF-8 CSV with one row per reported account: `UserPrincipalName`, `DisplayName`, `Created`, `LastInteractive`, `LastNonInteractive`, `LastActivity`, `DaysInactive` and `NeverSignedIn`. Rows are sorted with accounts that have signed in first, oldest activity at the top, then accounts that never signed in. A `UserPrincipalName` or `DisplayName` that starts with `=`, `+`, `-`, `@`, a tab or a carriage return gets a leading `'`, so Excel shows it as text instead of running it as a formula. The console table shows the values unchanged.

Errors stop the script with a message that says no report was written. It sets no custom exit code.

## Review notes

- The CSV holds user names and activity dates for accounts that are likely unmonitored, which is useful to an attacker. This is why it is off by default. When you do export, point `-OutputPath` at an access-controlled location and delete the file when the review is done.
- `Directory.Read.All` lets the signed-in session read the whole directory, not only users. It is requested because Microsoft documents intermittent sign-in activity failures without it. It is still read-only and still limited by the signed-in account's role.
- Sign-in uses the Windows sign-in window only. Device code sign-in was removed because it is a common phishing target and is often blocked by Conditional Access.
- Graph does not return sign-in activity for users who last signed in before April 2020, so those accounts show as `NeverSignedIn`.
- Service accounts are members too, and many sign in rarely. Review the list before disabling anything.

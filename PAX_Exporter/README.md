# PAX Exporter — build a validated AI Solutions data package

This tool produces the **thirteen CSV files** and
**`validation-manifest.json`** required by the AI Solutions Intelligence
Dashboard (`.pbit`). It is the automated path for repeat or high-volume
collection and conservatively partitions Advanced Hunting queries into smaller
time windows.

> **TL;DR:** connect to Exchange Online, run
> `Invoke-AISolutionsExport.ps1` with `-IncludeSectionA`, and enter the four
> printed values when the PBIT opens. No coding required.

> **Just exploring?** You don't need this tool to try the dashboard — the repo ships sample data. See the top-level [DATA_SETUP_START_HERE.md](../DATA_SETUP_START_HERE.md).

> **Controlled-pilot template:** use
> [AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit](../AI-Solutions-Intelligence-Dashboard%20V27.1%20Controlled%20Pilot.pbit)
> and review the [customer testing conditions](../CUSTOMER_TESTING.md). It is
> approved for bounded, supervised customer testing, not production.

---

## What this produces

The dashboard imports thirteen CSVs. Here is exactly where each one comes from:

| # | File | Produced by | What it needs |
| --- | --- | --- | --- |
| 1 | EntraUsers.csv | `Collect-AISolutionsGraph.ps1` | User.Read.All, LicenseAssignment.Read.All |
| 2 | ai_copilot_usage_graph.csv | `Collect-AICopilotUsage.ps1` | Exchange Online sign-in (see prereqs) |
| 3 | ai_copilot_surface_usage.csv | `Collect-AICopilotUsage.ps1` | Exchange Online sign-in (see prereqs) |
| 4 | ai_activity_sessions.csv | `Invoke-AISolutionsExport.ps1` | ThreatHunting.Read.All + `CloudAppEvents` (Defender for Cloud Apps) |
| 5 | ai_oauth_consents.csv | `Collect-AISolutionsGraph.ps1` | AuditLog.Read.All |
| 6 | ai_sso_signins.csv | `Collect-AISolutionsGraph.ps1` | AuditLog.Read.All |
| 7 | ai_file_proximity.csv | `Invoke-AISolutionsExport.ps1` | ThreatHunting.Read.All |
| 8 | ai_offhours_geo.csv | `Invoke-AISolutionsExport.ps1` | ThreatHunting.Read.All + Entra ID P2 + `EntraIdSignInEvents` |
| 9 | ai_solutions_catalog.csv | `Collect-AISolutionsGraph.ps1` (auto-seeded) | nothing — review & customize |
| 10 | ai_client_channel.csv | `Invoke-AISolutionsExport.ps1` | ThreatHunting.Read.All |
| 11 | ai_appgov_alerts.csv | `Invoke-AISolutionsExport.ps1` (placeholder) | Microsoft Defender for Cloud Apps — optional |
| 12 | ai_cloud_discovery.csv | `Invoke-AISolutionsExport.ps1` (placeholder) | Microsoft Defender for Cloud Apps — optional |
| 13 | ai_mda_sessions.csv | `Invoke-AISolutionsExport.ps1` (placeholder) | Microsoft Defender for Cloud Apps — optional |

**Files 11–13** are written as **empty placeholder files** (header row only) so the dashboard always opens, even if you don't have Microsoft Defender for Cloud Apps (MDA). If you *do* have MDA data, drop your real CSVs into the output folder with those exact names and the tool will leave them untouched. See [How the MDA files work](#how-the-mda-files-work) below.

**File 9** (`ai_solutions_catalog.csv`) is your list of known AI tools. The tool writes a ready-to-use starter version for you — you can edit it. See [The AI solutions catalog](#the-ai-solutions-catalog).

A successful full `-IncludeSectionA` run also writes:

- `.aisid-purview-collection.json` — collector completeness evidence used by
  the finalizer
- `validation-manifest.json` — the PBIT's required package seal containing the
  source window, row counts, byte lengths, and SHA-256 hash for every CSV

The manifest requires exactly the approved 13 CSV filenames. Missing files,
additional CSVs, invalid headers or typed values, incomplete/stale Purview
evidence, and any post-manifest CSV modification fail closed. Do not edit or
replace a CSV after finalization without regenerating the manifest.

### Exact CSV contracts

The first row of every file must match exactly. The collectors enforce these headers and also write them when a query returns zero rows.

| File | Exact header |
| --- | --- |
| `EntraUsers.csv` | `userPrincipalName,displayName,department,jobTitle,city,country,companyName,accountEnabled,userType,createdDateTime,hasLicense,assignedLicenses,manager_displayName,manager_userPrincipalName` |
| `ai_copilot_usage_graph.csv` | `UserPrincipalName,YearMonth,TeamsPrompts,WordPrompts,ExcelPrompts,OutlookPrompts,PowerPointPrompts,ChatPrompts,TotalPrompts,ActiveDays,LastActivityDate` |
| `ai_copilot_surface_usage.csv` | `UserPrincipalName,YearMonth,Surface,SourceWorkload,SourceAppHost,PromptCount,ActiveDays,LastActivityDate` |
| `ai_activity_sessions.csv` | `UPN,AISolution,YearMonth,Sessions,ActiveDays,EstimatedPrompts,DistinctDevices,Category,RiskTier` |
| `ai_oauth_consents.csv` | `UPN,AppName,YearMonth,ConsentCount,LastConsent,PermissionWeight,Permissions` |
| `ai_sso_signins.csv` | `UPN,Application,YearMonth,SignInCount,DistinctDays,IsGuest,Countries,HasConditionalAccess,LastSignIn` |
| `ai_file_proximity.csv` | `Timestamp,UPN,AISolution,YearMonth,FileName,FolderCategory,FolderPath,SecondsToAI,NameMatchesSensitivePattern,FolderMatchesSensitive` |
| `ai_offhours_geo.csv` | `UPN,YearMonth,TotalSessions,OffHoursSessions,OffHoursPct,DistinctCountries,AnomalousCountryCount,AnomalousCountries` |
| `ai_solutions_catalog.csv` | `AISolution,Category,Vendor,RiskTier,DefaultDataHandling,SolutionGroup` |
| `ai_client_channel.csv` | `AISite,Channel,YearMonth,EventCount` |
| `ai_appgov_alerts.csv` | `Timestamp,YearMonth,UPN,AppName,AlertType,Severity,Description` |
| `ai_cloud_discovery.csv` | `AIDomain,AppCategory,YearMonth,RiskScore,UploadVolumeMB,DownloadVolumeMB,TransactionCount,DistinctUsers,SanctionStatus` |
| `ai_mda_sessions.csv` | `Timestamp,YearMonth,UPN,AppName,ActionType,PolicyHit,PolicyAction,IPAddress,CountryCode,EventCount` |

For populated `ai_mda_sessions.csv` rows, `PolicyHit` must be `TRUE` or `FALSE`, and `PolicyAction` must be `Allow`, `Warn`, or `Block`.

---

## Mixed-license and partial-coverage tenants

The exporter does not require every observed user to have E5/E7, and it does not
filter output to an E5/E7 cohort. One authorized collector identity or app calls
Microsoft Graph, Defender, and Purview; the people represented in exported rows
do not supply collector credentials.

Source licensing and onboarding can still limit coverage by user, device, event,
or retention window. A full `EntraUsers.csv` can therefore be combined with
Defender or Purview telemetry that covers only part of the directory. Before a
pilot, record the intended cohort and verify coverage source by source:

| Source | Coverage check |
| --- | --- |
| Entra users and licenses | Does `EntraUsers.csv` contain the same population intended for the pilot? |
| Purview Copilot activity | Are the intended Copilot users licensed, audited, and retained for the full window? |
| MDE hunting tables | Are intended devices/users onboarded and entitled to the queried tables? |
| `EntraIdSignInEvents` | Is Entra ID P2 coverage present for the intended cohort? |
| `CloudAppEvents` and MDA exports | Are Defender for Cloud Apps and required connectors enabled for the intended scope? |

Use an exact header-only stub when an entire source is unavailable. For partial
coverage, retain the available rows, document the gap, and avoid presenting the
result as workforce-complete.

The model's `Copilot Adoption %` is `[Active Copilot Users] / [Total Entra Users]`;
partial Purview coverage with a full-directory denominator can understate it.
`Copilot License Utilization` is
`[Active Licensed Copilot Users] / [Licensed Copilot Users]` and is the preferred
licensed-cohort view when license inventory and activity coverage are aligned.

---

## Before you start (prerequisites)

Work through this list once. It takes a few minutes.

### 1. PowerShell 7 or newer

Open PowerShell and check your version:

```powershell
$PSVersionTable.PSVersion
```

`Major` must be `7` or higher. If not, install [PowerShell 7+](https://learn.microsoft.com/powershell/scripting/install/installing-powershell), then close and reopen your terminal.

### 2. One module (only for the Copilot usage file)

Only the Purview collection step adds a module dependency. The other collection
and validation scripts use built-in commands. Install:

```powershell
Install-Module ExchangeOnlineManagement -Scope CurrentUser
```

If asked to trust the PSGallery repository, answer **Y**. You only do this once.

### 3. Permissions
The identity you sign in with must have these Microsoft Graph permissions, all admin-consented:

- `ThreatHunting.Read.All` — `ai_activity_sessions.csv`,
  `ai_file_proximity.csv`, `ai_offhours_geo.csv`, and `ai_client_channel.csv`
- `User.Read.All` — users and managers in `EntraUsers.csv`
- `LicenseAssignment.Read.All` — resolves license GUIDs to `skuPartNumber`;
  broader `Directory.Read.All` also works
- `AuditLog.Read.All` — OAuth consents and sign-ins
- For the two Copilot usage files, an account that can run Exchange Online audit
  search

- Add the four Graph permissions as **Application permissions** for the documented
  app-only path. A Privileged Role Administrator or Global Administrator must
  grant tenant-wide admin consent.
- For `Search-UnifiedAuditLog`, the interactive collector identity needs
  **View-Only Audit Logs** or **Audit Logs** in Exchange Online. Purview portal
  search/export instead uses **Audit Reader** or **Audit Manager**; eDiscovery
  roles alone do not satisfy the cmdlet prerequisite.
- Delegated/interactive Graph access also depends on the signed-in user's supported
  Entra or Defender role. See [authentication.md](docs/authentication.md).

### 4. How you'll sign in (pick one)

You prove who you are to Microsoft Graph one of two ways:

- **Access token** — fastest to try. You paste a bearer token on the command line. Tokens expire after about an hour.
- **App registration (recommended for a full run)** — register an app once, grant the permissions above, create a client secret. Best for repeatable runs and long windows.

Full walk-throughs for both are in [docs/authentication.md](docs/authentication.md).

> **Never** paste a token or secret into a file. You pass it on the command line at runtime only. Nothing is written to disk or logged.

---

## Run it — step by step

The recommended path runs the complete export and finalizer from one
orchestrator command. It produces all thirteen CSVs, Purview completeness
evidence, and the required validation manifest in the **same output folder**.

### Step 1 — Open PowerShell 7 in this folder

Open **PowerShell 7** and run the `cd` command with the **full path** to the `PAX_Exporter` folder on your machine. The path depends on where you downloaded or cloned the repository.

**Example — if you cloned to your Downloads folder:**
```powershell
cd "C:\Users\YourName\Downloads\AI-Solutions-Intelligence-Dashboard\PAX_Exporter"
```

**Example — if you cloned to your Desktop:**
```powershell
cd "C:\Users\YourName\Desktop\AI-Solutions-Intelligence-Dashboard\PAX_Exporter"
```

> Replace `YourName` with your Windows username and adjust the path to match wherever you saved the repository. When the command works, your prompt will end with `...\PAX_Exporter>`.

### Step 2 — Pick your date window

Decide the start and end of the period you want to report on. Dates are written `YYYY-MM-DD`; the end date is **exclusive**. Native Defender Advanced Hunting commonly exposes about 30 days of data, while Entra and Purview retention depends on licensing and policy. A larger requested range does not recover data that the source no longer retains.

> `ai_activity_sessions.csv` uses `CloudAppEvents`, which requires Defender for Cloud Apps data in Advanced Hunting. MDE Plan 2 alone provides the device-event tables used by files 7 and 10, but not `CloudAppEvents`.
> For a tenant without `CloudAppEvents`, add `-SkipActivitySessions` to the
> Step 4 command. The orchestrator creates the exact header-only
> `ai_activity_sessions.csv` and continues with the other three presets.

### Step 3 — Get your Graph credentials ready

Follow [docs/authentication.md](docs/authentication.md) to either grab an **access token** or set up an **app registration**. Keep the values handy for the commands below. The examples use `<PLACEHOLDERS>` — replace them with your real values.

### Step 4 — Run the complete export and finalizer

Sign in to Exchange Online first:

```powershell
Connect-ExchangeOnline
```

Then run the full package with an access token:

```powershell
.\Invoke-AISolutionsExport.ps1 -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputDirectory '.\dashboard_data' -AccessToken '<YOUR_ACCESS_TOKEN>' -IncludeSectionA
```

Or with an app registration:

```powershell
$secret = Read-Host -AsSecureString 'Client secret'
.\Invoke-AISolutionsExport.ps1 -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputDirectory '.\dashboard_data' -TenantId '<TENANT_ID>' -ClientId '<CLIENT_ID>' -ClientSecret $secret -IncludeSectionA
```

This one run produces all thirteen CSVs, writes
`.aisid-purview-collection.json`, validates the package, and atomically writes
`validation-manifest.json`. With `-SkipActivitySessions`,
`ai_activity_sessions.csv` is a header-only stub and the other three Defender
presets still run.

Purview audit search sessions return at most 50,000 records per date window.
The collector can exceed 50,000 records overall by discarding saturated results
and recursively splitting the window into non-overlapping halves. If a
one-minute window still reaches the ceiling, it throws instead of silently
truncating data.

### Step 5 — Review the AI solutions catalog

Open `.\dashboard_data\ai_solutions_catalog.csv` and adjust it to your
organization (see the next section). If you edit it in Excel, use **File → Save
As → CSV UTF-8** to keep it a plain CSV.

Because the manifest seals every CSV, rerun the finalizer after editing:

```powershell
.\New-AISolutionsValidationManifest.ps1 -OutputDirectory '.\dashboard_data' -StartDate '<START_DATE>' -EndDate '<END_DATE>'
```

The Purview evidence must still be within the configured maximum age. If it is
not, rerun the full Step 4 export instead.

### Step 6 — Open the dashboard with all four parameter values

The finalizer prints the exact values to enter. Open
[AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit](../AI-Solutions-Intelligence-Dashboard%20V27.1%20Controlled%20Pilot.pbit)
in Power BI Desktop and enter:

| Power BI parameter | Value |
| --- | --- |
| `AI_Data_Folder_Path` | Full path to `dashboard_data` |
| `AI_Expected_Window_Start_Utc` | Printed start UTC value |
| `AI_Expected_Window_End_Utc` | Printed end UTC value |
| `AI_Maximum_Manifest_Age_Hours` | `36` for the controlled pilot |

Click **Load**. The report verifies the manifest and each CSV before importing
data.

> **Tip:** if a file comes back empty because there was no matching activity in
> your window, that's expected when its exact header-only stub is present. If
> validation fails, do not bypass the gate; correct the package and regenerate
> the manifest.

### Staged collection and manual finalization

If you intentionally run the collectors separately, use the same start and end
dates for every source and finalize only after all 13 CSVs are ready:

```powershell
.\Invoke-AISolutionsExport.ps1 -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputDirectory '.\dashboard_data' -AccessToken '<YOUR_ACCESS_TOKEN>'
.\Collect-AISolutionsGraph.ps1 -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputDirectory '.\dashboard_data' -AccessToken '<YOUR_ACCESS_TOKEN>'
Connect-ExchangeOnline
.\Collect-AICopilotUsage.ps1 -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputDirectory '.\dashboard_data'
.\New-AISolutionsValidationManifest.ps1 -OutputDirectory '.\dashboard_data' -StartDate '<START_DATE>' -EndDate '<END_DATE>'
```

Substitute the app-registration parameters for the token where needed. The last
command must succeed before the PBIT can refresh.

---

## The AI solutions catalog

`ai_solutions_catalog.csv` is the one file that describes *your* AI landscape — which tools are approved and which are shadow IT. Step 5 writes a starter version with 23 common tools so you're never staring at a blank file.

Its columns are:

```
AISolution,Category,Vendor,RiskTier,DefaultDataHandling,SolutionGroup
```

- **RiskTier** is one of `Sanctioned`, `Conditional`, `Unsanctioned`. The dashboard uses this to split tools into **Licensed** vs **Shadow** AI.
- **SolutionGroup** is a display label such as `Microsoft Copilot`, `Licensed Third-Party`, or `Shadow AI`.

Add, remove, or re-classify rows to match your organization, then save it back as CSV. The tool **never overwrites** a catalog that already exists, so your edits are safe on future runs.

---

## How the MDA files work

`ai_appgov_alerts.csv`, `ai_cloud_discovery.csv`, and `ai_mda_sessions.csv` come from **Microsoft Defender for Cloud Apps (MDA)**, which is a separate product from Defender Advanced Hunting. This tool cannot pull them for you, so it writes **empty placeholder files** (just the header row) so the dashboard still opens.

If you have MDA, export those three reports yourself and save them into your output folder using those exact filenames **before** you run Step 4 — the tool will detect them and leave them untouched. If you don't have MDA, leave the placeholders as-is; the dashboard degrades gracefully.

---

<a id="sensitive-data-warning"></a>

## ⚠️ Sensitive data warning

**The CSVs this tool produces contain raw audit data** — user identifiers, IP addresses, geolocation, user agents, and resource names, depending on the query.

- Treat all exported output as **Highly Confidential**.
- **You are responsible** for storing, transmitting, and disposing of this data securely and in line with your organization's policies and applicable law.
- **Never commit exported CSVs** or credentials to source control (see [.gitignore](.gitignore)).
- **Never paste tokens or secrets into files** — pass them at runtime only.
- The generated CSVs and derived PBIX files are **not automatically labeled,
  encrypted, or access-controlled**. Apply organizational sensitivity labels,
  retention, storage controls, and least-access rules before sharing.
- Purview audit-derived Copilot values are directional and can differ from the
  official Microsoft 365 Copilot usage report.

See [SECURITY.md](SECURITY.md) for responsible-use guidance.

---

## Advanced — run a single Defender query yourself

Under the hood, the four Defender files are produced by
`Export-DefenderAdvancedHunting.ps1`. It uses a conservative default saturation
threshold of 10,000 rows to subdivide time windows before they approach current
Advanced Hunting result limits.

> Current Microsoft documentation lists result-set quotas of up to 100,000 rows
> and 64 MB. Limits can change, and a result-size ceiling can be reached before a
> row threshold. The exporter's configurable `RowCap` is therefore a conservative
> partitioning trigger, not a statement of the current service maximum. Review
> saturation warnings, source retention, and output reasonableness before treating
> an export as complete.

You normally don't need to call it directly — `Invoke-AISolutionsExport.ps1` runs it for all four presets with the right settings. But if you want to run one query yourself:

```powershell
$kql = Get-Content .\presets\CloudAppEvents_ai_activity_sessions.kql -Raw
.\Export-DefenderAdvancedHunting.ps1 -Query $kql -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputPath '.\ai_activity_sessions.csv' -AccessToken '<YOUR_ACCESS_TOKEN>'
```

More detail:

| Page | What it covers |
| --- | --- |
| [docs/quickstart.md](docs/quickstart.md) | The long, step-by-step single-query first run |
| [docs/authentication.md](docs/authentication.md) | Access token vs. app registration |
| [docs/how-it-works.md](docs/how-it-works.md) | The time-slicing algorithm + a worked example |
| [docs/parameters.md](docs/parameters.md) | Full parameter reference |
| [docs/presets-and-kql.md](docs/presets-and-kql.md) | Using and editing the KQL presets |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Fixes for common errors |

---

## Repository layout

```
PAX_Exporter/
├── README.md                          ← you are here
├── Invoke-AISolutionsExport.ps1       ← full export orchestrator and package finalizer
├── Collect-AISolutionsGraph.ps1       ← Graph files 1,5,6 + catalog seed 9
├── Collect-AICopilotUsage.ps1         ← Purview files 2–3 (wide + normalized Copilot usage)
├── New-AISolutionsValidationManifest.ps1 ← validates and seals the complete package
├── Export-DefenderAdvancedHunting.ps1 ← low-level single-query exporter (called by the orchestrator)
├── Invoke-SmokeTest.ps1               ← validation harness (Defender path)
├── Invoke-FullExportSmokeTest.ps1     ← validation harness (all 13 files)
├── LICENSE                            ← MIT
├── SECURITY.md                        ← reporting + data-handling
├── .gitignore                         ← keeps exported data/secrets out of git
├── docs/
│   ├── quickstart.md
│   ├── authentication.md
│   ├── how-it-works.md
│   ├── parameters.md
│   ├── presets-and-kql.md
│   └── troubleshooting.md
├── presets/
│   ├── EntraIdSignInEvents_ai_offhours_geo.kql
│   ├── CloudAppEvents_ai_activity_sessions.kql
│   ├── DeviceNetworkEvents_ai_client_channel.kql
│   └── DeviceNetworkEvents_ai_file_proximity.kql
└── Tests/
```

---

## License & attribution

Licensed under the [MIT License](LICENSE) — Copyright (c) Microsoft Corporation.

Built on the time-slicing approach from the Microsoft PAX project (MIT).

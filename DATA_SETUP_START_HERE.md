# Get Your Data — Start Here 🟢

A friendly, step-by-step guide to collecting the data the **AI Solutions Intelligence Dashboard** needs — written for people who are **not** IT experts. No prior scripting experience required.

By the end you'll have **13 CSV files plus a validation manifest** in one folder
and an open Power BI report showing your organization's AI usage.

> **Controlled customer pilot:** use
> [AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit](AI-Solutions-Intelligence-Dashboard%20V27.1%20Controlled%20Pilot.pbit)
> and review the [customer testing conditions](CUSTOMER_TESTING.md). This build is
> approved for bounded, supervised testing; it is not production-certified.

> **Two detailed guides already exist** if you want the deep version:
> - Manual, click-by-click: [INSTRUCTIONS_v26.md](INSTRUCTIONS_v26.md)
> - Automated exporter: [PAX_Exporter/README.md](PAX_Exporter/README.md)
>
> This page is the gentle overview that ties them together. Start here.

---

## Choose your method

There are two ways to collect the data. Both produce the **same validated
13-CSV package** and open the **same** report. Pick **one** option below and
follow it from top to bottom — every step you need is inside that option, so you
never have to jump back and forth.

- **Option 1 — Manual (copy & paste)** — best for a one-time pull when the expected event volume fits the portal export limits. Mostly copy-paste from the Defender portal; a few files need PowerShell.
- **Option 2 — Automated exporter (run a script)** — best for repeat or high-volume pulls. It conservatively partitions Advanced Hunting queries into smaller time windows and surfaces saturation warnings.

> Not sure? Pick Option 1.

Go to [Option 1](#option-1--manual-step-by-step) · Go to [Option 2](#option-2--automated-step-by-step)

> **Heads-up on wording:** the detailed guide [INSTRUCTIONS_v26.md](INSTRUCTIONS_v26.md) uses **"Path A / Path B"** to mean something different — whether your tenant has **MDA** (Microsoft Defender for Cloud Apps). That is a separate choice from **Option 1 vs Option 2** here.

---

## Check source coverage before you collect

The report can run when only part of the workforce has E5/E7 or qualifying
standalone licenses. One authorized collector identity or app calls the APIs;
individual observed users do not sign in to the exporter or report. The exporter
does **not** automatically restrict rows to E5/E7 users.

Licensing, onboarding, connectors, and retention still determine which
users/devices/events each source returns. It is therefore possible to load a full
directory from `EntraUsers.csv` while Defender or Purview telemetry covers only a
subset. Before testing:

1. Record the intended pilot cohort and reporting window.
2. Confirm coverage separately for Entra, Purview Audit, MDE, and MDA.
3. Use exact header-only stubs only when an entire source is unavailable.
4. Do not mix a workforce-wide denominator with subset-only activity without
   labeling the result as partial coverage.

`Copilot Adoption %` is activity-based: observed active Copilot users divided by
eligible rows in `EntraUsers.csv`. Partial activity coverage can understate it.
`Copilot License Utilization` instead compares active licensed Copilot users with
users whose `assignedLicenses` contains `Microsoft_365_Copilot`; it is the better
licensed-cohort view when both the license inventory and activity source cover
that cohort. See [Customer Testing](CUSTOMER_TESTING.md#mixed-license-and-partial-coverage-pilots).

---

## Option 1 — Manual (step by step)

Follow these steps in order. The full click-by-click detail (with every query) is in [INSTRUCTIONS_v26.md](INSTRUCTIONS_v26.md) and the query pack [kql_queries_v22_E5V3.kql](kql_queries_v22_E5V3.kql).

> **What to expect — this option has two parts:**
> - **Part 1 (Steps 2–3): portal exports and one catalog file.** Collect the Defender data available under your licenses and create exact header-only files for unavailable sources.
> - **Part 2 (Steps 4–5): PowerShell.** Collect Entra users, audit logs, and Purview Copilot interactions with the supplied collectors.
>
> You install PowerShell only when you reach Part 2 — Part 1 doesn't need it.

### Step 1 — Make one folder for your data

Create a single, empty folder to hold all 13 CSV files and their generated
validation manifest. For example:
```
C:\AI_Usage_Data\
```
Remember this path — you'll type it into the report at the end. **Keep the trailing backslash.**

---

**Part 1 — Portal exports and the catalog**

### Step 2 — Six files from Microsoft Defender (copy & paste queries)
For each of the six Defender queries (no PowerShell needed for these — they come straight from the portal):
1. Go to **https://security.microsoft.com**
2. In the left menu, open **Hunting → Advanced Hunting**
3. Click **+ New query**
4. Open [kql_queries_v22_E5V3.kql](kql_queries_v22_E5V3.kql), copy one query, and paste it in
5. Click **Run query**
6. Click **Export → Export to CSV**
7. **Rename** the downloaded file to the exact name listed for that query (e.g. `ai_activity_sessions.csv`) and move it into your data folder

> **If you see "result set size exceeded the allowed limit":** narrow the time range or use the PAX exporter, which partitions queries and detects saturated windows. Native Defender Advanced Hunting commonly retains about 30 days; a wider query cannot recover expired data.

> **If you see "Failed to resolve table ...":** that table isn't available under your tenant's licenses or connected products. Do not omit the file; create the exact header-only stub documented in [INSTRUCTIONS_v26.md](INSTRUCTIONS_v26.md) so Power Query can refresh.

> **If you see "No results found in the specified time frame":** that's **fine** — the query ran correctly, there just wasn't matching activity. Save the exact header-only file so Power Query can refresh.

### Which AI tools does it collect?

By default both the manual queries and the exporter look for the same 60+ common
AI tools (Microsoft 365 Copilot, ChatGPT, Claude, Gemini, GitHub Copilot,
Perplexity, and many more).

Want to add your own or narrow the list? For the automated path, edit the preset
files in `PAX_Exporter/presets`. For a manual run, make the same change in the
corresponding section of `kql_queries_v22_E5V3.kql`. Step-by-step instructions
are in `PAX_Exporter/docs/presets-and-kql.md` under "Customize which AI tools are
collected."

### Step 3 — One file you fill in by hand
`ai_solutions_catalog.csv` is a small reference list of AI tools. A ready-to-use starter version is in [INSTRUCTIONS_v26.md](INSTRUCTIONS_v26.md) — copy it into your data folder and adjust for your organization. No tools needed — it's just a short list you edit.

---

**Part 2 — Files that need PowerShell**

### Step 4 — Install PowerShell 7

The remaining live files come from Microsoft Graph and Microsoft Purview, which are collected through **PowerShell 7** (newer than the Windows PowerShell included with Windows). Installing it is quick — pick **one** option:

**Option A — Microsoft Store (easiest):**
1. Open the **Microsoft Store** app.
2. Search for **PowerShell**.
3. Click the one published by **Microsoft** and press **Get / Install**.

**Option B — One command (if you have `winget`):**
```powershell
winget install --id Microsoft.PowerShell --source winget
```

**Option C — Download the installer:**
1. Go to the official [PowerShell installation guide](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows).
2. Download the **Windows x64 .msi** installer.
3. Double-click it and click **Next** through the wizard.

**Now confirm it worked:**
1. Press the **Start** menu and type **PowerShell 7**, then open the app named **PowerShell 7 (x64)**.
2. Paste this and press Enter:
   ```powershell
   $PSVersionTable.PSVersion
   ```
3. You should see a version starting with **7** (e.g. `7.4.x`). If you do, you're ready. ✅

> From here on, always use the **PowerShell 7** window (the one you just opened), not the older blue "Windows PowerShell".

**Optional install — the Microsoft Graph module**

The supplied `Collect-AISolutionsGraph.ps1` script uses Microsoft Graph REST and
does not require the Microsoft.Graph PowerShell module. Install the module only
if you plan to follow the manual `Connect-MgGraph` / `Get-MgUser` example in
`INSTRUCTIONS_v26.md`:
```powershell
Install-Module Microsoft.Graph -Scope CurrentUser
```
- If it asks to trust the **PSGallery** repository, type **Y** and press Enter.
- It takes a couple of minutes and only needs to be done **once**.

> `ai_copilot_usage_graph.csv` and `ai_copilot_surface_usage.csv` require Purview Audit and the Exchange module: `Install-Module ExchangeOnlineManagement -Scope CurrentUser`. The normalized surface file retains every workload Purview reports rather than limiting the dashboard to a fixed app list.

### Step 5 — Graph and Purview files (PowerShell 7)
Use `Collect-AISolutionsGraph.ps1` for Entra users, license SKU names, app
consents, sign-ins, and the catalog seed. Use
`Collect-AICopilotUsage.ps1` for both Purview Copilot files, passing the same
`-StartDate` and `-EndDate` used for the other exports. The collector can return
more than 50,000 records overall by adaptively splitting saturated date
windows; it stops with an error rather than silently truncating if even a
one-minute window reaches the service ceiling. The exact commands are in
[PAX_Exporter/README.md](PAX_Exporter/README.md).

---

### Step 6 — Validate and seal the data package

After all 13 CSVs are ready, run:

```powershell
.\PAX_Exporter\New-AISolutionsValidationManifest.ps1 -OutputDirectory 'C:\AI_Usage_Data' -StartDate '<START_DATE>' -EndDate '<END_DATE>'
```

The finalizer verifies the exact file set, headers, typed values, current
Purview completeness evidence, row counts, byte lengths, and hashes. It writes
`validation-manifest.json` and prints the four Power BI parameter values. Any
CSV edit after this step invalidates the package; rerun the finalizer before
refreshing.

---

### Step 7 — Open the dashboard

1. Make sure Power BI Desktop is installed (get it free from the Microsoft Store).
2. Double-click **AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit**, the repository's only published template.
3. Enter the four values printed by the finalizer:

   | Parameter | Pilot value |
   | --- | --- |
   | `AI_Data_Folder_Path` | `C:\AI_Usage_Data` |
   | `AI_Expected_Window_Start_Utc` | Printed UTC start |
   | `AI_Expected_Window_End_Utc` | Printed UTC end |
   | `AI_Maximum_Manifest_Age_Hours` | `36` |

4. Click **Load**. Power BI verifies the manifest and all 13 CSVs before it
   builds the report. 🎉

> To refresh later, recollect the data and regenerate
> `validation-manifest.json` before clicking **Refresh**. Never reuse a manifest
> after replacing or editing a CSV.

---

## Option 2 — Automated (step by step)

Follow these steps in order. This path produces and seals the validated
13-CSV package and conservatively partitions Advanced Hunting requests.
Current service quotas include result-count and result-size limits, so review
any saturation warning before treating an export as complete. Full detail is in
[PAX_Exporter/README.md](PAX_Exporter/README.md).

### Step 1 — Install PowerShell 7

The exporter scripts run in **PowerShell 7** (this is newer than the "Windows PowerShell" that ships with Windows). It's the same installer as Option 1 — pick **one** option:

**Option A — Microsoft Store (easiest):**
1. Open the **Microsoft Store** app.
2. Search for **PowerShell**.
3. Click the one published by **Microsoft** and press **Get / Install**.

**Option B — One command (if you have `winget`):**
```powershell
winget install --id Microsoft.PowerShell --source winget
```

**Option C — Download the installer:**
1. Go to the official [PowerShell installation guide](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows).
2. Download the **Windows x64 .msi** installer.
3. Double-click it and click **Next** through the wizard.

**Now confirm it worked:**
1. Press the **Start** menu and type **PowerShell 7**, then open the app named **PowerShell 7 (x64)**.
2. Paste this and press Enter:
   ```powershell
   $PSVersionTable.PSVersion
   ```
3. You should see a version starting with **7** (e.g. `7.4.x`). If you do, you're ready. ✅

> From here on, always use the **PowerShell 7** window (the one you just opened), not the older blue "Windows PowerShell".

### Step 2 — Make one folder for your data

Create a single, empty folder to hold all 13 CSV files and the generated
manifest. For example:
```
C:\AI_Usage_Data\
```
Remember this path — you'll type it into the report at the end. **Keep the trailing backslash.**

### Step 3 — Get permission to read the data
The scripts sign in to Microsoft Graph and need these permissions **granted and admin-consented** by your tenant admin:
- `ThreatHunting.Read.All` (for the Defender data)
- `User.Read.All`, `LicenseAssignment.Read.All`, `AuditLog.Read.All` (for the Graph data)

These are **Application permissions** for the documented app-only path. A
Privileged Role Administrator or Global Administrator must grant tenant-wide
admin consent. The interactive Copilot collector separately requires
`Search-UnifiedAuditLog` access: **View-Only Audit Logs** or **Audit Logs** in
Exchange Online. Purview portal search/export uses **Audit Reader** or **Audit
Manager**; eDiscovery roles alone are not sufficient.

> If a run stops with **HTTP 403**, verify both the app permission and admin-consent status. A 403 in the Purview step can instead mean the signed-in collector does not have the audit-log role.

### Step 4 — Sign in and get an access token
The most reliable option for repeat runs is an **app registration** (your admin creates one and gives you a Tenant ID, Client ID, and Client Secret). See [PAX_Exporter/docs/authentication.md](PAX_Exporter/docs/authentication.md) for both options explained simply.

### Step 5 — Run the complete exporter
In your **PowerShell 7** window, change into the exporter folder, connect to
Exchange Online, then run the full orchestrator (replace the
`<PLACEHOLDERS>`; your data folder is the one from Step 2):

<small style='color:#666'>Tip: copy each command below, paste it into PowerShell, then press Enter.</small>

Open **PowerShell 7** and navigate to the `PAX_Exporter` folder using the **full path** to wherever you downloaded or cloned the repository:

```powershell
# Replace YourName and the folder path to match where you saved the repo
cd "C:\Users\YourName\Downloads\AI-Solutions-Intelligence-Dashboard\PAX_Exporter"
```

> When the command works, your prompt will end with `...\PAX_Exporter>`. If you see a *"Cannot find path"* error, the path doesn't match — check the folder name and location and try again.

```powershell
Connect-ExchangeOnline
$secret = Read-Host -AsSecureString 'Client secret'
.\Invoke-AISolutionsExport.ps1 -TenantId <TENANT_ID> -ClientId <CLIENT_ID> -ClientSecret $secret -StartDate '<START_DATE>' -EndDate '<END_DATE>' -OutputDirectory 'C:\AI_Usage_Data' -IncludeSectionA
```

If Defender for Cloud Apps or `CloudAppEvents` is unavailable, add
`-SkipActivitySessions` to that command. The script then creates the exact
header-only `ai_activity_sessions.csv` and continues with the other three
Advanced Hunting exports.

The orchestrator writes the four Defender-based files, three MDA placeholders,
four Graph/catalog files, and two Purview files. It also writes current Purview
completeness evidence, verifies the exact 13-file contract, and creates
`validation-manifest.json`. It fails loudly if a non-skipped source or any
validation check fails. The final output prints the four values required by the
PBIT.

> **Never type your secret or token directly into a file.** The `Read-Host -AsSecureString` prompt above keeps it out of scripts and logs.

### Step 6 — Open the dashboard

1. Make sure Power BI Desktop is installed (get it free from the Microsoft Store).
2. Double-click **AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit**, the repository's only published template.
3. Enter the four values printed by the exporter:

   | Parameter | Pilot value |
   | --- | --- |
   | `AI_Data_Folder_Path` | `C:\AI_Usage_Data` |
   | `AI_Expected_Window_Start_Utc` | Printed UTC start |
   | `AI_Expected_Window_End_Utc` | Printed UTC end |
   | `AI_Maximum_Manifest_Age_Hours` | `36` |

4. Click **Load**. Power BI validates the manifest and all 13 CSVs before it
   builds the report. 🎉

> To refresh later, rerun the complete export so the CSVs, Purview evidence,
> and manifest are current, then click **Refresh** in Power BI Desktop.

---

## Quick help

| You saw... | What it means | What to do |
|---|---|---|
| "result set size exceeded the allowed limit" | Too much data for one screen | Shrink the time window (e.g. `ago(7d)`) or use **Run query as a search job** |
| "Failed to resolve table ..." | That table/license isn't in your tenant | Create the exact header-only stub; do not omit the file |
| "No results found in the specified time frame" | Query ran fine, no matching activity | Save the exact header-only file |
| **HTTP 403** when running a script | Missing admin-consented permissions | Send the Option 2 → Step 3 permission list to your admin |
| Report can't find files | Wrong folder path or missing CSV | Confirm the folder and CSV filename shown in the error |
| Package validation failed | Manifest missing/stale, window mismatch, or a CSV changed after finalization | Correct the reported issue and regenerate the manifest; do not bypass the gate |

---

## Before you interpret or share results

- `ai_offhours_geo.csv` requires Microsoft Entra ID P2, Advanced Hunting access,
  and retained `EntraIdSignInEvents` data.
- `CloudAppEvents` requires Defender for Cloud Apps data and the Microsoft 365
  activities connector; MDE Plan 2 alone does not provide it.
- Copilot values derived from Purview audit logs are directional and can differ
  from the official Microsoft 365 Copilot usage report.
- `Copilot Adoption %` uses observed active Copilot users divided by eligible
  `EntraUsers.csv` rows; subset-only telemetry can understate it.
- `Copilot License Utilization` is the licensed-cohort measure. The exporter does
  not automatically filter all report data to E5/E7 users.
- Risk scores, geo anomalies, file proximity, and estimated prompts are triage
  signals, not proof of misuse, disclosure, or data leakage.
- Exported CSVs and derived reports are not automatically labeled or encrypted.
  Apply your organization's access, retention, and sensitivity controls.
- For Power BI Service refresh, a local/UNC Folder source requires an on-premises
  gateway. Publishing does not convert `C:\AI_Usage_Data` into a
  SharePoint/OneDrive connector.

Read the complete [V27.1 interpretation and compliance guide](INTERPRETATION_GUIDE.md)
before operational use.

---

*Need the fully detailed versions? Manual: [INSTRUCTIONS_v26.md](INSTRUCTIONS_v26.md) · Automated: [PAX_Exporter/README.md](PAX_Exporter/README.md)*

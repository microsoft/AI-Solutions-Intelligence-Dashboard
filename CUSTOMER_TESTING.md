# V27.1 Controlled Customer Pilot

## Release status

**Controlled customer pilot: CONDITIONAL GO**

Use
[`AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit`](AI-Solutions-Intelligence-Dashboard%20V27.1%20Controlled%20Pilot.pbit)
for bounded, manually supervised customer testing. This release is **not
production-certified**.

| Artifact | Value |
| --- | --- |
| Release date | December 22, 2026 |
| Report pages | 10 |
| Data contract | Exactly 13 CSVs plus `validation-manifest.json` |
| PBIT SHA-256 | `0C579A0A8977F53198C53F7312E56EDB253AB0D82BCA94DFD93439AFC70EC779` |
| Checksum file | [`AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit.sha256`](AI-Solutions-Intelligence-Dashboard%20V27.1%20Controlled%20Pilot.pbit.sha256) |

Verify the download before opening it:

```powershell
(Get-FileHash '.\AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit' -Algorithm SHA256).Hash
```

## Certification evidence

The guarded remediation build completed:

- 14/14 adversarial package tests
- 48/48 live DAX assertions
- 8/8 focused reconstructed-defect tests
- 3/3 required-label checks
- 6/6 customer-ready screenshot checks
- privacy scan: PASS
- clean-refresh idempotence: 2/2 PASS
- refresh, save, close, reopen, and 10-page persistence validation

The original protected PBIX and remediation inputs were not modified.

## Required validated package

The approved PBIT fails closed unless its data folder contains exactly the 13
approved CSV filenames and a current `validation-manifest.json`. The manifest
records the source window, row counts, byte lengths, and SHA-256 hash of every
CSV. It also requires current, complete Purview collection evidence.

Use the full exporter command with `-IncludeSectionA` whenever possible; it
creates the CSVs, evidence, and manifest in one run. For staged/manual
collection, run `PAX_Exporter\New-AISolutionsValidationManifest.ps1` only after
all CSVs are final.

Enter all four PBIT parameters exactly as printed by the finalizer:

- `AI_Data_Folder_Path`
- `AI_Expected_Window_Start_Utc`
- `AI_Expected_Window_End_Utc`
- `AI_Maximum_Manifest_Age_Hours` (`36` for this controlled pilot)

Regenerate the package before every refresh. Missing/additional CSVs, invalid
headers or typed values, incomplete/stale Purview evidence, source-window
mismatch, or any CSV modification after finalization must remain blocking
errors.

## Required disclosures

- Exact replay of the original `run1`/`run2` customer artifacts was not tested
  because those artifacts were unavailable to the certification run.
- Exact original D1-D15 wording was unavailable; the reconstructed defect targets
  were independently validated.
- Risk scores, geo anomalies, file proximity, estimated prompts, and catalog
  classifications are triage signals, not proof of misuse, disclosure, policy
  breach, or malicious intent.
- Source availability depends on licensing, onboarding, connectors, permissions,
  retention, and regional/service support.
- Testing 100,000 rows does not prove performance or completeness at a 400 GB
  workload.

## Mixed-license and partial-coverage pilots

The report can run when only a subset of users has E5/E7 or qualifying standalone
licenses. One authorized collector identity or app supplies API credentials;
individual observed users do not sign in to the exporter or report.

The PAX exporter imports whatever each configured source returns. It does not
automatically filter results to E5/E7 users. A pilot can therefore contain a full
directory in `EntraUsers.csv` while Purview, MDE, Entra sign-in, or MDA telemetry
covers only a subset.

Before customer testing:

1. Define the pilot population and reporting dates.
2. Verify source coverage for that same population.
3. Use exact header-only stubs only for wholly unavailable sources.
4. Record any partial source coverage in the test result.
5. Do not present subset telemetry as workforce-complete.

Metric guardrails:

- `Copilot Adoption %` is active Copilot users divided by total eligible Entra
  users, implemented as `[Active Copilot Users] / [Total Entra Users]`. Partial
  activity coverage with a full-directory denominator can understate adoption.
- `Copilot License Utilization` is:
  `[Active Licensed Copilot Users] / [Licensed Copilot Users]`. Use it for a
  licensed cohort only when `Microsoft_365_Copilot` inventory and activity
  coverage are aligned.

## Customer test boundary

The pilot must be:

- time-boxed and manually supervised
- limited to approved users, data, and environments
- operated with least-privilege collector permissions
- monitored for refresh errors, saturation warnings, missing sources, and
  denominator mismatches
- backed by a rollback path to the prior report
- reviewed before any wider distribution or unattended refresh

Sharing through Power BI Service requires the appropriate Power BI Pro or
Premium Per User licenses, or a qualifying capacity arrangement, for publishers
and consumers. Local Power BI Desktop testing does not grant service-sharing
rights.

Apply organizational sensitivity labels, access controls, retention, deletion,
and auditing to exported CSVs and derived PBIX files. The template does not apply
those controls automatically.

## Production gates still open

Production certification requires, at minimum:

- row-level security design and validation
- secret storage and rotation
- least-privilege access review
- retention and deletion controls
- audit logging
- monitoring and alerting
- retry and rollback validation
- seven working days of unattended soak testing
- customer-scale load testing

Until those gates close, the production verdict remains **NOT CERTIFIED**.

## Start the pilot

1. Download the PBIT and verify its SHA-256 checksum.
2. Follow [Get Your Data - Start Here](DATA_SETUP_START_HERE.md).
3. Record source-by-source coverage and the intended cohort.
4. Generate `validation-manifest.json` after all 13 CSVs are final.
5. Open the PBIT with all four printed parameter values.
6. Compare results with source systems and record discrepancies through
   [GitHub Issues](https://github.com/microsoft/AI-Solutions-Intelligence-Dashboard/issues).

Read the [interpretation and compliance guide](INTERPRETATION_GUIDE.md) before
sharing results.

# AI Solutions Dashboard v26 Sample Data

This package contains the 13 CSV files used by
`AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit`, the repository's
only published template.

- The dataset is fully synthetic and generated with deterministic seed `20260504`.
- It contains 3,069 illustrative data rows.
- All sample user identities use the fictional `contoso.com` domain.
- It contains no tenant export or real employee data.

## Test the template

1. Extract the ZIP while keeping all 13 CSV files together in one folder.
2. Open **PowerShell 7** in the extracted folder and run:
   ```powershell
   .\Prepare-SampleData.ps1
   ```
   The script first verifies the SHA-256 hash of every approved synthetic CSV.
   It then writes fresh synthetic collection evidence and
   `validation-manifest.json`. A modified sample file is rejected.
3. Open `AI-Solutions-Intelligence-Dashboard V27.1 Controlled Pilot.pbit` in
   Power BI Desktop.
4. Enter these parameters:

   | Parameter | Value |
   | --- | --- |
   | `AI_Data_Folder_Path` | Full path to the extracted folder |
   | `AI_Expected_Window_Start_Utc` | `2025-09-01T00:00:00.0000000Z` |
   | `AI_Expected_Window_End_Utc` | `2026-07-01T00:00:00.0000000Z` |
   | `AI_Maximum_Manifest_Age_Hours` | `36` |

5. Load the report.

The manifest is intentionally time-limited. If more than 36 hours pass before a
refresh, rerun `Prepare-SampleData.ps1`; do not increase the pilot maximum age
or hand-edit the manifest.

Do not use the synthetic metrics for operational or governance decisions.

[CmdletBinding()]
param(
    [Parameter()]
    [string]$DataFolder = $PSScriptRoot,

    [Parameter()]
    [string]$ManifestBuilderPath = $(
        $packagedBuilder = Join-Path $PSScriptRoot 'New-AISolutionsValidationManifest.ps1'
        if (Test-Path -LiteralPath $packagedBuilder -PathType Leaf) {
            $packagedBuilder
        }
        else {
            Join-Path (Split-Path -Parent $PSScriptRoot) 'PAX_Exporter\New-AISolutionsValidationManifest.ps1'
        }
    ),

    [Parameter()]
    [ValidateRange(1, 168)]
    [int]$MaximumManifestAgeHours = 36
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$expectedHashes = [ordered]@{
    'EntraUsers.csv'                    = '7741D5AEB0B264676BECB9D24D248A0936AA09B4CC934D10FAA18FA80BE349A7'
    'ai_copilot_usage_graph.csv'         = '22E4E2037440BF71C63DF172B8BF202F6F99C64E2E9DD40B0C1781585623D7F2'
    'ai_copilot_surface_usage.csv'       = 'A7B38D41B9D4D67F2798785E9F1885C06EB5CEDC8593EF2C5C71660D12D01C64'
    'ai_oauth_consents.csv'              = 'D568D2B63CFFD8A7C05720891C9193DE835090AFC721814FDCCE07973681D2C0'
    'ai_sso_signins.csv'                 = '27C8CFF42300987BB333436CEB6338BB0FC448D175A45A32592AE469E8CB7CCE'
    'ai_solutions_catalog.csv'           = '6665875B987AB5C86B792A48AD7F1FB2B989E833E4F9EF1B2B525027472B92D0'
    'ai_appgov_alerts.csv'               = '4E115E33E1D0DCF488672E3053726E163F3E8D52F0E83843377E54D72AD1BE22'
    'ai_cloud_discovery.csv'              = 'A406A5D09DD64AB12C477414E00C04A4A545FED4B9D620E5D0D27E31BDAC047A'
    'ai_mda_sessions.csv'                 = '75288A15F274E0C8F9E40316986B92A543B75B88205ADB6B4C72A891036BC638'
    'ai_activity_sessions.csv'            = '31530956072B4FF26FFB0F1916C28414D4587F18EE492EC43572C6E4BD40B68D'
    'ai_offhours_geo.csv'                 = 'DD9BFDC70FFFA4AA40C50B6BEE1F350081A97938941B2569ACCCC392D9F268CC'
    'ai_client_channel.csv'               = '0B0338081DB79575222D5C1031AB419BAF9BF17CF3F34B04B4476F71EC360401'
    'ai_file_proximity.csv'               = 'FF82AEA9046F5E2ACE948EB11E984D715171E37C0CFA638ABCDAD23D43D1D655'
}

$resolvedDataFolder = [System.IO.Path]::GetFullPath($DataFolder)
if (-not (Test-Path -LiteralPath $resolvedDataFolder -PathType Container)) {
    throw "Sample data folder was not found: $resolvedDataFolder"
}

$resolvedManifestBuilderPath = [System.IO.Path]::GetFullPath($ManifestBuilderPath)
if (-not (Test-Path -LiteralPath $resolvedManifestBuilderPath -PathType Leaf)) {
    throw "Manifest builder was not found: $resolvedManifestBuilderPath. Run this script from the cloned repository or provide -ManifestBuilderPath."
}

$actualCsvNames = @(
    Get-ChildItem -LiteralPath $resolvedDataFolder -File -Filter '*.csv' |
        Sort-Object Name |
        ForEach-Object { $_.Name }
)
$expectedCsvNames = @($expectedHashes.Keys | Sort-Object)

if (($actualCsvNames -join '|') -cne ($expectedCsvNames -join '|')) {
    $missing = @($expectedCsvNames | Where-Object { $_ -cnotin $actualCsvNames })
    $additional = @($actualCsvNames | Where-Object { $_ -cnotin $expectedCsvNames })
    throw "Synthetic sample CSV set is invalid. Missing: $($missing -join ', '); additional: $($additional -join ', ')."
}

foreach ($fileName in $expectedHashes.Keys) {
    $filePath = Join-Path $resolvedDataFolder $fileName
    $actualHash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash
    if ($actualHash -cne $expectedHashes[$fileName]) {
        throw "Synthetic sample hash mismatch for '$fileName'. Restore the approved sample package before preparing it."
    }
}

$sourceWindowStartUtc = '2025-09-01T00:00:00.0000000Z'
$sourceWindowEndUtc = '2026-07-01T00:00:00.0000000Z'
$generatedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
$evidencePath = Join-Path $resolvedDataFolder '.aisid-purview-collection.json'
$temporaryEvidencePath = "$evidencePath.$([Guid]::NewGuid().ToString('N')).tmp"

$evidence = [ordered]@{
    schemaVersion = 1
    collector = 'Prepare-SampleData.ps1'
    status = 'PASS'
    generatedAtUtc = $generatedAtUtc
    sourceWindow = [ordered]@{
        startInclusiveUtc = $sourceWindowStartUtc
        endExclusiveUtc = $sourceWindowEndUtc
    }
    recordsReturned = 128518
    recordCountLimit = 50000
    partitionCount = 3
    isRecordCountLimitExceeded = $false
    isPartialExtraction = $false
    syntheticSample = $true
}

try {
    $json = $evidence | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText(
        $temporaryEvidencePath,
        $json,
        [System.Text.UTF8Encoding]::new($false)
    )
    Move-Item -LiteralPath $temporaryEvidencePath -Destination $evidencePath -Force
}
finally {
    if (Test-Path -LiteralPath $temporaryEvidencePath -PathType Leaf) {
        Remove-Item -LiteralPath $temporaryEvidencePath -Force
    }
}

& $resolvedManifestBuilderPath `
    -OutputDirectory $resolvedDataFolder `
    -StartDate ([datetime]::Parse($sourceWindowStartUtc).ToUniversalTime()) `
    -EndDate ([datetime]::Parse($sourceWindowEndUtc).ToUniversalTime()) `
    -MaximumEvidenceAgeHours $MaximumManifestAgeHours

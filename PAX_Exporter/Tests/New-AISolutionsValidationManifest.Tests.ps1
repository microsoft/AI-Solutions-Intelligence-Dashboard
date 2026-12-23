$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$scriptPath = (Resolve-Path (Join-Path $PSScriptRoot '..\New-AISolutionsValidationManifest.ps1')).Path
$startDate = [datetime]::SpecifyKind([datetime]'2026-05-01T00:00:00', [DateTimeKind]::Utc)
$endDate = [datetime]::SpecifyKind([datetime]'2026-06-01T00:00:00', [DateTimeKind]::Utc)

$headers = [ordered]@{
    'EntraUsers.csv' = 'userPrincipalName,displayName,department,jobTitle,city,country,companyName,accountEnabled,userType,createdDateTime,hasLicense,assignedLicenses,manager_displayName,manager_userPrincipalName'
    'ai_copilot_usage_graph.csv' = 'UserPrincipalName,YearMonth,TeamsPrompts,WordPrompts,ExcelPrompts,OutlookPrompts,PowerPointPrompts,ChatPrompts,TotalPrompts,ActiveDays,LastActivityDate'
    'ai_copilot_surface_usage.csv' = 'UserPrincipalName,YearMonth,Surface,SourceWorkload,SourceAppHost,PromptCount,ActiveDays,LastActivityDate'
    'ai_oauth_consents.csv' = 'UPN,AppName,YearMonth,ConsentCount,LastConsent,PermissionWeight,Permissions'
    'ai_sso_signins.csv' = 'UPN,Application,YearMonth,SignInCount,DistinctDays,IsGuest,Countries,HasConditionalAccess,LastSignIn'
    'ai_solutions_catalog.csv' = 'AISolution,Category,Vendor,RiskTier,DefaultDataHandling,SolutionGroup'
    'ai_appgov_alerts.csv' = 'Timestamp,YearMonth,UPN,AppName,AlertType,Severity,Description'
    'ai_cloud_discovery.csv' = 'AIDomain,AppCategory,YearMonth,RiskScore,UploadVolumeMB,DownloadVolumeMB,TransactionCount,DistinctUsers,SanctionStatus'
    'ai_mda_sessions.csv' = 'Timestamp,YearMonth,UPN,AppName,ActionType,PolicyHit,PolicyAction,IPAddress,CountryCode,EventCount'
    'ai_activity_sessions.csv' = '"UPN","AISolution","YearMonth","Sessions","ActiveDays","EstimatedPrompts","DistinctDevices","Category","RiskTier"'
    'ai_offhours_geo.csv' = '"UPN","YearMonth","TotalSessions","OffHoursSessions","OffHoursPct","DistinctCountries","AnomalousCountryCount","AnomalousCountries"'
    'ai_client_channel.csv' = '"AISite","Channel","YearMonth","EventCount"'
    'ai_file_proximity.csv' = '"Timestamp","UPN","AISolution","YearMonth","FileName","FolderCategory","FolderPath","SecondsToAI","NameMatchesSensitivePattern","FolderMatchesSensitive"'
}

$results = [System.Collections.Generic.List[object]]::new()
$tempDirectories = [System.Collections.Generic.List[string]]::new()

function Add-Result {
    param([string]$Name, [bool]$Pass, [string]$Detail)

    $results.Add([PSCustomObject]@{ Name = $Name; Pass = $Pass; Detail = $Detail })
    $label = if ($Pass) { 'PASS' } else { 'FAIL' }
    $color = if ($Pass) { [ConsoleColor]::Green } else { [ConsoleColor]::Red }
    Write-Host ("{0}: {1} -- {2}" -f $label, $Name, $Detail) -ForegroundColor $color
}

function ConvertTo-UtcIsoString {
    param([datetime]$Value)
    return $Value.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'", [Globalization.CultureInfo]::InvariantCulture)
}

function Write-PurviewEvidence {
    param(
        [string]$Directory,
        [datetime]$EvidenceStart = $startDate,
        [datetime]$EvidenceEnd = $endDate,
        [datetimeoffset]$GeneratedAt = [datetimeoffset]::UtcNow,
        [bool]$IsPartialExtraction = $false
    )

    $evidence = [ordered]@{
        schemaVersion = 1
        status = 'PASS'
        generatedAtUtc = $GeneratedAt.ToUniversalTime().ToString('o')
        sourceWindow = [ordered]@{
            startInclusiveUtc = ConvertTo-UtcIsoString -Value $EvidenceStart
            endExclusiveUtc = ConvertTo-UtcIsoString -Value $EvidenceEnd
        }
        recordsReturned = 0
        recordsParsed = 0
        recordCountLimit = 5000
        partitionCount = 1
        isRecordCountLimitExceeded = $false
        isPartialExtraction = $IsPartialExtraction
    }

    [IO.File]::WriteAllText(
        (Join-Path $Directory '.aisid-purview-collection.json'),
        ($evidence | ConvertTo-Json -Depth 5),
        [Text.UTF8Encoding]::new($false)
    )
}

function New-TestPackage {
    $directory = Join-Path ([IO.Path]::GetTempPath()) ('aisid_manifest_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $directory | Out-Null
    $tempDirectories.Add($directory)

    foreach ($entry in $headers.GetEnumerator()) {
        [IO.File]::WriteAllText(
            (Join-Path $directory $entry.Key),
            ([string]$entry.Value + "`n"),
            [Text.UTF8Encoding]::new($false)
        )
    }
    Write-PurviewEvidence -Directory $directory
    return $directory
}

function Test-Throws {
    param([scriptblock]$Action)

    try {
        & $Action
        return $false
    }
    catch {
        return $true
    }
}

Write-Host '==== New-AISolutionsValidationManifest focused tests ====' -ForegroundColor Cyan

try {
    $directory = New-TestPackage
    $summary = & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate
    $manifest = Get-Content -LiteralPath $summary.ManifestPath -Raw | ConvertFrom-Json
    $pass = (
        $manifest.validationStatus -ceq 'PASS' -and
        @($manifest.files).Count -eq 13 -and
        $manifest.artifactContract.byteExactHeadersPassed -eq $true -and
        $manifest.collection.purviewCopilot.status -ceq 'PASS' -and
        $manifest.collection.microsoftDefenderForCloudApps.status -ceq 'PLACEHOLDER' -and
        @($manifest.collection.microsoftDefenderForCloudApps.headerOnlyFiles).Count -eq 4
    )
    Add-Result -Name 'c1. valid package emits the certified manifest contract' -Pass $pass `
        -Detail ("status={0}; files={1}; mda={2}" -f $manifest.validationStatus, @($manifest.files).Count, $manifest.collection.microsoftDefenderForCloudApps.status)
}
catch {
    Add-Result -Name 'c1. valid package emits the certified manifest contract' -Pass $false -Detail $_.Exception.Message
}

$directory = New-TestPackage
Remove-Item -LiteralPath (Join-Path $directory 'ai_sso_signins.csv') -Force
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c2. missing required CSV fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

$directory = New-TestPackage
[IO.File]::WriteAllText((Join-Path $directory 'unexpected.csv'), "A`n", [Text.UTF8Encoding]::new($false))
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c3. additional CSV fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

$directory = New-TestPackage
[IO.File]::WriteAllText((Join-Path $directory 'EntraUsers.csv'), "wrong,header`n", [Text.UTF8Encoding]::new($false))
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c4. non-contract header fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

$directory = New-TestPackage
[IO.File]::WriteAllText(
    (Join-Path $directory 'ai_client_channel.csv'),
    ($headers['ai_client_channel.csv'] + "`nchatgpt.com,Browser,2026-05,not-a-number`n"),
    [Text.UTF8Encoding]::new($false)
)
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c5. malformed typed cell fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

$directory = New-TestPackage
Write-PurviewEvidence -Directory $directory -EvidenceStart $startDate.AddDays(1)
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c6. mismatched Purview source window fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

$directory = New-TestPackage
Write-PurviewEvidence -Directory $directory -GeneratedAt ([datetimeoffset]::UtcNow.AddHours(-48))
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c7. stale Purview evidence fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

$directory = New-TestPackage
Write-PurviewEvidence -Directory $directory -IsPartialExtraction $true
$pass = Test-Throws { & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null }
Add-Result -Name 'c8. partial Purview extraction fails closed' -Pass $pass -Detail ("threw={0}" -f $pass)

try {
    $directory = New-TestPackage
    & $scriptPath -OutputDirectory $directory -StartDate $startDate -EndDate $endDate | Out-Null
    $manifest = Get-Content -LiteralPath (Join-Path $directory 'validation-manifest.json') -Raw | ConvertFrom-Json
    $entry = $manifest.files | Where-Object { $_.name -ceq 'ai_solutions_catalog.csv' }
    [IO.File]::AppendAllText(
        (Join-Path $directory 'ai_solutions_catalog.csv'),
        "Modified,Other,Test,Low,None,Modified`n",
        [Text.UTF8Encoding]::new($false)
    )
    $currentHash = (Get-FileHash -LiteralPath (Join-Path $directory 'ai_solutions_catalog.csv') -Algorithm SHA256).Hash
    $pass = $entry.sha256 -cne $currentHash
    Add-Result -Name 'c9. generated manifest seals subsequent file modifications' -Pass $pass `
        -Detail ("hashChanged={0}" -f $pass)
}
catch {
    Add-Result -Name 'c9. generated manifest seals subsequent file modifications' -Pass $false -Detail $_.Exception.Message
}

foreach ($directory in $tempDirectories) {
    if (Test-Path -LiteralPath $directory) {
        Remove-Item -LiteralPath $directory -Recurse -Force
    }
}

$failed = @($results | Where-Object { -not $_.Pass })
Write-Host ''
Write-Host '==== VALIDATION MANIFEST RESULTS ====' -ForegroundColor White
foreach ($result in $results) {
    Write-Host ("  {0}: {1}" -f $(if ($result.Pass) { 'PASS' } else { 'FAIL' }), $result.Name)
}

if ($failed.Count -gt 0) {
    Write-Host ("OVERALL: FAIL ({0} of {1} cases failed)" -f $failed.Count, $results.Count) -ForegroundColor Red
    exit 1
}

Write-Host ("OVERALL: PASS (all {0} cases green)" -f $results.Count) -ForegroundColor Green
exit 0

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory,

    [Parameter(Mandatory = $true)]
    [datetime]$StartDate,

    [Parameter(Mandatory = $true)]
    [datetime]$EndDate,

    [string]$PurviewEvidencePath,

    [string]$ManifestPath,

    [ValidateRange(1, 720)]
    [int]$MaximumEvidenceAgeHours = 36
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($EndDate -le $StartDate) {
    throw 'EndDate must be later than StartDate.'
}

function ConvertTo-UtcIsoString {
    param([Parameter(Mandatory = $true)][datetime]$Value)

    $utcValue = if ($Value.Kind -eq [DateTimeKind]::Unspecified) {
        [DateTime]::SpecifyKind($Value, [DateTimeKind]::Utc)
    }
    else {
        $Value.ToUniversalTime()
    }

    return $utcValue.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'", [Globalization.CultureInfo]::InvariantCulture)
}

function Get-RequiredProperty {
    param(
        [Parameter(Mandatory = $true)]$InputObject,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) {
        throw "Required property '$Name' is missing."
    }

    return $property.Value
}

function ConvertTo-WindowString {
    param([Parameter(Mandatory = $true)]$Value)

    if ($Value -is [datetime]) {
        return ConvertTo-UtcIsoString -Value $Value
    }
    if ($Value -is [datetimeoffset]) {
        return $Value.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'", [Globalization.CultureInfo]::InvariantCulture)
    }

    return [string]$Value
}

function Test-TypedValue {
    param(
        [AllowNull()][string]$Value,
        [Parameter(Mandatory = $true)][ValidateSet('Int64', 'Number')][string]$Kind
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $true
    }

    $number = 0.0
    $styles = [Globalization.NumberStyles]::Float -bor [Globalization.NumberStyles]::AllowThousands
    $parsed = [double]::TryParse(
        $Value,
        $styles,
        [Globalization.CultureInfo]::InvariantCulture,
        [ref]$number
    )

    if (-not $parsed -or [double]::IsNaN($number) -or [double]::IsInfinity($number)) {
        return $false
    }

    if ($Kind -eq 'Number') {
        return $true
    }

    return (
        $number -ge [long]::MinValue -and
        $number -le [long]::MaxValue -and
        [math]::Truncate($number) -eq $number
    )
}

function Get-CsvEvidence {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$ExpectedHeader,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$TypedColumns
    )

    $fileInfo = Get-Item -LiteralPath $Path
    if ($fileInfo.Length -lt 1) {
        throw "CSV '$($fileInfo.Name)' is empty."
    }

    $fileStream = [IO.File]::OpenRead($Path)
    try {
        $firstBytes = New-Object byte[] 3
        $bytesRead = $fileStream.Read($firstBytes, 0, 3)
        if (
            $bytesRead -eq 3 -and
            $firstBytes[0] -eq 0xEF -and
            $firstBytes[1] -eq 0xBB -and
            $firstBytes[2] -eq 0xBF
        ) {
            throw "CSV '$($fileInfo.Name)' contains a UTF-8 BOM; the header must be byte-exact UTF-8 without a BOM."
        }
    }
    finally {
        $fileStream.Dispose()
    }

    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    $reader = [IO.StreamReader]::new($Path, $utf8, $false)
    try {
        $actualHeader = $reader.ReadLine()
    }
    finally {
        $reader.Dispose()
    }

    $quotedHeader = (($ExpectedHeader -split ',') | ForEach-Object { '"' + ($_ -replace '"', '""') + '"' }) -join ','
    if ($actualHeader -cne $ExpectedHeader -and $actualHeader -cne $quotedHeader) {
        throw "CSV '$($fileInfo.Name)' has an unexpected header. Expected '$ExpectedHeader' (unquoted or RFC 4180 quote-all); found '$actualHeader'."
    }

    $rowCount = 0L
    $firstTypedError = $null

    Import-Csv -LiteralPath $Path -Encoding UTF8 | ForEach-Object {
        $rowCount++
        if ($null -ne $firstTypedError) {
            return
        }

        foreach ($typedColumn in $TypedColumns) {
            $property = $_.PSObject.Properties[[string]$typedColumn.Name]
            if ($null -eq $property) {
                $firstTypedError = "required typed column '$($typedColumn.Name)' is missing"
                break
            }

            if (-not (Test-TypedValue -Value ([string]$property.Value) -Kind ([string]$typedColumn.Kind))) {
                $firstTypedError = "row $rowCount column '$($typedColumn.Name)' contains '$($property.Value)', which is not a valid $($typedColumn.Kind)"
                break
            }
        }
    }

    if ($null -ne $firstTypedError) {
        throw "CSV '$($fileInfo.Name)' failed typed-data validation: $firstTypedError."
    }

    return [PSCustomObject]@{
        name   = $fileInfo.Name
        rows   = $rowCount
        bytes  = [long]$fileInfo.Length
        sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
    }
}

$contracts = [ordered]@{
    'EntraUsers.csv' = [PSCustomObject]@{
        Header = 'userPrincipalName,displayName,department,jobTitle,city,country,companyName,accountEnabled,userType,createdDateTime,hasLicense,assignedLicenses,manager_displayName,manager_userPrincipalName'
        Typed = @()
    }
    'ai_copilot_usage_graph.csv' = [PSCustomObject]@{
        Header = 'UserPrincipalName,YearMonth,TeamsPrompts,WordPrompts,ExcelPrompts,OutlookPrompts,PowerPointPrompts,ChatPrompts,TotalPrompts,ActiveDays,LastActivityDate'
        Typed = @(
            [PSCustomObject]@{ Name = 'TeamsPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'WordPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'ExcelPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'OutlookPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'PowerPointPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'ChatPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'TotalPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'ActiveDays'; Kind = 'Int64' }
        )
    }
    'ai_copilot_surface_usage.csv' = [PSCustomObject]@{
        Header = 'UserPrincipalName,YearMonth,Surface,SourceWorkload,SourceAppHost,PromptCount,ActiveDays,LastActivityDate'
        Typed = @(
            [PSCustomObject]@{ Name = 'PromptCount'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'ActiveDays'; Kind = 'Int64' }
        )
    }
    'ai_oauth_consents.csv' = [PSCustomObject]@{
        Header = 'UPN,AppName,YearMonth,ConsentCount,LastConsent,PermissionWeight,Permissions'
        Typed = @(
            [PSCustomObject]@{ Name = 'ConsentCount'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'PermissionWeight'; Kind = 'Int64' }
        )
    }
    'ai_sso_signins.csv' = [PSCustomObject]@{
        Header = 'UPN,Application,YearMonth,SignInCount,DistinctDays,IsGuest,Countries,HasConditionalAccess,LastSignIn'
        Typed = @(
            [PSCustomObject]@{ Name = 'SignInCount'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'DistinctDays'; Kind = 'Int64' }
        )
    }
    'ai_solutions_catalog.csv' = [PSCustomObject]@{
        Header = 'AISolution,Category,Vendor,RiskTier,DefaultDataHandling,SolutionGroup'
        Typed = @()
    }
    'ai_appgov_alerts.csv' = [PSCustomObject]@{
        Header = 'Timestamp,YearMonth,UPN,AppName,AlertType,Severity,Description'
        Typed = @()
    }
    'ai_cloud_discovery.csv' = [PSCustomObject]@{
        Header = 'AIDomain,AppCategory,YearMonth,RiskScore,UploadVolumeMB,DownloadVolumeMB,TransactionCount,DistinctUsers,SanctionStatus'
        Typed = @(
            [PSCustomObject]@{ Name = 'RiskScore'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'UploadVolumeMB'; Kind = 'Number' }
            [PSCustomObject]@{ Name = 'DownloadVolumeMB'; Kind = 'Number' }
            [PSCustomObject]@{ Name = 'TransactionCount'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'DistinctUsers'; Kind = 'Int64' }
        )
    }
    'ai_mda_sessions.csv' = [PSCustomObject]@{
        Header = 'Timestamp,YearMonth,UPN,AppName,ActionType,PolicyHit,PolicyAction,IPAddress,CountryCode,EventCount'
        Typed = @([PSCustomObject]@{ Name = 'EventCount'; Kind = 'Int64' })
    }
    'ai_activity_sessions.csv' = [PSCustomObject]@{
        Header = 'UPN,AISolution,YearMonth,Sessions,ActiveDays,EstimatedPrompts,DistinctDevices,Category,RiskTier'
        Typed = @(
            [PSCustomObject]@{ Name = 'Sessions'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'ActiveDays'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'EstimatedPrompts'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'DistinctDevices'; Kind = 'Int64' }
        )
    }
    'ai_offhours_geo.csv' = [PSCustomObject]@{
        Header = 'UPN,YearMonth,TotalSessions,OffHoursSessions,OffHoursPct,DistinctCountries,AnomalousCountryCount,AnomalousCountries'
        Typed = @(
            [PSCustomObject]@{ Name = 'TotalSessions'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'OffHoursSessions'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'OffHoursPct'; Kind = 'Number' }
            [PSCustomObject]@{ Name = 'DistinctCountries'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'AnomalousCountryCount'; Kind = 'Int64' }
        )
    }
    'ai_client_channel.csv' = [PSCustomObject]@{
        Header = 'AISite,Channel,YearMonth,EventCount'
        Typed = @([PSCustomObject]@{ Name = 'EventCount'; Kind = 'Int64' })
    }
    'ai_file_proximity.csv' = [PSCustomObject]@{
        Header = 'Timestamp,UPN,AISolution,YearMonth,FileName,FolderCategory,FolderPath,SecondsToAI,NameMatchesSensitivePattern,FolderMatchesSensitive'
        Typed = @(
            [PSCustomObject]@{ Name = 'SecondsToAI'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'NameMatchesSensitivePattern'; Kind = 'Int64' }
            [PSCustomObject]@{ Name = 'FolderMatchesSensitive'; Kind = 'Int64' }
        )
    }
}

$resolvedDirectory = [IO.Path]::GetFullPath($OutputDirectory)
if (-not (Test-Path -LiteralPath $resolvedDirectory -PathType Container)) {
    throw "OutputDirectory does not exist: $resolvedDirectory"
}

$expectedNames = @($contracts.Keys)
$actualNames = @(
    Get-ChildItem -LiteralPath $resolvedDirectory -File -Filter '*.csv' |
        ForEach-Object { $_.Name }
)

$missingFiles = @($expectedNames | Where-Object { $_ -cnotin $actualNames })
$additionalFiles = @($actualNames | Where-Object { $_ -cnotin $expectedNames })

if ($missingFiles.Count -gt 0 -or $additionalFiles.Count -gt 0 -or $actualNames.Count -ne 13) {
    $missingText = if ($missingFiles.Count -gt 0) { $missingFiles -join ', ' } else { 'none' }
    $additionalText = if ($additionalFiles.Count -gt 0) { $additionalFiles -join ', ' } else { 'none' }
    throw "The package must contain exactly the 13 required CSVs. Missing: $missingText. Additional: $additionalText."
}

$expectedStart = ConvertTo-UtcIsoString -Value $StartDate
$expectedEnd = ConvertTo-UtcIsoString -Value $EndDate

if ([string]::IsNullOrWhiteSpace($PurviewEvidencePath)) {
    $PurviewEvidencePath = Join-Path $resolvedDirectory '.aisid-purview-collection.json'
}
elseif (-not [IO.Path]::IsPathRooted($PurviewEvidencePath)) {
    $PurviewEvidencePath = Join-Path $resolvedDirectory $PurviewEvidencePath
}

if (-not (Test-Path -LiteralPath $PurviewEvidencePath -PathType Leaf)) {
    throw "Purview collection evidence is missing: $PurviewEvidencePath. Run Collect-AICopilotUsage.ps1 successfully before finalizing the package."
}

try {
    $purviewEvidence = Get-Content -LiteralPath $PurviewEvidencePath -Raw | ConvertFrom-Json
}
catch {
    throw "Purview collection evidence is not valid JSON: $($_.Exception.Message)"
}

$purviewStatus = [string](Get-RequiredProperty -InputObject $purviewEvidence -Name 'status')
$purviewGeneratedAtRaw = Get-RequiredProperty -InputObject $purviewEvidence -Name 'generatedAtUtc'
$purviewWindow = Get-RequiredProperty -InputObject $purviewEvidence -Name 'sourceWindow'
$purviewStart = ConvertTo-WindowString -Value (Get-RequiredProperty -InputObject $purviewWindow -Name 'startInclusiveUtc')
$purviewEnd = ConvertTo-WindowString -Value (Get-RequiredProperty -InputObject $purviewWindow -Name 'endExclusiveUtc')
$recordsReturned = [long](Get-RequiredProperty -InputObject $purviewEvidence -Name 'recordsReturned')
$recordCountLimit = [long](Get-RequiredProperty -InputObject $purviewEvidence -Name 'recordCountLimit')
$partitionCount = [long](Get-RequiredProperty -InputObject $purviewEvidence -Name 'partitionCount')
$recordCountLimitExceeded = [bool](Get-RequiredProperty -InputObject $purviewEvidence -Name 'isRecordCountLimitExceeded')
$partialExtraction = [bool](Get-RequiredProperty -InputObject $purviewEvidence -Name 'isPartialExtraction')

if ($purviewStatus -cne 'PASS') {
    throw "Purview collection evidence status must be PASS; found '$purviewStatus'."
}

try {
    $purviewGeneratedAt = if ($purviewGeneratedAtRaw -is [datetime]) {
        [datetimeoffset]$purviewGeneratedAtRaw
    }
    elseif ($purviewGeneratedAtRaw -is [datetimeoffset]) {
        $purviewGeneratedAtRaw
    }
    else {
        [datetimeoffset]::Parse(
            [string]$purviewGeneratedAtRaw,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::RoundtripKind
        )
    }
}
catch {
    throw "Purview collection evidence has an invalid generatedAtUtc value: $purviewGeneratedAtRaw"
}

$evidenceAgeHours = ([datetimeoffset]::UtcNow - $purviewGeneratedAt.ToUniversalTime()).TotalHours
if ($evidenceAgeHours -lt -0.5 -or $evidenceAgeHours -gt $MaximumEvidenceAgeHours) {
    throw "Purview collection evidence is stale or future-dated. AgeHours=$([math]::Round($evidenceAgeHours, 2)); MaximumEvidenceAgeHours=$MaximumEvidenceAgeHours."
}
if ($purviewStart -cne $expectedStart -or $purviewEnd -cne $expectedEnd) {
    throw "Purview source window does not match the requested package window. Expected [$expectedStart, $expectedEnd); found [$purviewStart, $purviewEnd)."
}
if ($recordsReturned -lt 0 -or $recordCountLimit -le 0 -or $partitionCount -lt 1) {
    throw 'Purview collection evidence contains invalid counts.'
}
if ($partitionCount -eq 1 -and $recordsReturned -gt $recordCountLimit) {
    throw 'Purview collection evidence exceeds its record-count limit without partitioning.'
}
if ($recordCountLimitExceeded -or $partialExtraction) {
    throw 'Purview collection evidence reports an incomplete or record-limit-exceeded extraction.'
}

$fileEvidence = [System.Collections.Generic.List[object]]::new()
foreach ($fileName in $expectedNames) {
    $contract = $contracts[$fileName]
    $fileEvidence.Add(
        (Get-CsvEvidence `
            -Path (Join-Path $resolvedDirectory $fileName) `
            -ExpectedHeader $contract.Header `
            -TypedColumns @($contract.Typed))
    )
}

$optionalConnectorFiles = @(
    'ai_appgov_alerts.csv',
    'ai_cloud_discovery.csv',
    'ai_mda_sessions.csv',
    'ai_oauth_consents.csv'
)
$headerOnlyFiles = @(
    $fileEvidence |
        Where-Object { $_.name -cin $optionalConnectorFiles -and $_.rows -eq 0 } |
        ForEach-Object { $_.name }
)

$mdaStatus = if ($headerOnlyFiles.Count -eq $optionalConnectorFiles.Count) {
    'PLACEHOLDER'
}
elseif ($headerOnlyFiles.Count -eq 0) {
    'CONNECTED'
}
else {
    'MIXED'
}

$manifest = [ordered]@{
    schemaVersion    = 1
    validationStatus = 'PASS'
    generatedAtUtc   = ConvertTo-UtcIsoString -Value ([datetime]::UtcNow)
    sourceWindow     = [ordered]@{
        startInclusiveUtc = $expectedStart
        endExclusiveUtc   = $expectedEnd
    }
    artifactContract = [ordered]@{
        expectedCsvCount      = 13
        actualCsvCount        = $actualNames.Count
        allFilesPresent       = $true
        byteExactHeadersPassed = $true
        allDeclaredFilesMatch = $true
    }
    collection       = [ordered]@{
        purviewCopilot = [ordered]@{
            status                     = 'PASS'
            recordsReturned            = $recordsReturned
            recordCountLimit           = $recordCountLimit
            partitionCount             = $partitionCount
            isRecordCountLimitExceeded = $false
            isPartialExtraction        = $false
        }
        microsoftDefenderForCloudApps = [ordered]@{
            status          = $mdaStatus
            headerOnlyFiles = $headerOnlyFiles
        }
    }
    files            = @($fileEvidence)
}

if ([string]::IsNullOrWhiteSpace($ManifestPath)) {
    $ManifestPath = Join-Path $resolvedDirectory 'validation-manifest.json'
}
elseif (-not [IO.Path]::IsPathRooted($ManifestPath)) {
    $ManifestPath = Join-Path $resolvedDirectory $ManifestPath
}

$manifestDirectory = Split-Path -Parent $ManifestPath
if (-not (Test-Path -LiteralPath $manifestDirectory -PathType Container)) {
    throw "Manifest output directory does not exist: $manifestDirectory"
}

$temporaryManifest = Join-Path $manifestDirectory ('.validation-manifest.{0}.tmp' -f ([guid]::NewGuid().ToString('N')))
try {
    $json = $manifest | ConvertTo-Json -Depth 8
    [IO.File]::WriteAllText($temporaryManifest, $json, [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporaryManifest -Destination $ManifestPath -Force
}
finally {
    if (Test-Path -LiteralPath $temporaryManifest) {
        Remove-Item -LiteralPath $temporaryManifest -Force
    }
}

Write-Host "Validation manifest written: $ManifestPath" -ForegroundColor Green
Write-Host "Power BI parameters:" -ForegroundColor Cyan
Write-Host "  AI_Data_Folder_Path             = $resolvedDirectory"
Write-Host "  AI_Expected_Window_Start_Utc    = $expectedStart"
Write-Host "  AI_Expected_Window_End_Utc      = $expectedEnd"
Write-Host "  AI_Maximum_Manifest_Age_Hours   = 36 (recommended pilot value)"

[PSCustomObject]@{
    ManifestPath                  = $ManifestPath
    DataFolderPath               = $resolvedDirectory
    ExpectedWindowStartUtc       = $expectedStart
    ExpectedWindowEndUtc         = $expectedEnd
    RecommendedMaximumAgeHours   = 36
    CsvCount                     = $actualNames.Count
    ValidationStatus             = 'PASS'
    PurviewEvidencePath          = $PurviewEvidencePath
}

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Describe 'Prepare-SampleData.ps1' {
    BeforeAll {
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
        $script:sampleScript = Join-Path $script:repoRoot 'sample_data_v26\Prepare-SampleData.ps1'
        $script:sampleSource = Join-Path $script:repoRoot 'sample_data_v26'
        $script:manifestBuilder = Join-Path $script:repoRoot 'PAX_Exporter\New-AISolutionsValidationManifest.ps1'
    }

    BeforeEach {
        $script:caseFolder = Join-Path ([System.IO.Path]::GetTempPath()) "aisid_sample_$([Guid]::NewGuid().ToString('N'))"
        New-Item -Path $script:caseFolder -ItemType Directory -Force | Out-Null
        Copy-Item -Path (Join-Path $script:sampleSource '*.csv') -Destination $script:caseFolder
    }

    AfterEach {
        if ($script:caseFolder -and (Test-Path -LiteralPath $script:caseFolder -PathType Container)) {
            Remove-Item -LiteralPath $script:caseFolder -Recurse -Force
        }
    }

    It 'prepares the unchanged approved sample package' {
        $result = & $script:sampleScript `
            -DataFolder $script:caseFolder `
            -ManifestBuilderPath $script:manifestBuilder

        Test-Path -LiteralPath (Join-Path $script:caseFolder '.aisid-purview-collection.json') |
            Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:caseFolder 'validation-manifest.json') |
            Should -BeTrue

        $manifest = Get-Content -LiteralPath (Join-Path $script:caseFolder 'validation-manifest.json') -Raw |
            ConvertFrom-Json
        $manifest.validationStatus | Should -Be 'PASS'
        @($manifest.files).Count | Should -Be 13
        ([datetime]$manifest.sourceWindow.startInclusiveUtc).ToUniversalTime().ToString('o') |
            Should -Be '2025-09-01T00:00:00.0000000Z'
        ([datetime]$manifest.sourceWindow.endExclusiveUtc).ToUniversalTime().ToString('o') |
            Should -Be '2026-07-01T00:00:00.0000000Z'
        $result.ManifestPath | Should -Be (Join-Path $script:caseFolder 'validation-manifest.json')
    }

    It 'rejects a modified sample package before creating evidence or a manifest' {
        Add-Content -LiteralPath (Join-Path $script:caseFolder 'ai_activity_sessions.csv') -Value ''

        {
            & $script:sampleScript `
                -DataFolder $script:caseFolder `
                -ManifestBuilderPath $script:manifestBuilder
        } | Should -Throw "*hash mismatch*"

        Test-Path -LiteralPath (Join-Path $script:caseFolder '.aisid-purview-collection.json') |
            Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:caseFolder 'validation-manifest.json') |
            Should -BeFalse
    }
}

#Requires -Version 5.1
<#
.SYNOPSIS
    Pester tests for Install script structure and module availability.
    These are scaffold tests that verify script and module existence/syntax.
    Full install behavior tests require a Windows environment with administrative privileges.
#>

BeforeAll {
    $RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $InstallScript = Join-Path $RepoRoot 'scripts\Install-EnterpriseSI.ps1'
    $ValidFixture = Join-Path $RepoRoot 'tests\fixtures\package-config.valid.json'
}

Describe 'Install - Script existence' {
    It 'Install script exists' {
        $InstallScript | Should -Exist
    }

    It 'Install script has valid PowerShell syntax' {
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile(
            $InstallScript, [ref]$null, [ref]$errors
        )
        $errors | Should -BeNullOrEmpty
    }

    It 'Install script contains -ConfigPath parameter' {
        $content = Get-Content $InstallScript -Raw
        $content | Should -Match '-ConfigPath'
    }

    It 'Install script does not contain Invoke-WebRequest for external downloads' {
        $lines = Get-Content $InstallScript
        $downloadLines = $lines | Where-Object {
            $_ -notmatch '^\s*#' -and
            $_ -match 'Invoke-WebRequest' -and
            ($_ -match '\s-OutFile\s' -or $_ -match "-Uri\s+['""]https?://(?!localhost|127\.|::1)")
        }
        $downloadLines | Should -BeNullOrEmpty -Because 'install scripts must not download from internet at install time'
    }

    It 'Install script does not contain WebClient download calls' {
        $lines = Get-Content $InstallScript
        $downloadLines = $lines | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '\.DownloadFile\(' }
        $downloadLines | Should -BeNullOrEmpty -Because 'install scripts must not download from internet at install time'
    }
}

Describe 'Install - Required modules' {
    $modules = @(
        'EnterpriseSI.Logging.psm1',
        'EnterpriseSI.Config.psm1',
        'EnterpriseSI.Accounts.psm1',
        'EnterpriseSI.Acl.psm1',
        'EnterpriseSI.Services.psm1',
        'EnterpriseSI.Secrets.psm1',
        'EnterpriseSI.Firewall.psm1',
        'EnterpriseSI.Validation.psm1'
    )

    It 'Module <ModFile> exists' -TestCases ($modules | ForEach-Object { @{ ModFile = $_ } }) {
        $modPath = Join-Path $RepoRoot "scripts\modules\$ModFile"
        $modPath | Should -Exist
    }

    It 'Module <ModFile> has valid PowerShell syntax' -TestCases ($modules | ForEach-Object { @{ ModFile = $_ } }) {
        $modPath = Join-Path $RepoRoot "scripts\modules\$ModFile"
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile(
            $modPath, [ref]$null, [ref]$errors
        )
        $errors | Should -BeNullOrEmpty
    }
}

Describe 'Install - Config validation' {
    It 'Valid fixture passes LiteLLM loopback and Ollama network checks' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.LiteLLMEndpoint | Should -Match '^http://127\.'
        $config.OllamaEndpoint | Should -Be 'http://EnterpriseSI-Ollama:11434'
    }

    It 'Valid fixture has RuntimeModelPullsEnabled = false' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.RuntimeModelPullsEnabled | Should -Be $false
    }

    It 'Valid fixture has RequireLiteLLMApiKey = true' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.RequireLiteLLMApiKey | Should -Be $true
    }
}

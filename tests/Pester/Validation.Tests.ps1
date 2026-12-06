#Requires -Version 5.1
<#
.SYNOPSIS
    Pester tests for EnterpriseSI.Config module and config parsing.
#>

$script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:ModulePath = Join-Path $script:RepoRoot 'scripts\modules\EnterpriseSI.Config.psm1'

BeforeAll {
    $script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:ModulePath = Join-Path $script:RepoRoot 'scripts\modules\EnterpriseSI.Config.psm1'
    $ValidFixture = Join-Path $script:RepoRoot 'tests\fixtures\package-config.valid.json'
    $InvalidFixture = Join-Path $script:RepoRoot 'tests\fixtures\package-config.invalid.json'

    if (Test-Path $script:ModulePath) {
        Import-Module $script:ModulePath -Force
    }
}

Describe 'Config - Valid fixture' {
    It 'Valid config fixture is valid JSON' {
        { Get-Content $ValidFixture -Raw | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Valid config has required fields' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.PackageName | Should -Not -BeNullOrEmpty
        $config.InstallRoot | Should -Not -BeNullOrEmpty
        $config.ProgramDataRoot | Should -Not -BeNullOrEmpty
        $config.ServiceAccountName | Should -Not -BeNullOrEmpty
        $config.MistralRSContainerName | Should -Not -BeNullOrEmpty
        $config.LiteLLMServiceName | Should -Not -BeNullOrEmpty
    }

    It 'Valid config LiteLLMEndpoint is loopback-only' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.LiteLLMEndpoint | Should -Match '^http://127\.'
    }

    It 'Valid config MistralRSEndpoint is on the runtime network' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.MistralRSEndpoint | Should -Be 'http://EnterpriseSI-MistralRS:1234'
    }

    It 'Valid config RuntimeModelPullsEnabled defaults to false' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.RuntimeModelPullsEnabled | Should -Be $false
    }

    It 'Valid config RequireLiteLLMApiKey defaults to true' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.RequireLiteLLMApiKey | Should -Be $true
    }

    It 'Valid config PreserveProgramDataOnUninstall defaults to true' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.PreserveProgramDataOnUninstall | Should -Be $true
    }

    It 'Valid config FirewallRulePrefix starts with EnterpriseSI-' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.FirewallRulePrefix | Should -BeLike 'EnterpriseSI-*'
    }
}

Describe 'Config - Invalid fixture' {
    It 'Invalid config fixture is valid JSON' {
        { Get-Content $InvalidFixture -Raw | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Invalid config has non-loopback LiteLLMEndpoint' {
        $config = Get-Content $InvalidFixture -Raw | ConvertFrom-Json
        $config.LiteLLMEndpoint | Should -Not -Match '^http://127\.'
    }

    It 'Invalid config has non-loopback MistralRSEndpoint' {
        $config = Get-Content $InvalidFixture -Raw | ConvertFrom-Json
        $config.MistralRSEndpoint | Should -Not -Match '^http://127\.'
    }

    It 'Invalid config has empty InstallRoot' {
        $config = Get-Content $InvalidFixture -Raw | ConvertFrom-Json
        $config.InstallRoot | Should -BeNullOrEmpty
    }
}

Describe 'Config - EnterpriseSI.Config module' {
    It 'Module file exists' {
        $script:ModulePath | Should -Exist
    }

    It 'Module can be imported without errors' -Skip:(!(Test-Path $script:ModulePath)) {
        { Import-Module $script:ModulePath -Force } | Should -Not -Throw
    }

    It 'Read-ESIPackageConfig function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Read-ESIPackageConfig -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-ESIConfigValid function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-ESIConfigValid -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Read-ESIPackageConfig returns valid config from valid fixture' -Skip:(!(Test-Path $script:ModulePath)) {
        $result = Read-ESIPackageConfig -Path $ValidFixture
        $result | Should -Not -BeNullOrEmpty
        $result.PackageName | Should -Not -BeNullOrEmpty
    }
}

Describe 'Config - Approved models fixture' {
    It 'Approved models fixture is valid JSON' {
        $fixture = Join-Path $script:RepoRoot 'tests\fixtures\approved-models.valid.json'
        { Get-Content $fixture -Raw | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Approved models fixture has Models array' {
        $fixture = Join-Path $script:RepoRoot 'tests\fixtures\approved-models.valid.json'
        $models = (Get-Content $fixture -Raw | ConvertFrom-Json).Models
        $models | Should -Not -BeNullOrEmpty
        $models.Count | Should -BeGreaterThan 0
    }

    It 'All model aliases are non-empty' {
        $fixture = Join-Path $script:RepoRoot 'tests\fixtures\approved-models.valid.json'
        $models = (Get-Content $fixture -Raw | ConvertFrom-Json).Models
        foreach ($model in $models) {
            $model.Alias | Should -Not -BeNullOrEmpty
        }
    }
}

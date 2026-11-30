#Requires -Version 5.1
<#
.SYNOPSIS
    Pester tests for EnterpriseSI Services module.
#>

$script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:ModulePath = Join-Path $script:RepoRoot 'scripts\modules\EnterpriseSI.Services.psm1'

BeforeAll {
    $script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:ModulePath = Join-Path $script:RepoRoot 'scripts\modules\EnterpriseSI.Services.psm1'
    if (Test-Path $script:ModulePath) {
        Import-Module $script:ModulePath -Force
    }
}

Describe 'Services - Module' {
    It 'Services module file exists' {
        $script:ModulePath | Should -Exist
    }

    It 'Module can be imported without errors' -Skip:(!(Test-Path $script:ModulePath)) {
        { Import-Module $script:ModulePath -Force } | Should -Not -Throw
    }

    It 'New-EAIOllamaService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-EAIOllamaService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'New-EAILiteLLMService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-EAILiteLLMService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'New-EAIRuntimeService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-EAIRuntimeService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Set-EAIServiceRecovery function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-EAIServiceRecovery -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Start-EAIService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Start-EAIService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Stop-EAIService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Stop-EAIService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Remove-EAIService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Remove-EAIService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-EAIServiceExists function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-EAIServiceExists -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-EAIServiceRunning function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-EAIServiceRunning -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Repair-EAIServices function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Repair-EAIServices -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }
}

Describe 'Services - Config values' {
    It 'Config OllamaServiceName is EnterpriseSI-Ollama' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.OllamaServiceName | Should -Be 'EnterpriseSI-Ollama'
    }

    It 'Config LiteLLMServiceName is EnterpriseSI-LiteLLM' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.LiteLLMServiceName | Should -Be 'EnterpriseSI-LiteLLM'
    }

    It 'Config RuntimeServiceName is EnterpriseSI-Runtime' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.RuntimeServiceName | Should -Be 'EnterpriseSI-Runtime'
    }

    It 'Runtime authorized group is configured' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.RuntimeAuthorizedGroup | Should -Be 'EnterpriseSI-Runtime-Users'
    }
}

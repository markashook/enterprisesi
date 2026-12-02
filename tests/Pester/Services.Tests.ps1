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

    It 'New-ESIOllamaService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-ESIOllamaService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'New-ESILiteLLMService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-ESILiteLLMService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'New-ESIRuntimeService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-ESIRuntimeService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Set-ESIServiceRecovery function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-ESIServiceRecovery -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Start-ESIService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Start-ESIService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Stop-ESIService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Stop-ESIService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Remove-ESIService function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Remove-ESIService -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-ESIServiceExists function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-ESIServiceExists -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-ESIServiceRunning function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-ESIServiceRunning -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Repair-ESIServices function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Repair-ESIServices -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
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

    It 'Config RuntimeServiceName is EnterpriseSI-Manager' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.RuntimeServiceName | Should -Be 'EnterpriseSI-Manager'
        $config.RuntimePipeName | Should -Be 'EnterpriseSI-Manager'
    }

    It 'Runtime authorized group is configured' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.RuntimeAuthorizedGroup | Should -Be 'EnterpriseSI-Manager-Users'
    }
}


Describe 'Manager - Upgrade compatibility' {
    BeforeAll {
        Import-Module (Join-Path $script:RepoRoot 'scripts/modules/EnterpriseSI.Accounts.psm1') -Force
    }

    It 'retires the previous service only for the standard manager name' {
        Mock -ModuleName EnterpriseSI.Services Remove-ESIService {}
        Remove-ESIPreviousManagerService -ServiceName 'CustomManager'
        Should -Invoke -ModuleName EnterpriseSI.Services Remove-ESIService -Exactly -Times 0
        Remove-ESIPreviousManagerService -ServiceName 'EnterpriseSI-Manager'
        Should -Invoke -ModuleName EnterpriseSI.Services Remove-ESIService -Exactly -Times 1 -ParameterFilter {
            $ServiceName -eq 'EnterpriseSI-Runtime'
        }
    }

    It 'renames the previous access group in place when the manager group is absent' {
        Mock -ModuleName EnterpriseSI.Accounts Get-LocalGroup { $null }
        Mock -ModuleName EnterpriseSI.Accounts Get-LocalGroup {
            [pscustomobject]@{ Name = 'EnterpriseSI-Runtime-Users' }
        } -ParameterFilter { $Name -eq 'EnterpriseSI-Runtime-Users' }
        Mock -ModuleName EnterpriseSI.Accounts Rename-LocalGroup {}
        Mock -ModuleName EnterpriseSI.Accounts New-LocalGroup {}

        $null = Ensure-ESIRuntimeAuthorizedGroup -GroupName 'EnterpriseSI-Manager-Users'

        Should -Invoke -ModuleName EnterpriseSI.Accounts Rename-LocalGroup -Exactly -Times 1 -ParameterFilter {
            $Name -eq 'EnterpriseSI-Runtime-Users' -and $NewName -eq 'EnterpriseSI-Manager-Users'
        }
        Should -Invoke -ModuleName EnterpriseSI.Accounts New-LocalGroup -Exactly -Times 0
    }

    It 'keeps an existing manager access group without changing its membership' {
        Mock -ModuleName EnterpriseSI.Accounts Get-LocalGroup {
            [pscustomobject]@{ Name = 'EnterpriseSI-Manager-Users' }
        }
        Mock -ModuleName EnterpriseSI.Accounts Rename-LocalGroup {}
        Mock -ModuleName EnterpriseSI.Accounts New-LocalGroup {}

        (Ensure-ESIRuntimeAuthorizedGroup -GroupName 'EnterpriseSI-Manager-Users').Name |
            Should -Be 'EnterpriseSI-Manager-Users'

        Should -Invoke -ModuleName EnterpriseSI.Accounts Rename-LocalGroup -Exactly -Times 0
        Should -Invoke -ModuleName EnterpriseSI.Accounts New-LocalGroup -Exactly -Times 0
    }
}

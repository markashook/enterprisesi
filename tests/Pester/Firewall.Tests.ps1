#Requires -Version 5.1
<#
.SYNOPSIS
    Pester tests for EnterpriseSI firewall module.
#>

$script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:ModulePath = Join-Path $script:RepoRoot 'scripts\modules\EnterpriseSI.Firewall.psm1'

BeforeAll {
    $script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:ModulePath = Join-Path $script:RepoRoot 'scripts\modules\EnterpriseSI.Firewall.psm1'
    $FirewallPolicy = Join-Path $script:RepoRoot 'config\firewall.policy.json'

    if (Test-Path $script:ModulePath) {
        Import-Module $script:ModulePath -Force
    }
}

Describe 'Firewall - Policy file' {
    It 'Firewall policy file exists' {
        $FirewallPolicy | Should -Exist
    }

    It 'Firewall policy is valid JSON' {
        { Get-Content $FirewallPolicy -Raw | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'All firewall rule names use EnterpriseSI- prefix' {
        $policy = Get-Content $FirewallPolicy -Raw | ConvertFrom-Json
        foreach ($rule in $policy.Rules) {
            $rule.Name | Should -BeLike 'EnterpriseSI-*' -Because "all package firewall rules must use the EnterpriseSI- prefix"
        }
    }

    It 'Firewall policy has LiteLLM inbound block rule' {
        $policy = Get-Content $FirewallPolicy -Raw | ConvertFrom-Json
        $litellmBlockRule = $policy.Rules | Where-Object {
            $_.Name -like '*LiteLLM*Inbound*Block*' -and $_.Direction -eq 'Inbound' -and $_.Action -eq 'Block'
        }
        $litellmBlockRule | Should -Not -BeNullOrEmpty
    }

    It 'Firewall policy has no MistralRS host firewall rule' {
        $policy = Get-Content $FirewallPolicy -Raw | ConvertFrom-Json
        $mistralrsRules = $policy.Rules | Where-Object { $_.Name -like '*MistralRS*' }
        $mistralrsRules | Should -BeNullOrEmpty
    }

    It 'Firewall policy does not publish MistralRS port 1234' {
        $policy = Get-Content $FirewallPolicy -Raw | ConvertFrom-Json
        $mistralrsPortRules = $policy.Rules | Where-Object {
            $_.LocalPort -eq 1234 -or $_.RemotePort -eq 1234
        }
        $mistralrsPortRules | Should -BeNullOrEmpty
    }

    It 'LiteLLM rules target port 4000' {
        $policy = Get-Content $FirewallPolicy -Raw | ConvertFrom-Json
        $litellmRules = $policy.Rules | Where-Object { $_.Name -like '*LiteLLM*' }
        $litellmRules | Should -Not -BeNullOrEmpty
        foreach ($rule in $litellmRules) {
            if ($rule.LocalPort) {
                $rule.LocalPort | Should -Be 4000
            }
        }
    }

    It 'Firewall policy contains no MistralRS host port rules' {
        $policy = Get-Content $FirewallPolicy -Raw | ConvertFrom-Json
        ($policy.Rules | Where-Object { $_.Name -like '*MistralRS*' -or $_.LocalPort -eq 1234 }) | Should -BeNullOrEmpty
    }
}

Describe 'Firewall - Module' {
    It 'Firewall module file exists' {
        $script:ModulePath | Should -Exist
    }

    It 'Module can be imported without errors' -Skip:(!(Test-Path $script:ModulePath)) {
        { Import-Module $script:ModulePath -Force } | Should -Not -Throw
    }

    It 'New-ESIFirewallRules function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name New-ESIFirewallRules -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-ESIFirewallRules function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-ESIFirewallRules -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Repair-ESIFirewallRules function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Repair-ESIFirewallRules -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Remove-ESIFirewallRules function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Remove-ESIFirewallRules -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }
}

Describe 'Firewall - Security requirements' {
    It 'LiteLLM endpoint is loopback-only and MistralRS is internal-only' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.LiteLLMEndpoint | Should -Match '^http://127\.'
        $config.MistralRSEndpoint | Should -Be 'http://EnterpriseSI-MistralRS:1234'
    }

    It 'Config RuntimeModelPullsEnabled is false by default' {
        $configPath = Join-Path $script:RepoRoot 'config\enterprisesi.package.json'
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
        $config.RuntimeModelPullsEnabled | Should -Be $false
    }
}

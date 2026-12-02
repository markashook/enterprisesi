#Requires -Version 5.1
<#
.SYNOPSIS
    Pester tests for EnterpriseSI ACL module.
#>

$RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$script:ModulePath = Join-Path $RepoRoot 'scripts\modules\EnterpriseSI.Acl.psm1'

BeforeAll {
    $script:ModulePath = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'scripts\modules\EnterpriseSI.Acl.psm1'
    if (Test-Path $script:ModulePath) {
        Import-Module $script:ModulePath -Force
    }
}

Describe 'ACL - Module' {
    It 'ACL module file exists' {
        $script:ModulePath | Should -Exist
    }

    It 'Module can be imported without errors' -Skip:(!(Test-Path $script:ModulePath)) {
        { Import-Module $script:ModulePath -Force } | Should -Not -Throw
    }

    It 'Set-ESIInstallRootAcl function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-ESIInstallRootAcl -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Set-ESIProgramDataAcl function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-ESIProgramDataAcl -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Set-ESISecretsAcl function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-ESISecretsAcl -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Set-ESILogsAcl function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-ESILogsAcl -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Set-ESIModelsAcl function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Set-ESIModelsAcl -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Test-ESIAclCompliant function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Test-ESIAclCompliant -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It 'Repair-ESIAcls function exists' -Skip:(!(Test-Path $script:ModulePath)) {
        Get-Command -Name Repair-ESIAcls -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }
}

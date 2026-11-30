#Requires -Version 5.1

BeforeAll {
    $script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:BuildPackage = Join-Path $script:RepoRoot 'packaging\Build-Package.ps1'
    $script:BuildRelease = Join-Path $script:RepoRoot 'packaging\Build-Release.ps1'
}

Describe 'Packaging - Simplified WSLC build' {
    It 'Build-Package script exists and parses' {
        $script:BuildPackage | Should -Exist
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($script:BuildPackage, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty
    }

    It 'Build-Release script exists and parses' {
        $script:BuildRelease | Should -Exist
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($script:BuildRelease, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty
    }

    It 'Build-Package uses Release switch instead of PLACEHOLDER gates' {
        $content = Get-Content $script:BuildPackage -Raw
        $content | Should -Match '\[switch\]\$Release'
        $content | Should -Not -Match '"PLACEHOLDER"'
        $content | Should -Not -Match 'Compress-Archive'
        $content | Should -Match 'New-EAIStreamingZip'
    }

    It 'Build-Release delegates to Build-Package with Release mode' {
        $content = Get-Content $script:BuildRelease -Raw
        $content | Should -Match 'Build-Package\.ps1'
        $content | Should -Match "\['Release'\]"
    }

    It 'Dependency lock describes WSLC artifacts instead of native runtime dependencies' {
        $lock = Get-Content (Join-Path $script:RepoRoot 'manifest\dependencies.lock.json') -Raw | ConvertFrom-Json
        $lock.Dependencies.WSL.ArtifactFilename | Should -Be 'wsl.2.9.3.0.x64.msi'
        $lock.Dependencies.UbuntuRootFS.ArtifactFilename | Should -Be 'ubuntu-enterprisesi-rootfs.tar'
        $lock.Dependencies.OllamaImage.ArtifactFilename | Should -Be 'ollama.tar'
        $lock.Dependencies.LiteLLMImage.ArtifactFilename | Should -Be 'litellm.tar'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'Ollama'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'Python'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'LiteLLM'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'NSSM'
    }

    It 'WSL build dependency has a pinned download URL and SHA256' {
        $lock = Get-Content (Join-Path $script:RepoRoot 'manifest\dependencies.lock.json') -Raw | ConvertFrom-Json
        $lock.Dependencies.WSL.DownloadUrl | Should -Match '^https://'
        $lock.Dependencies.WSL.Sha256 | Should -Match '^[a-f0-9]{64}$'
    }

    It 'Build-Package retrieves missing release dependencies' {
        $content = Get-Content $script:BuildPackage -Raw
        $content | Should -Match 'New-DependencyBundle\.ps1'
        $content | Should -Match 'Missing release artifacts'
    }

    It 'Dependency download retries hash mismatches twice' {
        $content = Get-Content (Join-Path $script:RepoRoot 'packaging\New-DependencyBundle.ps1') -Raw
        $content | Should -Match '\$attempt -le 3'
        $content | Should -Match 'Hash mismatch'
        $content | Should -Match 'after 3 attempts'
    }
}

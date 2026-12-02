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


Describe 'Install - Offline WSL setup' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($InstallScript, [ref]$null, [ref]$null)
        $definition = $ast.Find({ param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $node.Name -eq 'Install-ESIOfflineWsl'
        }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    BeforeEach {
        $package = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString()))).FullName
        $config = [pscustomobject]@{ WslInstallerRelativePath = 'wsl.msi' }
        $msiPath = Join-Path $package 'wsl.msi'
        Set-Content -LiteralPath $msiPath 'synthetic MSI fixture'
        New-Item -ItemType Directory -Path (Join-Path $package 'manifest') | Out-Null
        $lockPath = Join-Path $package 'manifest\dependencies.lock.json'
        @{ Dependencies = @{ WSL = @{ Sha256 = (Get-FileHash -LiteralPath $msiPath).Hash } } } |
            ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $lockPath
        Mock Test-Path { $false } -ParameterFilter { $LiteralPath -eq 'C:\Program Files\WSL\wslc.exe' }
        Mock Start-Process { [pscustomobject]@{ ExitCode = 3010 } }
    }

    It 'runs the verified bundled MSI quietly and propagates the restart result' {
        Install-ESIOfflineWsl -Config $config -PackageRoot $package | Should -Be 3010
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'msiexec.exe' -and $ArgumentList -contains ('"{0}"' -f $msiPath) -and
            $ArgumentList -contains '/quiet' -and $ArgumentList -contains '/norestart' -and $Wait
        }
    }

    It 'refuses to execute an MSI whose bytes differ from the lock' {
        Set-Content -LiteralPath $msiPath 'changed fixture'
        { Install-ESIOfflineWsl -Config $config -PackageRoot $package } | Should -Throw '*does not match its release SHA256*'
        Should -Invoke Start-Process -Times 0 -Exactly
    }
}


Describe 'Install - Shared gateway settings' {
    It 'renders the managed aliases and appends the gateway settings from the package' {
        Import-Module (Join-Path $RepoRoot 'scripts/modules/EnterpriseSI.Config.psm1') -Force
        $dataRoot = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString()))).FullName
        $config = [pscustomobject]@{
            ProgramDataRoot = $dataRoot
            OllamaEndpoint = 'http://EnterpriseSI-Ollama:11434'
        }
        $outputPath = Write-ESILiteLLMConfiguration -Config $config -PackageRoot $RepoRoot
        $output = [IO.File]::ReadAllText($outputPath)
        $shared = [IO.File]::ReadAllText((Join-Path $RepoRoot 'config/litellm.shared.yaml'))
        $output.EndsWith($shared, [StringComparison]::Ordinal) | Should -BeTrue
        $output | Should -Match 'model_name: "approved-chat"'
        $output | Should -Match 'api_base: "http://EnterpriseSI-Ollama:11434"'
    }
}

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
    It 'Valid fixture passes ApiGateway loopback and InferenceRuntime network checks' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.ApiGatewayEndpoint | Should -Match '^http://127\.'
        $config.InferenceRuntimeEndpoint | Should -Be 'http://EnterpriseSI-InferenceRuntime:1234'
    }

    It 'Valid fixture has RuntimeModelPullsEnabled = false' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.RuntimeModelPullsEnabled | Should -Be $false
    }

    It 'Valid fixture has RequireApiGatewayApiKey = true' {
        $config = Get-Content $ValidFixture -Raw | ConvertFrom-Json
        $config.RequireApiGatewayApiKey | Should -Be $true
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


Describe 'Install - Offline model configuration' {
    BeforeEach {
        Import-Module (Join-Path $RepoRoot 'scripts/modules/EnterpriseSI.Config.psm1') -Force
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $dataRoot = Join-Path $root 'Program Data'
        $package = Join-Path $root 'Package'
        $packageConfig = New-Item -ItemType Directory -Path (Join-Path $package 'config') -Force
        Copy-Item (Join-Path $RepoRoot 'config/api-gateway.shared.yaml') $packageConfig.FullName
        $gatewaySettings = Join-Path $packageConfig.FullName 'api-gateway.shared.yaml'
        $approved = Join-Path $packageConfig.FullName 'approved-models.example.json'
        Set-Content -LiteralPath $approved -Value '{"Models":[{"Alias":"approved-chat","ModelDirectory":"chat-checkpoint","Enabled":true},{"Alias":"disabled","ModelDirectory":"absent","Enabled":false}]}'
        $checkpoint = New-Item -ItemType Directory -Path (Join-Path $dataRoot 'Models/chat-checkpoint') -Force
        foreach ($file in @('config.json', 'tokenizer.json', 'model.safetensors')) {
            Set-Content -LiteralPath (Join-Path $checkpoint.FullName $file) -Value 'synthetic fixture'
        }
        $sidecar = Join-Path $checkpoint.FullName 'inference-settings.json'
        Set-Content -LiteralPath $sidecar -Value '{"isq":"Q4K","dtype":"f32","max_model_len":4096}'
        $config = [pscustomobject]@{
            ProgramDataRoot = $dataRoot
            InferenceRuntimeEndpoint = 'http://EnterpriseSI-InferenceRuntime:1234'
            InferenceRuntimeDevice = 'cpu'
        }
        $generated = Join-Path $dataRoot 'State/RuntimeConfig'
        $gatewayPath = Join-Path $generated 'api-gateway.config.yaml'
        $runtimePath = Join-Path $generated 'inference-runtime.toml'
    }

    It 'renders the same local model for the Inference Runtime and its approved gateway alias' {
        $rendered = New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $gatewaySettings
        $rendered.InferenceRuntimeEnabled | Should -BeTrue
        Write-ESIModelConfiguration -Directory $generated -Configuration $rendered
        $output = [IO.File]::ReadAllText($gatewayPath)
        $shared = [IO.File]::ReadAllText((Join-Path $RepoRoot 'config/api-gateway.shared.yaml'))
        $output.EndsWith($shared, [StringComparison]::Ordinal) | Should -BeTrue
        $output | Should -Match 'model_name: "approved-chat"'
        $output | Should -Match 'model: "openai//models/chat-checkpoint"'
        $output | Should -Match 'api_base: "http://EnterpriseSI-InferenceRuntime:1234/v1"'
        $output | Should -Not -Match 'model_name: "disabled"'
        $runtime = Get-Content -LiteralPath $runtimePath -Raw
        $runtime | Should -Match 'model_id = "/models/chat-checkpoint"'
        $runtime | Should -Match 'format = "plain"'
        $runtime | Should -Match 'isq = "Q4K"'
        $runtime | Should -Match 'dtype = "f32"'
        $runtime | Should -Match 'max_model_len = 4096'
        $runtime | Should -Match 'cpu = true'
        $runtime | Should -Not -Match '/models/absent'
    }

    It 'seeds operator settings and keeps all image variants for startup selection' {
        $config = Read-ESIPackageConfig -Path (Join-Path $RepoRoot 'config/enterprisesi.package.json')
        $config.ProgramDataRoot = $dataRoot
        $config.ApiGatewayEndpoint = 'http://127.0.0.1:4300'
        $brokerPath = Write-ESIRuntimeBrokerConfig -Config $config -ProgramDataRoot $dataRoot -PackageRoot $package
        $broker = Get-Content -LiteralPath $brokerPath -Raw | ConvertFrom-Json
        $broker.api_gateway_port | Should -Be 4300
        $broker.inference_runtime_images.cpu.reference | Should -Be $config.InferenceRuntimeImageReference
        $broker.inference_runtime_images.'cuda-ampere'.reference | Should -Be $config.InferenceRuntimeCudaAmpereImageReference
        $broker.inference_runtime_images.'cuda-ampere'.tar | Should -Be (Join-Path $config.InstallRoot $config.InferenceRuntimeCudaAmpereImageTarRelativePath)
        $broker.inference_runtime_images.'cuda-ada'.reference | Should -Be $config.InferenceRuntimeCudaAdaImageReference
        $broker.inference_runtime_images.'cuda-blackwell'.tar | Should -Be (Join-Path $config.InstallRoot $config.InferenceRuntimeCudaBlackwellImageTarRelativePath)
        (Get-Content -LiteralPath $broker.inference_runtime_device_path -Raw | ConvertFrom-Json).device | Should -Be 'cpu'

        Set-Content -LiteralPath $broker.inference_runtime_device_path -Value '{"device":"cuda-ada"}'
        $installedApprovals = Join-Path $dataRoot 'Config/approved-models.json'
        Set-Content -LiteralPath $installedApprovals -Value '{"Models":[]}'
        $null = Write-ESIRuntimeBrokerConfig -Config $config -ProgramDataRoot $dataRoot -PackageRoot $package
        (Get-Content -LiteralPath $broker.inference_runtime_device_path -Raw | ConvertFrom-Json).device | Should -Be 'cuda-ada'
        Get-Content -LiteralPath $installedApprovals -Raw | Should -Match '"Models":\[\]'
    }

    It 'renders Ampere as a CUDA startup mode' {
        $installedConfig = New-Item -Path (Join-Path $dataRoot 'Config') -ItemType Directory -Force
        Copy-Item -LiteralPath $approved -Destination (Join-Path $installedConfig.FullName 'approved-models.json')
        $startup = Join-Path $RepoRoot 'scripts/Initialize-EnterpriseSIRuntimeConfiguration.ps1'
        & $startup -ProgramDataRoot $dataRoot -InferenceRuntimeContainerName 'EnterpriseSI-InferenceRuntime' -Device cuda-ampere -OutputDirectory $generated | Should -Be 'enabled'
        Get-Content -LiteralPath $runtimePath -Raw | Should -Not -Match 'cpu = true'
    }

    It 'picks up sidecar and alias changes on the next startup render' {
        $installedConfig = New-Item -Path (Join-Path $dataRoot 'Config') -ItemType Directory -Force
        $installedApprovals = Join-Path $installedConfig.FullName 'approved-models.json'
        Copy-Item -LiteralPath $approved -Destination $installedApprovals
        $startup = Join-Path $RepoRoot 'scripts/Initialize-EnterpriseSIRuntimeConfiguration.ps1'
        & $startup -ProgramDataRoot $dataRoot -InferenceRuntimeContainerName 'EnterpriseSI-InferenceRuntime' -Device cpu -OutputDirectory $generated | Should -Be 'enabled'
        Get-Content -LiteralPath $runtimePath -Raw | Should -Match 'cpu = true'

        Set-Content -LiteralPath $sidecar -Value '{"isq":"Q8_0","max_model_len":2048}'
        Set-Content -LiteralPath $installedApprovals -Value '{"Models":[{"Alias":"updated-chat","ModelDirectory":"chat-checkpoint","Enabled":true}]}'
        & $startup -ProgramDataRoot $dataRoot -InferenceRuntimeContainerName 'EnterpriseSI-InferenceRuntime' -Device cuda-blackwell -OutputDirectory $generated | Should -Be 'enabled'
        $runtime = Get-Content -LiteralPath $runtimePath -Raw
        $runtime | Should -Match 'isq = "Q8_0"'
        $runtime | Should -Match 'max_model_len = 2048'
        $runtime | Should -Not -Match 'cpu = true'
        Get-Content -LiteralPath $gatewayPath -Raw | Should -Match 'model_name: "updated-chat"'
    }

    It 'keeps a checkpoint with the previous sidecar filename usable' {
        Rename-Item -LiteralPath $sidecar -NewName 'mistralrs.json'
        $rendered = New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $gatewaySettings
        ($rendered.InferenceRuntimeToml -join "`n") | Should -Match 'isq = "Q4K"'

        Set-Content -LiteralPath $sidecar -Value '{"isq":"Q8_0"}'
        $rendered = New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $gatewaySettings
        ($rendered.InferenceRuntimeToml -join "`n") | Should -Match 'isq = "Q8_0"'
    }

    It 'carries forward the previous device setting and selects the existing gateway key path' {
        $config = Read-ESIPackageConfig -Path (Join-Path $RepoRoot 'config/enterprisesi.package.json')
        $config.ProgramDataRoot = $dataRoot
        New-Item -ItemType Directory -Path (Join-Path $dataRoot 'Config'), (Join-Path $dataRoot 'Secrets') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $dataRoot 'Config/mistralrs-device.json') -Value '{"device":"cuda-blackwell"}'
        $legacyKey = Join-Path $dataRoot 'Secrets/litellm-master-key.txt'
        Set-Content -LiteralPath $legacyKey -Value 'synthetic-legacy-key'

        $brokerPath = Write-ESIRuntimeBrokerConfig -Config $config -ProgramDataRoot $dataRoot -PackageRoot $package
        $broker = Get-Content -LiteralPath $brokerPath -Raw | ConvertFrom-Json
        (Get-Content -LiteralPath $broker.inference_runtime_device_path -Raw | ConvertFrom-Json).device | Should -Be 'cuda-blackwell'
        Get-ESIApiGatewayKeyPath -ProgramDataRoot $dataRoot | Should -Be $legacyKey
        $broker.api_gateway_key_path | Should -Be (Get-ESIApiGatewayKeyPath -ProgramDataRoot $dataRoot -ForWrite)
    }

    It 'renders an empty gateway before any checkpoint is enabled' {
        Set-Content -LiteralPath $approved -Value '{"Models":[]}'
        $rendered = New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $gatewaySettings
        $rendered.InferenceRuntimeEnabled | Should -BeFalse
        Write-ESIModelConfiguration -Directory $generated -Configuration $rendered
        Get-Content -LiteralPath $gatewayPath -Raw | Should -Match 'model_list: \[\]'
    }

    It 'rejects a directory outside Models before writing either configuration' {
        Set-Content -LiteralPath $approved -Value '{"Models":[{"Alias":"chat","ModelDirectory":"../elsewhere","Enabled":true}]}'
        { New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $gatewaySettings } | Should -Throw '*ModelDirectory*'
        Test-Path -LiteralPath $gatewayPath | Should -BeFalse
        Test-Path -LiteralPath $runtimePath | Should -BeFalse
    }

    It 'rejects sidecar fields that could override the model source' {
        Set-Content -LiteralPath $sidecar -Value '{"model_id":"remote/model"}'
        { New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $gatewaySettings } | Should -Throw '*Unsupported setting*'
        Test-Path -LiteralPath $gatewayPath | Should -BeFalse
    }
}

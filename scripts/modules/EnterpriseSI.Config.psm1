#Requires -Version 5.1
Set-StrictMode -Version Latest

$script:ESIRequiredConfigFields = @(
    'PackageName',
    'PackageShortName',
    'InstallRoot',
    'ProgramDataRoot',
    'ServiceAccountName',
    'RuntimeServiceName',
    'RuntimePipeName',
    'RuntimeHTTPPort',
    'WslDistroName',
    'WSLCNetworkName',
    'RuntimeAuthorizedGroup',
    'InferenceRuntimeImageReference',
    'InferenceRuntimeCudaAmpereImageReference',
    'InferenceRuntimeCudaAdaImageReference',
    'InferenceRuntimeCudaBlackwellImageReference',
    'ApiGatewayImageReference',
    'WslInstallerRelativePath',
    'UbuntuRootfsRelativePath',
    'InferenceRuntimeImageTarRelativePath',
    'InferenceRuntimeCudaAmpereImageTarRelativePath',
    'InferenceRuntimeCudaAdaImageTarRelativePath',
    'InferenceRuntimeCudaBlackwellImageTarRelativePath',
    'ApiGatewayImageTarRelativePath',
    'InferenceRuntimeContainerName',
    'InferenceRuntimeDevice',
    'ApiGatewayContainerName',
    'InferenceRuntimeEndpoint',
    'ApiGatewayEndpoint',
    'FirewallRulePrefix'
)

function Get-ESIConfigPath {
    [CmdletBinding()]
    param()

    $candidate = Join-Path -Path $PSScriptRoot -ChildPath '..\..\config\enterprisesi.package.json'
    try {
        return (Resolve-Path -Path $candidate -ErrorAction Stop).Path
    }
    catch {
        return $candidate
    }
}

function Get-ESIApiGatewayKeyPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ProgramDataRoot,
        [switch]$ForWrite
    )

    $directory = Join-Path $ProgramDataRoot 'Secrets'
    $path = Join-Path $directory 'api-gateway-master-key.txt'
    if (-not $ForWrite -and -not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $legacyPath = Join-Path $directory 'litellm-master-key.txt'
        if (Test-Path -LiteralPath $legacyPath -PathType Leaf) { return $legacyPath }
    }
    return $path
}

function Get-ESILegacyComponentNames {
    'EnterpriseSI-Ollama'
    'EnterpriseSI-MistralRS'
    'EnterpriseSI-LiteLLM'
}

function Get-ESIApiGatewayPort {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Endpoint)

    if ($Endpoint -notmatch '^http://127\.0\.0\.1:([0-9]{1,5})/?\z' -or
        [int]$Matches[1] -lt 1 -or [int]$Matches[1] -gt 65535) {
        throw 'ApiGatewayEndpoint must be http://127.0.0.1:<port> with a port from 1 to 65535.'
    }
    return [int]$Matches[1]
}

function Test-ESIConfigValid {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [psobject]$Config
    )

    foreach ($field in $script:ESIRequiredConfigFields) {
        if ($field -notin $Config.PSObject.Properties.Name) {
            Write-Verbose ('Missing config field {0}' -f $field)
            return $false
        }

        $value = $Config.$field
        if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) {
            Write-Verbose ('Empty config field {0}' -f $field)
            return $false
        }
    }

    if (-not [System.IO.Path]::IsPathRooted([string]$Config.InstallRoot)) {
        Write-Verbose 'InstallRoot must be an absolute path.'
        return $false
    }

    if (-not [System.IO.Path]::IsPathRooted([string]$Config.ProgramDataRoot)) {
        Write-Verbose 'ProgramDataRoot must be an absolute path.'
        return $false
    }

    try {
        $null = Get-ESIApiGatewayPort -Endpoint $Config.ApiGatewayEndpoint
    }
    catch {
        Write-Verbose $_.Exception.Message
        return $false
    }

    $legacyNames = @(Get-ESILegacyComponentNames)
    if ($Config.InferenceRuntimeContainerName -notmatch '^[a-zA-Z0-9][a-zA-Z0-9-]*$' -or
        $Config.InferenceRuntimeContainerName -eq $Config.ApiGatewayContainerName -or
        $Config.InferenceRuntimeContainerName -in $legacyNames -or $Config.ApiGatewayContainerName -in $legacyNames -or
        $Config.InferenceRuntimeEndpoint -ne "http://$($Config.InferenceRuntimeContainerName):1234") {
        Write-Verbose 'InferenceRuntimeEndpoint must use the internal WSLC container address on port 1234.'
        return $false
    }

    if ($Config.InferenceRuntimeDevice -cnotin @('cpu', 'cuda-ampere', 'cuda-ada', 'cuda-blackwell')) {
        Write-Verbose 'InferenceRuntimeDevice must be cpu, cuda-ampere, cuda-ada, or cuda-blackwell.'
        return $false
    }

    return $true
}

function Read-ESIPackageConfig {
    [CmdletBinding()]
    param(
        [Parameter()]
        [Alias('ConfigPath')]
        [ValidateNotNullOrEmpty()]
        [string]$Path = (Get-ESIConfigPath)
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw ('Configuration file not found: {0}' -f $Path)
    }

    $rawContent = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($rawContent)) {
        throw ('Configuration file is empty: {0}' -f $Path)
    }

    try {
        $config = $rawContent | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        throw ('Failed to parse configuration file {0}. {1}' -f $Path, $_.Exception.Message)
    }

    if (-not (Test-ESIConfigValid -Config $config)) {
        throw ('Configuration file failed validation: {0}' -f $Path)
    }

    return $config
}

function Copy-ESIManagedRuntimePayload {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][psobject]$Config,
        [Parameter(Mandatory = $true)][string]$PackageRoot
    )

    $files = [ordered]@{
        ([string]$Config.UbuntuRootfsRelativePath) = [string]$Config.UbuntuRootfsRelativePath
        ([string]$Config.InferenceRuntimeImageTarRelativePath) = [string]$Config.InferenceRuntimeImageTarRelativePath
        ([string]$Config.InferenceRuntimeCudaAmpereImageTarRelativePath) = [string]$Config.InferenceRuntimeCudaAmpereImageTarRelativePath
        ([string]$Config.InferenceRuntimeCudaAdaImageTarRelativePath) = [string]$Config.InferenceRuntimeCudaAdaImageTarRelativePath
        ([string]$Config.InferenceRuntimeCudaBlackwellImageTarRelativePath) = [string]$Config.InferenceRuntimeCudaBlackwellImageTarRelativePath
        ([string]$Config.ApiGatewayImageTarRelativePath) = [string]$Config.ApiGatewayImageTarRelativePath
        'scripts\Initialize-EnterpriseSIRuntimeConfiguration.ps1' = 'scripts\Initialize-EnterpriseSIRuntimeConfiguration.ps1'
        'scripts\modules\EnterpriseSI.Config.psm1' = 'scripts\modules\EnterpriseSI.Config.psm1'
        'config\api-gateway.shared.yaml' = 'config\api-gateway.shared.yaml'
        'vendor\service-wrapper\EnterpriseSI-Manager.exe' = 'service-wrapper\EnterpriseSI-Manager.exe'
    }
    foreach ($relativePath in $files.Keys) {
        $source = Join-Path $PackageRoot $relativePath
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "WSLC package artifact is missing: $relativePath"
        }
    }
    foreach ($relativePath in $files.Keys) {
        $source = Join-Path $PackageRoot $relativePath
        $destination = Join-Path $Config.InstallRoot $files[$relativePath]
        if ([IO.Path]::GetFullPath($source) -eq [IO.Path]::GetFullPath($destination)) { continue }
        New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $source -Destination $destination -Force
    }
}

function New-ESIModelConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][psobject]$Config,
        [Parameter(Mandatory = $true)][string]$ApprovedModelsPath,
        [Parameter(Mandatory = $true)][string]$GatewaySettingsPath
    )

    $settings = Get-Content -LiteralPath $GatewaySettingsPath -Raw -ErrorAction Stop
    $approved = Get-Content -LiteralPath $ApprovedModelsPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    $models = @($approved.Models | Where-Object { $_.Enabled -ne $false })
    $aliases = @{}
    $directories = @{}
    $modelsRoot = Join-Path $Config.ProgramDataRoot 'Models'
    $toml = @('command = "serve"', '', '[server]', 'host = "0.0.0.0"', 'port = 1234', 'no_ui = true')
    $backendUrl = ConvertTo-Json -InputObject ($Config.InferenceRuntimeEndpoint + '/v1') -Compress
    $modelLines = foreach ($model in $models) {
        if ($model.Alias -isnot [string] -or $model.Alias -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_.-]*$' -or $aliases.ContainsKey($model.Alias)) {
            throw 'Each enabled model needs a unique Alias containing only letters, digits, dots, underscores, or hyphens.'
        }
        $modelDirectory = $model.PSObject.Properties['ModelDirectory']
        if ($null -eq $modelDirectory -or $modelDirectory.Value -isnot [string] -or
            $modelDirectory.Value -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_-]*(?:\.[a-zA-Z0-9_-]+)*$' -or
            $directories.ContainsKey($modelDirectory.Value)) {
            throw "Approved alias '$($model.Alias)' needs a unique ModelDirectory directly under Models."
        }
        $aliases[$model.Alias] = $true
        $directoryName = $modelDirectory.Value
        $directories[$directoryName] = $true
        $checkpointPath = Join-Path $modelsRoot $directoryName
        $checkpoint = Get-Item -LiteralPath $checkpointPath -ErrorAction SilentlyContinue
        if (-not $checkpoint -or -not $checkpoint.PSIsContainer -or ($checkpoint.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Approved alias '$($model.Alias)' needs a local checkpoint directory at $checkpointPath."
        }
        $files = @(Get-ChildItem -LiteralPath $checkpointPath -File -Force -ErrorAction Stop)
        $fileNames = @($files | ForEach-Object Name)
        if ($fileNames -cnotcontains 'config.json' -or
            ($fileNames -cnotcontains 'tokenizer.json' -and $fileNames -cnotcontains 'tekken.json') -or
            -not ($files | Where-Object { $_.Extension -ceq '.safetensors' })) {
            throw "Checkpoint $checkpointPath needs config.json, a tokenizer, and SafeTensors weights."
        }
        if ($files | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }) {
            throw "Copy the checkpoint files directly into $checkpointPath."
        }
        $sidecar = Join-Path $checkpointPath 'inference-settings.json'
        if (-not (Test-Path -LiteralPath $sidecar -PathType Leaf)) {
            $legacySidecar = Join-Path $checkpointPath 'mistralrs.json'
            if (Test-Path -LiteralPath $legacySidecar -PathType Leaf) { $sidecar = $legacySidecar }
        }
        $modelSettings = Get-Content -LiteralPath $sidecar -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($modelSettings -isnot [pscustomobject]) {
            throw "Expected a JSON object in $sidecar."
        }

        $modelId = '/models/' + $directoryName
        $toml += '', '[[models]]', ('model_id = "{0}"' -f $modelId)
        $quantization = @()
        foreach ($setting in $modelSettings.PSObject.Properties) {
            switch -CaseSensitive ($setting.Name) {
                'dtype' {
                    if ($setting.Value -cnotin @('auto', 'f16', 'bf16', 'f32')) { throw "Invalid dtype in $sidecar." }
                    $toml += 'dtype = "{0}"' -f $setting.Value
                }
                'max_model_len' {
                    if (($setting.Value -isnot [int] -and $setting.Value -isnot [long]) -or $setting.Value -lt 1) {
                        throw "max_model_len must be a positive integer in $sidecar."
                    }
                    $toml += 'max_model_len = {0}' -f $setting.Value
                }
                'isq' {
                    if ($setting.Value -isnot [string] -or $setting.Value -notmatch '^[a-zA-Z0-9_-]+$') {
                        throw "Invalid isq in $sidecar."
                    }
                    $quantization += 'isq = "{0}"' -f $setting.Value
                }
                default { throw "Unsupported setting '$($setting.Name)' in $sidecar." }
            }
        }
        $toml += '[models.format]', 'format = "plain"'
        if ($quantization.Count -gt 0) {
            $toml += '[models.quantization]'
            $toml += $quantization
        }
        if ($Config.InferenceRuntimeDevice -eq 'cpu') {
            $toml += '[models.device]', 'cpu = true'
        }
        $alias = ConvertTo-Json -InputObject ([string]$model.Alias) -Compress
        $backend = ConvertTo-Json -InputObject ('openai/' + $modelId) -Compress
@"
  - model_name: $alias
    litellm_params:
      model: $backend
      api_base: $backendUrl
      api_key: "local"
    model_info:
      require_auth: true
"@
    }
    $modelList = if ($models.Count -gt 0) {
        "model_list:" + [Environment]::NewLine + ($modelLines -join [Environment]::NewLine)
    } else {
        'model_list: []'
    }

    [pscustomobject]@{
        InferenceRuntimeEnabled = $models.Count -gt 0
        ApiGatewayYaml = $modelList + [Environment]::NewLine + $settings
        InferenceRuntimeToml = [string[]]$toml
        ApprovedModelsJson = ConvertTo-Json -InputObject @{ Models = $models } -Depth 4
    }
}

function Write-ESIModelConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Directory,
        [Parameter(Mandatory = $true)][psobject]$Configuration
    )

    New-Item -Path $directory -ItemType Directory -Force | Out-Null
    $encoding = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $directory 'api-gateway.config.yaml'), $Configuration.ApiGatewayYaml, $encoding)
    [IO.File]::WriteAllLines((Join-Path $directory 'inference-runtime.toml'), $Configuration.InferenceRuntimeToml, $encoding)
    [IO.File]::WriteAllText((Join-Path $directory 'approved-models.json'), $Configuration.ApprovedModelsJson, $encoding)
}

function Write-ESIRuntimeBrokerConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [psobject]$Config,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot,

        [Parameter(Mandatory = $true)][string]$PackageRoot
    )

    $apiGatewayPort = Get-ESIApiGatewayPort -Endpoint $Config.ApiGatewayEndpoint
    $configDirectory = Join-Path -Path $ProgramDataRoot -ChildPath 'Config'
    if (-not (Test-Path -LiteralPath $configDirectory -PathType Container)) {
        New-Item -Path $configDirectory -ItemType Directory -Force | Out-Null
    }

    $devicePath = Join-Path $configDirectory 'inference-runtime-device.json'
    if (-not (Test-Path -LiteralPath $devicePath)) {
        $legacyDevicePath = Join-Path $configDirectory 'mistralrs-device.json'
        if (Test-Path -LiteralPath $legacyDevicePath -PathType Leaf) {
            Copy-Item -LiteralPath $legacyDevicePath -Destination $devicePath -ErrorAction Stop
        }
        else {
            $deviceJson = ConvertTo-Json -InputObject @{ device = $Config.InferenceRuntimeDevice }
            [IO.File]::WriteAllText($devicePath, $deviceJson, [Text.UTF8Encoding]::new($false))
        }
    }
    $approvedModelsPath = Join-Path $configDirectory 'approved-models.json'
    if (-not (Test-Path -LiteralPath $approvedModelsPath)) {
        Copy-Item -LiteralPath (Join-Path $PackageRoot 'config\approved-models.example.json') -Destination $approvedModelsPath
    }

    $images = [ordered]@{}
    foreach ($entry in ([ordered]@{
        'cpu' = 'InferenceRuntimeImage'
        'cuda-ampere' = 'InferenceRuntimeCudaAmpereImage'
        'cuda-ada' = 'InferenceRuntimeCudaAdaImage'
        'cuda-blackwell' = 'InferenceRuntimeCudaBlackwellImage'
    }).GetEnumerator()) {
        $images[$entry.Key] = @{
            reference = [string]$Config.($entry.Value + 'Reference')
            tar = Join-Path $Config.InstallRoot $Config.($entry.Value + 'TarRelativePath')
        }
    }
    $generatedDirectory = Join-Path $ProgramDataRoot 'State\RuntimeConfig'
    $runtimeConfig = [ordered]@{
        distro_name = [string]$Config.WslDistroName
        runtime_root = [string]$Config.ProgramDataRoot
        wslc_path = 'C:\Program Files\WSL\wslc.exe'
        pipe_name = [string]$Config.RuntimePipeName
        network_name = [string]$Config.WSLCNetworkName
        ubuntu_rootfs_path = (Join-Path -Path ([string]$Config.InstallRoot) -ChildPath ([string]$Config.UbuntuRootfsRelativePath))
        api_gateway_image_tar = (Join-Path -Path ([string]$Config.InstallRoot) -ChildPath ([string]$Config.ApiGatewayImageTarRelativePath))
        inference_runtime_container = [string]$Config.InferenceRuntimeContainerName
        api_gateway_container = [string]$Config.ApiGatewayContainerName
        api_gateway_port = $apiGatewayPort
        inference_runtime_images = $images
        inference_runtime_device_path = $devicePath
        startup_script_path = Join-Path $Config.InstallRoot 'scripts\Initialize-EnterpriseSIRuntimeConfiguration.ps1'
        generated_config_directory = $generatedDirectory
        api_gateway_image = [string]$Config.ApiGatewayImageReference
        authorized_group = [string]$Config.RuntimeAuthorizedGroup
        monitor_interval_seconds = 5
        api_gateway_config_path = Join-Path $generatedDirectory 'api-gateway.config.yaml'
        api_gateway_key_path = Get-ESIApiGatewayKeyPath -ProgramDataRoot $ProgramDataRoot -ForWrite
        model_store_path = Join-Path $ProgramDataRoot 'Models'
        inference_runtime_config_path = Join-Path $generatedDirectory 'inference-runtime.toml'
    }
    $path = Join-Path -Path $configDirectory -ChildPath 'runtime-broker.json'
    $runtimeConfigJson = $runtimeConfig | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($path, $runtimeConfigJson, [System.Text.UTF8Encoding]::new($false))
    return $path
}

Export-ModuleMember -Function Get-ESIConfigPath, Get-ESIApiGatewayPort, Get-ESIApiGatewayKeyPath, Get-ESILegacyComponentNames, Read-ESIPackageConfig, Test-ESIConfigValid, Copy-ESIManagedRuntimePayload, New-ESIModelConfiguration, Write-ESIModelConfiguration, Write-ESIRuntimeBrokerConfig

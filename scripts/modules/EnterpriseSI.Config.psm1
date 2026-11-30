#Requires -Version 5.1
Set-StrictMode -Version Latest

$script:EAIRequiredConfigFields = @(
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
    'OllamaImageReference',
    'LiteLLMImageReference',
    'WslInstallerRelativePath',
    'UbuntuRootfsRelativePath',
    'OllamaImageTarRelativePath',
    'LiteLLMImageTarRelativePath',
    'OllamaServiceName',
    'LiteLLMServiceName',
    'OllamaEndpoint',
    'LiteLLMEndpoint',
    'FirewallRulePrefix'
)

function Get-EAIConfigPath {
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

function Test-EAILoopbackUri {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$UriString
    )

    $uri = $null
    if (-not [System.Uri]::TryCreate($UriString, [System.UriKind]::Absolute, [ref]$uri)) {
        return $false
    }

    if ($uri.Scheme -notin @('http', 'https')) {
        return $false
    }

    if ($uri.Host -eq 'localhost') {
        return $true
    }

    $address = $null
    if (-not [System.Net.IPAddress]::TryParse($uri.Host, [ref]$address)) {
        return $false
    }

    $bytes = $address.GetAddressBytes()
    return ($address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and $bytes[0] -eq 127)
}

function Test-EAIConfigValid {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [psobject]$Config
    )

    foreach ($field in $script:EAIRequiredConfigFields) {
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

    if (-not (Test-EAILoopbackUri -UriString ([string]$Config.LiteLLMEndpoint))) {
        Write-Verbose 'LiteLLMEndpoint must be loopback-only.'
        return $false
    }

    return $true
}

function Read-EAIPackageConfig {
    [CmdletBinding()]
    param(
        [Parameter()]
        [Alias('ConfigPath')]
        [ValidateNotNullOrEmpty()]
        [string]$Path = (Get-EAIConfigPath)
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

    if (-not (Test-EAIConfigValid -Config $config)) {
        throw ('Configuration file failed validation: {0}' -f $Path)
    }

    return $config
}

function Write-EAIRuntimeBrokerConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [psobject]$Config,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot
    )

    $configDirectory = Join-Path -Path $ProgramDataRoot -ChildPath 'Config'
    if (-not (Test-Path -LiteralPath $configDirectory -PathType Container)) {
        New-Item -Path $configDirectory -ItemType Directory -Force | Out-Null
    }

    $runtimeConfig = [ordered]@{
        distro_name = [string]$Config.WslDistroName
        runtime_root = [string]$Config.ProgramDataRoot
        wslc_path = 'C:\Program Files\WSL\wslc.exe'
        pipe_name = [string]$Config.RuntimePipeName
        network_name = [string]$Config.WSLCNetworkName
        ubuntu_rootfs_path = (Join-Path -Path ([string]$Config.InstallRoot) -ChildPath ([string]$Config.UbuntuRootfsRelativePath))
        ollama_image_tar = (Join-Path -Path ([string]$Config.InstallRoot) -ChildPath ([string]$Config.OllamaImageTarRelativePath))
        litellm_image_tar = (Join-Path -Path ([string]$Config.InstallRoot) -ChildPath ([string]$Config.LiteLLMImageTarRelativePath))
        ollama_container = [string]$Config.OllamaServiceName
        litellm_container = [string]$Config.LiteLLMServiceName
        ollama_image = [string]$Config.OllamaImageReference
        litellm_image = [string]$Config.LiteLLMImageReference
        authorized_group = [string]$Config.RuntimeAuthorizedGroup
        monitor_interval_seconds = 5
    }
    $path = Join-Path -Path $configDirectory -ChildPath 'runtime-broker.json'
    $runtimeConfigJson = $runtimeConfig | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($path, $runtimeConfigJson, [System.Text.UTF8Encoding]::new($false))
    return $path
}

Export-ModuleMember -Function Get-EAIConfigPath, Read-EAIPackageConfig, Test-EAIConfigValid, Write-EAIRuntimeBrokerConfig

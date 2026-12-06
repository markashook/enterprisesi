#Requires -Version 5.1
<#
.SYNOPSIS
    MECM/SCCM detection method for EnterpriseSI Local Runtime and Gateway.

.DESCRIPTION
    This script is used as the MECM/SCCM detection method for the EnterpriseSI application.
    It checks whether the package is correctly installed by verifying:
    - Registry key and version
    - Services exist
    - Install root and ProgramData root exist

    Per MECM convention:
    - If the application IS installed: output a value (e.g., "Installed") and exit 0.
    - If the application is NOT installed: output nothing and exit 0 (or exit 1 for error).
    - MECM interprets any output + exit 0 as "detected".

.NOTES
    Run by MECM/SCCM in the context of the deploying user or system account.
    Do not write to log files from this script; it must be silent on non-detection.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RegistryKey = 'HKLM:\Software\EnterpriseSI\LocalRuntimeGateway'
$ExpectedInstallRoot = 'C:\Program Files\EnterpriseSI'
$ExpectedProgramDataRoot = 'C:\ProgramData\EnterpriseSI'
$LegacyComponentNames = 'EnterpriseSI-Ollama', 'EnterpriseSI-MistralRS', 'EnterpriseSI-LiteLLM'
$InferenceRuntimeContainerName = 'EnterpriseSI-InferenceRuntime'
$ApiGatewayContainerName = 'EnterpriseSI-ApiGateway'
$RuntimeServiceName = 'EnterpriseSI-Manager'
$RuntimePipeName = 'EnterpriseSI-Manager'
$VersionFile = Join-Path $ExpectedInstallRoot 'VERSION'

function Get-ExpectedVersion {
    # Read expected version from registry or VERSION file
    try {
        if (Test-Path $RegistryKey) {
            $val = (Get-ItemProperty -Path $RegistryKey -ErrorAction SilentlyContinue).PackageVersion
            if ($val) { return $val }
        }
    } catch { }
    return $null
}

try {
    # 1. Check registry key exists
    if (-not (Test-Path $RegistryKey)) {
        exit 0
    }

    # 2. Check PackageVersion value exists
    $regProps = Get-ItemProperty -Path $RegistryKey -ErrorAction SilentlyContinue
    if (-not $regProps -or -not $regProps.PackageVersion) {
        exit 0
    }

    # 3. Check VERSION file exists and matches registry
    if (-not (Test-Path $VersionFile)) {
        exit 0
    }
    $fileVersion = (Get-Content $VersionFile -Raw -ErrorAction SilentlyContinue).Trim()
    if ($fileVersion -ne $regProps.PackageVersion) {
        exit 0
    }

    # 4. Check the single runtime service exists
    $runtimeService = Get-Service -Name $RuntimeServiceName -ErrorAction SilentlyContinue
    if (-not $runtimeService) {
        exit 0
    }

    # 5. Check removed native services are absent
    foreach ($nativeServiceName in ($LegacyComponentNames + @($InferenceRuntimeContainerName, $ApiGatewayContainerName))) {
        if (Get-Service -Name $nativeServiceName -ErrorAction SilentlyContinue) {
            exit 0
        }
    }

    # 6. Check install root directory exists
    if (-not (Test-Path $ExpectedInstallRoot -PathType Container)) {
        exit 0
    }

    # 7. Check ProgramData root directory exists
    if (-not (Test-Path $ExpectedProgramDataRoot -PathType Container)) {
        exit 0
    }

    # 8. Detect the managed Inference Runtime package even when inference is disabled.
    $brokerPath = Join-Path $ExpectedProgramDataRoot 'Config\runtime-broker.json'
    if (-not (Test-Path -LiteralPath $brokerPath -PathType Leaf)) { exit 0 }
    $broker = Get-Content -LiteralPath $brokerPath -Raw | ConvertFrom-Json
    if (-not $broker.PSObject.Properties['inference_runtime_device_path'] -or
        -not $broker.PSObject.Properties['startup_script_path'] -or
        -not (Test-Path -LiteralPath $broker.inference_runtime_device_path -PathType Leaf) -or
        -not (Test-Path -LiteralPath $broker.startup_script_path -PathType Leaf)) { exit 0 }

    # All checks passed - output detected value and exit 0
    Write-Output "Installed"
    exit 0

} catch {
    # Unexpected error during detection - do not output anything
    exit 1
}

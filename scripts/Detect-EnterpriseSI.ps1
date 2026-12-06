#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$packageRoot = Split-Path -Path $PSScriptRoot -Parent
$configPath = Join-Path -Path $packageRoot -ChildPath 'config\enterprisesi.package.json'
$registryKey = 'HKLM:\Software\EnterpriseSI\LocalRuntimeGateway'
$installRoot = 'C:\Program Files\EnterpriseSI'
$programDataRoot = 'C:\ProgramData\EnterpriseSI'
$runtimeService = 'EnterpriseSI-Manager'

try {
    if (Test-Path -LiteralPath $configPath -PathType Leaf) {
        $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
        if ($config.PSObject.Properties['RegistryKey'] -and $config.RegistryKey) { $registryKey = $config.RegistryKey }
        if ($config.PSObject.Properties['InstallRoot'] -and $config.InstallRoot) { $installRoot = $config.InstallRoot }
        if ($config.PSObject.Properties['ProgramDataRoot'] -and $config.ProgramDataRoot) { $programDataRoot = $config.ProgramDataRoot }
        if ($config.PSObject.Properties['RuntimeServiceName'] -and $config.RuntimeServiceName) { $runtimeService = $config.RuntimeServiceName }
    }

    $versionPath = Join-Path $installRoot 'VERSION'
    if (-not (Test-Path -LiteralPath $registryKey)) { exit 1 }
    if (-not (Test-Path -LiteralPath $versionPath -PathType Leaf)) { exit 1 }
    $installedVersion = (Get-Content -LiteralPath $versionPath -Raw).Trim()
    $registryVersion = (Get-ItemProperty -LiteralPath $registryKey -Name PackageVersion).PackageVersion
    if (-not $installedVersion -or $registryVersion -ne $installedVersion) { exit 1 }
    if (-not (Get-Service -Name $runtimeService -ErrorAction SilentlyContinue)) { exit 1 }
    if (-not (Test-Path -LiteralPath $programDataRoot -PathType Container)) { exit 1 }
    $brokerPath = Join-Path $programDataRoot 'Config\runtime-broker.json'
    if (-not (Test-Path -LiteralPath $brokerPath -PathType Leaf)) { exit 1 }
    $broker = Get-Content -LiteralPath $brokerPath -Raw | ConvertFrom-Json
    if (-not $broker.PSObject.Properties['inference_runtime_device_path'] -or
        -not $broker.PSObject.Properties['startup_script_path'] -or
        -not (Test-Path -LiteralPath $broker.inference_runtime_device_path -PathType Leaf) -or
        -not (Test-Path -LiteralPath $broker.startup_script_path -PathType Leaf)) { exit 1 }

    Write-Output 'Installed'
    exit 0
}
catch {
    exit 1
}

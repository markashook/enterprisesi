#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ProgramDataRoot,
    [Parameter(Mandatory = $true)][string]$InferenceRuntimeContainerName,
    [Parameter(Mandatory = $true)][ValidateSet('cpu', 'cuda-ampere', 'cuda-ada', 'cuda-blackwell')][string]$Device,
    [Parameter(Mandatory = $true)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'modules\EnterpriseSI.Config.psm1')

$config = [pscustomobject]@{
    ProgramDataRoot = $ProgramDataRoot
    InferenceRuntimeEndpoint = "http://${InferenceRuntimeContainerName}:1234"
    InferenceRuntimeDevice = $Device
}
$approved = Join-Path $ProgramDataRoot 'Config\approved-models.json'
$settings = Join-Path (Split-Path $PSScriptRoot -Parent) 'config\api-gateway.shared.yaml'
$rendered = New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $settings
Write-ESIModelConfiguration -Directory $OutputDirectory -Configuration $rendered
if ($rendered.InferenceRuntimeEnabled) { 'enabled' } else { 'disabled' }

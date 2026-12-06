#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ProgramDataRoot,
    [Parameter(Mandatory = $true)][string]$MistralRSContainerName,
    [Parameter(Mandatory = $true)][ValidateSet('cpu', 'cuda-ada', 'cuda-blackwell')][string]$Device,
    [Parameter(Mandatory = $true)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'modules\EnterpriseSI.Config.psm1')

$config = [pscustomobject]@{
    ProgramDataRoot = $ProgramDataRoot
    MistralRSEndpoint = "http://${MistralRSContainerName}:1234"
    MistralRSDevice = $Device
}
$approved = Join-Path $ProgramDataRoot 'Config\approved-models.json'
$settings = Join-Path (Split-Path $PSScriptRoot -Parent) 'config\litellm.shared.yaml'
$rendered = New-ESIModelConfiguration -Config $config -ApprovedModelsPath $approved -GatewaySettingsPath $settings
Write-ESIModelConfiguration -Directory $OutputDirectory -Configuration $rendered
if ($rendered.MistralRSEnabled) { 'enabled' } else { 'disabled' }

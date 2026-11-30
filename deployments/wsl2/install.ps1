#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Docker', 'Podman')]
    [string]$Runtime = 'Auto',
    [ValidatePattern('^[a-z0-9][a-z0-9_-]*$')]
    [string]$ProjectName = 'enterprisesi',
    [string]$EnvFile,
    [switch]$MigrateLegacyData,
    [switch]$SkipCompose
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'deployment.ps1')

if ($Runtime -eq 'Auto') {
    if (Get-Command docker -ErrorAction SilentlyContinue) { $Runtime = 'Docker' }
    elseif (Get-Command podman -ErrorAction SilentlyContinue) { $Runtime = 'Podman' }
    else { throw 'Install Docker or Podman, or use deployments\wslc\start.ps1 to provision Docker inside WSL.' }
}
$Runtime = $Runtime.ToLowerInvariant()
$composeExecutable = $Runtime
$composePrefix = @('compose')
if (-not (Get-Command $Runtime -ErrorAction SilentlyContinue)) { throw "$Runtime is not installed." }
if ($Runtime -eq 'docker' -and (Get-Command docker-compose -ErrorAction SilentlyContinue)) {
    $composeExecutable = 'docker-compose'
    $composePrefix = @()
}
& $composeExecutable @composePrefix version | Out-Host
if ($LASTEXITCODE -ne 0) { throw "$Runtime requires a working Compose provider supporting --wait and !reset overrides." }
if (-not $EnvFile) { $EnvFile = Join-Path $PSScriptRoot '.env' }
$EnvFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($EnvFile)
$run = {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Executable failed with exit code $LASTEXITCODE. See the output above." }
}
Invoke-ContainerDeployment -Runtime $Runtime -ComposeExecutable $composeExecutable -ComposePrefix $composePrefix `
    -ComposeFile (Join-Path $PSScriptRoot 'docker-compose.yml') -EnvFile $EnvFile -ProjectName $ProjectName `
    -Run $run -ConvertPath { param($Path) $Path } -MigrateLegacyData:$MigrateLegacyData -SkipCompose:$SkipCompose

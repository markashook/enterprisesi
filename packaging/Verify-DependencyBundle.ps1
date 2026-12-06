#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$LockFilePath = (Join-Path $PSScriptRoot '..\manifest\dependencies.lock.json'),
    [string]$PackageConfigPath = (Join-Path $PSScriptRoot '..\config\enterprisesi.package.json'),
    [string]$VendorRoot = (Join-Path $PSScriptRoot '..\vendor'),
    [switch]$MetadataOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $dependencies = (Get-Content -LiteralPath $LockFilePath -Raw | ConvertFrom-Json).Dependencies
    $config = Get-Content -LiteralPath $PackageConfigPath -Raw | ConvertFrom-Json
    $requiredPaths = [ordered]@{
        WSL = $config.WslInstallerRelativePath
        UbuntuRootFS = $config.UbuntuRootfsRelativePath
        InferenceRuntimeImage = $config.InferenceRuntimeImageTarRelativePath
        InferenceRuntimeCudaAmpereImage = $config.InferenceRuntimeCudaAmpereImageTarRelativePath
        InferenceRuntimeCudaAdaImage = $config.InferenceRuntimeCudaAdaImageTarRelativePath
        InferenceRuntimeCudaBlackwellImage = $config.InferenceRuntimeCudaBlackwellImageTarRelativePath
        ApiGatewayImage = $config.ApiGatewayImageTarRelativePath
        RuntimeBroker = 'vendor\service-wrapper\EnterpriseSI-Manager.exe'
    }
    $imageReferences = @{
        InferenceRuntimeImage = $config.InferenceRuntimeImageReference
        InferenceRuntimeCudaAmpereImage = $config.InferenceRuntimeCudaAmpereImageReference
        InferenceRuntimeCudaAdaImage = $config.InferenceRuntimeCudaAdaImageReference
        InferenceRuntimeCudaBlackwellImage = $config.InferenceRuntimeCudaBlackwellImageReference
        ApiGatewayImage = $config.ApiGatewayImageReference
    }
    if ($dependencies.PSObject.Properties.Name.Count -ne $requiredPaths.Count) {
        throw 'The release lock must list exactly the managed package dependencies.'
    }

    $hashLines = foreach ($name in $requiredPaths.Keys) {
        $entry = $dependencies.PSObject.Properties[$name]
        if ($null -eq $entry) { throw "Release lock is missing $name." }
        $dependency = $entry.Value
        if ($dependency.Version -notmatch '^[a-z0-9][a-z0-9.-]*$' -or $dependency.Version -match '^(latest|placeholder)$') {
            throw "$name must have a pinned release version."
        }
        if ($dependency.Sha256 -notmatch '^[a-f0-9]{64}$' -or $dependency.Sha256 -match '^0{64}$') {
            throw "$name must have a verified SHA256 in the release lock."
        }
        $lockedPath = "$($dependency.VendorPath)/$($dependency.ArtifactFilename)" -replace '\\', '/'
        if ($lockedPath -notmatch '^vendor/(?:[a-z0-9_-]+/)+[a-z0-9_-][a-z0-9_.-]*$' -or
            $lockedPath -ne ($requiredPaths[$name] -replace '\\', '/')) {
            throw "$name artifact path must match the package configuration."
        }
        if ($imageReferences.ContainsKey($name)) {
            if ($dependency.ImageReference -notmatch '^[^\s@]+@sha256:[a-f0-9]{64}$' -or
                $dependency.ImageReference -match ':latest@sha256:|@sha256:0{64}$' -or
                $dependency.ImageReference -cne $imageReferences[$name]) {
                throw "$name must use the same immutable image digest in the release lock and package configuration."
            }
        }

        if (-not $MetadataOnly) {
            $artifactPath = Join-Path $VendorRoot $lockedPath.Substring('vendor/'.Length)
            if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
                throw "Release artifact missing for $name ($artifactPath)."
            }
            $actualHash = (Get-FileHash -LiteralPath $artifactPath -Algorithm SHA256).Hash
            if ($actualHash -ne $dependency.Sha256) {
                throw "SHA256 mismatch for $name ($artifactPath)."
            }
            '{0}  {1}' -f $actualHash.ToLowerInvariant(), $dependency.ArtifactFilename
        }
    }
    if (-not $MetadataOnly) { $hashLines }
    exit 0
}
catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 5
}

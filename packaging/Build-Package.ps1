#Requires -Version 5.1
<#
.SYNOPSIS
    Builds the EnterpriseSI release package ZIP artifact.

.DESCRIPTION
    Assembles all package components into a release ZIP archive with the standard layout:

        EnterpriseSI-LocalRuntimeGateway/
        ├── README.txt
        ├── VERSION
        ├── manifest/
        ├── config/
        ├── scripts/
        ├── vendor/
        ├── docs/
        └── packaging/mecm/

    Output filename format: EnterpriseSI-LocalRuntimeGateway-<version>-win-x64.zip

.PARAMETER RepoRoot
    Root of the repository. Defaults to two levels up from script location.

.PARAMETER OutputDir
    Directory where the ZIP artifact will be written.

.PARAMETER Version
    Package version string. Defaults to contents of VERSION file.

.PARAMETER Release
    Require pinned release dependencies and verify staged artifacts before building.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [string]$RepoRoot,

    [Parameter()]
    [string]$OutputDir,

    [Parameter()]
    [string]$Version,

    [Parameter()]
    [switch]$Release
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptRoot = $PSScriptRoot
if (-not $RepoRoot) {
    $RepoRoot = Split-Path $ScriptRoot -Parent
}
if (-not $OutputDir) {
    $OutputDir = Join-Path $RepoRoot 'dist'
}

function Write-Log {
    param([string]$Message, [string]$Severity = 'INFO')
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Write-Host "[$ts] [$Severity] $Message"
}

function New-ESIStreamingZip {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourceDirectory,

        [Parameter(Mandatory = $true)]
        [string]$DestinationPath
    )

    Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem -ErrorAction Stop

    if (Test-Path -LiteralPath $DestinationPath -PathType Leaf) {
        Remove-Item -LiteralPath $DestinationPath -Force
    }

    $destinationStream = [System.IO.File]::Open(
        $DestinationPath,
        [System.IO.FileMode]::Create,
        [System.IO.FileAccess]::Write,
        [System.IO.FileShare]::None
    )
    $archive = [System.IO.Compression.ZipArchive]::new(
        $destinationStream,
        [System.IO.Compression.ZipArchiveMode]::Create,
        $false
    )

    try {
        $rootPrefix = (Get-Item -LiteralPath $SourceDirectory).FullName.TrimEnd(
            [IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar
        ) + [IO.Path]::DirectorySeparatorChar
        foreach ($file in Get-ChildItem -LiteralPath $SourceDirectory -Recurse -File) {
            $relativePath = $file.FullName.Substring($rootPrefix.Length).Replace('\', '/')
            $entry = $archive.CreateEntry(
                $relativePath,
                [System.IO.Compression.CompressionLevel]::NoCompression
            )
            $sourceStream = [System.IO.File]::OpenRead($file.FullName)
            $entryStream = $entry.Open()
            try {
                $sourceStream.CopyTo($entryStream)
            }
            finally {
                $entryStream.Dispose()
                $sourceStream.Dispose()
            }
        }
    }
    finally {
        $archive.Dispose()
        $destinationStream.Dispose()
    }
}

$stagingDir = $null
try {
    # Determine version
    if (-not $Version) {
        $versionFile = Join-Path $RepoRoot 'VERSION'
        if (-not (Test-Path $versionFile)) {
            Write-Log "VERSION file not found: $versionFile" 'ERROR'
            exit 1
        }
        $Version = (Get-Content $versionFile -Raw).Trim()
    }
    Write-Log "Building package version: $Version"

    $dependencyScript = Join-Path $PSScriptRoot 'New-DependencyBundle.ps1'
    $runtimeExecutable = Join-Path $RepoRoot 'vendor\service-wrapper\EnterpriseSI-Manager.exe'
    if ($Release) {
        $verifyScript = Join-Path $PSScriptRoot 'Verify-DependencyBundle.ps1'
        $verifyArgs = @{
            LockFilePath = Join-Path $RepoRoot 'manifest\dependencies.lock.json'
            PackageConfigPath = Join-Path $RepoRoot 'config\enterprisesi.package.json'
            VendorRoot = Join-Path $RepoRoot 'vendor'
        }
        & $verifyScript @verifyArgs -MetadataOnly
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        $lock = Get-Content -LiteralPath $verifyArgs.LockFilePath -Raw | ConvertFrom-Json
        $missingArtifacts = $lock.Dependencies.PSObject.Properties.Value | Where-Object {
            -not (Test-Path -LiteralPath (Join-Path $RepoRoot "$($_.VendorPath)/$($_.ArtifactFilename)") -PathType Leaf)
        }
        if ($missingArtifacts) {
            Write-Log 'Missing release artifacts; retrieving pinned build dependencies...'
            & $dependencyScript -LockFilePath $verifyArgs.LockFilePath -OutputPath $RepoRoot
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        }
        $null = & $verifyScript @verifyArgs
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } else {
        if (-not (Test-Path -LiteralPath $runtimeExecutable -PathType Leaf)) {
            & $dependencyScript -OutputPath $RepoRoot
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        }
        Write-Log 'Building source/package-development ZIP; use -Release for verified release content.'
    }

    # Prepare staging directory
    $stagingDir = Join-Path $env:TEMP "EnterpriseSI-Build-$(Get-Date -Format 'yyyyMMddHHmmss')"
    $packageDir = Join-Path $stagingDir 'EnterpriseSI-LocalRuntimeGateway'
    New-Item -ItemType Directory -Path $packageDir -Force | Out-Null

    Write-Log "Staging package to: $packageDir"

    # Copy files to package layout
    $copyMappings = @(
        @{ Src = 'README.md';         Dst = 'README.md' }
        @{ Src = 'VERSION';           Dst = 'VERSION' }
        @{ Src = 'LICENSE';           Dst = 'LICENSE' }
        @{ Src = 'manifest';          Dst = 'manifest' }
        @{ Src = 'config';            Dst = 'config' }
        @{ Src = 'scripts';           Dst = 'scripts' }
        @{ Src = 'docs';              Dst = 'docs' }
        @{ Src = 'packaging\mecm';    Dst = 'packaging\mecm' }
        @{ Src = 'packaging\package-layout\README.txt'; Dst = 'README.txt' }
    )

    if ($Release) {
        foreach ($dependency in $lock.Dependencies.PSObject.Properties.Value) {
            $relativePath = Join-Path $dependency.VendorPath $dependency.ArtifactFilename
            $copyMappings += @{ Src = $relativePath; Dst = $relativePath }
        }
    } else {
        $copyMappings += @{ Src = 'vendor'; Dst = 'vendor' }
    }

    foreach ($mapping in $copyMappings) {
        $src = Join-Path $RepoRoot $mapping.Src
        $dst = Join-Path $packageDir $mapping.Dst
        if (-not (Test-Path $src)) {
            Write-Log "Source not found, skipping: $src" 'WARN'
            continue
        }
        if (Test-Path $src -PathType Container) {
            Copy-Item -Path $src -Destination $dst -Recurse -Force
        } else {
            $dstParent = Split-Path $dst -Parent
            if (-not (Test-Path $dstParent)) {
                New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
            }
            Copy-Item -Path $src -Destination $dst -Force
        }
    }

    if ($Release) {
        $verifyArgs.VendorRoot = Join-Path $packageDir 'vendor'
        $verifiedHashes = & $verifyScript @verifyArgs
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        $verifiedHashes | Set-Content -LiteralPath (Join-Path $packageDir 'manifest\hashes.sha256') -Encoding ASCII
    }

    # Create output directory
    if (-not (Test-Path $OutputDir)) {
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    }

    # Build ZIP
    $zipName = "EnterpriseSI-LocalRuntimeGateway-$Version-win-x64.zip"
    $zipPath = Join-Path $OutputDir $zipName

    Write-Log "Creating ZIP: $zipPath"
    if ($PSCmdlet.ShouldProcess($zipPath, "Create ZIP archive")) {
        New-ESIStreamingZip -SourceDirectory $packageDir -DestinationPath $zipPath
    }

    # Generate checksum
    $checksumPath = "$zipPath.sha256"
    $hash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLower()
    "$hash  $zipName" | Set-Content -Path $checksumPath -Encoding ASCII
    Write-Log "SHA256: $hash"
    Write-Log "Checksum written: $checksumPath"

    Write-Log "Package built successfully: $zipPath"

} catch {
    Write-Log "Build failed: $($_.Exception.Message)" 'ERROR'
    exit 1
} finally {
    if ($stagingDir -and (Test-Path $stagingDir)) {
        Remove-Item $stagingDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

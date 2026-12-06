#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$LockFilePath,
    [string]$OutputPath,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $LockFilePath) {
    $LockFilePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'manifest\dependencies.lock.json'
}
if (-not $OutputPath) {
    $OutputPath = Split-Path $PSScriptRoot -Parent
}

function Write-ESIBuildLog {
    param([string]$Message, [string]$Severity = 'INFO')
    Write-Host ('[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Severity, $Message)
}

function Invoke-ESIArtifactDownload {
    param(
        [string]$Url,
        [string]$Destination,
        [string]$ExpectedHash
    )

    New-Item -Path (Split-Path $Destination -Parent) -ItemType Directory -Force | Out-Null

    if ((Test-Path $Destination -PathType Leaf) -and -not $Force) {
        if ([string]::IsNullOrWhiteSpace($ExpectedHash)) {
            return
        }
        $existingHash = (Get-FileHash -Path $Destination -Algorithm SHA256).Hash.ToLower()
        if ($existingHash -eq $ExpectedHash.ToLower()) {
            return
        }
        Write-ESIBuildLog "Existing artifact hash mismatch; redownloading: $Destination" 'WARN'
    }

    $previousProgressPreference = $ProgressPreference
    try {
        $ProgressPreference = 'SilentlyContinue'
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            Write-ESIBuildLog "Downloading $Url (attempt $attempt of 3)"
            try {
                Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue
                Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing
                if (-not [string]::IsNullOrWhiteSpace($ExpectedHash)) {
                    $actualHash = (Get-FileHash -Path $Destination -Algorithm SHA256).Hash.ToLower()
                    if ($actualHash -ne $ExpectedHash.ToLower()) {
                        throw "Hash mismatch for $Destination; expected $ExpectedHash, got $actualHash"
                    }
                }
                return
            }
            catch {
                if ($attempt -eq 3) {
                    throw ("Failed to download and verify {0} after 3 attempts: {1}" -f $Destination, $_.Exception.Message)
                }
                Write-ESIBuildLog "Download or verification failed; retrying: $($_.Exception.Message)" 'WARN'
                Start-Sleep -Seconds (2 * $attempt)
            }
        }
    }
    finally {
        $ProgressPreference = $previousProgressPreference
    }
}

function Test-ESIArtifactHash {
    param([string]$Path, [string]$ExpectedHash)

    if ([string]::IsNullOrWhiteSpace($ExpectedHash)) {
        return $true
    }
    $actual = (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $ExpectedHash.ToLower()) {
        throw ("Hash mismatch for {0}: expected {1}, got {2}" -f $Path, $ExpectedHash, $actual)
    }
}

$lock = Get-Content $LockFilePath -Raw | ConvertFrom-Json -ErrorAction Stop

foreach ($dependencyName in @($lock.Dependencies.PSObject.Properties.Name)) {
    $dependency = $lock.Dependencies.$dependencyName
    $destinationDirectory = Join-Path $OutputPath $dependency.VendorPath.Replace('/', '\')
    New-Item -Path $destinationDirectory -ItemType Directory -Force | Out-Null
    $destination = Join-Path $destinationDirectory $dependency.ArtifactFilename

    if ($dependencyName -eq 'WSL') {
        if (-not $dependency.DownloadUrl) {
            throw 'WSL dependency is missing DownloadUrl.'
        }
        Invoke-ESIArtifactDownload -Url $dependency.DownloadUrl -Destination $destination -ExpectedHash $dependency.Sha256
        continue
    }

    if ($dependencyName -eq 'UbuntuRootFS') {
        if (-not $dependency.Distribution) {
            throw 'UbuntuRootFS dependency is missing Distribution.'
        }
        if ((Test-Path $destination -PathType Leaf) -and -not $Force) {
            continue
        }
        $listing = @(& wsl.exe --list --quiet 2>&1)
        if ($LASTEXITCODE -ne 0) {
            throw 'Unable to list WSL distributions.'
        }
        $installed = @($listing | ForEach-Object { ($_ -replace "`0", '').Trim() })
        if ($dependency.Distribution -notin $installed) {
            & wsl.exe --install -d $dependency.Distribution --no-launch
            if ($LASTEXITCODE -ne 0) {
                throw "Unable to install WSL distribution $($dependency.Distribution)."
            }
        }
        & wsl.exe --export $dependency.Distribution $destination
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to export WSL distribution $($dependency.Distribution)."
        }
        continue
    }

    if ($dependencyName -in @('InferenceRuntimeImage', 'InferenceRuntimeCudaAmpereImage', 'InferenceRuntimeCudaAdaImage', 'InferenceRuntimeCudaBlackwellImage', 'ApiGatewayImage')) {
        if (-not $dependency.ImageReference) {
            throw "$dependencyName dependency is missing ImageReference."
        }
        if ((Test-Path $destination -PathType Leaf) -and -not $Force) {
            continue
        }
        $wslc = Get-Command wslc.exe -ErrorAction SilentlyContinue
        if (-not $wslc) {
            throw 'wslc.exe is required to retrieve and save WSLC image tars.'
        }
        & $wslc.Source pull $dependency.ImageReference
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to pull $($dependency.ImageReference)."
        }
        & $wslc.Source image save --output $destination $dependency.ImageReference
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to save $($dependency.ImageReference)."
        }
        continue
    }

    if ($dependencyName -eq 'RuntimeBroker') {
        if ((Test-Path $destination -PathType Leaf) -and -not $Force) {
            continue
        }
        $go = Get-Command go.exe -ErrorAction SilentlyContinue
        if (-not $go) {
            throw 'Go is required to build EnterpriseSI-Manager.exe when it is absent.'
        }
        Push-Location (Join-Path $OutputPath 'runtime-broker')
        try {
            & $go.Source build -trimpath -ldflags '-s -w' -o $destination './cmd/enterprise-si-manager'
            if ($LASTEXITCODE -ne 0) {
                throw 'EnterpriseSI-Manager broker build failed.'
            }
        }
        finally {
            Pop-Location
        }
    }
}

Write-ESIBuildLog 'Offline package dependencies staged successfully.'

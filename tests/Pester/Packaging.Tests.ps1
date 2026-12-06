#Requires -Version 5.1

BeforeAll {
    $script:RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $script:BuildPackage = Join-Path $script:RepoRoot 'packaging\Build-Package.ps1'
    $script:BuildRelease = Join-Path $script:RepoRoot 'packaging\Build-Release.ps1'
}

Describe 'Packaging - Simplified WSLC build' {
    It 'Build-Package script exists and parses' {
        $script:BuildPackage | Should -Exist
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($script:BuildPackage, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty
    }

    It 'Build-Release script exists and parses' {
        $script:BuildRelease | Should -Exist
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($script:BuildRelease, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty
    }

    It 'Build-Package uses Release switch instead of PLACEHOLDER gates' {
        $content = Get-Content $script:BuildPackage -Raw
        $content | Should -Match '\[switch\]\$Release'
        $content | Should -Not -Match '"PLACEHOLDER"'
        $content | Should -Not -Match 'Compress-Archive'
        $content | Should -Match 'New-ESIStreamingZip'
    }

    It 'Build-Release delegates to Build-Package with Release mode' {
        $content = Get-Content $script:BuildRelease -Raw
        $content | Should -Match 'Build-Package\.ps1'
        $content | Should -Match "\['Release'\]"
    }

    It 'Dependency lock describes WSLC artifacts instead of native runtime dependencies' {
        $lock = Get-Content (Join-Path $script:RepoRoot 'manifest\dependencies.lock.json') -Raw | ConvertFrom-Json
        $lock.Dependencies.WSL.ArtifactFilename | Should -Be 'wsl.2.9.3.0.x64.msi'
        $lock.Dependencies.UbuntuRootFS.ArtifactFilename | Should -Be 'ubuntu-enterprisesi-rootfs.tar'
        $lock.Dependencies.InferenceRuntimeImage.ArtifactFilename | Should -Be 'inference-runtime.tar'
        $lock.Dependencies.InferenceRuntimeCudaAmpereImage.ArtifactFilename | Should -Be 'inference-runtime-cuda-ampere.tar'
        $lock.Dependencies.InferenceRuntimeCudaAdaImage.ArtifactFilename | Should -Be 'inference-runtime-cuda-ada.tar'
        $lock.Dependencies.InferenceRuntimeCudaBlackwellImage.ArtifactFilename | Should -Be 'inference-runtime-cuda-blackwell.tar'
        $lock.Dependencies.ApiGatewayImage.ArtifactFilename | Should -Be 'api-gateway.tar'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'InferenceRuntime'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'Python'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'ApiGateway'
        $lock.Dependencies.PSObject.Properties.Name | Should -Not -Contain 'NSSM'
    }

    It 'WSL build dependency has a pinned download URL and SHA256' {
        $lock = Get-Content (Join-Path $script:RepoRoot 'manifest\dependencies.lock.json') -Raw | ConvertFrom-Json
        $lock.Dependencies.WSL.DownloadUrl | Should -Match '^https://'
        $lock.Dependencies.WSL.Sha256 | Should -Match '^[a-f0-9]{64}$'
    }

    It 'Build-Package retrieves missing release dependencies' {
        $content = Get-Content $script:BuildPackage -Raw
        $content | Should -Match 'New-DependencyBundle\.ps1'
        $content | Should -Match 'Missing release artifacts'
    }

    It 'Dependency download retries hash mismatches twice' {
        $content = Get-Content (Join-Path $script:RepoRoot 'packaging\New-DependencyBundle.ps1') -Raw
        $content | Should -Match '\$attempt -le 3'
        $content | Should -Match 'Hash mismatch'
        $content | Should -Match 'after 3 attempts'
    }
}


Describe 'Packaging - Release verification' {
    BeforeEach {
        $fixture = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString()))).FullName
        $vendorRoot = Join-Path $fixture 'vendor'
        $manifestRoot = (New-Item -ItemType Directory -Path (Join-Path $fixture 'manifest')).FullName
        $configRoot = (New-Item -ItemType Directory -Path (Join-Path $fixture 'config')).FullName
        Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'config/api-gateway.shared.yaml') -Destination $configRoot
        $configPath = Join-Path $configRoot 'enterprisesi.package.json'
        $lockPath = Join-Path $manifestRoot 'dependencies.lock.json'
        $lock = Get-Content (Join-Path $script:RepoRoot 'manifest\dependencies.lock.json') -Raw | ConvertFrom-Json
        $config = Get-Content (Join-Path $script:RepoRoot 'config\enterprisesi.package.json') -Raw | ConvertFrom-Json
        $lock.Dependencies.InferenceRuntimeImage.ImageReference = "test-inference-runtime:v1@sha256:$('1' * 64)"
        $lock.Dependencies.ApiGatewayImage.ImageReference = "test-api-gateway:v1@sha256:$('2' * 64)"
        $config.InferenceRuntimeImageReference = $lock.Dependencies.InferenceRuntimeImage.ImageReference
        $lock.Dependencies.InferenceRuntimeCudaAmpereImage.ImageReference = "test-inference-runtime:cuda-ampere@sha256:$('5' * 64)"
        $lock.Dependencies.InferenceRuntimeCudaAdaImage.ImageReference = "test-inference-runtime:cuda-ada@sha256:$('3' * 64)"
        $config.InferenceRuntimeCudaAmpereImageReference = $lock.Dependencies.InferenceRuntimeCudaAmpereImage.ImageReference
        $config.InferenceRuntimeCudaAdaImageReference = $lock.Dependencies.InferenceRuntimeCudaAdaImage.ImageReference
        $lock.Dependencies.InferenceRuntimeCudaBlackwellImage.ImageReference = "test-inference-runtime:cuda-blackwell@sha256:$('4' * 64)"
        $config.InferenceRuntimeCudaBlackwellImageReference = $lock.Dependencies.InferenceRuntimeCudaBlackwellImage.ImageReference
        $config.ApiGatewayImageReference = $lock.Dependencies.ApiGatewayImage.ImageReference
        $config | ConvertTo-Json | Set-Content -LiteralPath $configPath
        foreach ($dependency in $lock.Dependencies.PSObject.Properties.Value) {
            $directory = Join-Path $fixture $dependency.VendorPath
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
            $artifact = Join-Path $directory $dependency.ArtifactFilename
            $dependency.ArtifactFilename | Set-Content -LiteralPath $artifact
            $dependency.Sha256 = (Get-FileHash -LiteralPath $artifact).Hash
        }
        $lock | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $lockPath
        $verifier = Join-Path $script:RepoRoot 'packaging\Verify-DependencyBundle.ps1'
        $verifyArgs = @{ LockFilePath = $lockPath; PackageConfigPath = $configPath; VendorRoot = $vendorRoot }
    }

    It 'rejects incomplete hash metadata before looking for artifacts' {
        $lock.Dependencies.UbuntuRootFS.Sha256 = ''
        $lock | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $lockPath
        $result = & $verifier @verifyArgs -MetadataOnly 2>&1
        $LASTEXITCODE | Should -Be 5
        "$result" | Should -Match 'UbuntuRootFS must have a verified SHA256'
    }

    It 'rejects a mutable image tag' {
        $lock.Dependencies.InferenceRuntimeImage.ImageReference = 'test-inference-runtime:latest'
        $lock | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $lockPath
        $result = & $verifier @verifyArgs -MetadataOnly 2>&1
        $LASTEXITCODE | Should -Be 5
        "$result" | Should -Match 'InferenceRuntimeImage must use the same immutable image digest'
    }

    It 'rejects altered artifact bytes even when the file exists' {
        Set-Content -LiteralPath (Join-Path $fixture $config.InferenceRuntimeImageTarRelativePath) -Value 'unexpected bytes'
        $result = & $verifier @verifyArgs 2>&1
        $LASTEXITCODE | Should -Be 5
        "$result" | Should -Match 'SHA256 mismatch for InferenceRuntimeImage'
    }

    It 'writes only verified vendor artifacts and hashes to the release ZIP' {
        Set-Content -LiteralPath (Join-Path $vendorRoot 'do-not-stage.txt') -Value 'unexpected file'
        $output = Join-Path $fixture 'dist'
        $tempDirectory = New-Item -ItemType Directory -Path (Join-Path $fixture 'temp')
        $originalTemp = $env:TEMP
        try {
            $env:TEMP = Join-Path $tempDirectory.FullName '..'
            & $script:BuildPackage -RepoRoot $fixture -OutputDir $output -Version '1.0.0' -Release
        }
        finally {
            $env:TEMP = $originalTemp
        }
        $LASTEXITCODE | Should -Be 0
        $zipPath = Join-Path $output 'EnterpriseSI-LocalRuntimeGateway-1.0.0-win-x64.zip'
        $zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            @($zip.Entries | Where-Object { $_.FullName -match '^vendor/' }).Count | Should -Be 8
            foreach ($dependency in $lock.Dependencies.PSObject.Properties.Value) {
                $entryPath = "$($dependency.VendorPath)/$($dependency.ArtifactFilename)" -replace '\\', '/'
                $zip.GetEntry($entryPath) | Should -Not -BeNullOrEmpty
            }
            $zip.GetEntry('config/api-gateway.shared.yaml') | Should -Not -BeNullOrEmpty
            @($zip.Entries | Where-Object { $_.FullName -match '^deployments/' }).Count | Should -Be 0
            $manifestEntry = $zip.GetEntry('manifest/hashes.sha256')
            $manifestEntry | Should -Not -BeNullOrEmpty
            $reader = [IO.StreamReader]::new($manifestEntry.Open())
            try {
                $manifest = $reader.ReadToEnd()
        ([regex]::Matches($manifest, '(?m)^[a-f0-9]{64}  \S+')).Count | Should -Be 8
            }
            finally { $reader.Dispose() }
        }
        finally { $zip.Dispose() }
    }
}

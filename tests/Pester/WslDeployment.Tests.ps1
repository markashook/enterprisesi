#Requires -Version 5.1
Describe 'WSL deployment' {
BeforeAll {
    $RepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    . (Join-Path $RepoRoot 'deployments\wsl2\deployment.ps1')

    $tokens = $null
    $parseErrors = $null
    $launcher = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $RepoRoot 'deployments\wslc\start.ps1'), [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count) { throw 'Unable to parse the WSL launcher.' }
    foreach ($name in @('Invoke-Native', 'Set-Wsl2IfNeeded', 'Invoke-UbuntuScript')) {
        $definition = $launcher.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
        }, $true)
        if (-not $definition) { throw "Missing launcher function: $name" }
        Invoke-Expression $definition.Extent.Text
    }

    function wsl.exe {
        $script:WslCalls.Add(@($args))
        if ($args[0] -eq '--list') {
            $global:LASTEXITCODE = $script:WslListExitCode
            return $script:WslListing
        }
        if ($args[0] -eq '--set-version') {
            $global:LASTEXITCODE = $script:WslConvertExitCode
            return
        }
        if ($args[0] -eq '--distribution') {
            $expected = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($script:ExpectedScript))
            $input | & python -c 'import base64, sys; data = sys.stdin.buffer.read(); expected = base64.b64decode(sys.argv[1]); sys.exit(0 if data in (expected + bytes((10,35,13,10)), expected + bytes((10,35,10))) else 17)' $expected
            $global:LASTEXITCODE = if ($script:WslScriptExitCode) { $script:WslScriptExitCode } else { $LASTEXITCODE }
            return
        }
        throw "Unexpected WSL command: $args"
    }

    function Assert-DeploymentFailure {
        param([scriptblock]$Action, [string]$Pattern)
        $failure = $null
        try { & $Action }
        catch { $failure = $_ }
        if (-not $failure -or $failure.Exception.Message -notmatch $Pattern) {
            throw "Expected failure matching '$Pattern'; received '$failure'."
        }
    }
}

Context 'Ubuntu script transport' {
    BeforeEach {
        $script:WslCalls = New-Object 'System.Collections.Generic.List[object]'
        $script:WslScriptExitCode = 0
        $Distribution = 'Ubuntu'
    }

    It 'sends both embedded scripts with LF endings and protects the final command' {
        $calls = $launcher.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.CommandAst] -and
                $node.GetCommandName() -eq 'Invoke-UbuntuScript'
        }, $true)
        if ($calls.Count -ne 2) { throw 'Expected both Ubuntu provisioning scripts.' }
        foreach ($call in $calls) {
            $script:ExpectedScript = $call.CommandElements[1].Value -replace "`r`n", "`n"
            Invoke-UbuntuScript -Script $call.CommandElements[1].Value
        }
    }

    It 'forwards arguments and propagates script failure' {
        $script:ExpectedScript = "printf '%s\n' `"`$1`""
        $script:WslScriptExitCode = 9
        Assert-DeploymentFailure { Invoke-UbuntuScript -Script $script:ExpectedScript -Arguments @('test argument') } 'exit code 9'
        if (($script:WslCalls[0] -join '|') -cne '--distribution|Ubuntu|--user|root|--exec|bash|-s|test argument') {
            throw "Ubuntu script arguments were not forwarded: $($script:WslCalls[0] -join '|')"
        }
    }
}

Context 'WSL distribution version' {
    BeforeEach {
        $script:WslCalls = New-Object 'System.Collections.Generic.List[object]'
        $script:WslListExitCode = 0
        $script:WslConvertExitCode = 0
        $script:WslListing = @('  NAME            STATE           VERSION', '* Ubuntu          Running         2')
    }

    It 'skips conversion when the selected distribution is already WSL 2' {
        Set-Wsl2IfNeeded -Name 'Ubuntu'
        if ($script:WslCalls.Count -ne 1) { throw 'An already converted distribution was converted again.' }
    }

    It 'converts the selected WSL 1 distribution, including names with spaces and regex characters' {
        $script:WslListing = @(
            "  NAME                       STATE           VERSION",
            "* Ubuntu                     Running         2",
            "  Ubuntu (test) 22.04        Stopped         1"
        ) | ForEach-Object { ($_ -split '' | ForEach-Object { "$_`0" }) -join '' }
        Set-Wsl2IfNeeded -Name 'Ubuntu (test) 22.04'
        if ($script:WslCalls.Count -ne 2 -or
            ($script:WslCalls[1] -join '|') -cne '--set-version|Ubuntu (test) 22.04|2') {
            throw 'The selected distribution was not converted.'
        }
    }

    It 'propagates a failed conversion' {
        $script:WslListing = @('  Ubuntu  Stopped  1')
        $script:WslConvertExitCode = 9
        Assert-DeploymentFailure { Set-Wsl2IfNeeded -Name 'Ubuntu' } 'exit code 9'
    }

    It 'fails rather than assuming success when the version cannot be determined' {
        foreach ($listing in @(
            @('  Ubuntu-other  Stopped  2'),
            @('  Ubuntu  Stopped  3'),
            @('  Ubuntu  Stopped  2', '  Ubuntu  Running  2')
        )) {
            $script:WslListing = $listing
            Assert-DeploymentFailure { Set-Wsl2IfNeeded -Name 'Ubuntu' } 'Unable to determine'
        }
        if ($script:WslCalls.Count -ne 3) { throw 'Conversion ran without a known version.' }
        $script:WslListExitCode = 7
        Assert-DeploymentFailure { Set-Wsl2IfNeeded -Name 'Ubuntu' } 'exit code 7'
    }
}

Context 'Resources and environment' {
    It 'budgets no more than 75 percent of engine RAM and respects CPU capacity' {
        foreach ($memory in @(8GB, 16GB, 32GB, 64GB)) {
            foreach ($processors in @(2, 4, 16)) {
                $settings = Get-DeploymentResourceDefaults $memory $processors
                $total = 0
                foreach ($name in @('OLLAMA', 'LITELLM', 'WEBUI', 'POSTGRES', 'REDIS')) {
                    $total += [int]$settings["${name}_MEMORY_LIMIT"].TrimEnd('m')
                    if ([double]$settings["${name}_CPU_LIMIT"] -gt $processors) {
                        throw 'A CPU limit exceeds engine capacity.'
                    }
                }
                if ($total * 1MB -gt $memory * 0.75) { throw 'Memory budget exceeded.' }
                $redis = [int]$settings.REDIS_MEMORY_LIMIT.TrimEnd('m')
                $cache = [int]$settings.REDIS_MAXMEMORY.TrimEnd('m', 'b')
                if ($redis -gt 256 -or $cache -gt $redis / 2) { throw 'Redis budget exceeded.' }
            }
        }
    }

    It 'rejects insufficient engine resources' {
        Assert-DeploymentFailure { Get-DeploymentResourceDefaults 4GB 4 } 'at least 8 GiB'
        Assert-DeploymentFailure { Get-DeploymentResourceDefaults 16GB 1 } 'at least 8 GiB'
    }

    It 'creates random first-run credentials and preserves all existing overrides' {
        $path = Join-Path $TestDrive 'fresh.env'
        $defaults = Get-DeploymentResourceDefaults 16GB 8
        Initialize-DeploymentEnvironment $path $defaults
        $original = [IO.File]::ReadAllText($path)
        if ($original -notmatch 'LITELLM_MASTER_KEY=sk-[a-f0-9]{64}') { throw 'Invalid generated API key.' }
        if ($original -notmatch 'LITELLM_DATABASE_PASSWORD=[a-f0-9]{64}') { throw 'Invalid generated password.' }
        Initialize-DeploymentEnvironment $path (Get-DeploymentResourceDefaults 32GB 16)
        if ([IO.File]::ReadAllText($path) -cne $original) { throw 'Existing values were changed.' }
        $other = Join-Path $TestDrive 'other.env'
        Initialize-DeploymentEnvironment $other $defaults
        if ([IO.File]::ReadAllText($other) -ceq $original) { throw 'Credentials were reused.' }
    }

    It 'rejects empty, placeholder, duplicate and URL-unsafe existing credentials' {
        $path = Join-Path $TestDrive 'invalid.env'
        $defaults = Get-DeploymentResourceDefaults 16GB 8
        foreach ($text in @(
            "LITELLM_MASTER_KEY=`nLITELLM_DATABASE_PASSWORD=",
            "LITELLM_MASTER_KEY=change-me`nLITELLM_DATABASE_PASSWORD=change-me-db",
            "LITELLM_MASTER_KEY=sk-example`nLITELLM_DATABASE_PASSWORD=password-with-@-character",
            "LITELLM_MASTER_KEY=sk-example`nLITELLM_MASTER_KEY=sk-duplicate`nLITELLM_DATABASE_PASSWORD=valid-password-value"
        )) {
            [IO.File]::WriteAllText($path, $text)
            Assert-DeploymentFailure { Initialize-DeploymentEnvironment $path $defaults } 'Set |Duplicate'
            if ([IO.File]::ReadAllText($path) -cne $text) { throw 'Invalid existing credentials were modified.' }
        }
    }
}

Context 'Orchestration without a live engine' {
    BeforeEach {
        $script:Calls = New-Object 'System.Collections.Generic.List[object]'
        $script:ExistingVolumes = @()
        $script:RunningContainers = @()
        $script:RunningProject = @()
        $script:Run = {
            param([string]$Executable, [string[]]$Arguments)
            $script:Calls.Add(@{ Executable = $Executable; Arguments = $Arguments })
            if ($Arguments[0] -eq 'info') { return '17179869184 8' }
            if ($Arguments -contains 'config') {
                return '{"volumes":{"ollama-data":{"name":"enterprisesi_ollama-data"},"open-webui-data":{"name":"enterprisesi_open-webui-data"},"litellm-postgres-data":{"name":"enterprisesi_litellm-postgres-data"}},"services":{"litellm-redis":{"image":"pinned-test-image"}}}'
            }
            if ($Arguments[0] -eq 'volume' -and $Arguments[1] -eq 'ls') { return $script:ExistingVolumes }
            if ($Arguments[0] -eq 'ps' -and $Arguments -contains '--quiet') { return $script:RunningProject }
            if ($Arguments[0] -eq 'ps') { return $script:RunningContainers }
        }
        $directory = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $directory | Out-Null
        $script:Options = @{
            Runtime = 'docker'
            ComposeExecutable = 'docker'
            ComposePrefix = @('compose')
            ComposeFile = Join-Path $directory 'docker-compose.yml'
            EnvFile = Join-Path $directory '.env'
            ProjectName = 'enterprisesi'
            Run = $script:Run
            ConvertPath = { param($Path) $Path }
        }
    }

    It 'stops inference writers before provisioning and waits for health' {
        Invoke-ContainerDeployment @script:Options
        $operations = @($script:Calls | Where-Object { $_.Arguments -contains 'stop' -or $_.Arguments -contains 'up' })
        if ($operations.Count -ne 2 -or $operations[0].Arguments -notcontains 'stop') { throw 'Writers were not stopped first.' }
        if ($operations[1].Arguments -notcontains '--wait') { throw 'Startup does not wait for health.' }
    }

    It 'does not start or stop services in configuration-only mode' {
        Invoke-ContainerDeployment @script:Options -SkipCompose
        if (@($script:Calls | Where-Object { $_.Arguments -contains 'up' -or $_.Arguments -contains 'stop' }).Count) {
            throw 'Configuration-only mode changed services.'
        }
    }

    It 'selects the Podman CDI override' {
        $script:Options.Runtime = 'podman'
        Invoke-ContainerDeployment @script:Options -SkipCompose
        $configCall = $script:Calls | Where-Object { $_.Arguments -contains 'config' }
        if (-not ($configCall.Arguments -match 'docker-compose.podman.yml$')) { throw 'Podman override missing.' }
    }

    It 'refuses to silently select a new database volume' {
        $script:ExistingVolumes = @('wsl2_litellm-postgres-data')
        Initialize-DeploymentEnvironment $script:Options.EnvFile (Get-DeploymentResourceDefaults 16GB 8)
        Assert-DeploymentFailure { Invoke-ContainerDeployment @script:Options } 'ProjectName wsl2'
    }

    It 'never creates replacement credentials for an existing database' {
        $script:ExistingVolumes = @('enterprisesi_litellm-postgres-data')
        Assert-DeploymentFailure { Invoke-ContainerDeployment @script:Options } 'matching credentials'
        if (Test-Path -LiteralPath $script:Options.EnvFile) { throw 'Replacement credentials were generated.' }
    }

    It 'requires explicit migration and refuses live writers' {
        $source = Join-Path (Split-Path $script:Options.ComposeFile) 'data\ollama'
        New-Item -ItemType Directory -Path $source -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $source 'test-model') -Value 'model'
        Assert-DeploymentFailure { Invoke-ContainerDeployment @script:Options } 'MigrateLegacyData'
        $script:RunningContainers = @('enterprisesi-ollama')
        Assert-DeploymentFailure { Invoke-ContainerDeployment @script:Options -MigrateLegacyData } 'writers'
    }

    It 'migrates read-only sources without networking or deleting the source' {
        $source = Join-Path (Split-Path $script:Options.ComposeFile) 'data\ollama'
        New-Item -ItemType Directory -Path $source -Force | Out-Null
        $model = Join-Path $source 'test-model'
        Set-Content -LiteralPath $model -Value 'model'
        Invoke-ContainerDeployment @script:Options -MigrateLegacyData
        $copy = $script:Calls | Where-Object { $_.Arguments[0] -eq 'run' }
        if (-not ($copy.Arguments -contains 'none') -or -not ($copy.Arguments -match 'target=/source,readonly$')) {
            throw 'Migration did not isolate the copy.'
        }
        if (-not (Test-Path -LiteralPath $model)) { throw 'Migration removed the source.' }
    }

    It 'does not start services when the engine reports an error' {
        $script:Options.Run = { throw 'engine unavailable' }
        Assert-DeploymentFailure { Invoke-ContainerDeployment @script:Options } 'engine unavailable'
        if (Test-Path -LiteralPath $script:Options.EnvFile) { throw 'Configuration was created after an engine failure.' }
    }
}
}

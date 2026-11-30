#Requires -Version 5.1
Set-StrictMode -Version Latest

function Get-DeploymentResourceDefaults {
    param([long]$MemoryBytes, [int]$ProcessorCount)
    if ($MemoryBytes -lt 8GB -or $ProcessorCount -lt 2) {
        throw 'The container engine needs at least 8 GiB RAM and 2 CPUs. Increase the WSL VM allocation and rerun.'
    }
    $budget = [math]::Floor(($MemoryBytes / 1MB) * 0.75)
    $redisMemory = [math]::Min(256, [math]::Floor($budget * 0.03))
    return [ordered]@{
        OLLAMA_MEMORY_LIMIT = "$([math]::Floor($budget * 0.60))m"
        OLLAMA_CPU_LIMIT = [string][math]::Max(1, [math]::Min(8, $ProcessorCount - 2))
        LITELLM_MEMORY_LIMIT = "$([math]::Floor($budget * 0.15))m"
        LITELLM_CPU_LIMIT = [string][math]::Min(2, $ProcessorCount)
        WEBUI_MEMORY_LIMIT = "$([math]::Floor($budget * 0.12))m"
        WEBUI_CPU_LIMIT = [string][math]::Min(2, $ProcessorCount)
        POSTGRES_MEMORY_LIMIT = "$([math]::Floor($budget * 0.10))m"
        POSTGRES_CPU_LIMIT = '1'
        REDIS_MEMORY_LIMIT = "${redisMemory}m"
        REDIS_CPU_LIMIT = '0.5'
        REDIS_MAXMEMORY = "$([math]::Floor($redisMemory / 2))mb"
        INIT_MEMORY_LIMIT = '1024m'
        INIT_CPU_LIMIT = [string][math]::Min(2, $ProcessorCount)
    }
}

function New-DeploymentSecret {
    $bytes = New-Object byte[] 32
    $generator = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generator.GetBytes($bytes) }
    finally { $generator.Dispose() }
    return ([BitConverter]::ToString($bytes)).Replace('-', '').ToLowerInvariant()
}

function Initialize-DeploymentEnvironment {
    param([string]$Path, [System.Collections.IDictionary]$ResourceDefaults)
    $exists = Test-Path -LiteralPath $Path -PathType Leaf
    if ($exists) {
        $text = [IO.File]::ReadAllText($Path)
    } else {
        $text = "LITELLM_MASTER_KEY=sk-$(New-DeploymentSecret)`nLITELLM_DATABASE_PASSWORD=$(New-DeploymentSecret)`n"
        $text += "OLLAMA_MODELS_TO_PULL=granite3.1-dense:8b-instruct-q4_K_M`n"
    }
    $values = @{}
    foreach ($line in ($text -split '\r?\n')) {
        if ($line -match '^\s*([A-Z][A-Z0-9_]*)=(.*)$') {
            if ($values.ContainsKey($Matches[1])) { throw "Duplicate environment setting: $($Matches[1])." }
            $values[$Matches[1]] = $Matches[2].Trim().Trim('"').Trim("'")
        }
    }
    if (-not $values.ContainsKey('LITELLM_MASTER_KEY') -or $values.LITELLM_MASTER_KEY -notmatch '^sk-.+') {
        throw 'Set a unique LITELLM_MASTER_KEY starting with sk- in the environment file. Existing credentials are never rotated automatically.'
    }
    if (-not $values.ContainsKey('LITELLM_DATABASE_PASSWORD') -or
        $values.LITELLM_DATABASE_PASSWORD -notmatch '^[a-zA-Z0-9._~-]{16,}$' -or
        $values.LITELLM_DATABASE_PASSWORD -match '^change-me') {
        throw 'Set LITELLM_DATABASE_PASSWORD to at least 16 URL-safe characters (letters, digits, . _ ~ -). For an existing database, rotate its password in PostgreSQL as well.'
    }
    if (-not $text.EndsWith("`n")) { $text += "`n" }
    foreach ($entry in $ResourceDefaults.GetEnumerator()) {
        if (-not $values.ContainsKey($entry.Key)) { $text += "$($entry.Key)=$($entry.Value)`n" }
    }
    if (-not $exists -or $text -cne [IO.File]::ReadAllText($Path)) {
        [IO.File]::WriteAllText($Path, $text, (New-Object Text.UTF8Encoding($false)))
    }
    Write-Host "Environment ready: $Path. Existing overrides preserved; protect this file because it contains credentials."
}

function Invoke-ContainerDeployment {
    param(
        [string]$Runtime,
        [string]$ComposeExecutable,
        [string[]]$ComposePrefix,
        [string]$ComposeFile,
        [string]$EnvFile,
        [string]$ProjectName,
        [scriptblock]$Run,
        [scriptblock]$ConvertPath,
        [switch]$MigrateLegacyData,
        [switch]$SkipCompose
    )
    $format = if ($Runtime -eq 'podman') { '{{.Host.MemTotal}} {{.Host.CPUs}}' } else { '{{.MemTotal}} {{.NCPU}}' }
    $resources = ((& $Run -Executable $Runtime -Arguments @('info', '--format', $format)) -join '').Trim()
    if ($resources -notmatch '^(\d+)\s+(\d+)$') { throw 'Cannot determine container engine RAM and CPU resources.' }
    $defaults = Get-DeploymentResourceDefaults -MemoryBytes ([long]$Matches[1]) -ProcessorCount ([int]$Matches[2])
    $volumes = @(& $Run -Executable $Runtime -Arguments @('volume', 'ls', '--format', '{{.Name}}'))
    $knownDatabases = @("${ProjectName}_litellm-postgres-data", 'wsl2_litellm-postgres-data', 'enterprisesi_litellm-postgres-data')
    if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf) -and
        @($volumes | Where-Object { $_ -in $knownDatabases }).Count -gt 0) {
        throw 'An existing database volume was found but the environment file is missing. Restore its matching credentials before rerunning; no replacement credentials were generated.'
    }
    Initialize-DeploymentEnvironment -Path $EnvFile -ResourceDefaults $defaults

    $composeArgs = @($ComposePrefix) + @('--project-name', $ProjectName, '--file', (& $ConvertPath $ComposeFile))
    if ($Runtime -eq 'podman') {
        $override = Join-Path (Split-Path $ComposeFile) 'docker-compose.podman.yml'
        $composeArgs += @('--file', (& $ConvertPath $override))
    }
    $composeArgs += @('--env-file', (& $ConvertPath $EnvFile))
    $configuration = (& $Run -Executable $ComposeExecutable -Arguments ($composeArgs + @('config', '--format', 'json'))) -join "`n"
    $config = ConvertFrom-Json -InputObject $configuration

    $databaseVolume = $config.volumes.'litellm-postgres-data'.name
    foreach ($previousProject in @('wsl2', 'enterprisesi')) {
        $previousVolume = "${previousProject}_litellm-postgres-data"
        if ($previousVolume -ne $databaseVolume -and $previousVolume -in $volumes -and $databaseVolume -notin $volumes) {
            throw "Existing database volume $previousVolume found. Rerun with -ProjectName $previousProject to preserve it, or explicitly migrate the database first."
        }
    }

    $legacyRoot = Join-Path (Split-Path $ComposeFile) 'data'
    $sources = @()
    foreach ($item in @(@{ Directory = 'ollama'; Volume = 'ollama-data' }, @{ Directory = 'open-webui'; Volume = 'open-webui-data' })) {
        $source = Join-Path $legacyRoot $item.Directory
        if ((Test-Path -LiteralPath $source -PathType Container) -and
            @(Get-ChildItem -LiteralPath $source -Force | Select-Object -First 1).Count -gt 0) {
            $sources += @{ Path = $source; Volume = $config.volumes.($item.Volume).name }
        }
    }
    if ($sources.Count -gt 0 -and -not $MigrateLegacyData) {
        # A completed migration may leave backups in place. Never assume they were copied.
        $marker = Join-Path (Split-Path $EnvFile) ".$ProjectName-volumes-migrated"
        $missingVolume = @($sources | Where-Object { $_.Volume -notin $volumes }).Count -gt 0
        if ($missingVolume -or -not (Test-Path -LiteralPath $marker -PathType Leaf)) {
            throw 'Legacy model/WebUI data found. Stop the old stack and rerun with -MigrateLegacyData. See the WSL2 README; no data has been deleted.'
        }
    }
    if ($MigrateLegacyData) {
        if ($SkipCompose) { throw '-MigrateLegacyData cannot be combined with -SkipCompose.' }
        $running = @(& $Run -Executable $Runtime -Arguments @('ps', '--format', '{{.Names}}'))
        $projectRunning = @(& $Run -Executable $Runtime -Arguments @('ps', '--filter', "label=com.docker.compose.project=$ProjectName", '--quiet'))
        if ($projectRunning.Count -gt 0 -or @($running | Where-Object { $_ -match '^enterprisesi-(ollama|open-webui|litellm|litellm-db|litellm-redis)$' }).Count -gt 0) {
            throw 'Stop the old and new EnterpriseSI stacks before migrating. Migration requires all writers to be stopped.'
        }
        foreach ($source in $sources) {
            $null = & $Run -Executable $Runtime -Arguments @('volume', 'create', $source.Volume)
            $sourcePath = & $ConvertPath $source.Path
            if ($sourcePath.Contains(',')) { throw 'Migration source paths containing commas are unsupported by --mount.' }
            $migrationScript = & $ConvertPath (Join-Path $PSScriptRoot 'migrate-data.sh')
            if ($migrationScript.Contains(',')) { throw 'Migration script paths containing commas are unsupported by --mount.' }
            & $Run -Executable $Runtime -Arguments @('run', '--rm', '--network', 'none', '--entrypoint', '/bin/sh',
                '--mount', "type=bind,source=$sourcePath,target=/source,readonly",
                '--mount', "type=volume,source=$($source.Volume),target=/target",
                '--mount', "type=bind,source=$migrationScript,target=/migration.sh,readonly",
                $config.services.'litellm-redis'.image, '/migration.sh', $sourcePath) | Out-Host
        }
        $marker = Join-Path (Split-Path $EnvFile) ".$ProjectName-volumes-migrated"
        [IO.File]::WriteAllText($marker, 'Legacy data copied; source directories retained.')
    }
    if ($SkipCompose) {
        Write-Host 'Environment and Compose configuration validated; no services started.'
        return
    }
    # Provisioning uses the same model volume; stop inference writers before restarting it.
    & $Run -Executable $ComposeExecutable -Arguments ($composeArgs + @('stop', 'open-webui', 'litellm', 'ollama', 'model-init')) | Out-Host
    & $Run -Executable $ComposeExecutable -Arguments ($composeArgs + @('up', '--detach', '--wait', '--wait-timeout', '1800')) | Out-Host
    & $Run -Executable $ComposeExecutable -Arguments ($composeArgs + @('ps')) | Out-Host
    Write-Host 'Open WebUI: http://127.0.0.1:3000'
    Write-Host 'LiteLLM API: http://127.0.0.1:4000/v1'
}

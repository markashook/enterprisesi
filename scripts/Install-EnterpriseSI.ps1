#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigPath,

    [Parameter()]
    [Security.SecureString]$ServiceAccountPassword,

    [Parameter()]
    [Security.SecureString]$LiteLLMApiKey
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:ScriptName = [System.IO.Path]::GetFileName($PSCommandPath)
$script:LogPath = $null
$script:ExitCodes = [ordered]@{
    Success              = 0
    Failure              = 1
    InvalidArguments     = 2
    NotElevated          = 3
    UnsupportedOS        = 4
    DependencyFailed     = 5
    ServiceAccountFailed = 6
    AclFailed            = 7
    ServiceFailed        = 8
    FirewallFailed       = 9
    ValidationFailed     = 10
    LiteLLMAuthFailed    = 11
    EndpointBindingFailed= 12
    UninstallPartial     = 13
}

function Import-ESIModules {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Name
    )

    foreach ($moduleName in $Name) {
        $modulePath = Join-Path -Path $PSScriptRoot -ChildPath (Join-Path -Path 'modules' -ChildPath ($moduleName + '.psm1'))
        if (Test-Path -LiteralPath $modulePath) {
            Import-Module -Name $modulePath -Force -ErrorAction Stop
        }
        else {
            Write-Verbose ('Module not found at expected path: {0}' -f $modulePath)
        }
    }
}

function Initialize-ESILogging {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$LogPath
    )

    $logDirectory = Split-Path -Path $LogPath -Parent
    if (-not (Test-Path -LiteralPath $logDirectory)) {
        New-Item -Path $logDirectory -ItemType Directory -Force | Out-Null
    }

    if (-not (Test-Path -LiteralPath $LogPath)) {
        New-Item -Path $LogPath -ItemType File -Force | Out-Null
    }

    $script:LogPath = $LogPath
}

function Write-ESIScriptLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter()]
        [ValidateSet('DEBUG', 'INFO', 'WARN', 'ERROR')]
        [string]$Level = 'INFO',

        [Parameter()]
        [hashtable]$Data
    )

    $writer = Get-Command -Name Write-ESILog -ErrorAction SilentlyContinue
    if ($writer) {
        $parameters = @{}
        if ($writer.Parameters.ContainsKey('Severity')) {
            $parameters['Severity'] = $Level
        }
        elseif ($writer.Parameters.ContainsKey('Level')) {
            $parameters['Level'] = $Level
        }
        if ($writer.Parameters.ContainsKey('Message')) { $parameters['Message'] = $Message }
        elseif ($writer.Parameters.ContainsKey('Text')) { $parameters['Text'] = $Message }
        if ($writer.Parameters.ContainsKey('Component')) { $parameters['Component'] = $script:ScriptName }
        if ($writer.Parameters.ContainsKey('Path') -and $script:LogPath) { $parameters['Path'] = $script:LogPath }
        if ($writer.Parameters.ContainsKey('LogPath') -and $script:LogPath) { $parameters['LogPath'] = $script:LogPath }
        if ($writer.Parameters.ContainsKey('Data') -and $Data) { $parameters['Data'] = $Data }
        if ($writer.Parameters.ContainsKey('Metadata') -and $Data) { $parameters['Metadata'] = $Data }

        try {
            & $writer @parameters
            return
        }
        catch {
            Write-Verbose ('Write-ESILog failed, using local fallback. {0}' -f $_.Exception.Message)
        }
    }

    $entry = [ordered]@{
        Timestamp = (Get-Date).ToString('o')
        Level     = $Level
        Component = $script:ScriptName
        Message   = $Message
        Data      = $Data
    }

    if ($script:LogPath) {
        Add-Content -Path $script:LogPath -Value ($entry | ConvertTo-Json -Depth 8 -Compress)
    }

    switch ($Level) {
        'ERROR' { Write-Verbose $Message }
        'WARN'  { Write-Verbose $Message }
        default { Write-Verbose $Message }
    }
}

function Exit-ESIScript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [int]$Code,

        [Parameter()]
        [string]$Message,

        [Parameter()]
        [ValidateSet('INFO', 'WARN', 'ERROR')]
        [string]$Level = 'INFO'
    )

    if ($Message) {
        Write-ESIScriptLog -Message $Message -Level $Level
    }

    exit $Code
}

function Install-ESIOfflineWsl {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][psobject]$Config,
        [Parameter(Mandatory = $true)][string]$PackageRoot
    )

    $wslcPath = 'C:\Program Files\WSL\wslc.exe'
    if (-not (Test-Path -LiteralPath $wslcPath -PathType Leaf)) {
        $msi = Join-Path $PackageRoot $Config.WslInstallerRelativePath
        $lock = Get-Content -LiteralPath (Join-Path $PackageRoot 'manifest\dependencies.lock.json') -Raw | ConvertFrom-Json
        $expectedHash = $lock.Dependencies.WSL.Sha256
        if ($expectedHash -notmatch '^[a-f0-9]{64}$' -or
            (Get-FileHash -LiteralPath $msi -Algorithm SHA256).Hash -ne $expectedHash) {
            throw 'The bundled WSL MSI does not match its release SHA256.'
        }

        $result = Start-Process -FilePath 'msiexec.exe' -ArgumentList @('/i', ('"{0}"' -f $msi), '/quiet', '/norestart') -Wait -PassThru -WindowStyle Hidden
        if ($result.ExitCode -in @(1641, 3010)) { return 3010 }
        if ($result.ExitCode -ne 0) { throw "Offline WSL MSI failed with exit code $($result.ExitCode)." }
    }

    $feature = Get-WindowsOptionalFeature -Online -FeatureName 'VirtualMachinePlatform'
    if ($feature.State -eq 'EnablePending') { return 3010 }
    if ($feature.State -ne 'Enabled') {
        $feature = Enable-WindowsOptionalFeature -Online -FeatureName 'VirtualMachinePlatform' -All -NoRestart -LimitAccess
        if ($feature.RestartNeeded) { return 3010 }
        if ((Get-WindowsOptionalFeature -Online -FeatureName 'VirtualMachinePlatform').State -ne 'Enabled') {
            throw 'Virtual Machine Platform is unavailable. Provide the required Windows feature content locally.'
        }
    }
    if (-not (Test-Path -LiteralPath $wslcPath -PathType Leaf)) {
        throw 'The supplied WSL installation did not provide wslc.exe.'
    }
    return 0
}

function Test-ESIIsAdministrator {
    [CmdletBinding()]
    param()

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-ESIElevation {
    [CmdletBinding()]
    param()

    if (-not (Test-ESIIsAdministrator)) {
        Exit-ESIScript -Code $script:ExitCodes.NotElevated -Message 'Script must be run with administrative privileges.' -Level 'ERROR'
    }
}

function Test-ESIWindowsSupported {
    [CmdletBinding()]
    param()

    if ($env:OS -ne 'Windows_NT') {
        return $false
    }

    $minimum = [version]'10.0.17763'
    $current = [Environment]::OSVersion.Version
    return ($current -ge $minimum)
}

function Get-ESIPackageRoot {
    [CmdletBinding()]
    param()

    return (Split-Path -Path $PSScriptRoot -Parent)
}

function Get-ESIPackageVersion {
    [CmdletBinding()]
    param()

    $versionPath = Join-Path -Path (Get-ESIPackageRoot) -ChildPath 'VERSION'
    if (Test-Path -LiteralPath $versionPath) {
        return (Get-Content -Path $versionPath -ErrorAction Stop | Select-Object -First 1).Trim()
    }

    return '0.0.0'
}

function Get-ESIDefaultConfigPath {
    [CmdletBinding()]
    param()

    $programDataPath = 'C:\ProgramData\EnterpriseSI\Config\enterprisesi.package.json'
    if (Test-Path -LiteralPath $programDataPath) {
        return $programDataPath
    }

    return (Join-Path -Path (Get-ESIPackageRoot) -ChildPath 'config\enterprisesi.package.json')
}

function Read-ESIConfigFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath,

        [Parameter()]
        [switch]$SkipRuntimeChecks
    )

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        throw 'Configuration file not found.'
    }

    $raw = Get-Content -Path $ConfigPath -Raw -ErrorAction Stop
    $configObject = $raw | ConvertFrom-Json -ErrorAction Stop

    $defaults = [ordered]@{
        PackageShortName                = 'EnterpriseSI'
        InstallRoot                     = 'C:\Program Files\EnterpriseSI'
        ProgramDataRoot                 = 'C:\ProgramData\EnterpriseSI'
        ServiceAccountName              = 'svc_EnterpriseSI'
        RuntimeServiceName              = 'EnterpriseSI-Manager'
        RuntimePipeName                 = 'EnterpriseSI-Manager'
        RuntimeHTTPPort                 = 4100
        WslDistroName                   = 'EnterpriseSI'
        WSLCNetworkName                 = 'EnterpriseSI'
        RuntimeAuthorizedGroup          = 'EnterpriseSI-Manager-Users'
        OllamaServiceName               = 'EnterpriseSI-Ollama'
        LiteLLMServiceName              = 'EnterpriseSI-LiteLLM'
        RegistryKey                     = 'HKLM:\Software\EnterpriseSI\LocalRuntimeGateway'
        FirewallRulePrefix              = 'EnterpriseSI-'
        RequireLiteLLMApiKey            = $true
        OllamaEndpoint                  = 'http://EnterpriseSI-Ollama:11434'
        LiteLLMEndpoint                 = 'http://127.0.0.1:4000'
        RuntimeModelPullsEnabled        = $false
    }

    foreach ($key in $defaults.Keys) {
        if (-not ($configObject.PSObject.Properties.Name -contains $key) -or $null -eq $configObject.$key -or ($configObject.$key -is [string] -and [string]::IsNullOrWhiteSpace($configObject.$key))) {
            $configObject | Add-Member -MemberType NoteProperty -Name $key -Value $defaults[$key] -Force
        }
    }

    $requiredProperties = 'InstallRoot', 'ProgramDataRoot', 'ServiceAccountName', 'RuntimeServiceName', 'RuntimePipeName', 'WslDistroName', 'WSLCNetworkName', 'RuntimeAuthorizedGroup', 'OllamaServiceName', 'LiteLLMServiceName', 'OllamaEndpoint', 'LiteLLMEndpoint'
    foreach ($requiredProperty in $requiredProperties) {
        if ([string]::IsNullOrWhiteSpace([string]$configObject.$requiredProperty)) {
            throw ('Configuration property is required: {0}' -f $requiredProperty)
        }
    }

    [void][Uri]$configObject.OllamaEndpoint
    [void][Uri]$configObject.LiteLLMEndpoint

    if (-not $SkipRuntimeChecks -and $configObject.RuntimeModelPullsEnabled -ne $false) {
        throw 'RuntimeModelPullsEnabled must be false. Deliver approved models offline.'
    }

    return $configObject
}

function Ensure-ESIDirectory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Test-ESIDirectoryHasPayload {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }

    $items = Get-ChildItem -Path $Path -Force -Recurse -ErrorAction SilentlyContinue | Where-Object {
        -not $_.PSIsContainer -and $_.Name -ne '.gitkeep'
    }

    return [bool]($items | Select-Object -First 1)
}

function Copy-ESIVendorPayload {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Source,

        [Parameter(Mandatory = $true)]
        [string]$Destination
    )

    if (-not (Test-ESIDirectoryHasPayload -Path $Source)) {
        Write-ESIScriptLog -Message ('Skipping empty vendor directory: {0}' -f $Source) -Level 'INFO'
        return
    }

    Ensure-ESIDirectory -Path $Destination
    Copy-Item -Path (Join-Path -Path $Source -ChildPath '*') -Destination $Destination -Recurse -Force
}

function Test-ESIPackageIntegrity {
    [CmdletBinding()]
    param()

    $manifestPath = Join-Path -Path (Get-ESIPackageRoot) -ChildPath 'manifest\hashes.sha256'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        Write-ESIScriptLog -Message 'hashes.sha256 not found; skipping package integrity verification.' -Level 'WARN'
        return $true
    }

    $lines = Get-Content -Path $manifestPath -ErrorAction Stop | Where-Object {
        -not [string]::IsNullOrWhiteSpace($_) -and -not $_.TrimStart().StartsWith('#')
    }

    if (-not $lines) {
        Write-ESIScriptLog -Message 'hashes.sha256 is empty; skipping package integrity verification.' -Level 'WARN'
        return $true
    }

    $packageRoot = Get-ESIPackageRoot
    foreach ($artifactProperty in @('WslInstallerRelativePath', 'UbuntuRootfsRelativePath', 'OllamaImageTarRelativePath', 'LiteLLMImageTarRelativePath')) {
        $relativePath = [string]$config.$artifactProperty
        $artifactPath = Join-Path -Path $packageRoot -ChildPath $relativePath
        if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
            Exit-ESIScript -Code $script:ExitCodes.DependencyFailed -Message ('Required pinned offline artifact is missing: {0}' -f $artifactProperty) -Level 'ERROR'
        }
    }
    $validatedAny = $false
    foreach ($line in $lines) {
        if ($line -match 'PLACEHOLDER') {
            continue
        }

        $parts = $line -split '\s{2,}', 2
        if ($parts.Count -lt 2) {
            continue
        }

        $expectedHash = $parts[0].Trim().ToUpperInvariant()
        $relativeName = $parts[1].Trim()
        $matches = Get-ChildItem -Path $packageRoot -Recurse -File -Filter $relativeName -ErrorAction SilentlyContinue
        if (-not $matches) {
            Write-ESIScriptLog -Message ('Hash entry file not present in expanded package payload: {0}' -f $relativeName) -Level 'WARN'
            continue
        }

        foreach ($match in $matches) {
            $validatedAny = $true
            $actualHash = (Get-FileHash -Path $match.FullName -Algorithm SHA256).Hash.ToUpperInvariant()
            if ($actualHash -ne $expectedHash) {
                Write-ESIScriptLog -Message ('Hash mismatch for {0}' -f $match.FullName) -Level 'ERROR'
                return $false
            }
        }
    }

    if (-not $validatedAny) {
        Write-ESIScriptLog -Message 'No concrete hash entries were validated; continuing with warning.' -Level 'WARN'
    }
    else {
        Write-ESIScriptLog -Message 'Package integrity verification completed.' -Level 'INFO'
    }

    return $true
}

function Get-ESIPlainTextFromSecureString {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [Security.SecureString]$SecureString
    )

    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureString)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    }
    finally {
        if ($bstr -ne [IntPtr]::Zero) {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }
    }
}

function Invoke-ESIExternalCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter()]
        [string[]]$ArgumentList,

        [Parameter()]
        [switch]$AllowFailure
    )

    $output = & $FilePath @ArgumentList 2>&1
    $exitCode = $LASTEXITCODE
    if (-not $AllowFailure -and $exitCode -ne 0) {
        $message = if ($output) { ($output | Out-String).Trim() } else { 'Command failed.' }
        throw ('{0} exited with code {1}: {2}' -f $FilePath, $exitCode, $message)
    }

    return ,$output
}

function Get-ESILocalAccountName {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return ('{0}\{1}' -f $env:COMPUTERNAME, $Name)
}

function Test-ESILocalUserExists {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $getLocalUser = Get-Command -Name Get-LocalUser -ErrorAction SilentlyContinue
    if ($getLocalUser) {
        return [bool](Get-LocalUser -Name $Name -ErrorAction SilentlyContinue)
    }

    try {
        $null = [ADSI]('WinNT://{0}/{1},user' -f $env:COMPUTERNAME, $Name)
        return $true
    }
    catch {
        return $false
    }
}

function Grant-ESILogOnAsServiceRight {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$AccountName,

        [Parameter(Mandatory = $true)]
        [string]$ProgramDataRoot
    )

    $statePath = Join-Path -Path $ProgramDataRoot -ChildPath 'State\SecEdit'
    Ensure-ESIDirectory -Path $statePath

    $exportPath = Join-Path -Path $statePath -ChildPath 'user-rights-export.inf'
    $importPath = Join-Path -Path $statePath -ChildPath 'user-rights-import.inf'
    $databasePath = Join-Path -Path $statePath -ChildPath 'user-rights.sdb'

    Invoke-ESIExternalCommand -FilePath 'secedit.exe' -ArgumentList @('/export', '/cfg', $exportPath, '/areas', 'USER_RIGHTS') | Out-Null

    $sid = ([System.Security.Principal.NTAccount]$AccountName).Translate([System.Security.Principal.SecurityIdentifier]).Value
    $sidEntry = '*' + $sid
    $content = Get-Content -Path $exportPath -ErrorAction Stop
    $updated = $false
    $outputLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in $content) {
        if ($line -match '^SeServiceLogonRight\s*=') {
            $existing = @()
            $parts = ($line -split '=', 2)[1].Trim()
            if (-not [string]::IsNullOrWhiteSpace($parts)) {
                $existing = $parts -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }
            }
            if ($existing -notcontains $sidEntry) {
                $existing += $sidEntry
            }
            $outputLines.Add('SeServiceLogonRight = ' + ($existing -join ','))
            $updated = $true
        }
        else {
            $outputLines.Add($line)
        }
    }

    if (-not $updated) {
        $outputLines.Add('SeServiceLogonRight = ' + $sidEntry)
    }

    Set-Content -Path $importPath -Value $outputLines -Encoding Unicode
    Invoke-ESIExternalCommand -FilePath 'secedit.exe' -ArgumentList @('/configure', '/db', $databasePath, '/cfg', $importPath, '/areas', 'USER_RIGHTS') | Out-Null
}

function Ensure-ESIServiceAccount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter()]
        [Security.SecureString]$Password,

        [Parameter(Mandatory = $true)]
        [string]$ProgramDataRoot,

        [Parameter()]
        [switch]$RepairOnly
    )

    $exists = Test-ESILocalUserExists -Name $Name
    $plainPassword = $null
    if ($Password) {
        $plainPassword = Get-ESIPlainTextFromSecureString -SecureString $Password
    }

    try {
        if (-not $exists) {
            if ($RepairOnly) {
                throw 'Service account is missing.'
            }
            if (-not $Password) {
                throw 'Service account password is required to create a new account.'
            }

            $newLocalUser = Get-Command -Name New-LocalUser -ErrorAction SilentlyContinue
            if ($newLocalUser) {
                New-LocalUser -Name $Name -Password $Password -AccountNeverExpires -PasswordNeverExpires -UserMayNotChangePassword -Description 'EnterpriseSI service account' | Out-Null
            }
            else {
                Invoke-ESIExternalCommand -FilePath 'net.exe' -ArgumentList @('user', $Name, $plainPassword, '/add', '/expires:never', '/passwordchg:no') | Out-Null
            }
        }
        elseif ($Password) {
            $setLocalUser = Get-Command -Name Set-LocalUser -ErrorAction SilentlyContinue
            if ($setLocalUser) {
                Set-LocalUser -Name $Name -Password $Password | Out-Null
            }
        }

        $enableLocalUser = Get-Command -Name Enable-LocalUser -ErrorAction SilentlyContinue
        if ($enableLocalUser) {
            Enable-LocalUser -Name $Name -ErrorAction SilentlyContinue
        }
        else {
            Invoke-ESIExternalCommand -FilePath 'net.exe' -ArgumentList @('user', $Name, '/active:yes') -AllowFailure | Out-Null
        }

        Grant-ESILogOnAsServiceRight -AccountName (Get-ESILocalAccountName -Name $Name) -ProgramDataRoot $ProgramDataRoot
    }
    finally {
        $plainPassword = $null
    }
}

function Disable-ESIServiceAccount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    if (-not (Test-ESILocalUserExists -Name $Name)) {
        return
    }

    $disableLocalUser = Get-Command -Name Disable-LocalUser -ErrorAction SilentlyContinue
    if ($disableLocalUser) {
        Disable-LocalUser -Name $Name -ErrorAction SilentlyContinue
    }
    else {
        Invoke-ESIExternalCommand -FilePath 'net.exe' -ArgumentList @('user', $Name, '/active:no') -AllowFailure | Out-Null
    }
}

function Remove-ESIServiceAccountInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    if (-not (Test-ESILocalUserExists -Name $Name)) {
        return
    }

    $removeLocalUser = Get-Command -Name Remove-LocalUser -ErrorAction SilentlyContinue
    if ($removeLocalUser) {
        Remove-LocalUser -Name $Name -ErrorAction Stop
    }
    else {
        Invoke-ESIExternalCommand -FilePath 'net.exe' -ArgumentList @('user', $Name, '/delete') | Out-Null
    }
}

function Set-ESIAcls {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    $serviceAccount = Get-ESILocalAccountName -Name $Config.ServiceAccountName
    $grantSpecs = @(
        @{ Path = $Config.InstallRoot; Args = @('/inheritance:e', '/grant:r', 'Administrators:(OI)(CI)(F)', 'SYSTEM:(OI)(CI)(F)', ('{0}:(OI)(CI)(RX)' -f $serviceAccount)) },
        @{ Path = $Config.ProgramDataRoot; Args = @('/inheritance:e', '/grant:r', 'Administrators:(OI)(CI)(F)', 'SYSTEM:(OI)(CI)(F)', ('{0}:(OI)(CI)(RX)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Config'); Args = @('/grant:r', ('{0}:(OI)(CI)(R)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Secrets'); Args = @('/grant:r', ('{0}:(OI)(CI)(R)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Models'); Args = @('/grant:r', ('{0}:(OI)(CI)(RX)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Logs'); Args = @('/grant:r', ('{0}:(OI)(CI)(M)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'LiteLLM'); Args = @('/grant:r', ('{0}:(OI)(CI)(M)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Ollama'); Args = @('/grant:r', ('{0}:(OI)(CI)(M)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'State'); Args = @('/grant:r', ('{0}:(OI)(CI)(M)' -f $serviceAccount)) },
        @{ Path = (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Validation'); Args = @('/grant:r', ('{0}:(OI)(CI)(M)' -f $serviceAccount)) }
    )

    foreach ($grantSpec in $grantSpecs) {
        if (Test-Path -LiteralPath $grantSpec.Path) {
            $icaclsArguments = (@($grantSpec.Path) + @($grantSpec.Args))
            Invoke-ESIExternalCommand -FilePath 'icacls.exe' -ArgumentList $icaclsArguments | Out-Null
        }
    }
}

function Get-ESILiteLLMSecretPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    return (Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Secrets\litellm-master-key.txt')
}

function Set-ESILiteLLMApiKeySecret {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,

        [Parameter()]
        [Security.SecureString]$LiteLLMApiKey
    )

    $secretPath = Get-ESILiteLLMSecretPath -Config $Config
    Ensure-ESIDirectory -Path (Split-Path -Path $secretPath -Parent)

    if ($LiteLLMApiKey) {
        $plainText = Get-ESIPlainTextFromSecureString -SecureString $LiteLLMApiKey
        try {
            Set-Content -Path $secretPath -Value $plainText -Encoding ASCII -NoNewline -Force
            Write-ESIScriptLog -Message 'LiteLLM API key secret written to protected secrets path.' -Level 'INFO'
        }
        finally {
            $plainText = $null
        }
    }

    if ($Config.RequireLiteLLMApiKey -and -not (Test-Path -LiteralPath $secretPath)) {
        throw 'LiteLLM API key is required but was not provided and no existing secret is present.'
    }

    if (Test-Path -LiteralPath $secretPath) {
        Invoke-ESIExternalCommand -FilePath 'icacls.exe' -ArgumentList @($secretPath, '/inheritance:r', '/grant:r', 'Administrators:F', 'SYSTEM:F', ((Get-ESILocalAccountName -Name $Config.ServiceAccountName) + ':R')) | Out-Null
    }
}

function Get-ESINssmPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    $matches = Get-ChildItem -Path (Join-Path -Path $Config.InstallRoot -ChildPath 'service-wrapper') -Filter 'nssm.exe' -Recurse -File -ErrorAction SilentlyContinue
    if ($matches) {
        return ($matches | Select-Object -First 1).FullName
    }

    return $null
}

function Get-ESIOllamaExecutablePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    $matches = Get-ChildItem -Path (Join-Path -Path $Config.InstallRoot -ChildPath 'ollama') -Filter 'ollama.exe' -Recurse -File -ErrorAction SilentlyContinue
    if ($matches) {
        return ($matches | Select-Object -First 1).FullName
    }

    throw 'Unable to locate ollama.exe in install root.'
}

function Get-ESIPythonExecutablePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    $matches = Get-ChildItem -Path (Join-Path -Path $Config.InstallRoot -ChildPath 'python') -Filter 'python.exe' -Recurse -File -ErrorAction SilentlyContinue
    if ($matches) {
        return ($matches | Select-Object -First 1).FullName
    }

    throw 'Unable to locate python.exe in install root.'
}

function Test-ESIServiceExists {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return [bool](Get-Service -Name $Name -ErrorAction SilentlyContinue)
}

function Ensure-ESIWindowsService {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [string]$Executable,

        [Parameter()]
        [string]$Arguments,

        [Parameter(Mandatory = $true)]
        [string]$WorkingDirectory,

        [Parameter(Mandatory = $true)]
        [string]$Description,

        [Parameter(Mandatory = $true)]
        [string]$StdOutLog,

        [Parameter(Mandatory = $true)]
        [string]$StdErrLog,

        [Parameter()]
        [hashtable]$Environment,

        [Parameter()]
        [Security.SecureString]$Password
    )

    Ensure-ESIDirectory -Path (Split-Path -Path $StdOutLog -Parent)
    Ensure-ESIDirectory -Path (Split-Path -Path $StdErrLog -Parent)

    $nssmPath = Get-ESINssmPath -Config $Config
    $accountName = '.\' + $Config.ServiceAccountName
    $plainPassword = if ($Password) { Get-ESIPlainTextFromSecureString -SecureString $Password } else { $null }
    $serviceExists = Test-ESIServiceExists -Name $Name

    try {
        if (-not $serviceExists -and -not $plainPassword) {
            throw 'Service account password is required to create a missing service.'
        }

        if ($nssmPath) {
            if (-not $serviceExists) {
                Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('install', $Name, $Executable, $Arguments) | Out-Null
            }

            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'AppDirectory', $WorkingDirectory) | Out-Null
            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'Description', $Description) | Out-Null
            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'Start', 'SERVICE_AUTO_START') | Out-Null
            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'AppStdout', $StdOutLog) | Out-Null
            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'AppStderr', $StdErrLog) | Out-Null
            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'AppRotateFiles', '1') | Out-Null
            Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'AppRotateOnline', '1') | Out-Null
            if ($plainPassword) {
                Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('set', $Name, 'ObjectName', $accountName, $plainPassword) | Out-Null
            }
            if ($Environment -and $Environment.Count -gt 0) {
                $pairs = @()
                foreach ($key in $Environment.Keys) {
                    $pairs += ('{0}={1}' -f $key, $Environment[$key])
                }
                Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList (@('set', $Name, 'AppEnvironmentExtra') + $pairs) | Out-Null
            }
        }
        else {
            $binPath = '"{0}" {1}' -f $Executable, $Arguments
            if (-not $plainPassword) {
                throw 'Service account password is required to create or recreate a Windows service.'
            }
            if (Test-ESIServiceExists -Name $Name) {
                Invoke-ESIExternalCommand -FilePath 'sc.exe' -ArgumentList @('delete', $Name) -AllowFailure | Out-Null
                Start-Sleep -Seconds 1
            }
            $credential = New-Object System.Management.Automation.PSCredential($accountName, $Password)
            if (-not (Test-ESIServiceExists -Name $Name)) {
                New-Service -Name $Name -BinaryPathName $binPath -Credential $credential -DisplayName $Name -Description $Description -StartupType Automatic -ErrorAction Stop | Out-Null
            }
            Invoke-ESIExternalCommand -FilePath 'sc.exe' -ArgumentList @('description', $Name, $Description) | Out-Null
            Write-ESIScriptLog -Message ('NSSM was not found; environment customization for service {0} may be limited.' -f $Name) -Level 'WARN'
        }
    }
    finally {
        $plainPassword = $null
    }
}

function Set-ESIServiceRecovery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    Invoke-ESIExternalCommand -FilePath 'sc.exe' -ArgumentList @('failure', $Name, 'reset=', '86400', 'actions=', 'restart/60000/restart/60000/restart/60000') | Out-Null
    Invoke-ESIExternalCommand -FilePath 'sc.exe' -ArgumentList @('failureflag', $Name, '1') | Out-Null
}

function Start-ESIServiceSafe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $service = Get-Service -Name $Name -ErrorAction Stop
    if ($service.Status -ne 'Running') {
        Start-Service -Name $Name -ErrorAction Stop
        $service.WaitForStatus('Running', [TimeSpan]::FromMinutes(2))
    }
}

function Stop-ESIServiceSafe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($service -and $service.Status -ne 'Stopped') {
        Stop-Service -Name $Name -Force -ErrorAction Stop
        $service.WaitForStatus('Stopped', [TimeSpan]::FromMinutes(2))
    }
}

function Remove-ESIWindowsService {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    if (-not (Test-ESIServiceExists -Name $Name)) {
        return
    }

    $nssmPath = Get-ESINssmPath -Config $Config
    if ($nssmPath) {
        Invoke-ESIExternalCommand -FilePath $nssmPath -ArgumentList @('remove', $Name, 'confirm') -AllowFailure | Out-Null
    }
    else {
        Invoke-ESIExternalCommand -FilePath 'sc.exe' -ArgumentList @('delete', $Name) -AllowFailure | Out-Null
    }
}

function Set-ESIFirewallRules {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    $policyPath = Join-Path -Path (Get-ESIPackageRoot) -ChildPath 'config\firewall.policy.json'
    if (-not (Test-Path -LiteralPath $policyPath)) {
        throw 'Firewall policy file not found.'
    }

    $policy = Get-Content -Path $policyPath -Raw | ConvertFrom-Json -ErrorAction Stop
    foreach ($rule in $policy.Rules) {
        $existing = Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue
        if ($existing) {
            Remove-NetFirewallRule -Name $rule.Name -ErrorAction Stop | Out-Null
        }

        $parameters = @{
            Name        = $rule.Name
            DisplayName = $rule.Name
            Description = $rule.Description
            Direction   = $rule.Direction
            Action      = $rule.Action
            Enabled     = 'True'
            Profile     = 'Any'
            Protocol    = $rule.Protocol
        }
        if ($rule.PSObject.Properties.Name -contains 'LocalPort') { $parameters['LocalPort'] = [string]$rule.LocalPort }
        if ($rule.PSObject.Properties.Name -contains 'RemotePort') { $parameters['RemotePort'] = [string]$rule.RemotePort }
        if ($rule.PSObject.Properties.Name -contains 'RemoteAddress') { $parameters['RemoteAddress'] = [string]$rule.RemoteAddress }
        New-NetFirewallRule @parameters | Out-Null
    }
}

function Remove-ESIFirewallRulesByPrefix {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prefix
    )

    Get-NetFirewallRule -ErrorAction SilentlyContinue | Where-Object { $_.Name -like ($Prefix + '*') } | Remove-NetFirewallRule -ErrorAction SilentlyContinue | Out-Null
}

function Write-ESIRegistryState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,

        [Parameter(Mandatory = $true)]
        [string]$ConfigPath
    )

    if (-not (Test-Path -LiteralPath $Config.RegistryKey)) {
        New-Item -Path $Config.RegistryKey -Force | Out-Null
    }

    $values = [ordered]@{
        PackageVersion      = Get-ESIPackageVersion
        InstallRoot         = $Config.InstallRoot
        ProgramDataRoot     = $Config.ProgramDataRoot
        ServiceAccountName  = $Config.ServiceAccountName
        OllamaServiceName   = $Config.OllamaServiceName
        LiteLLMServiceName  = $Config.LiteLLMServiceName
        ConfigPath          = $ConfigPath
        InstalledOnUtc      = (Get-Date).ToUniversalTime().ToString('o')
    }

    foreach ($key in $values.Keys) {
        New-ItemProperty -Path $Config.RegistryKey -Name $key -Value $values[$key] -PropertyType String -Force | Out-Null
    }
}

function Remove-ESIRegistryState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config
    )

    if (Test-Path -LiteralPath $Config.RegistryKey) {
        Remove-Item -Path $Config.RegistryKey -Recurse -Force
    }
}

function Invoke-ESIHttpProbe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri,

        [Parameter()]
        [hashtable]$Headers,

        [Parameter()]
        [ValidateSet('Get', 'Post')]
        [string]$Method = 'Get'
    )

    try {
        $response = Invoke-WebRequest -Uri $Uri -Method $Method -Headers $Headers -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop
        return [pscustomobject]@{
            StatusCode = [int]$response.StatusCode
            Content    = $response.Content
            Success    = $true
        }
    }
    catch {
        $statusCode = $null
        $content = $null
        if ($_.Exception.Response) {
            try { $statusCode = [int]$_.Exception.Response.StatusCode } catch {}
            try {
                $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
                $content = $reader.ReadToEnd()
                $reader.Dispose()
            }
            catch {}
        }

        return [pscustomobject]@{
            StatusCode = $statusCode
            Content    = $content
            Success    = $false
            Error      = $_.Exception.Message
        }
    }
}

function Invoke-ESIValidationSuite {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,

        [Parameter()]
        [switch]$PersistReport
    )

    $results = New-Object System.Collections.Generic.List[object]
    $version = Get-ESIPackageVersion
    $secretPath = Get-ESILiteLLMSecretPath -Config $Config

    $results.Add([pscustomobject]@{ Name = 'InstallRoot'; Status = if (Test-Path -LiteralPath $Config.InstallRoot) { 'PASS' } else { 'FAIL' }; Details = $Config.InstallRoot })
    $results.Add([pscustomobject]@{ Name = 'ProgramDataRoot'; Status = if (Test-Path -LiteralPath $Config.ProgramDataRoot) { 'PASS' } else { 'FAIL' }; Details = $Config.ProgramDataRoot })
    $results.Add([pscustomobject]@{ Name = 'OllamaServiceExists'; Status = if (Test-ESIServiceExists -Name $Config.OllamaServiceName) { 'PASS' } else { 'FAIL' }; Details = $Config.OllamaServiceName })
    $results.Add([pscustomobject]@{ Name = 'LiteLLMServiceExists'; Status = if (Test-ESIServiceExists -Name $Config.LiteLLMServiceName) { 'PASS' } else { 'FAIL' }; Details = $Config.LiteLLMServiceName })

    if (Test-ESIServiceExists -Name $Config.OllamaServiceName) {
        $results.Add([pscustomobject]@{ Name = 'OllamaServiceRunning'; Status = if ((Get-Service -Name $Config.OllamaServiceName).Status -eq 'Running') { 'PASS' } else { 'FAIL' }; Details = ((Get-Service -Name $Config.OllamaServiceName).Status.ToString()) })
    }
    if (Test-ESIServiceExists -Name $Config.LiteLLMServiceName) {
        $results.Add([pscustomobject]@{ Name = 'LiteLLMServiceRunning'; Status = if ((Get-Service -Name $Config.LiteLLMServiceName).Status -eq 'Running') { 'PASS' } else { 'FAIL' }; Details = ((Get-Service -Name $Config.LiteLLMServiceName).Status.ToString()) })
    }

    $registryOk = $false
    if (Test-Path -LiteralPath $Config.RegistryKey) {
        try {
            $registryVersion = (Get-ItemProperty -Path $Config.RegistryKey -Name PackageVersion -ErrorAction Stop).PackageVersion
            $registryOk = ($registryVersion -eq $version)
        }
        catch {
            $registryOk = $false
        }
    }
    $results.Add([pscustomobject]@{ Name = 'RegistryState'; Status = if ($registryOk) { 'PASS' } else { 'FAIL' }; Details = $Config.RegistryKey })

    $unauthenticated = Invoke-ESIHttpProbe -Uri ($Config.LiteLLMEndpoint.TrimEnd('/') + '/v1/models')
    if ($Config.RequireLiteLLMApiKey) {
        $results.Add([pscustomobject]@{ Name = 'LiteLLMUnauthenticatedReject'; Status = if ($unauthenticated.StatusCode -eq 401) { 'PASS' } else { 'FAIL' }; Details = ('HTTP {0}' -f $unauthenticated.StatusCode) })
    }
    else {
        $results.Add([pscustomobject]@{ Name = 'LiteLLMUnauthenticatedReject'; Status = 'SKIP'; Details = 'API key requirement disabled in configuration.' })
    }

    if (Test-Path -LiteralPath $secretPath) {
        $apiKey = (Get-Content -Path $secretPath -Raw).Trim()
        $authenticated = Invoke-ESIHttpProbe -Uri ($Config.LiteLLMEndpoint.TrimEnd('/') + '/v1/models') -Headers @{ Authorization = 'Bearer ' + $apiKey }
        $authStatus = if ($authenticated.StatusCode -in @(200, 201)) { 'PASS' } else { 'FAIL' }
        $results.Add([pscustomobject]@{ Name = 'LiteLLMAuthenticatedAccess'; Status = $authStatus; Details = ('HTTP {0}' -f $authenticated.StatusCode) })
    }
    elseif ($Config.RequireLiteLLMApiKey) {
        $results.Add([pscustomobject]@{ Name = 'LiteLLMAuthenticatedAccess'; Status = 'FAIL'; Details = 'LiteLLM API key secret is missing.' })
    }
    else {
        $results.Add([pscustomobject]@{ Name = 'LiteLLMAuthenticatedAccess'; Status = 'SKIP'; Details = 'No API key configured.' })
    }

    $ollama = Invoke-ESIHttpProbe -Uri ($Config.OllamaEndpoint.TrimEnd('/') + '/api/tags')
    $results.Add([pscustomobject]@{ Name = 'OllamaEndpointReachable'; Status = if ($ollama.StatusCode -in @(200, 404)) { 'PASS' } else { 'FAIL' }; Details = ('HTTP {0}' -f $ollama.StatusCode) })

    if ($Config.RuntimeModelPullsEnabled -ne $false) {
        $results.Add([pscustomobject]@{ Name = 'RuntimePullPolicy'; Status = 'FAIL'; Details = 'Runtime model pulls are unsupported. Deliver approved models offline.' })
    }
    else {
        $results.Add([pscustomobject]@{ Name = 'RuntimePullPolicy'; Status = 'PASS'; Details = 'Runtime model pull policy is valid.' })
    }

    if ($PersistReport) {
        $reportPath = Join-Path -Path $Config.ProgramDataRoot -ChildPath 'Validation\latest-validation.json'
        Ensure-ESIDirectory -Path (Split-Path -Path $reportPath -Parent)
        $results | ConvertTo-Json -Depth 6 | Set-Content -Path $reportPath -Encoding UTF8
    }

    return $results
}

function Get-ESIValidationExitCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Results
    )

    if ($Results | Where-Object { $_.Status -eq 'FAIL' }) {
        return $script:ExitCodes.ValidationFailed
    }

    return $script:ExitCodes.Success
}

Import-ESIModules -Name @(
    'EnterpriseSI.Logging',
    'EnterpriseSI.Config',
    'EnterpriseSI.Accounts',
    'EnterpriseSI.Acl',
    'EnterpriseSI.Services',
    'EnterpriseSI.Secrets',
    'EnterpriseSI.Firewall',
    'EnterpriseSI.Validation'
)

try {
    if (-not (Test-ESIIsAdministrator)) {
        Exit-ESIScript -Code $script:ExitCodes.NotElevated -Message 'Install requires elevation.' -Level 'ERROR'
    }

    if (-not (Test-ESIWindowsSupported)) {
        Exit-ESIScript -Code $script:ExitCodes.UnsupportedOS -Message 'Unsupported operating system. Windows 10 / Server 2019 or newer is required.' -Level 'ERROR'
    }

    try {
        $config = Read-ESIConfigFile -ConfigPath $ConfigPath
    }
    catch {
        Write-Error ('Configuration validation failed: {0}' -f $_.Exception.Message)
        exit $script:ExitCodes.InvalidArguments
    }

    Initialize-ESILogging -LogPath (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Install\install.log')
    Write-ESIScriptLog -Message 'Starting EnterpriseSI installation.' -Level 'INFO'

    if (-not (Test-ESIPackageIntegrity)) {
        Exit-ESIScript -Code $script:ExitCodes.DependencyFailed -Message 'Package integrity verification failed.' -Level 'ERROR'
    }

    $installDirectories = @(
        $config.InstallRoot,
        (Join-Path -Path $config.InstallRoot -ChildPath 'bin'),
        (Join-Path -Path $config.InstallRoot -ChildPath 'ollama'),
        (Join-Path -Path $config.InstallRoot -ChildPath 'litellm'),
        (Join-Path -Path $config.InstallRoot -ChildPath 'python'),
        (Join-Path -Path $config.InstallRoot -ChildPath 'service-wrapper')
    )
    $programDataDirectories = @(
        $config.ProgramDataRoot,
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Config'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'LiteLLM'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Ollama'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Models'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Secrets'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'State'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Validation'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Install'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Repair'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Uninstall'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\LiteLLM'),
        (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Ollama')
    )

    foreach ($directory in ($installDirectories + $programDataDirectories)) {
        if ($PSCmdlet.ShouldProcess($directory, 'Ensure directory exists')) {
            Ensure-ESIDirectory -Path $directory
        }
    }

    $packageRoot = Get-ESIPackageRoot
    try {
        if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Install offline WSL and enable Virtual Machine Platform')) {
            if ((Install-ESIOfflineWsl -Config $config -PackageRoot $packageRoot) -eq 3010) {
                Exit-ESIScript -Code 3010 -Message 'Restart required for offline WSL. Rerun EnterpriseSI install after restarting.'
            }
        }
        if ($PSCmdlet.ShouldProcess($config.InstallRoot, 'Stage the WSLC runtime payload')) {
            Copy-ESIManagedRuntimePayload -Config $config -PackageRoot $packageRoot
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.DependencyFailed -Message ('WSLC dependency setup failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    $versionPath = Join-Path -Path $config.InstallRoot -ChildPath 'VERSION'
    if ($PSCmdlet.ShouldProcess($versionPath, 'Write package version file')) {
        Set-Content -Path $versionPath -Value (Get-ESIPackageVersion) -Encoding ASCII -Force
    }

    try {
        if ($PSCmdlet.ShouldProcess($config.ServiceAccountName, 'Create or repair service account')) {
            Ensure-ESIServiceAccount -Name $config.ServiceAccountName -Password $ServiceAccountPassword -ProgramDataRoot $config.ProgramDataRoot
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.ServiceAccountFailed -Message ('Service account operation failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    try {
        if ($PSCmdlet.ShouldProcess($config.ProgramDataRoot, 'Apply filesystem ACLs')) {
            Set-ESIAcls -Config $config
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.AclFailed -Message ('ACL application failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    try {
        if ($PSCmdlet.ShouldProcess((Join-Path -Path $config.ProgramDataRoot -ChildPath 'Secrets'), 'Write LiteLLM API key secret')) {
            Set-ESILiteLLMApiKeySecret -Config $config -LiteLLMApiKey $LiteLLMApiKey
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.Failure -Message ('LiteLLM secret operation failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    try {
        if ($PSCmdlet.ShouldProcess($config.RuntimeServiceName, 'Replace the previous EnterpriseSI management service and configure its access group')) {
            Remove-ESIPreviousManagerService -ServiceName $config.RuntimeServiceName
            $null = Ensure-ESIRuntimeAuthorizedGroup -GroupName $config.RuntimeAuthorizedGroup
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.ServiceFailed -Message ('Management service upgrade failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    if ($PSCmdlet.ShouldProcess((Join-Path -Path $config.ProgramDataRoot -ChildPath 'Config'), 'Render runtime configuration files')) {
        $null = Write-ESILiteLLMConfiguration -Config $config -PackageRoot (Get-ESIPackageRoot)
        $null = Write-ESIRuntimeBrokerConfig -Config $config -ProgramDataRoot $config.ProgramDataRoot
    }

    try {
        foreach ($nativeServiceName in @($config.OllamaServiceName, $config.LiteLLMServiceName)) {
            if (Test-ESIServiceExists -Name $nativeServiceName) {
                Remove-ESIWindowsService -Config $config -Name $nativeServiceName
            }
        }

        $runtimeExecutable = Join-Path -Path $config.InstallRoot -ChildPath 'service-wrapper\EnterpriseSI-Manager.exe'
        if (-not (Test-Path -LiteralPath $runtimeExecutable -PathType Leaf)) {
            throw ('EnterpriseSI-Manager executable is missing: {0}' -f $runtimeExecutable)
        }
        if ($PSCmdlet.ShouldProcess($config.RuntimeServiceName, 'Create or update WSLC runtime service')) {
            Ensure-ESIWindowsService -Config $config -Name $config.RuntimeServiceName -Executable $runtimeExecutable -Arguments ('-config "{0}"' -f (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Config\runtime-broker.json')) -WorkingDirectory (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Runtime') -Description 'EnterpriseSI WSLC runtime supervisor and local broker.' -StdOutLog (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Runtime\stdout.log') -StdErrLog (Join-Path -Path $config.ProgramDataRoot -ChildPath 'Logs\Runtime\stderr.log') -Password $ServiceAccountPassword
            Set-ESIServiceRecovery -Name $config.RuntimeServiceName
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.ServiceFailed -Message ('Service configuration failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    try {
        if ($PSCmdlet.ShouldProcess($config.FirewallRulePrefix, 'Create firewall rules')) {
            Set-ESIFirewallRules -Config $config
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.FirewallFailed -Message ('Firewall configuration failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    try {
        if ($PSCmdlet.ShouldProcess($config.RuntimeServiceName, 'Start WSLC runtime service')) {
            Start-ESIServiceSafe -Name $config.RuntimeServiceName
        }
    }
    catch {
        Exit-ESIScript -Code $script:ExitCodes.ServiceFailed -Message ('Service start failed: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }

    $validationResults = Invoke-ESIValidationSuite -Config $config -PersistReport
    if ($validationResults | Where-Object { $_.Status -eq 'FAIL' }) {
        Write-ESIScriptLog -Message 'Post-install validation reported failures.' -Level 'ERROR'
        $validationResults | ConvertTo-Json -Depth 6 | Write-Verbose
        Exit-ESIScript -Code $script:ExitCodes.ValidationFailed -Message 'Installation validation failed.' -Level 'ERROR'
    }

    if ($PSCmdlet.ShouldProcess($config.RegistryKey, 'Write registry package state')) {
        Write-ESIRegistryState -Config $config -ConfigPath $ConfigPath
    }

    Write-ESIRuntimeEvent -EntryType Information -EventId 1001 -Message 'EnterpriseSI installation completed successfully.'
    Write-ESIScriptLog -Message 'EnterpriseSI installation completed successfully.' -Level 'INFO'
    exit $script:ExitCodes.Success
}
catch {
    if ($script:LogPath) {
        Write-ESIScriptLog -Message ('Unhandled install error: {0}' -f $_.Exception.Message) -Level 'ERROR'
    }
    else {
        Write-Error $_.Exception.Message
    }
    exit $script:ExitCodes.Failure
}

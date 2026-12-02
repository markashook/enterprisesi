#Requires -Version 5.1
Set-StrictMode -Version Latest

$script:ESILogFilePath = $null
$script:ESILogWriter = $null
$script:ESILogInitialized = $false
$script:ESILogLevels = @('INFO', 'WARN', 'ERROR', 'DEBUG')

function Protect-ESILogMessage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Message
    )

    $sanitized = $Message
    $patterns = @(
        '(?i)(api[_-]?key\s*[:=]\s*)([^;\s]+)',
        '(?i)(password\s*[:=]\s*)([^;\s]+)',
        '(?i)(secret\s*[:=]\s*)([^;\s]+)',
        '(?i)(token\s*[:=]\s*)([^;\s]+)',
        '(?i)(authorization\s*[:=]\s*bearer\s+)([^;\s]+)'
    )

    foreach ($pattern in $patterns) {
        $sanitized = [System.Text.RegularExpressions.Regex]::Replace(
            $sanitized,
            $pattern,
            '$1[REDACTED]'
        )
    }

    return $sanitized.Replace([Environment]::NewLine, ' ')
}

function Initialize-ESILog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$LogDirectory,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$LogFileName = 'EnterpriseSI.log',

        [Parameter()]
        [switch]$Force
    )

    if ($script:ESILogInitialized -and -not $Force.IsPresent) {
        return $script:ESILogFilePath
    }

    if ($script:ESILogInitialized -and $Force.IsPresent) {
        Close-ESILog
    }

    if (-not (Test-Path -LiteralPath $LogDirectory -PathType Container)) {
        New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
    }

    $script:ESILogFilePath = Join-Path -Path $LogDirectory -ChildPath $LogFileName
    $fileMode = [System.IO.FileMode]::Append
    if ($Force.IsPresent -and -not (Test-Path -LiteralPath $script:ESILogFilePath -PathType Leaf)) {
        $fileMode = [System.IO.FileMode]::Create
    }

    $encoding = New-Object System.Text.UTF8Encoding($false)
    $stream = New-Object System.IO.FileStream(
        $script:ESILogFilePath,
        $fileMode,
        [System.IO.FileAccess]::Write,
        [System.IO.FileShare]::Read
    )
    $writer = New-Object System.IO.StreamWriter($stream, $encoding)
    $writer.AutoFlush = $true

    $script:ESILogWriter = $writer
    $script:ESILogInitialized = $true

    Write-ESILog -Severity INFO -Message ('Initialized log file at {0}' -f $script:ESILogFilePath)
    return $script:ESILogFilePath
}

function Write-ESILog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('INFO', 'WARN', 'ERROR', 'DEBUG')]
        [string]$Severity,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Message
    )

    if ($script:ESILogLevels -notcontains $Severity) {
        throw 'Unsupported log severity.'
    }

    $timestamp = [DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    $safeMessage = Protect-ESILogMessage -Message $Message
    $entry = '{0} [{1}] {2}' -f $timestamp, $Severity, $safeMessage

    switch ($Severity) {
        'ERROR' { Write-Error -Message $safeMessage -ErrorAction Continue }
        'WARN'  { Write-Warning -Message $safeMessage }
        'DEBUG' { Write-Verbose -Message $safeMessage -Verbose }
        default { Write-Host $entry }
    }

    if ($Severity -eq 'DEBUG') {
        Write-Host $entry
    }

    if ($script:ESILogInitialized -and $null -ne $script:ESILogWriter) {
        $script:ESILogWriter.WriteLine($entry)
    }
}

function Close-ESILog {
    [CmdletBinding()]
    param()

    if ($script:ESILogInitialized -and $null -ne $script:ESILogWriter) {
        try {
            $script:ESILogWriter.Flush()
            $script:ESILogWriter.Dispose()
        }
        finally {
            $script:ESILogWriter = $null
            $script:ESILogInitialized = $false
        }
    }

    if ($null -ne $script:ESILogFilePath) {
        Write-Host ('Closed log file {0}' -f $script:ESILogFilePath)
    }
}

Export-ModuleMember -Function Initialize-ESILog, Write-ESILog, Close-ESILog

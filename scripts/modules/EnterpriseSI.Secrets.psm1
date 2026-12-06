#Requires -Version 5.1
Set-StrictMode -Version Latest

Import-Module (Join-Path $PSScriptRoot 'EnterpriseSI.Config.psm1') -ErrorAction Stop

function Import-ESIAclDependency {
    [CmdletBinding()]
    param()

    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath 'EnterpriseSI.Acl.psm1'
    if (Test-Path -LiteralPath $modulePath -PathType Leaf) {
        Import-Module -Name $modulePath -Force -ErrorAction Stop | Out-Null
    }
}

function ConvertTo-ESISecretPlainText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [System.Security.SecureString]$SecureString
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

function Set-ESIApiGatewayApiKey {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [System.Security.SecureString]$ApiKey,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot = 'C:\ProgramData\EnterpriseSI',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    $secretPath = Get-ESIApiGatewayKeyPath -ProgramDataRoot $ProgramDataRoot -ForWrite
    $secretDirectory = Split-Path -Path $secretPath -Parent
    if (-not (Test-Path -LiteralPath $secretDirectory -PathType Container)) {
        New-Item -Path $secretDirectory -ItemType Directory -Force | Out-Null
    }

    $plainText = ConvertTo-ESISecretPlainText -SecureString $ApiKey
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($secretPath, $plainText, $encoding)

    Import-ESIAclDependency
    if (Get-Command -Name Set-ESISecretsAcl -ErrorAction SilentlyContinue) {
        Set-ESISecretsAcl -SecretsPath $secretDirectory -ServiceAccountName $ServiceAccountName | Out-Null
    }

    return $secretPath
}

function Get-ESIApiGatewayApiKey {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot = 'C:\ProgramData\EnterpriseSI'
    )

    $secretPath = Get-ESIApiGatewayKeyPath -ProgramDataRoot $ProgramDataRoot
    if (-not (Test-Path -LiteralPath $secretPath -PathType Leaf)) {
        throw ('API Gateway key file not found: {0}' -f $secretPath)
    }

    $plainText = (Get-Content -LiteralPath $secretPath -Raw -ErrorAction Stop).Trim()
    $secureString = New-Object System.Security.SecureString
    foreach ($character in $plainText.ToCharArray()) {
        $secureString.AppendChar($character)
    }

    $secureString.MakeReadOnly()
    return $secureString
}

function Test-ESISecretExists {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot = 'C:\ProgramData\EnterpriseSI'
    )

    return (Test-Path -LiteralPath (Get-ESIApiGatewayKeyPath -ProgramDataRoot $ProgramDataRoot) -PathType Leaf)
}

function Test-ESISecretsAclRestricted {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot = 'C:\ProgramData\EnterpriseSI',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    $secretDirectory = Split-Path -Path (Get-ESIApiGatewayKeyPath -ProgramDataRoot $ProgramDataRoot) -Parent
    if (-not (Test-Path -LiteralPath $secretDirectory -PathType Container)) {
        return $false
    }

    $acl = Get-Acl -Path $secretDirectory
    $allowRules = @($acl.Access | Where-Object { $_.AccessControlType -eq 'Allow' })
    $userRules = $allowRules | Where-Object { $_.IdentityReference.Value -eq 'BUILTIN\Users' }
    $serviceRules = $allowRules | Where-Object { $_.IdentityReference.Value -eq ('{0}\{1}' -f $env:COMPUTERNAME, $ServiceAccountName) }

    if ($userRules.Count -gt 0) {
        return $false
    }

    return ($serviceRules.Count -gt 0)
}

Export-ModuleMember -Function Set-ESIApiGatewayApiKey, Get-ESIApiGatewayApiKey, Test-ESISecretExists, Test-ESISecretsAclRestricted

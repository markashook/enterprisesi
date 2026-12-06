#Requires -Version 5.1
Set-StrictMode -Version Latest

$script:ESIServiceLogonRight = 'SeServiceLogonRight'
$script:ESIInteractiveDenyRights = @('SeDenyInteractiveLogonRight', 'SeDenyRemoteInteractiveLogonRight')

function ConvertTo-ESIPlainText {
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

function Get-ESILocalUserObject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName
    )

    if (Get-Command -Name Get-LocalUser -ErrorAction SilentlyContinue) {
        return Get-LocalUser -Name $AccountName -ErrorAction SilentlyContinue
    }

    try {
        $account = [ADSI]('WinNT://{0}/{1},user' -f $env:COMPUTERNAME, $AccountName)
        $null = $account.Name
        return $account
    }
    catch {
        return $null
    }
}

function Get-ESIAccountSid {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName
    )

    $account = New-Object System.Security.Principal.NTAccount($env:COMPUTERNAME, $AccountName)
    return $account.Translate([System.Security.Principal.SecurityIdentifier]).Value
}

function Set-ESILsaRight {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Right
    )

    $workingDirectory = Join-Path -Path ${env:ProgramData} -ChildPath 'EnterpriseSI\Temp'
    if (-not (Test-Path -LiteralPath $workingDirectory -PathType Container)) {
        New-Item -Path $workingDirectory -ItemType Directory -Force | Out-Null
    }

    $sid = Get-ESIAccountSid -AccountName $AccountName
    $cfgPath = Join-Path -Path $workingDirectory -ChildPath ('{0}.inf' -f $Right)
    $dbPath = Join-Path -Path $workingDirectory -ChildPath ('{0}.sdb' -f $Right)

    & secedit.exe /export /cfg $cfgPath /areas USER_RIGHTS | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $cfgPath -PathType Leaf)) {
        throw ('Failed to export local security policy for right {0}.' -f $Right)
    }

    $content = Get-Content -LiteralPath $cfgPath -ErrorAction Stop
    $marker = '{0} = ' -f $Right
    $updated = $false

    for ($index = 0; $index -lt $content.Count; $index++) {
        if ($content[$index] -like ($marker + '*')) {
            $currentValues = @()
            $currentText = $content[$index].Substring($marker.Length).Trim()
            if (-not [string]::IsNullOrWhiteSpace($currentText)) {
                $currentValues = $currentText.Split(',')
            }

            if ($currentValues -notcontains ('*' + $sid)) {
                $currentValues += ('*' + $sid)
            }

            $content[$index] = $marker + ($currentValues -join ',')
            $updated = $true
            break
        }
    }

    if (-not $updated) {
        $content += ($marker + '*' + $sid)
    }

    Set-Content -LiteralPath $cfgPath -Value $content -Encoding Unicode -Force
    & secedit.exe /configure /db $dbPath /cfg $cfgPath /areas USER_RIGHTS | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw ('Failed to assign local security right {0} to {1}.' -f $Right, $AccountName)
    }
}

function Test-ESIServiceAccountExists {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI'
    )

    return ($null -ne (Get-ESILocalUserObject -AccountName $AccountName))
}

function New-ESIServiceAccount {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI',

        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [System.Security.SecureString]$Password,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Description = 'EnterpriseSI local runtime service account'
    )

    if (Test-ESIServiceAccountExists -AccountName $AccountName) {
        return Get-ESILocalUserObject -AccountName $AccountName
    }

    if ($null -eq $Password) {
        throw 'A SecureString password is required. Do not hardcode or log service account passwords.'
    }

    if (Get-Command -Name New-LocalUser -ErrorAction SilentlyContinue) {
        $user = New-LocalUser -Name $AccountName -Password $Password -FullName $AccountName -Description $Description -PasswordNeverExpires -UserMayNotChangePassword -AccountNeverExpires
    }
    else {
        $plainText = ConvertTo-ESIPlainText -SecureString $Password
        $computer = [ADSI]('WinNT://{0},computer' -f $env:COMPUTERNAME)
        $user = $computer.Create('user', $AccountName)
        $user.SetPassword($plainText)
        $user.Put('Description', $Description)
        $user.SetInfo()
        $userFlags = 0x10000
        $user.Put('UserFlags', $userFlags)
        $user.SetInfo()
    }

    Grant-ESIServiceAccountLsaRight -AccountName $AccountName
    Deny-ESIServiceAccountInteractiveLogon -AccountName $AccountName
    return Get-ESILocalUserObject -AccountName $AccountName
}

function Repair-ESIServiceAccount {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI',

        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [System.Security.SecureString]$Password
    )

    if (-not (Test-ESIServiceAccountExists -AccountName $AccountName)) {
        return New-ESIServiceAccount -AccountName $AccountName -Password $Password
    }

    if (Get-Command -Name Set-LocalUser -ErrorAction SilentlyContinue) {
        Set-LocalUser -Name $AccountName -PasswordNeverExpires $true -UserMayChangePassword $false -Description 'EnterpriseSI local runtime service account' -ErrorAction Stop
        Enable-LocalUser -Name $AccountName -ErrorAction SilentlyContinue
    }

    Grant-ESIServiceAccountLsaRight -AccountName $AccountName
    Deny-ESIServiceAccountInteractiveLogon -AccountName $AccountName
    return Get-ESILocalUserObject -AccountName $AccountName
}

function Grant-ESIServiceAccountLsaRight {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI'
    )

    if (-not (Test-ESIServiceAccountExists -AccountName $AccountName)) {
        throw ('Service account not found: {0}' -f $AccountName)
    }

    Set-ESILsaRight -AccountName $AccountName -Right $script:ESIServiceLogonRight
}

function Deny-ESIServiceAccountInteractiveLogon {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI'
    )

    foreach ($right in $script:ESIInteractiveDenyRights) {
        try {
            Set-ESILsaRight -AccountName $AccountName -Right $right
        }
        catch {
            Write-Warning ('Unable to assign {0} to {1}: {2}' -f $right, $AccountName, $_.Exception.Message)
        }
    }
}

function Disable-ESIServiceAccount {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI'
    )

    if (-not (Test-ESIServiceAccountExists -AccountName $AccountName)) {
        return $false
    }

    if (Get-Command -Name Disable-LocalUser -ErrorAction SilentlyContinue) {
        Disable-LocalUser -Name $AccountName -ErrorAction Stop
    }
    else {
        $user = Get-ESILocalUserObject -AccountName $AccountName
        $flags = [int]$user.UserFlags.Value
        $user.Put('UserFlags', ($flags -bor 0x0002))
        $user.SetInfo()
    }

    return $true
}

function Ensure-ESIRuntimeAuthorizedGroup {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$GroupName = 'EnterpriseSI-Manager-Users'
    )

    if (Get-Command -Name Get-LocalGroup -ErrorAction SilentlyContinue) {
        $group = Get-LocalGroup -Name $GroupName -ErrorAction SilentlyContinue
        if ($null -eq $group) {
            $previousGroup = if ($GroupName -eq 'EnterpriseSI-Manager-Users') {
                Get-LocalGroup -Name 'EnterpriseSI-Runtime-Users' -ErrorAction SilentlyContinue
            }
            if ($null -ne $previousGroup) {
                Rename-LocalGroup -Name $previousGroup.Name -NewName $GroupName -ErrorAction Stop
            } else {
                New-LocalGroup -Name $GroupName -Description 'EnterpriseSI Manager control users' -ErrorAction Stop | Out-Null
            }
            return Get-LocalGroup -Name $GroupName -ErrorAction Stop
        }
        return $group
    }

    $computer = [ADSI]('WinNT://{0},computer' -f $env:COMPUTERNAME)
    try {
        $group = [ADSI]('WinNT://{0}/{1},group' -f $env:COMPUTERNAME, $GroupName)
        $null = $group.Name
        return $group
    }
    catch {
        $group = $computer.Create('group', $GroupName)
        $group.Put('Description', 'EnterpriseSI runtime control users')
        $group.SetInfo()
        return [ADSI]('WinNT://{0}/{1},group' -f $env:COMPUTERNAME, $GroupName)
    }
}

function Test-ESIServiceAccountIsNonAdmin {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$AccountName = 'svc_EnterpriseSI'
    )

    if (-not (Test-ESIServiceAccountExists -AccountName $AccountName)) {
        return $false
    }

    if (Get-Command -Name Get-LocalGroupMember -ErrorAction SilentlyContinue) {
        $members = Get-LocalGroupMember -Group 'Administrators' -ErrorAction Stop | Select-Object -ExpandProperty Name
        return ($members -notcontains ('{0}\{1}' -f $env:COMPUTERNAME, $AccountName))
    }

    $group = [ADSI]('WinNT://{0}/Administrators,group' -f $env:COMPUTERNAME)
    $names = @($group.psbase.Invoke('Members')) | ForEach-Object {
        $_.GetType().InvokeMember('Name', 'GetProperty', $null, $_, $null)
    }
    return ($names -notcontains $AccountName)
}

Export-ModuleMember -Function New-ESIServiceAccount, Repair-ESIServiceAccount, Grant-ESIServiceAccountLsaRight, Deny-ESIServiceAccountInteractiveLogon, Disable-ESIServiceAccount, Ensure-ESIRuntimeAuthorizedGroup, Test-ESIServiceAccountExists, Test-ESIServiceAccountIsNonAdmin

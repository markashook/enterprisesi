#Requires -Version 5.1
Set-StrictMode -Version Latest

function New-ESIAccessRuleSpec {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Identity,

        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [System.Security.AccessControl.FileSystemRights]$Rights
    )

    return [pscustomobject]@{
        Identity          = $Identity
        Rights            = $Rights
        InheritanceFlags  = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
        PropagationFlags  = [System.Security.AccessControl.PropagationFlags]::None
        AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
    }
}

function Get-ESIAclSpecification {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('InstallRoot', 'ProgramData', 'Secrets', 'Logs', 'Models')]
        [string]$Profile,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName
    )

    $serviceIdentity = '{0}\{1}' -f $env:COMPUTERNAME, $ServiceAccountName
    switch ($Profile) {
        'InstallRoot' {
            return @(
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Administrators' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity 'NT AUTHORITY\SYSTEM' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity $serviceIdentity -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute),
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Users' -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute)
            )
        }
        'ProgramData' {
            return @(
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Administrators' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity 'NT AUTHORITY\SYSTEM' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity $serviceIdentity -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute),
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Users' -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute)
            )
        }
        'Secrets' {
            return @(
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Administrators' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity 'NT AUTHORITY\SYSTEM' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity $serviceIdentity -Rights ([System.Security.AccessControl.FileSystemRights]::Read)
            )
        }
        'Logs' {
            return @(
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Administrators' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity 'NT AUTHORITY\SYSTEM' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity $serviceIdentity -Rights ([System.Security.AccessControl.FileSystemRights]'ReadAndExecute, Write, Synchronize'),
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Users' -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute)
            )
        }
        'Models' {
            return @(
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Administrators' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity 'NT AUTHORITY\SYSTEM' -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl),
                New-ESIAccessRuleSpec -Identity $serviceIdentity -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute),
                New-ESIAccessRuleSpec -Identity 'BUILTIN\Users' -Rights ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute)
            )
        }
    }
}

function Set-ESIAclProfile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [ValidateSet('InstallRoot', 'ProgramData', 'Secrets', 'Logs', 'Models')]
        [string]$Profile,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }

    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)

    foreach ($spec in (Get-ESIAclSpecification -Profile $Profile -ServiceAccountName $ServiceAccountName)) {
        $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            $spec.Identity,
            $spec.Rights,
            $spec.InheritanceFlags,
            $spec.PropagationFlags,
            $spec.AccessControlType
        )
        $acl.AddAccessRule($rule) | Out-Null
    }

    Set-Acl -Path $Path -AclObject $acl
    return $true
}

function Set-ESIInstallRootAcl {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$InstallRoot = 'C:\Program Files\EnterpriseSI',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    Set-ESIAclProfile -Path $InstallRoot -Profile InstallRoot -ServiceAccountName $ServiceAccountName
}

function Set-ESIProgramDataAcl {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot = 'C:\ProgramData\EnterpriseSI',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    Set-ESIAclProfile -Path $ProgramDataRoot -Profile ProgramData -ServiceAccountName $ServiceAccountName
}

function Set-ESISecretsAcl {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$SecretsPath = 'C:\ProgramData\EnterpriseSI\Secrets',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    Set-ESIAclProfile -Path $SecretsPath -Profile Secrets -ServiceAccountName $ServiceAccountName
}

function Set-ESILogsAcl {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$LogsPath = 'C:\ProgramData\EnterpriseSI\Logs',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    Set-ESIAclProfile -Path $LogsPath -Profile Logs -ServiceAccountName $ServiceAccountName
}

function Set-ESIModelsAcl {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ModelsPath = 'C:\ProgramData\EnterpriseSI\Models',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    Set-ESIAclProfile -Path $ModelsPath -Profile Models -ServiceAccountName $ServiceAccountName
}

function Test-ESIAclCompliant {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [ValidateSet('InstallRoot', 'ProgramData', 'Secrets', 'Logs', 'Models')]
        [string]$Profile,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        return [pscustomobject]@{ Path = $Path; Profile = $Profile; State = 'FAIL'; Message = 'Directory is missing.' }
    }

    $acl = Get-Acl -Path $Path
    $rules = @($acl.Access)
    $expectedRules = Get-ESIAclSpecification -Profile $Profile -ServiceAccountName $ServiceAccountName

    foreach ($expected in $expectedRules) {
        $matches = $rules | Where-Object {
            $_.IdentityReference.Value -eq $expected.Identity -and
            $_.AccessControlType -eq $expected.AccessControlType -and
            (($_.FileSystemRights -band $expected.Rights) -eq $expected.Rights)
        }

        if (-not $matches) {
            return [pscustomobject]@{ Path = $Path; Profile = $Profile; State = 'FAIL'; Message = ('Missing expected ACL for {0}.' -f $expected.Identity) }
        }
    }

    $userRules = $rules | Where-Object { $_.IdentityReference.Value -eq 'BUILTIN\Users' -and $_.AccessControlType -eq 'Allow' }
    foreach ($userRule in $userRules) {
        if (($userRule.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]'Write, Modify, FullControl, CreateFiles, AppendData') -ne 0) {
            return [pscustomobject]@{ Path = $Path; Profile = $Profile; State = 'FAIL'; Message = 'Users group has write-capable access.' }
        }
    }

    if ($Profile -eq 'Secrets' -and $userRules.Count -gt 0) {
        return [pscustomobject]@{ Path = $Path; Profile = $Profile; State = 'FAIL'; Message = 'Secrets directory must not grant Users access.' }
    }

    return [pscustomobject]@{ Path = $Path; Profile = $Profile; State = 'PASS'; Message = 'ACL matches the expected baseline.' }
}

function Repair-ESIAcls {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$InstallRoot = 'C:\Program Files\EnterpriseSI',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ProgramDataRoot = 'C:\ProgramData\EnterpriseSI',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceAccountName = 'svc_EnterpriseSI'
    )

    Set-ESIInstallRootAcl -InstallRoot $InstallRoot -ServiceAccountName $ServiceAccountName | Out-Null
    Set-ESIProgramDataAcl -ProgramDataRoot $ProgramDataRoot -ServiceAccountName $ServiceAccountName | Out-Null
    Set-ESISecretsAcl -SecretsPath (Join-Path -Path $ProgramDataRoot -ChildPath 'Secrets') -ServiceAccountName $ServiceAccountName | Out-Null
    Set-ESILogsAcl -LogsPath (Join-Path -Path $ProgramDataRoot -ChildPath 'Logs') -ServiceAccountName $ServiceAccountName | Out-Null
    Set-ESIModelsAcl -ModelsPath (Join-Path -Path $ProgramDataRoot -ChildPath 'Models') -ServiceAccountName $ServiceAccountName | Out-Null
    return $true
}

Export-ModuleMember -Function Set-ESIInstallRootAcl, Set-ESIProgramDataAcl, Set-ESISecretsAcl, Set-ESILogsAcl, Set-ESIModelsAcl, Test-ESIAclCompliant, Repair-ESIAcls

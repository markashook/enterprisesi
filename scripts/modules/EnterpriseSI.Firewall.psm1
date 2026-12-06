#Requires -Version 5.1
Set-StrictMode -Version Latest

# Windows Firewall cannot perfectly guarantee per-process loopback isolation in every configuration.
# The primary protection for this package is the explicit loopback-only binding on the services.

function Get-ESIFirewallRuleDefinitions {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Prefix = 'EnterpriseSI-',
        [ValidateRange(1, 65535)][int]$Port = 4000
    )

    $rules = @(
        [ordered]@{ Name = $Prefix + 'ApiGateway-Inbound-Block-NonLoopback'; Direction = 'Inbound'; Action = 'Block'; Protocol = 'TCP'; LocalPort = [string]$Port; RemoteAddress = 'Any'; Description = 'Block non-loopback inbound traffic to the API Gateway. Loopback binding remains the primary protection.' },
        [ordered]@{ Name = $Prefix + 'ApiGateway-Inbound-Allow-Loopback'; Direction = 'Inbound'; Action = 'Allow'; Protocol = 'TCP'; LocalPort = [string]$Port; RemoteAddress = '127.0.0.1'; Description = 'Allow loopback traffic to the API Gateway.' }
    )

    return $rules
}

function New-ESIFirewallRules {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Prefix = 'EnterpriseSI-',
        [ValidateRange(1, 65535)][int]$Port = 4000
    )

    foreach ($definition in (Get-ESIFirewallRuleDefinitions -Prefix $Prefix -Port $Port)) {
        $rule = Get-NetFirewallRule -DisplayName $definition.Name -ErrorAction SilentlyContinue
        if ($rule) {
            $rule | Get-NetFirewallPortFilter | Set-NetFirewallPortFilter -LocalPort $definition.LocalPort -ErrorAction Stop | Out-Null
        }
        else {
            $splat = @{
                DisplayName = $definition.Name
                Direction   = $definition.Direction
                Action      = $definition.Action
                Protocol    = $definition.Protocol
                Description = $definition.Description
                Enabled     = 'True'
                Profile     = 'Any'
            }

            if ($definition.ContainsKey('LocalPort')) {
                $splat['LocalPort'] = $definition.LocalPort
            }

            if ($definition.ContainsKey('RemotePort')) {
                $splat['RemotePort'] = $definition.RemotePort
            }

            if ($definition.ContainsKey('RemoteAddress')) {
                $splat['RemoteAddress'] = $definition.RemoteAddress
            }

            if ($definition.ContainsKey('Program')) {
                $splat['Program'] = $definition.Program
            }

            New-NetFirewallRule @splat | Out-Null
        }
    }

    Remove-ESILegacyApiGatewayFirewallRules -Prefix $Prefix
    return $true
}

function Remove-ESILegacyApiGatewayFirewallRules {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Prefix)

    foreach ($suffix in @('LiteLLM-Inbound-Block-NonLoopback', 'LiteLLM-Inbound-Allow-Loopback')) {
        $name = $Prefix + $suffix
        if (Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue) {
            Remove-NetFirewallRule -Name $name -ErrorAction Stop | Out-Null
        }
    }
}

function Test-ESIFirewallRules {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Prefix = 'EnterpriseSI-',
        [ValidateRange(1, 65535)][int]$Port = 4000
    )

    $result = [ordered]@{}
    foreach ($definition in (Get-ESIFirewallRuleDefinitions -Prefix $Prefix -Port $Port)) {
        $rule = Get-NetFirewallRule -DisplayName $definition.Name -ErrorAction SilentlyContinue
        if ($null -eq $rule) {
            $result[$definition.Name] = [pscustomobject]@{ State = 'FAIL'; Message = 'Firewall rule is missing.' }
        }
        elseif (@($rule | Get-NetFirewallPortFilter | ForEach-Object LocalPort) -notcontains $definition.LocalPort) {
            $result[$definition.Name] = [pscustomobject]@{ State = 'FAIL'; Message = "Firewall rule must use TCP port $Port." }
        }
        else {
            $result[$definition.Name] = [pscustomobject]@{ State = 'PASS'; Message = 'Firewall rule is present.' }
        }
    }

    $result['LoopbackIsolationNote'] = [pscustomobject]@{
        State   = 'WARN'
        Message = 'Windows Firewall may not perfectly enforce per-process loopback isolation. Loopback binding is the primary control.'
    }
    return $result
}

function Repair-ESIFirewallRules {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Prefix = 'EnterpriseSI-',
        [ValidateRange(1, 65535)][int]$Port = 4000
    )

    $status = Test-ESIFirewallRules -Prefix $Prefix -Port $Port
    $missing = @($status.GetEnumerator() | Where-Object { $_.Key -ne 'LoopbackIsolationNote' -and $_.Value.State -eq 'FAIL' })
    if ($missing.Count -gt 0) {
        New-ESIFirewallRules -Prefix $Prefix -Port $Port | Out-Null
    }

    return (Test-ESIFirewallRules -Prefix $Prefix -Port $Port)
}

function Remove-ESIFirewallRules {
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Prefix = 'EnterpriseSI-'
    )

    $rules = Get-NetFirewallRule -PolicyStore ActiveStore -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like ($Prefix + '*') }
    foreach ($rule in $rules) {
        Remove-NetFirewallRule -Name $rule.Name | Out-Null
    }

    return $true
}

Export-ModuleMember -Function New-ESIFirewallRules, Test-ESIFirewallRules, Repair-ESIFirewallRules, Remove-ESIFirewallRules, Remove-ESILegacyApiGatewayFirewallRules

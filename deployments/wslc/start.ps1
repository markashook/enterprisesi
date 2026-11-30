#Requires -Version 5.1
<#
.SYNOPSIS
Sets up WSL containers and starts the documented EnterpriseSI stack.
.DESCRIPTION
The script requests administrator elevation when required to configure WSL.
Feature installation may require a reboot; restart Windows and rerun this script
when requested. Firmware virtualization and a Windows NVIDIA driver supporting
CUDA on WSL must be installed separately if they cannot be used. No Linux
NVIDIA display driver is installed.
.EXAMPLE
.\start.ps1
#>
[CmdletBinding()]
param(
	[string]$Distribution = 'Ubuntu',
	[string]$ComposeFile,
	[string]$EnvFile,
	[ValidatePattern('^[a-z0-9][a-z0-9_-]*$')]
	[string]$ProjectName = 'enterprisesi',
	[switch]$MigrateLegacyData
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$boundParameters = $PSBoundParameters
foreach ($parameterName in @('ComposeFile', 'EnvFile')) {
	if ($boundParameters.ContainsKey($parameterName)) {
		$boundParameters[$parameterName] = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($boundParameters[$parameterName])
		Set-Variable -Name $parameterName -Value $boundParameters[$parameterName]
	}
}

function ConvertTo-PowerShellLiteral {
	param([AllowEmptyString()][string]$Value)
	return "'" + $Value.Replace("'", "''") + "'"
}

function Request-AdministratorElevation {
	$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
	$principal = New-Object Security.Principal.WindowsPrincipal($identity)
	if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
		return $true
	}

	Write-Host 'Administrator privileges are required to configure WSL. Requesting elevation...'
	$forwardedArguments = @()
	foreach ($entry in $boundParameters.GetEnumerator()) {
		if ($entry.Value -is [System.Management.Automation.SwitchParameter]) {
			$forwardedArguments += "-$($entry.Key):`$$([bool]$entry.Value)"
		} else {
			$forwardedArguments += "-$($entry.Key)"
			$forwardedArguments += ConvertTo-PowerShellLiteral -Value ([string]$entry.Value)
		}
	}
	$command = '& ' + (ConvertTo-PowerShellLiteral -Value $PSCommandPath)
	if ($forwardedArguments.Count -gt 0) {
		$command += ' ' + ($forwardedArguments -join ' ')
	}
	$sid = ConvertTo-PowerShellLiteral -Value $identity.User.Value
	$command = "if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $sid) { throw 'Elevation must use the same Windows account because WSL distributions are per-user.' }; $command"
	$command = "`$ErrorActionPreference = 'Stop'; try { $command; exit 0 } catch { Write-Error -ErrorRecord `$_ -ErrorAction Continue; exit 1 }"
	$encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
	$executable = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
	$currentPowerShell = Join-Path $PSHOME $executable
	$elevatedProcess = Start-Process -FilePath $currentPowerShell `
		-Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encodedCommand) `
		-Wait -PassThru
	if ($elevatedProcess.ExitCode -ne 0) {
		throw "Elevated start.ps1 failed with exit code $($elevatedProcess.ExitCode)."
	}
	return $false
}

if (-not (Request-AdministratorElevation)) {
	return
}
. (Join-Path $repositoryRoot 'deployments\wsl2\deployment.ps1')

function Invoke-Native {
	param([string]$Executable, [string[]]$Arguments)
	& $Executable @Arguments | Out-Host
	if ($LASTEXITCODE -ne 0) {
		throw "$Executable failed with exit code $LASTEXITCODE."
	}
}

function Set-Wsl2IfNeeded {
	param([string]$Name)
	$listing = @(& wsl.exe --list --verbose)
	if ($LASTEXITCODE -ne 0) {
		throw "Unable to determine the WSL version for '$Name' (exit code $LASTEXITCODE)."
	}
	$pattern = '^\s*(?:\*\s+)?' + [regex]::Escape($Name) + '\s+.+?\s+(\d+)\s*$'
	$versions = @($listing | ForEach-Object {
		$line = $_ -replace "`0", ''
		if ($line -match $pattern) { $Matches[1] }
	})
	if ($versions.Count -ne 1 -or $versions[0] -notin @('1', '2')) {
		throw "Unable to determine the WSL version for '$Name' from wsl.exe --list --verbose."
	}
	if ($versions[0] -eq '2') {
		Write-Host "WSL distribution '$Name' is already using WSL 2."
		return
	}
	Invoke-Native 'wsl.exe' @('--set-version', $Name, '2')
}

function Invoke-UbuntuScript {
	param([string]$Script, [string[]]$Arguments = @())
	# Windows PowerShell appends CRLF to native stdin; keep its CR inside a comment.
	(($Script -replace "`r`n", "`n") + "`n#") |
		& wsl.exe --distribution $Distribution --user root --exec bash -s -- @Arguments |
		Out-Host
	if ($LASTEXITCODE -ne 0) {
		throw "Ubuntu provisioning failed (exit code $LASTEXITCODE). See the output above."
	}
}

function ConvertTo-WslPath {
	param([string]$WindowsPath)
	$result = & wsl.exe --distribution $Distribution --user root --exec wslpath -a -u $WindowsPath
	if ($LASTEXITCODE -ne 0) { throw "Cannot translate path: $WindowsPath" }
	return ($result -join "`n").Trim()
}

# Use this project's actual Compose definition, not an invented deployment manifest.
if (-not $ComposeFile) {
	$ComposeFile = Join-Path $repositoryRoot 'deployments\wsl2\docker-compose.yml'
}
$ComposeFile = (Resolve-Path -LiteralPath $ComposeFile).Path
if (-not (Test-Path -LiteralPath $ComposeFile -PathType Leaf)) { throw 'ComposeFile must be a file.' }
if ($EnvFile) {
	$EnvFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($EnvFile)
} else {
	$EnvFile = Join-Path (Split-Path $ComposeFile) '.env'
}

$os = Get-CimInstance Win32_OperatingSystem
if ([int]$os.BuildNumber -lt 19044) {
	throw 'Update Windows to Windows 10 build 19044 or newer (Windows 11 recommended), then rerun.'
}
$computer = Get-CimInstance Win32_ComputerSystem
$processors = @(Get-CimInstance Win32_Processor)
if (-not $computer.HypervisorPresent -and
	-not ($processors | Where-Object { $_.VirtualizationFirmwareEnabled })) {
	throw 'Enable CPU virtualization in BIOS/UEFI (and nested virtualization if this is a VM), then rerun.'
}

$restartRequired = $false
foreach ($featureName in @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform')) {
	$feature = Get-WindowsOptionalFeature -Online -FeatureName $featureName
	if ($feature.State -eq 'EnablePending') { $restartRequired = $true }
	elseif ($feature.State -ne 'Enabled') {
		$result = Enable-WindowsOptionalFeature -Online -FeatureName $featureName -All -NoRestart
		$restartRequired = $restartRequired -or $result.RestartNeeded
	}
}
if ($restartRequired) {
	throw 'WSL prerequisites were enabled. Restart Windows, then rerun this installer.'
}
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
	throw 'wsl.exe is unavailable. Install Windows updates, restart Windows, and rerun.'
}

Write-Host 'Updating WSL and enabling WSL 2...'
Invoke-Native 'wsl.exe' @('--update')
Invoke-Native 'wsl.exe' @('--set-default-version', '2')
$installed = @(& wsl.exe --list --quiet)
if ($LASTEXITCODE -ne 0) { throw 'Unable to list WSL distributions.' }
$installed = @($installed | ForEach-Object { ($_ -replace "`0", '').Trim() })
if ($Distribution -notin $installed) {
	Invoke-Native 'wsl.exe' @('--install', '--distribution', $Distribution, '--no-launch')
}
Set-Wsl2IfNeeded -Name $Distribution

# CUDA on WSL uses the Windows NVIDIA driver through /dev/dxg.
# Updating WSL above updates its GPU-capable kernel as well.
Invoke-UbuntuScript @'
set -euo pipefail
source /etc/os-release
if [ "$ID" != ubuntu ]; then
	echo 'Select an Ubuntu WSL distribution.' >&2
	exit 1
fi
if [ ! -e /dev/dxg ]; then
	echo 'No WSL GPU device. Install/update the Windows NVIDIA CUDA-on-WSL driver, restart Windows, and rerun.' >&2
	exit 1
fi
if [ -x /usr/lib/wsl/lib/nvidia-smi ]; then
	/usr/lib/wsl/lib/nvidia-smi
elif command -v nvidia-smi >/dev/null; then
	nvidia-smi
else
	echo 'An NVIDIA GPU and a compatible Windows NVIDIA driver are required for this CUDA deployment.' >&2
	exit 1
fi
'@

Write-Host 'Installing Docker Engine, Compose, and NVIDIA Container Toolkit inside Ubuntu...'
Invoke-UbuntuScript @'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
if command -v docker >/dev/null && docker info --format '{{.OperatingSystem}}' 2>/dev/null | grep -q 'Docker Desktop'; then
	echo 'Docker Desktop already manages this WSL engine. Use deployments/wsl2/install.ps1 instead; do not install a second Docker daemon.' >&2
	exit 1
fi
if command -v docker >/dev/null && command -v nvidia-ctk >/dev/null &&
	docker compose version >/dev/null 2>&1 &&
	docker info --format '{{json .Runtimes}}' 2>/dev/null | grep -q '"nvidia"'; then
	echo 'Using the existing Docker Engine, Compose, and NVIDIA runtime.'
	docker run --rm --gpus all ubuntu:22.04 nvidia-smi
	exit 0
fi
apt-get update
apt-get install -y ca-certificates curl gnupg
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg
source /etc/os-release
printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu %s stable\n' \
	"$(dpkg --print-architecture)" "$VERSION_CODENAME" > /etc/apt/sources.list.d/docker.list
apt-get update
# Do not silently remove an existing container installation and its workloads.
if dpkg-query -W -f='${Status}' docker.io 2>/dev/null | grep -q 'install ok installed'; then
	echo 'Conflicting docker.io package installed. Migrate it to Docker CE before rerunning.' >&2
	exit 1
fi
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey |
	gpg --dearmor --yes -o /etc/apt/keyrings/nvidia-container-toolkit.gpg
curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list |
	sed 's#deb https://#deb [signed-by=/etc/apt/keyrings/nvidia-container-toolkit.gpg] https://#g' \
	> /etc/apt/sources.list.d/nvidia-container-toolkit.list
apt-get update
apt-get install -y nvidia-container-toolkit
nvidia-ctk runtime configure --runtime=docker
echo 'Docker runtime configuration changed; restarting the daemon.'
if [ -d /run/systemd/system ]; then
	systemctl enable docker
	systemctl restart docker
else
	service docker restart
fi
docker info >/dev/null
docker compose version
# Verify GPU access in a container, not merely in the WSL host.
docker run --rm --gpus all ubuntu:22.04 nvidia-smi
'@

Write-Host "Deploying $ProjectName from $ComposeFile..."
$run = {
	param([string]$Executable, [string[]]$Arguments)
	& wsl.exe --distribution $Distribution --user root --exec $Executable @Arguments
	if ($LASTEXITCODE -ne 0) { throw "$Executable failed in WSL with exit code $LASTEXITCODE. See the output above." }
}
Invoke-ContainerDeployment -Runtime docker -ComposeExecutable docker -ComposePrefix @('compose') `
	-ComposeFile $ComposeFile -EnvFile $EnvFile -ProjectName $ProjectName -Run $run `
	-ConvertPath { param($Path) ConvertTo-WslPath $Path } -MigrateLegacyData:$MigrateLegacyData

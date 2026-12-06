# EnterpriseSI Local Runtime and Gateway — MECM/SCCM Application Notes

## Overview

This document describes how to configure the EnterpriseSI Local Runtime and Gateway as a MECM/SCCM application.
The production package uses one [`EnterpriseSI-Manager`](../../docs/engineering/architecture.md#manager-service) Windows service, a
service-account-owned Ubuntu WSLC distro, a dedicated internal WSLC network,
and a loopback-only [API Gateway](../../docs/engineering/architecture.md#api-gateway) endpoint on the configured port. The default is `127.0.0.1:4000`. [Package configuration](../../docs/admin/configuration.md)

## Application Type

- **Type:** Script Installer
- **Platform:** Windows x64 with bundled WSL/WSLC support
- **Requires elevation:** Yes (must run as Local System or equivalent)
- **Offline:** Yes — no Internet access required on the target workstation

## Deployment Type Commands

### Install Command

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

To pass a service account password securely via MECM task sequence variables, use a wrapper script or pass as an encrypted MECM parameter. Do NOT hardcode passwords in the install command. Example with a task sequence variable:

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& { $pw = ConvertTo-SecureString '%SVC_PASSWORD%' -AsPlainText -Force; & '.\scripts\Install-EnterpriseSI.ps1' -ConfigPath '.\config\enterprisesi.package.json' -ServiceAccountPassword $pw }"
```

> **Security note:** Use MECM task sequence variables or Configuration Manager application parameters for sensitive values. Do not embed plaintext passwords in the content source.

### Repair Command

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

### Uninstall Command

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

## Detection Method

- **Type:** Custom Script
- **Script:** `packaging/mecm/detection-method.ps1`
- **Run script as 32-bit process:** No
- **Run script in 64-bit PowerShell host:** Yes

The detection method outputs `"Installed"` and exits 0 if the application is detected. If the application is not detected (or partially installed), the script outputs nothing and exits 0. MECM interprets output presence as detection.

## Application Properties

| Property            | Value                                              |
|---------------------|----------------------------------------------------|
| Name                | EnterpriseSI Local Runtime and Gateway             |
| Publisher           | EnterpriseSI                                       |
| Software version    | See VERSION file in package source                 |
| Category            | Developer Tools / Language [Inference Runtime](../../docs/engineering/architecture.md#inference-runtime)                                  |
| Maximum allowed run time | 60 minutes                                   |
| Estimated installation time | 10 minutes                              |

## Deployment Settings

- **Purpose:** Required (for developer workstations)
- **Action:** Install
- **User experience:** Install for system
- **Logon requirement:** Whether or not a user is logged on
- **Installation behavior:** Install for system

## Content Source

The content source must be the unpacked release ZIP:

```
EnterpriseSI-LocalRuntimeGateway-<version>-win-x64\
├── README.txt
├── VERSION
├── manifest\
├── config\
├── scripts\
├── vendor\
├── docs\
└── packaging\mecm\
```

The content source must be accessible from the distribution point(s). The vendor directories contain all upstream components; no Internet access is required during installation.

## Prerequisites

- Windows x64 compatible with the bundled WSL MSI and WSLC
- x64 architecture
- Hardware virtualization and local Windows feature content for Virtual Machine Platform
- The installer uses the bundled, verified WSL MSI if WSLC is missing. Handle exit code 3010 as a soft reboot and rerun installation after the restart.

## Service Account

The installer creates a local service account `svc_EnterpriseSI`. If your organization requires the password to be set, pass it via a MECM task sequence variable or secure parameter. The installer will fail clearly if a required password is not provided.

## Post-Install Validation

After deployment, run the validation script to confirm correct installation:

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Test-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

## Known Limitations

- **Windows Firewall loopback enforcement:** Windows Firewall cannot guarantee per-process isolation for all loopback traffic. The primary protection is the loopback-only service binding. See `docs/admin/firewall.md` for details.
- **Local administrator bypass:** Local administrators can bypass all workstation-local controls. This package is not a substitute for enterprise-level network controls.
- **WSLC readiness:** A running [Manager Service](../../docs/engineering/architecture.md#manager-service) does not establish authenticated inference. Validate the [API Gateway](../../docs/engineering/architecture.md#api-gateway) and run a chat with an approved offline model.

## Troubleshooting

See `docs/admin/troubleshooting.md` for MECM/SCCM-specific troubleshooting guidance.

Install log: `C:\ProgramData\EnterpriseSI\Logs\Install\install.log`

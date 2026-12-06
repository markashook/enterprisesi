EnterpriseSI Local Runtime and Gateway
======================================

VERSION: See VERSION file
PLATFORM: Windows 10 / Server 2019 x64 and later

CONTENTS
--------
  README.txt              - This file
  VERSION                 - Package version
  manifest/               - Package manifest, dependency lock, hashes, SBOM
  config/                 - Configuration templates and package config
  scripts/                - Install, repair, uninstall, detection, validation scripts
  scripts/modules/        - Reusable PowerShell modules
  vendor/                 - Pinned WSL installer/rootfs, WSLC image tars, and runtime broker
  docs/                   - Administrator and user documentation
  packaging/mecm/         - MECM/SCCM detection method, command files, and application notes

QUICK START (MECM/SCCM)
------------------------
See packaging/mecm/application-notes.md for MECM/SCCM application setup.

Install command:
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json

Repair command:
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json

Uninstall command:
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json

Detection method:
  See packaging/mecm/detection-method.ps1

REQUIREMENTS
------------
- Windows 10 (1809 / build 17763) or later, or Windows Server 2019 or later
- x64 architecture
- Local administrator privileges for install/repair/uninstall
- Internet access NOT required during installation (offline-installable)

ENDPOINTS AFTER INSTALL
-----------------------
  API Gateway:   http://127.0.0.1:4000   (default, requires API key)
  Set the host loopback port in ApiGatewayEndpoint in config/enterprisesi.package.json.
  Inference Runtime: EnterpriseSI-InferenceRuntime:1234 (internal WSLC network only)

SUPPORT
-------
See docs/admin/troubleshooting.md for troubleshooting guidance.

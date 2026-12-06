# Uninstall the managed WSLC package

Run from the extracted package in an elevated 64-bit PowerShell session:

```powershell
.\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

Uninstall asks the running [Manager Service](../engineering/architecture.md#manager-service) to remove the managed WSLC containers, network, and images. It then stops and removes the [Manager Service](../engineering/architecture.md#manager-service), removes package-owned firewall rules and registry state, and cleans up the installation directory. By default it preserves the registered distro and ProgramData, including offline model files, and disables the service account.

| Option | Effect |
| --- | --- |
| -RemoveDistro | Ask the [Manager Service](../engineering/architecture.md#manager-service) to unregister the managed distro. This removes its filesystem. |
| -RemoveProgramData | Delete the managed ProgramData directory, including models, credentials, and logs stored there. |
| -RemoveServiceAccount | Delete the managed Windows service account. |

The bundled WSL host installation is shared system software. Uninstall manages the EnterpriseSI deployment and its selected data. Review C:\ProgramData\EnterpriseSI\Logs\Uninstall\uninstall.log before removing ProgramData.

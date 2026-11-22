# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- WSL2 deployment uses digest-pinned Linux x64 images, Docker NVIDIA reservations,
  and an optional Podman CDI override.
- Added isolated model provisioning, generated LiteLLM model aliases, working
  WebUI gateway settings, health-based startup, and bounded disposable Redis.
- Moved model/WebUI state to Linux-backed named volumes with explicit,
  non-overwriting migration and existing database/project-name checks.
- Added shared engine-resource detection, preserved configurable limits, random
  first-run credentials, bounded logs, and same-user UAC elevation.
- Updated documentation to distinguish the online container lab deployment from
  the offline native Windows package.

## [1.0.0] - Unreleased

### Added
- Initial repository scaffold for EnterpriseSI Local Runtime and Gateway.
- Install, repair, uninstall, detection, validation, and health-check scripts.
- PowerShell modules for accounts, ACLs, firewall, services, config, secrets, logging, and validation.
- Configuration templates for LiteLLM and Ollama.
- MECM/SCCM deployment files.
- GitHub Actions workflows for CI, packaging, and release.
- Dependency manifest and lockfile.
- Administrator and user documentation.
- Pester test scaffolding.

# SystemForge 0.8.0 — Public Beta

Windows maintenance utility built with Windows PowerShell 5.1 and WPF, using the original AimForge Neon Arena theme.

## Installation
Download the Windows x64 executable from Releases and open it. Administrator privileges are required only for selected maintenance operations. The optional installation package creates desktop and Start menu shortcuts in the current user profile.

## Features
- System dashboard and local CPU, RAM and disk monitoring.
- Conservative temporary-file scanning, exclusions and Recycle Bin cleanup.
- Installed application inventory, multi-selection and sequential official uninstallers with individual exit codes and inventory checks.
- Driver inventory, official Windows Update driver search and selective installation, driver export and compatible driver reinstallation from backups.
- Startup management with backups, power plans, process and service inventory, disk analysis, duplicate detection and system repair tools.
- Local activity history and GitHub update checks with SHA-256 integrity verification.

## Limitations
Public beta: Windows runtime behavior must be validated. Residual files and registry keys are review-only. GPU counters and ACPI temperatures depend on hardware; ACPI is not necessarily a CPU/GPU sensor. No indiscriminate registry cleaning, forced driver downgrades or promised gaming speedups. No digital signature yet; hashes verify integrity but do not replace code signing. Some advanced functionality, including multilingual UI, full installer registration and advanced per-game profiles, remains incomplete.

## 0.8.0 changes
Native CLR-backed WPF rows, multiple selection, individual uninstall results, contextual action panels, driver backup selection and reinstallation, cached exclusion checks, more conservative cleanup, original power-plan preservation and per-user shortcuts.

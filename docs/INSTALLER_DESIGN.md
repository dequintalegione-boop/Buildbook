# Buildbook Windows installer

`scripts/install-buildbook.bat` is an ASCII/CRLF launcher. It only configures the console and delegates all user-facing work to the UTF-8-with-BOM PowerShell installer.

`install-buildbook.ps1` supports `auto`, `install`, `update` and `repair` modes. It obtains the current `main` commit from the official GitHub repository, downloads it into a unique temporary directory with three attempts, validates the archive structure, checks Node.js 22+, and verifies that the target is writable and has free space.

Before replacing an existing installation the installer takes an application backup, stops only a Buildbook host whose command line belongs to the selected installation, and copies files with user data, `.env`, dependencies and logs excluded. The metadata file is written atomically and is marked `completed` only after the local host responds successfully. If the new host fails, the previous copy is restored automatically.

Diagnostics are written to `%LOCALAPPDATA%\Buildbook\logs\install.log`; temporary packages are removed in `finally`. A lock file prevents concurrent installer runs.

Exit codes: `0` success, `1` general error, `2` host failure, `3` download failure, `4` dependency failure, `5` cancelled, `6` another installer is running, `7` rollback completed, `8` package validation failure, `9` insufficient disk space, `10` rollback failure.

<p align="center">
  <img src="Assets/Mark.png" width="92" height="92" alt="PIP-in app icon">
</p>

<h1 align="center">PIP-in</h1>

<p align="center">
  A native macOS app for finding, installing, and managing Python packages with pip.
</p>

<p align="center">
  <strong><a href="https://github.com/msalty/pipin/releases/download/v1.0.0/PIP-in-1.0.0-macOS-universal.zip">Download PIP-in 1.0.0 for Mac</a></strong><br>
  macOS 14 or later · Apple silicon and Intel · ZIP, 1.94 MB
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="https://github.com/msalty/pipin/releases/tag/v1.0.0">Release notes</a> ·
  <a href="#build-and-run">Build from source</a> ·
  <a href="#choose-a-python-environment">Environments</a> ·
  <a href="#explore-dependencies">Dependency trees</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a>
</p>

![PIP-in Discover in light mode, showing Python essentials, popular projects, and the Browse all PyPI button](docs/screenshots/discover.png)

PIP-in shows which Python environment you're working in, what's installed there, and which packages depend on each other. Search PyPI, choose a version, and review the interpreter path and pip command before making a change.

## Install

1. [Download the universal Mac app](https://github.com/msalty/pipin/releases/download/v1.0.0/PIP-in-1.0.0-macOS-universal.zip) and double-click the ZIP to extract it.
2. Drag **PIP-in.app** into **Applications** and open it.
3. Select a Python environment in the sidebar. You'll need [Python 3.8 or later](https://www.python.org/downloads/macos/) with pip to manage packages. The prebuilt app doesn't require Xcode.

> [!IMPORTANT]
> PIP-in 1.0.0 is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. Review [Apple’s guidance for downloaded apps](https://support.apple.com/en-us/102445) before deciding whether to open it. The [release notes](https://github.com/msalty/pipin/releases/tag/v1.0.0) include the ZIP’s SHA-256 checksum.

## Build and run

You'll need macOS 14 Sonoma or later, Xcode 16 or later with its command-line tools selected, and [Python 3.8 or later](https://www.python.org/downloads/macos/). Package changes require pip in the selected environment.

```sh
git clone https://github.com/msalty/pipin.git
cd pipin
./scripts/build.sh
open PIP-in.app
```

The script builds a release version for your Mac, bundles the artwork, and signs the app locally. You can drag **PIP-in.app** into **Applications**. To work on the source, open [Package.swift](Package.swift) in Xcode.

## Choose a Python environment

1. Click the Python version at the bottom of the sidebar. The menu shows the detected source and access level for each installation.
2. Choose an existing environment or select **Create Virtual Environment…** and give it a new folder. For a project with a `.venv` folder, use **Choose Python or Environment…**.
3. Open **Installed** to check the package list. Switching environments changes which packages you see and where pip runs.

| Menu label | What it means |
| --- | --- |
| **Editable** | PIP-in can request changes. Your permissions and pip configuration still apply. |
| **Read-only** | The installation is externally managed, belongs to Apple developer tools, or lacks pip. You can inspect packages and create a separate environment. |

PIP-in checks common locations for Python.org, Homebrew, Xcode, uv, pyenv, Conda, Poetry, pipx, and virtual environments. It runs candidate interpreters to read their metadata and infers the source from local files and paths. Only add interpreters you trust.

## Find and manage packages

- **Discover** offers curated collections and a rotating selection under **More to explore**. Type at least two characters to search the PyPI index. Choose **Browse all PyPI** to filter by initial and page through the full directory.
- **Install** offers the latest compatible release by default. Enter an exact version to pin the install. Use **⌘I** if you already know the project name.
- **Installed** shows versions, locations, dependencies, and commands. **Apps & commands** filters the list to packages with console or GUI entry points.
- **Updates** checks for compatible releases in the selected environment. Review and update packages individually.
- **Favorites** saves starred packages between launches. **Activity** records pip output and errors for the current session.

<details>
<summary>Screenshot of the Data Science collection</summary>

![Data Science packages with installed versions for Jupyter, JupyterLab, and Notebook alongside packages available to install](docs/screenshots/data-science.png)

</details>

## Explore dependencies

Open **Installed → Dependency trees** and expand a package. **Direct** indicates an explicit install recorded by pip. **Shared by** counts the immediate parents of a dependency. Search for a package to start a tree there, even if it usually appears several levels down.

![PIP-in in dark mode with Jupyter and ipywidgets expanded, showing shared dependencies and version numbers](docs/screenshots/dependencies.png)

### Remove a package and review unused dependencies

An ordinary uninstall keeps dependencies. If PIP-in finds cleanup candidates, the confirmation window lists their names and versions. Select **Also remove unused dependencies** to include them.

PIP-in considers only dependencies of the package you're removing. It protects packages still referenced by other installations, direct installs recorded by pip, core packaging tools, direct URL installs, and packages without pip ownership records. It rechecks the environment before removal and stops cleanup if it detects unexpected changes.

> [!IMPORTANT]
> Review the list before confirming. Package metadata can't tell whether a standalone script imports a library. Older installs and optional extras may have incomplete records. If cleanup is unavailable, you can still uninstall the selected package. If pip fails partway through, check **Activity** and refresh **Installed**.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘F | Search the current view |
| ⇧⌘F | Search PyPI |
| ⌘I | Install by name |
| ⌘U | Check for updates |
| ⌘R | Rescan environments and packages |

## Network and package sources

The first search or directory visit downloads project names from the [PyPI index](https://docs.pypi.org/api/index-api/). PIP-in caches the list in `~/Library/Caches/PIP-in` for a day and can reuse an older copy offline. Opening an uninstalled project fetches its [PyPI metadata](https://docs.pypi.org/api/json/).

Installs and update checks use the selected Python's pip configuration, which may point to a different index. Update checks send installed package names to that index. PIP-in invokes Python directly without a shell or elevated privileges. Package builds can run code, so review the source and use a virtual environment for new projects.

## Development and tests

[Sources/PIPin](Sources/PIPin) contains the SwiftUI interface. [Sources/PipCore](Sources/PipCore) handles interpreter discovery, pip operations, dependency analysis, and PyPI search.

```sh
# Local tests, including interpreter discovery
swift test

# Include live PyPI search, pagination, and package lifecycle tests
LIVE_TEST=1 swift test -c release
```

The live tests require internet access and a Python installation with `venv` support. They install, update, and remove packages in temporary environments and check that cleanup preserves a separately installed dependency.

## License and credits

PIP-in is released under the [MIT License](LICENSE). [BrewUI](https://github.com/Homebrew/BrewUI) inspired the workflow. Project logos, including the Python logo in the featured illustration, come from [Devicon](https://github.com/devicons/devicon) under its [MIT license](Assets/Devicon-LICENSE.txt). Names and logos belong to their respective projects.

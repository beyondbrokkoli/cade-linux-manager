# CaptureAge (CA:DE) Linux Manager

A toggle-driven Bash manager for installing, upgrading, uninstalling, and integrating **CaptureAge** with **Age of Empires II: Definitive Edition** (Steam AppID `813780`) on Linux via Proton.

It builds on community guides and fixes common Linux integration headaches—including broken Windows path escaping, stale script collisions, secondary Steam library detection, and Proton version changes.

## Features

- **Dynamic Proton Resolution:** Reads Steam's `compatdata/813780/config_info` at runtime. When you switch or update Proton in Steam, your scripts keep working automatically without editing paths.
- **Clean Uninstall (`--clean`):** Runs CaptureAge's silent uninstaller, removes leftover prefix directories and old scripts, and clears stale Windows registry keys.
- **Safe Prefix Upgrade (`--upgrade-prefix` / `--extras`):** Configures `win10`, installs `d3dcompiler_47`, and optionally adds `corefonts` via `protontricks` (supports native and Flatpak).
- **In-Game Integration (`--register`):** Writes the `captureage://` Windows URL protocol and `App Paths` registry keys so the in-game **"Watch with CaptureAge"** button works seamlessly.
- **Windows-Like Shell Tools (`--scripts`):** Installs `captureage`, `aoe2-explorer`, and `aoe2-shell` into `~/.local/bin/`.
- **Optional Browser Links (`--url-handler`):** Registers a user-local `aoe2de://` MIME handler (no `sudo` required).
- **Dry-Run Mode (`--dry-run`):** Preview detected paths and commands before changing anything.

---

## Prerequisites

- **Age of Empires II: Definitive Edition** installed via Steam and launched at least once.
- **Proton Experimental** or **GE-Proton** recommended (see [Proton Compatibility Note](#proton-compatibility-note)).
- `curl` and `protontricks` (native or Flatpak) if using `--upgrade-prefix`.
- `~/.local/bin` in your `$PATH`.

---

## Quick Start

```bash
git clone [https://github.com/beyondbrokkoli/cade-linux-manager.git](https://github.com/beyondbrokkoli/cade-linux-manager.git)
cd cade-linux-manager
chmod +x cade-manager.sh

# 1. Preview detected Steam, prefix, and Proton paths
./cade-manager.sh --all --extras --dry-run

# 2. Run clean install, prefix upgrade, registry integration, and shell tools
./cade-manager.sh --all --extras
```

### Launching CaptureAge

1. Start **Age of Empires II: Definitive Edition** via Steam and wait for the main menu to load.
2. Go to **Single Player → Load Game → Replays**, select a replay, and click **Watch with CaptureAge**.

---

## Command-Line Toggles

| Flag | Description |
|---|---|
| `--all` | Runs `--clean --upgrade-prefix --install --register --scripts`. |
| `--clean` / `--uninstall` | Detects and removes existing CaptureAge files, registry keys, and old wrapper scripts. |
| `--upgrade-prefix` | Sets the `813780` prefix to `win10` and installs `d3dcompiler_47`. |
| `--extras` | Used with `--upgrade-prefix`: also installs `corefonts`. |
| `--install` | Downloads and runs the latest CaptureAge installer in the `813780` prefix. |
| `--installer PATH` | Uses a local `CaptureAgeSetup.exe` instead of downloading. |
| `--register` | Writes Windows `captureage://` protocol and `App Paths` registry keys. |
| `--scripts` | Installs `captureage`, `aoe2-explorer`, and `aoe2-shell` into `~/.local/bin/`. |
| `--url-handler` | Installs the Linux `aoe2de://` desktop MIME handler (no `sudo` required). |
| `--virtual-desktop` | Makes `captureage` default to Wine's virtual desktop mode. |
| `--res WxH` | Sets virtual desktop resolution (default: `1920x1080`). |
| `--steamapps PATH` | Overrides auto-detected `steamapps` directory. |
| `--proton PATH` | Overrides auto-detected Proton executable. |
| `--yes` / `-y` | Skips confirmation prompts. |
| `--dry-run` | Prints planned actions without modifying the system. |

### Common Workflows

```bash
# Switched Proton versions in Steam? Launch AoE2:DE once, close it, then re-register:
./cade-manager.sh --register --scripts

# Enable clicking aoe2de:// spectator links from your web browser:
./cade-manager.sh --url-handler

# Completely uninstall CaptureAge and all helper scripts:
./cade-manager.sh --clean
```

---

## Installed Shell Helpers

Running `--scripts` creates three wrappers in `~/.local/bin/` that automatically attach to the `813780` prefix using AoE2:DE's active Proton version:

- **`captureage [--desktop|--no-desktop] [--res WxH] [--log] [--obs]`** — Launches CaptureAge directly inside the prefix.
- **`aoe2-explorer [--classic] [win_path]`** — Opens Wine's built-in `explorer.exe` (or `winefile` with `--classic`) inside the prefix without installing extra packages.
- **`aoe2-shell [command]`** — Runs built-in Windows utilities inside the prefix (`aoe2-shell cmd`, `aoe2-shell taskmgr`, `aoe2-shell regedit`, `aoe2-shell winecfg`).

---

## OBS Studio

CaptureAge runs as a standard desktop window, so **OBS Window Capture** (PipeWire on Wayland or XComposite on X11) works out of the box. If you prefer Vulkan game capture, launch with `captureage --obs` (sets `OBS_VKCAPTURE=1`).

---

## Troubleshooting

### Proton Compatibility Note
If you use a Steam Linux Runtime (`-slr`) container build such as `proton-cachyos-slr` and experience Steam freezes or CaptureAge flickering/closing:

1. Close AoE2:DE and clear any stuck Wine processes or lock files:
   ```bash
   pkill -fi 'CaptureAge|AoE2DE|wineserver' || true
   rm -f ~/.local/share/Steam/steamapps/compatdata/813780/pfx.lock
   ```
2. In Steam, open **Age of Empires II: Definitive Edition → Properties → Compatibility**, force **Proton Experimental** (or **GE-Proton** / native `proton-cachyos`), launch AoE2:DE once to the main menu, and close it.
3. Re-register integration without virtual desktop mode:
   ```bash
   ./cade-manager.sh --register --scripts
   ```

### Harmless `Xalia.Win32.HwndProvider` Errors
Stack traces mentioning `Xalia.Win32.HwndProvider` or `win32_process_name` in terminal output come from Proton's Wine Mono accessibility helper when an installer window closes and can be safely ignored.

---

## Credits & Acknowledgments

This tool builds on the work of the Linux AoE2 community:

- **[aoe2ct/cade-linux-installer](https://github.com/aoe2ct/cade-linux-installer/)** — Unofficial CA:DE Linux installer script.
- **[Kjir's CaptureAge on Linux Gist](https://gist.github.com/Kjir/dadb0a2bc1a71aa265cfdbecaf7569b8)** — Original manual Linux setup instructions and `aoe2de://` URL helper workflow.
- **[TeknoHamster's Gist](https://gist.github.com/TeknoHamster/d8b2f90a1cd618074aa1e35c81e7bc4b)** — Windows `captureage://` registry keys enabling the in-game "Watch with CaptureAge" button.

## Disclaimer

This is an unofficial community tool provided AS IS and is not affiliated with CaptureAge, Forgotten Empires, or Microsoft. Using CaptureAge is subject to the [CaptureAge Terms of Service](https://captureage.com/terms).

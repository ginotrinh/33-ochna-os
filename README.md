# OchnaOS

A personal Linux distribution for a Lenovo ThinkPad P50. It is built from a kernel.org LTS kernel, a minimal Ubuntu 26.04 base and a custom desktop, `ochna-aero`, which is a soft fork of COSMIC. Every package is built on GitHub Actions; the machine installs updates from a signed apt repository.

## Big picture

```mermaid
flowchart LR
    subgraph CI["GitHub Actions"]
        K["kernel<br/>kernel.org LTS → .deb"]
        D["desktop<br/>COSMIC + ochna-aero patches<br/>theme, icons, ochna-update"]
        B["base<br/>mmdebstrap image<br/>(VM tests)"]
        A["apt<br/>sign + publish"]
    end
    R[("GitHub Releases<br/>kernel debs")]
    P[("GitHub Pages<br/>signed apt repo")]
    M["ThinkPad P50<br/>sudo ochna-update"]
    K --> R
    R --> B
    D --> B
    R --> A
    D --> A
    A --> P
    P --> M
```

## Phases

| Phase | Scope | Status |
|---|---|---|
| 1. Kernel and CI | LTS kernel as `linux-image`/`linux-headers` debs, NVIDIA 580 builds against it, weekly workflow, GitHub Releases | done, weekly-run check pending |
| 2. Base | Ubuntu 26.04 image with `mmdebstrap`, UEFI + `systemd-boot`, NetworkManager, SSH, apt | done |
| 3. Desktop, round 1 | `ochna-aero`: theme, left round window buttons, dock glow, frosted glass, WhiteSur icons, no COSMIC branding | done |
| 4a. Kernel updates | new kernels land on the ESP, old entries stay bootable | done |
| 4b. Signed apt repo | `ochna-archive-keyring`, `linux-ochna`, `ochna-update`, repo on GitHub Pages | done |
| 4c. Installer, round 1 | `ochna-install`: live USB image or a running Linux, tested in QEMU | done |
| 4c. Installer, round 2 | installed on the P50's SATA SSD from the running Ubuntu: Wi-Fi, audio, battery, restart work | done |
| 5. P50 hardware, round 1 | NVIDIA 580 driver as the opt-in package `ochna-p50-nvidia`: render offload on the Quadro M2000M, panel on Intel | done |
| **5. P50 hardware, round 2** | **Bluetooth audio: PipeWire BlueZ plugin in the image, the greeter leaves Bluetooth devices to the user session** | **done ◀ current: running on the P50** |
| 3, later rounds | own icon set, Liquid Glass rim, global menu, tuning on the real machine | planned |

## Layout

| Path | Content |
|---|---|
| `kernel/` | kernel config, build, VM test |
| `base/` | base image build, rootfs overlay, VM tests |
| `desktop/` | COSMIC components, patches, rebrand, theme, icons |
| `tools/ochna-update/` | update command (Rust) |
| `packaging/` | keyring, `linux-ochna`, apt repo build, key rotation |
| `.github/workflows/` | `kernel`, `desktop`, `base`, `apt` |
| `docs/` | SPEC, plan, asset licences |

## Update a machine

```sh
sudo ochna-update          # update; exit 0 updated, 3 nothing new, 1 error
sudo ochna-update --check  # list changes only
```

## License

GPL-2.0 (`LICENSE`). Third-party assets keep their own licences, listed in `docs/ASSETS.md`.

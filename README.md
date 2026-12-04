# VORTEX-IOS26-SWEET

Port experimental de **iOS 26.6.2 (23G90)** al **Redmi Note 10 Pro (sweet, SM7150 / Snapdragon 732G)**, sobre el
trabajo de DC28088 (`ios-sweet`, a669078) y Bergamota (37a7a7a), con XNU `xnu-12377.121.6`.

> Experimental. No es un sistema para uso diario: el modelo de seguridad de Apple está desactivado en gran parte, la
> raíz de iOS ocupa `userdata` (borra Android) y no hay SEP, Face ID, Apple ID ni App Store.

## Estado (2026-12-04, visto en un sweet real)

| | |
|---|---|
| Arranque | `fastboot boot` del shim (solo RAM) → XNU → raíz HFSX en `userdata` → launchd → **pantalla de bloqueo e inicio de iOS 26.6.2** |
| Táctil | Funciona (deslizar, abrir Ajustes, General → Información: "iOS 26.6.2", "iPhone 11") |
| USB / SSH | CDC-ECM → SSH `root@192.168.7.2` (en Windows: usbipd-win + WSL) |
| GPU Adreno 618 | Arriba en el kernel (fence 29/29, DCVS 800 MHz). **Sin Metal en userspace:** todo se dibuja en la CPU |
| Bluetooth | Controlador WCN3990 arriba en el kernel (patch + NVM, 3 Mbaud). No verificado en Ajustes |
| Carga | Límite de corriente según la fuente (modo 2) |
| Lento / se congela | Ajustes se congeló en vx26b. Faltan Metal, audio y AMP (userspace de DC28088 compilado en macOS) |
| No funciona | Wi-Fi, módem, cámaras, micrófono, RTC (hay que poner la hora por SSH) |

Detalle con evidencias: [docs/BUILD-REPORT.md](docs/BUILD-REPORT.md) §8-§11. Plan: [docs/ROADMAP.md](docs/ROADMAP.md).
Receta de la mejor imagen de DC28088: [docs/RECETA-26cF.md](docs/RECETA-26cF.md).

## Flujo

| Paso | Script |
|---|---|
| Copia de seguridad (solo lectura, OrangeFox) | `scripts/backup-sweet-partitions.sh` |
| Kernel | CI de GitHub en el fork `ios-sweet` (`xnu26.yml`, KDK 26.5); auditoría ISA `scripts/isa-audit.sh` |
| ADT + imágenes shim | `scripts/build-boot-images.sh` (ADT con las herramientas de Bergamota **37a7a7a**: el kernel busca `/sweet-ufs`, no `/bergamota-ufs`), `scripts/build-boot-images-vx26.sh` |
| Raíz iOS | `scripts/prepare-ios26-root-user.sh` (dmgs de Apple verificados con el BuildManifest) + `sudo scripts/build-ios26-root-sudo.sh` (Renegade) |
| Flasheo de `userdata` | `scripts/flash-ios26-root.sh` (solo comprueba; escribe solo con `--flash` y `VX_CONFIRM=borrar-userdata`) |
| Arranque | `scripts/fastboot-boot-image.sh NAME` |
| USB / log | `scripts/sweet-usbnet-up.sh`, `scripts/install-sweet-usbnet-udev.sh`, `scripts/sweet-log-recv.py` |
| Firmware del teléfono (GPU/BT/…) | `scripts/pull-sweet-firmware.sh` (solo lectura) |
| Herramientas iOS | `userspace/vxreboot` (reinicio limpio a normal/recovery/fastboot), `userspace/vxdmesg` |

Linux / HakiOS (experimentos de build): `scripts/validate-ios26-sweet-series.sh`, `scripts/build-hakios-kernel.sh`,
`scripts/build-sweet-ios26-linux.sh`, `boards/sweet/`, `patches/linux-build/`.

## Qué NO hay en este repositorio
Nada de Apple ni de Qualcomm/Xiaomi: ni IPSW, dmgs, DeviceTree/ADT, kernels compilados, imágenes de arranque, raíces,
firmware, ni copias de particiones. Todo se genera en tu máquina desde fuentes legítimas (los scripts verifican
hashes) y queda en `~/VORTEX-IOS26/private`. Los logs y fotos del teléfono tampoco se suben.

Créditos: DC28088 (`ios-sweet`), Bergamota, HakiOS (`hakios-xnu-kernel`), Apple (XNU, APSL 2.0).

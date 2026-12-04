# Receta de la imagen 26cF/26cJ de DC28088 (reconstruida de refs/dc-ios-sweet NOTES.md, a669078)

Las líneas (L…) se refieren a `refs/dc-ios-sweet/NOTES.md`. La reconstrucción es de un subagente y fue revisada; las longitudes de 26bT (600 B) y 26cJ (590 B) coinciden con NOTES.

## Cmdline 26cF
```
debug=0xc serial=1 keepsyms=1 rd=ufsroot0 ufsrw=1 rootrw=1 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin launchd_unsecure_cache=1 wdt=-1 sweetusb=2 sweetarm64e=1 launchd_disable_all_timeouts=1 -v sweetearlyfb=1 cpus=8 sweetfb_scale=2 sweetpmem=1 sweetsmmuprobe=1 sweetsmmuwlan=1 sweetbt=1 sweetbtfast=1 sweetbtibs=1 sweetbtsk=1 sweetamp=2 sweetvaudio=1 sweethaptic=3 sweetcharge=2 sweetfiles=1 sweetgpu=9 sweetmtl=2 sweetgles=0 sweetwptrkick=1 sweetfb_hz=60 sweetfb_mdp=1 sweetfb_flip=1 sweetjetsamlimits=0 sweetbb=1 sweetfb_hw=1 sweetfb_ec=3 sweeticr=1 sweetbuild=2695
```
26cJ = 26cF − `sweetbuild` + `sweetsbmps=1`; además requiere `/var/local/sweet-sb-keeppages`=1.

Cadena: 26cF ← 26cE ← 26cC ← 26cB ← 26bZ ← 26bY ← 26bX ← 26bU ← 26bR… ← 26bHb ← 26bD ← 26bC ← 26bB ← 26b9 ← 26b8 ← 26b7 ← 26b6 ← 26b5 ← 26b4/26b3 ← 26a1 ← 26c8 ← 26r8 (L5–L1857).
Eslabones ambiguos: 26b4 (sin cmdline escrita, L1771), 26bF/26bG (sin imagen de origen; irrelevante porque 26bU quita sweetdtlog) y 1 byte sin explicar en 26bC.

## ADT `sweet-n104-2x-wbgb.adt`
- Base: mkadt de Bergamota anterior al cambio de nombres (aquí: 37a7a7a).
- **w:** `tools/adt-add-wlan.py`.
- **b:** `tools/adt-add-bluetooth.py IN OUT <fw>`, con `crbtfw21.tlv` y `crnv21.bin` de la partición `bluetooth` (L1813-1814).
- **g:** `tools/sweet-adreno-firmware.py` con `a618_gmu.bin`, `a630_sqe.fw` y `a615_zap.mdt/.b02` de `/vendor/firmware` (L1772-1774).
- **b (segunda):** `tools/adt-add-baseband.py` (L1144).
- Firmware fuera del ADT: `/var/local/fw/modem` (321 ficheros), `/var/local/fw/rmtfs/*.img` y `/var/local/fw/adsp` (L1817-1820).

## Userspace (todo se compila en GitHub CI macOS con xcrun/codesign)
| Pieza | Workflow |
|---|---|
| SweetMetal2.bundle | `native-metal.yml` |
| wland 0239 (módem/BT) | `wifi-0239.yml` |
| wland-0225 + SweetAudio.driver | `audio.yml` |
| BlueTool stub | `bt.yml` |
| sweetfp26.dylib | Bergamota `sweetnet26.yml` |
| sweet-mtlfail.dylib, sweet-icr-log.dylib | `tools.yml` |
| SSH | `ssh.yml` |

Se instalan con `sweet-install-metal2.sh` y `prepare-sweet-*.py`. `pkg26.sh`, `session.sh` y `checkboot.sh` no están en el repo.

## Reloj
No hay RTC útil y el reloj arranca en el epoch. Workaround: `date -u -s @EPOCH` por SSH en cada arranque (L387-388). El 0166 `sweetSetCalendarFromRtc` no lo arregla en iOS 26.

## Peligroso (evitar)
| Argumento o acción | Efecto | Referencia |
|---|---|---|
| `sweetsbcpu=6` | Se cuelga; el reset posterior dañó HFS | L121 |
| `sweetm2who=3` / `metal_profile=1` | Bucle de reinicios | L43 |
| `sweetfb_blsvc=1` | backboardd SIGSEGV | L1472 |
| `sweetfb_zc*` | Pantalla negra | L644 |
| `serial=3` | Poller al 100 % de un núcleo; usar `serial=1` | L1364 |
| `cpus=1` | No llega a PID 1 | L1861 |
| `sweetmtl=2` sin un bundle compatible | Bucle de reinicios | L1731 |
| Kernel RELEASE | No arranca | L232 |
| `dd` de `/dev/rufsroot0` en vivo | Cuelga el teléfono | L1833 |

Arrancar siempre después de `fsck -n` = 0.

## Clasificación para VORTEX (nuestro kernel ya tiene los parches 2000-2029)
- **A. Solo cmdline, sin userspace ni ADT nuevo:**
  - `serial=1` (quita el poller al 100 %).
  - Pantalla: `sweetfb_scale=2 sweetfb_hz=60 sweetfb_mdp=1 sweetfb_flip=1 sweetfb_hw=1 sweetfb_ec=3`.
  - `sweetpmem=1 sweetjetsamlimits=0 sweetcharge=2 sweetfiles=1`.
- **B. ADT nuevo con firmware del teléfono** (vendor/bluetooth siguen intactos):
  - `sweetgpu=9` (Adreno).
  - `sweetbt*` (Bluetooth).
  - `sweethaptic=3` (`/product/haptics`).
  - `sweetsmmu*` / `sweetbb` (módem).
- **C. Userspace de CI macOS** (requiere publicar workflows en el fork; pedir autorización):
  - Metal (`sweetmtl=2`).
  - Audio (`sweetamp=2 sweetvaudio=1`).
  - `sweeticr` / `sweetsbmps` con sus dylibs.

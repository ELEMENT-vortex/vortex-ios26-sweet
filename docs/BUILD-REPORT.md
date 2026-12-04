# BUILD-REPORT — VORTEX iOS 26 sweet (2026-12-03, WSL2 Ubuntu 24.04, sin sudo)

Todo comando está en un script de `VORTEX-IOS26-SWEET/scripts/`. Cada log de `VORTEX-IOS26-SWEET/logs/` termina en `EXIT CODE: n`.
Los logs no van al repo (están en `.gitignore`) y viven en ese directorio local.
**Ningún resultado de esta tabla se obtuvo en el teléfono.** El teléfono no se conectó ni se flasheó.

## 0. Toolchain (sin root)
`source ~/VORTEX-IOS26/toolchain/env.sh`

| Componente | Origen |
|---|---|
| clang/lld/llvm 20, qemu-system-aarch64 8.2, AAVMF, uuid-dev, mkbootimg, ipxe-qemu | `.deb` de Ubuntu extraídos con `dpkg -x` en `toolchain/root` |
| autoconf 2.72, automake 1.16.5, libtool 2.4.7 | compilados desde fuentes GNU en `toolchain/autotools` |
| iPhoneOS16.5.sdk (solo cabeceras) | theos/sdks `0222fd5` |

Hay tres wrappers:
- `hostbin/clang`: añade `uuid.h`.
- `hostbin/qemu-system-aarch64`: añade `-L` para las ROM.
- `pystub/gki`: stub para que `mkbootimg` funcione.

## 1. Resultados

| # | Prueba | Comando / script | Log | Exit | Resultado |
|---|---|---|---|---|---|
| 1 | Kernel HakiOS 12377 base (BCM2837), Linux | `build-hakios-kernel.sh` | `hakios-baseline-qemu-virt-*193312.log` | **0** | 18 473 744 B, "Darwin Kernel Version 12377.121.6" |
| 2 | Arranque QEMU del kernel base de HakiOS (prueba propia de HakiOS) | `make qemu-boot` | `qemu-boot-baseline-aavmf-193944.log` | 1 | 109 ok / 1 FAIL. Falta la línea de log "2 processors running", aunque la prueba 97 "threads run on both processors at once" pasa. Se registra como FAIL. |
| 3 | `make check` de HakiOS con la placa sweet | `make -j3 check` | `make-check-sweet-aavmf-194912.log` | ver §5 | |
| 4 | Kernel HakiOS + paquete de placa sweet | `HAKIOS_TREE=work/hakios-sweet build-hakios-kernel.sh` | `hakios-sweet-board-*193908.log` | **0** | `boards.py check`: "3 boards, 3 SoCs: ok" |
| 5 | Serie iOS 26 sweet sobre xnu-12377.121.6 | `validate-ios26-sweet-series.sh` | `ios26-sweet-series-*200101.log` | **0** | `applied=302 dxb_skipped=2 fatal=0` |
| 6 | **Kernel SWEET iOS 26 compilado y enlazado en Linux** | `build-sweet-ios26-linux.sh` | `sweet-ios26-linux-build-*200121.log` + `sweet-ios26-make-*200121.log` | **0** | Ver §2 |
| 7 | Reproducción desde cero (pasos 5 y 6 sobre un árbol borrado) | — | `repro-from-scratch-a55-200101.log` | **0** | El 6 es la compilación de esta misma ejecución. No es reproducible bit a bit: la cadena de versión lleva fecha y hash del árbol |
| 8 | Auditoría ISA para SM7150 | `isa-audit.sh` | `isa-audit-a55-final.txt` | **0** | 0 instrucciones fuera de ARMv8.2+RCPC |
| 9 | Prueba en QEMU del kernel SWEET | Bergamota `mkpayload.py` + `qemu-bergamota.py` | `qemu-sweet-ios26-kernel-a55-200817.log`, `qemu-sweet-a55-run2-*.{log,txt}` | 3 (panic) | Ver §3 |
| 10 | Shim (`fastboot boot` v2) con la DTB local de sweet | `make` en `shim-test/` | `shim-build-194414.log` | **0** | Cabecera v2 verificada con `unpack_bootimg`. Es diagnóstico, sin payload, y **no se arrancó** |

## 2. El kernel SWEET en Linux

Binario: `ARTIFACTS/kernel/kernel.development.sweet.a55.linux-lld`

| Propiedad | Valor |
|---|---|
| sha256 | `64209f8c…7152b` |
| Tamaño | 19 871 728 B |
| Formato | Mach-O arm64 EXECUTE, plataforma macOS (PLATFORM=MacOSX, igual que dxb) |
| `__TEXT` | 0xfffffe0007004000 |
| Símbolos `sweet_*` | 1 353 |
| Cadenas que comprueba la CI de `xnu26.yml` | `SWEET CPUFREQ`, `SWEET GPU: GPUCC audit v2`, `SWEET RENDER: Metal plugin`: todas presentes |

### Correcciones necesarias para compilar en Linux

Todas están en `patches/linux-build/0001-sweet-linux-build-from-hakios.patch` y en `scripts/host/`. Ninguna toca la lógica de sweet.

1. **`exporthdrs`: `/usr/bin/xcrun` no encontrado.** Se aplicaron los hunks de build de HakiOS 0001 (Makefile, `doconf`, `kextsymboltool`, `MakeInc.*`). Los hunks 1 y 3 de `MakeInc.def` son de BCM2837 y se dejaron fuera.
2. **Errores al compilar como iphoneos.** Fallaban la `static_assert` de OSData, `iig` de TestDextRematch, `CONFIG_PROTECT` de HFS, `memorystatus_swap_all_apps` y `sweet_ls_reset`.
   - Causa: dxb compila SWEET con **PLATFORM=MacOSX**.
   - Solución: `SDKROOT=macosx` y `MacOSX.platform`; `TargetConditionals` de macOS para `bsd/sweet_hfs`; `XNU_NO_TYPE_BUILTINS` en OSData; TestDextRematch pasa a ser `optional`.
3. **asm de SHA-256 con sintaxis Apple de registros q** ("invalid operand"). Se usa el hunk de HakiOS 0002 en `arm64_isa_compatibility.h`.
4. **Enlace "platform macOS ≠ iOS".** Se usa el wrapper `scripts/host/ld-sweet` (`-platform_version 1`) y firehose se compila con `-mmacosx-version-min=26.5`.
5. **Símbolos `__cxa_atexit` y `__llvm_profile_*` sin definir.** En macOS vienen de `cc_kext` de Xcode. Aquí se enlazan con `scripts/host/linux_link_stubs.c`.
   - Son sustitutos documentados para comprobar el enlace. No son funcionalidad nueva.
   - `__cxa_atexit` devuelve 0 porque el kernel nunca descarga estáticos.
   - El perfilado devuelve -1 porque no está soportado.
6. **Hallazgo importante: el kernel no debe usar la CPU por defecto de macOS.**
   - Con objetivo macOS, clang elige una CPU Apple (v8.5 con PAuth) y emite instrucciones que el Snapdragon 732G no tiene.
   - La primera compilación contenía 177 `xpaci`, 131 `ldapur`/`stlur` (LRCPC2) y 1 MTE.
   - En QEMU con `-cpu cortex-a76` causó un bucle de excepciones. La primera fue *Undefined Instruction* en `xpaci x30` dentro de `kprintf`.
   - Solución: `XNU_CPU_FLAGS="-mcpu=cortex-a55 -D__ARM_ARCH_8_2__=1"`. Tras recompilar, la auditoría da 0. El único `subg` que aparece está dentro de la tabla de datos K256 y es un falso positivo de objdump.
   - Quedan 183 instrucciones PAC/BTI del espacio *hint*, que son NOP en A55/A76.
   - **Hay que comprobar el mismo riesgo en la CI de macOS de DC28088** comparando con su binario. Su kernel arranca en sweet, lo que sugiere que su Xcode o sus flags ya lo evitan, pero eso no está verificado aquí.

### Limitación que impide usarlo en el teléfono
El kernel está enlazado con **ld64.lld**, no con ld64 de cctools. El orden de segmentos y el layout de fixups no son los del kernel de la CI, y HakiOS advierte "Do not boot it".
Además:
- Faltan las cabeceras cerradas del KDK 26.5; se usan los sustitutos de HakiOS.
- Faltan `cc_kext` y la corecrypto de Apple; SWEET ya usa BearSSL.

**El binario sirve para validar compilación, enlace, ISA y QEMU. No es un kernel candidato para sweet.**

## 3. QEMU (máquina virt, `-cpu cortex-a76`, sin PAuth, 1 CPU)

ADT de prueba: `mkadt.py --qemu`. Payload: `mkpayload.py` con los boot-args `debug=0xc serial=3 cpus=1 keepsyms=1 -enable_kprintf_spam rd=md0`.

| Kernel | Hasta dónde llega |
|---|---|
| Primera compilación (CPU por defecto) | MMU encendida, VA del kernel. Después, bucle de *Undefined Instruction* (`xpaci`) en `kprintf`. Exit 3 |
| **Compilación A55** | Pasa las etapas `SWEET EARLY 1`→`20` (en el framebuffer): `arm_init`, `PE_init_platform`, topología, `cpu_bootstrap`, `arm_vm_init`/`pmap_bootstrap`, `serial_init` y "kprintf startup complete". Después hace **panic** |

Detalle del panic de la compilación A55:
- Hay un *Data Abort* síncrono externo (ESR 0x96000010) en **`sweet_spmi_init`**.
- QEMU registra `Invalid read at addr 0xC440000`. Es el controlador SPMI (PMIC) de SM7150, que la máquina virt no tiene.
- Le siguen el panic "Unhandled implementation specific error" y `panic_spin_forever`.

**Interpretación:** el kernel funciona en un núcleo ARMv8.2 genérico hasta que toca hardware real de sweet. Más allá no se puede ir en QEMU sin emular SPMI, TLMM, UFS, etc., lo que sería una simulación y no prueba nada del hardware.
Esto **no** garantiza el arranque en sweet. En el teléfono, ABL y el shim aportan memoria, GIC y temporizadores distintos.
Captura del framebuffer: `ARTIFACTS/qemu-sweet-a55-fb.png`.

## 4. Shim
`shim-test/` es una copia del shim de DC28088 (`a669078`). Se enlazó con la DTB local de sweet (`private/`, sin versionar). El resultado es una imagen boot v2 válida (`unpack_bootimg` OK) **sin payload**: no hay raíz ni ADT N104AP. Solo es diagnóstico y no se ejecutó en el dispositivo.

## 5. `make check` de HakiOS con la placa sweet
Log: `make-check-sweet-aavmf-194912.log`. **Exit 2**: 2315 ok / 9 FAIL.
- Todos los FAIL son de una sola prueba, `workbench/loader_boot_test.sh`: el loader UEFI con identidad en QEMU.
- Las demás pasan, entre ellas `boards.py` ("9 boards, 9 SoCs: ok", con sweet incluida), las pruebas de host de drivers y `loader.efi`.
- La misma prueba, ejecutada sola después, da **9/9 ok y exit 0** (`loader-boot-test-rerun-*.log`).
- Interpretación: la prueba espera "jumping to" un máximo de 120 s. Durante el `make check -j3` la máquina estaba compilando XNU y ejecutando QEMU a la vez, así que es un timeout por carga y no un fallo del paquete sweet. No lo verifiqué repitiendo el `make check` completo (unos 50 min).

## 6. Bloqueos reales (con evidencia)

| Bloqueo | Evidencia | Qué lo desbloquea |
|---|---|---|
| Sin `sudo` | `sudo -n true` falla | Montar HFS+/APFS y ejecutar `renegade root` para la raíz iOS 26.6.2 |
| Sin macOS, Xcode 26 ni KDK 26.5 | entorno WSL2 | 🔒 Un fork propio con `xnu26.yml` en GitHub Actions (necesita autorización), o un Mac |
| Layout ld64.lld | advertencia de HakiOS y §2 | cctools ld64 (theos) o `place-kernel.py`, y comparar con el binario de la CI |
| IPSW 23G90 / ADT N104AP | no descargados; no se redistribuyen | El usuario los descarga de Apple |
| Sin emulación de periféricos SM7150 | panic en `sweet_spmi_init` | Solo se valida en el teléfono 🔒 |

## 7. CI oficial `xnu26.yml` en el fork ELEMENT-vortex/ios-sweet (autorizado por el usuario, 2026-12-04)

Fork: <https://github.com/ELEMENT-vortex/ios-sweet>, en `a669078`, sin ningún push.

| Run | Entradas | Resultado | Log |
|---|---|---|---|
| [47241813056](https://github.com/ELEMENT-vortex/ios-sweet/actions/runs/47241813056) | `use_kdk=false`, DEVELOPMENT, `macos-15-intel`, `-k` | **failure** (build exit 2, 15 min 46 s). No produce kernel | `logs/ci-xnu26-47241813056-nokdk.log` |

Lo que confirma en macOS con Xcode 26:
- Los parches `sweet-*` (Bergamota y DC28088) aplican todos; el hook fatal no saltó.
- Solo fallan 2 parches propios de dxb (`MakeInc.def`, `vm_resident.c`), los mismos que se saltaron en Linux.

Causa del fallo:
- `fatal error: 'TrustCache/API.h' file not found` en `pmap_cs.h`, `amfi.h` y `trust_caches.h`.
- `'CodeSignature/Entitlements.h'` en `necp_client.c`.

Son cabeceras cerradas del KDK 26.5, y el stub 0027 de CoreEntitlements no las cubre.
En Linux se resolvió con los sustitutos MIT de HakiOS (`include/external`).

Dos formas de obtener un kernel de CI:
1. `use_kdk=true`, como hace upstream. dxb descarga el KDK del mirror **de terceros** `dortania/KdkSupportPkg`, no de Apple. El KDK se usa dentro del runner y no se redistribuye; el artefacto solo contiene el kernel.
2. Workflow modificado en una rama del fork que copie los sustitutos de HakiOS, como en `build-sweet-ios26-linux.sh`. Exige **hacer push** de un cambio al fork.

Las dos necesitan una decisión del usuario. **El usuario eligió la opción 1.**

### 7.1 Run con KDK: kernel oficial SWEET

| Run | Entradas | Resultado | Log |
|---|---|---|---|
| [47244606501](https://github.com/ELEMENT-vortex/ios-sweet/actions/runs/47244606501) | `use_kdk=true` (KDK 26.5 25F71 vía el mirror dortania, usado solo en el runner), DEVELOPMENT, `macos-15-intel`, Xcode 26.1.1 | **success**. `errors.txt` vacío. Las cadenas 2000 (cpufreq) y 2001 (GPU) están presentes | `build/ci-47244606501/job.log` |

Binario: `ARTIFACTS/kernel/kernel.development.sweet.ci-47244606501`.

| Propiedad | Kernel CI | Kernel Linux (§2) |
|---|---|---|
| sha256 | `afe952db…5749b83f` (coincide con el `SHA256SUMS` del propio artefacto) | `64209f8c…7152b` |
| Tamaño | 22 916 400 B | 19 871 728 B |
| Plataforma / SDK | macOS, minos/sdk 26.1 | macOS, 26.5 |
| Símbolos (total / `sweet_*`) | 92 128 / 463 | 69 257 / 449 |
| Orden de segmentos | `__KLD`, `__LASTDATA_CONST`, `__LAST`, `__KLDDATA` **antes** de `__DATA`; `__PRELINK_TEXT` en 0xfffffe0004004000 | Esos cuatro **después** de `__BOOTDATA`; `__PRELINK_TEXT` contiguo a 0xfffffe000858c000 |
| Auditoría ISA (`isa-audit-ci-47244606501.txt`) | **exit 0**: 0 fuera de ARMv8.2+RCPC y **0 PAC/BTI ni siquiera en espacio hint** | exit 0, con 183 hints PAC/BTI (NOP) |
| QEMU (`qemu-sweet-ios26-kernel-ci-*.log`) | `SWEET EARLY 1→20` y luego Data Abort en `sweet_spmi_init` (lectura de 0xC440000) | idéntico; la captura del framebuffer es igual byte a byte |

Conclusiones:
- **El layout de ld64.lld es distinto** del de ld64 de Apple; así queda medido, no solo citado de HakiOS. El kernel de Linux sigue sin ser candidato para el teléfono.
- Xcode compila el kernel `-arch arm64` sin `-mcpu`. Aun así, el binario de la CI no contiene ni `xpaci` ni LRCPC2 ni MTE. El problema del §2.6 es propio del clang upstream con objetivo macOS.
- **El candidato para el Hito 1 es el kernel de la CI** (`afe952db…`). Como cualquier resultado de QEMU, esto no prueba que arranque en sweet.

## 8. ADT N104AP e imágenes de arranque del shim (2026-12-04)

Script: `VORTEX-IOS26-SWEET/scripts/build-boot-images.sh`. Log: `logs/build-boot-images-*.log`, **exit 0**.
Receta: NOTES de DC28088 del 2026-11-13 (imagen 26r8, la primera pantalla de inicio de iOS 26 en sweet).

### 8.1 DeviceTree de Apple
| Dato | Valor |
|---|---|
| Origen | CDN de Apple `updates.cdn-apple.com`, `iPhone12,1_26.6.2_23G90_Restore.ipsw` (URL obtenida de api.ipsw.me) |
| Descarga | Solo `Firmware/all_flash/DeviceTree.n104ap.im4p` (45 160 B) y `BuildManifest.plist`, con peticiones HTTP por rangos (`scripts/fetch-ipsw-member.py`). CRC del zip verificado |
| Autenticidad | **El SHA-384 del im4p coincide con `Manifest/DeviceTree/Digest` del BuildManifest de Apple** (23G90, iPhone12,1) |
| Desempaquetado | `adt.py unwrap` de Bergamota + lzfse 1.0 (deb de Ubuntu extraído con `dpkg -x`) → `n104ap.adt`, 234 368 B |

Todo queda en `~/VORTEX-IOS26/private/`: no se versiona ni se redistribuye.

### 8.2 ADT de sweet
`mkadt.py --highmem --display-scale 2 --points 414x896 --identity n104ap` (Bergamota `11bca72`) → `sweet-n104-2x.adt`, 13 688 B. Contenido:
- compatible `N104AP|iPhone12,1|xiaomi,sweet|qcom,sm7150|AppleARM`.
- 8 CPUs `qcom,kryo470`, GICv3 y `sweet,display`.
- `/chosen/random-seed` de 256 B y `kernel-ctrr-to-be-enabled=1`.
- `/product` copiado del árbol N104AP real, con `artwork-display-gamut=sRGB`.

El random-seed se regenera en cada ejecución, así que el ADT y las imágenes **no** son idénticos bit a bit entre ejecuciones.

### 8.3 Imágenes

Las dos imágenes comparten:
- Kernel: el de la CI, `afe952db…` (§7.1).
- Payload: `mkpayload.py` de Bergamota (añade `/chosen/manifest-properties`).
- Shim: DC28088 `a669078` con la DTB de sweet.

| Imagen (`private/boot-images/`) | cmdline | ¿Escribe en el teléfono? |
|---|---|---|
| `shim-boot-vx26-diag-ro.img` | 26r8 **sin** `ufsrw=1 rootrw=1` | **No.** Sin `ufsrw`, `sweet_ufs.c` rechaza toda escritura, también el anillo de log de 4 MiB (`:536`, `:680`, `:1345`). Sin raíz iOS, el kernel se queda esperando a `ufsroot0` |
| `shim-boot-vx26-26r8.img` | 26r8 literal: `debug=0xc serial=3 keepsyms=1 -noprogress rd=ufsroot0 ufsrw=1 rootrw=1 … sweetusb=2 sweetarm64e=1 launchd_disable_all_timeouts=1 -v sweetearlyfb=1 cpus=8` | Sí: monta la raíz HFSX en lectura/escritura y escribe el log al final de `userdata`. **Solo después de flashear la raíz iOS** |

Verificación (`logs/verify-boot-images-*.log` y el propio script):
- Cabecera boot.img v2, página de 4096 y cmdline `console=null`.
- `Image` del shim de 180 224 B; DTB de 346 982 B (la de sweet).
- **ramdisk == payload** byte a byte.
- `diag-ro` no contiene `ufsrw=1`.

**No se ha arrancado**: WSL no ve ningún teléfono (`fastboot devices` y `adb devices` salen vacíos).

Error detectado durante el proceso: el primer intento falló en `mkbootimg` porque faltaba el stub `gki` en `PYTHONPATH`, y la copia recogió la imagen **antigua** que quedaba en `out/`. Lo detecté porque su hash coincidía con la imagen de diagnóstico anterior, y la borré sin usarla. Correcciones:
- `env.sh` ahora exporta `PYTHONPATH`.
- El script limpia `out/` y comprueba que ramdisk == payload.

### 8.4 Copia de seguridad de particiones (2026-12-04, autorizada por el usuario)
Script: `scripts/backup-sweet-partitions.sh` (con `ADB=/mnt/c/adb/adb.exe`, el adb de Windows desde WSL, sin usbipd).
Log: `logs/backup-sweet-*.log`, **exit 0**. Destino: `~/VORTEX-IOS26/private/backup-sweet-20261204T021001Z/` (461 MB, permisos 600, fuera de git).

Procedimiento, **solo lectura**:
1. OrangeFox con root; se comprueba que el dispositivo es `sweet`.
2. `dd` de cada partición a `/tmp` del recovery (tmpfs en RAM, verificado).
3. `adb pull` y borrado de la copia temporal.
4. Para cada imagen, el sha256 del bloque **en el teléfono**, el de la copia temporal y el local coinciden, y el tamaño es igual a `blockdev --getsize64`.

| Partición | Tamaño | sha256 |
|---|---|---|
| persist | 64 MiB | `43a1dd6a…` |
| persistbak | 64 MiB | `511f0b82…` |
| modemst1 | 8 MiB | `b777b296…` |
| modemst2 | 8 MiB | `8ddbd661…` |
| fsg | 8 MiB | `726b38e2…` |
| fsc | 256 KiB | `8a39d2ab…` |
| devinfo | 16 MiB | `cd75dd45…` |
| vbmeta | 128 KiB | `6b9b350a…` |
| vbmeta_system | 128 KiB | `b526c860…` |
| dtbo | 32 MiB | `ec0d5c67…` |
| boot | 128 MiB | `09aa5042…` |
| recovery (OrangeFox) | 128 MiB | `ccbf8eea…` |
| misc | 4 MiB | `9c2c7c8e…` |

- `boot`, `recovery` y `dtbo` son **idénticas** a las copias anteriores de `~/VORTEX/BACKUPS/telefono-sweet-vortex2.0`.
- Limpieza comprobada: no queda `/tmp/vx-backup` en el teléfono ni `C:\vx-backup-tmp` en Windows.

**Incidencia (sin daño):** el primer método, `adb exec-out`, generó copias corruptas.
- Causa: el adb 1.0.32 de Windows convierte LF en CRLF (persist quedó con 67 121 952 B en vez de 67 108 864).
- La verificación sha256 lo detectó y se borraron las dos carpetas defectuosas.
- En el teléfono solo se leyó.

## 9. Primera prueba en hardware: `fastboot boot shim-boot-vx26-diag-ro.img` (2026-12-04 02:14 UTC, autorizada)
- Antes: OrangeFox → `adb reboot bootloader`. `fastboot getvar`: product `sweet`, unlocked `yes`, max-download-size 805306368.
- Imagen copiada a `C:\vx-boot\` con sha256 `067c44ba…` (el mismo que en `private/`). Se usó `C:\adb\fastboot.exe`.
- Log `logs/fastboot-boot-diag-ro-*.log`: `downloading 'boot.img'... OKAY [0.481s]`, `booting... OKAY [0.130s]`, **exit 0**.
- **ABL aceptó la imagen y saltó al shim.** Nada se grabó: `fastboot boot` carga en RAM y la imagen no tiene `ufsrw=1`.
- Por USB, Windows no ve ningún dispositivo del teléfono tras el arranque. Es lo esperado con `cpus=8` según las NOTES de DC28088.
- La única salida es la pantalla (`-v sweetearlyfb=1`). Se capturó con la webcam del PC (app Cámara de Windows, a las 21:15 hora local, unos 60 s después del arranque). La imagen sale espejada y girada; se corrigió con PIL. Evidencia en `logs/hw-diag-ro-20261204/`: `webcam-raw.jpg`, `phone_top.png`, `phone_bot.png`.

**Resultado: el kernel iOS 26 SWEET de la CI arranca en el sweet real y llega hasta IOKit/BSD.** Se detiene exactamente donde se esperaba: no hay raíz iOS en `userdata`.

Líneas leídas en pantalla (la cabecera es `BERGAMOTA verbose boot`):
- `SWEET CPUFREQ: domain 1 lut 14 … 2304000 kHz cores=2` y `domain 2 lut 7 … 1190400 kHz cores=6`. Driver 2000: lee las LUT de los A76 y A55 y fija la frecuencia (se mide `before=299989 kHz` y luego `readback`).
- `SWEET BATTERY: QG SDAM b640 …`, `seed 61% from QG SDAM (curve 64%)`, `PM6150 / estimated SOC, 61% 4053mV external=1 charging=1 full=0`. El driver de batería lee el PMIC real por SPMI. **En QEMU el kernel moría justo en `sweet_spmi_init`; en el hardware real funciona.**
- `SWEET MOTION: … orientation off / compass off / prox off (sweetmotion=0x0)`: los sensores están desactivados por defecto.
- `SWEET FB: state sweet_fb v1 mode=copy hz=59 …`: el framebuffer funciona.
- **`SWEET EARLY PANIC: IOFindBSDRoot: SWEET UFS root ufsroot0 unavailable`** (`IOKitBSDInit.cpp:813`). Este es el final previsto: el driver UFS no encuentra un volumen raíz HFSX porque `userdata` no tiene la raíz iOS.

Qué **no** prueba:
- GPU, táctil, audio, Wi-Fi y módem: no se ejercitaron.
- Ni launchd ni el userland: no hay raíz.
- `cpus=8`: no se comprobó en el log si arrancaron los 8 núcleos.

El teléfono queda en el panic, sin escribir nada. Para salir: Power + Volumen abajo.

## 10. Preparación de la raíz iOS 26.6.2 (2026-12-04)

Receta: la misma que usó DC28088 para la raíz que llegó a la pantalla de inicio (NOTES del 2026-11-13). Es Renegade `mkroot-full.py --size 24g --no-jb` con `berga-tools-v3`, aquí con Bergamota `11bca72` y `RENEGADE_TARGET=ios26`.
Copia de trabajo: `work/bergamota-root`; `refs/` no se toca. `research/ios26` → `private/ios26-root`, fuera de git.

### 10.1 Bloqueo encontrado: el kernel de WSL2 no tiene HFS+
- `/proc/config.gz` del kernel `6.18.58.1-microsoft-standard-WSL2` dice `# CONFIG_HFSPLUS_FS is not set`. No existe ni como módulo.
- Renegade monta la imagen con `mount -t hfsplus`, así que fallaría incluso con sudo.
- Las cabeceras instaladas (`/usr/src/linux-headers-…`) solo traen `include/`, sin `Module.symvers` ni scripts.

**Solución.** Se compila `fs/hfsplus/hfsplus.ko` desde el código de Microsoft `linux-msft-wsl-6.18.58.1` (tag `a989171`) con la `.config` del kernel en ejecución más `CONFIG_HFSPLUS_FS=m`, y `LOCALVERSION=` para que el vermagic coincida.
- Compilarlo no reemplaza ni modifica el kernel instalado.
- El kernel acepta módulos sin firmar (`CONFIG_MODULE_SIG` desactivado) y comprueba la compatibilidad de símbolos (`CONFIG_MODVERSIONS=y`).
- Log: `logs/wsl-hfsplus-module-*.log`, **exit 0** (compilación completa `-j8`, unos 30 min).
- `fs/hfsplus/hfsplus.ko`: 7 202 648 B. vermagic `6.18.58.1-microsoft-standard-WSL2 SMP preempt mod_unload modversions`, idéntico a `uname -r`.
- CRC de símbolos: de los 164 que importa, 137 se compararon con los `__versions` de los módulos que trae el kernel instalado. **0 discrepancias.**

### 10.2 Fuentes del IPSW
- Del CDN de Apple, `iPhone12,1_26.6.2_23G90_Restore.ipsw`, se descargaron solo los tres dmgs por rangos (`tools/remotezip.py`, con CRC-32 del zip correcto). Log: `logs/ipsw-dmgs-download-*.log`.
- Descifrado AEA: `ipsw` 3.1.758 de blacktop. El tarball se verificó contra el `checksums.txt` de la release; la clave la sirve Apple.
- **Verificación contra el BuildManifest de Apple:** los tres dmgs descifrados coinciden con el SHA-384 de `Manifest/{OS, Cryptex1,SystemOS, Cryptex1,AppOS}/Digest`. Log: `logs/prepare-ios26-root-user-*.log`.
- Hallazgo: en las entradas `.aea`, el digest corresponde al dmg **descifrado**, no al contenedor AEA (comprobado con 094-97202-092).

| dmg | Rol | Tamaño | Formato |
|---|---|---|---|
| 094-95954-090.dmg | OS | 8 514 437 120 B | APFS (`NXSB`) |
| 094-97202-092.dmg | Cryptex1,SystemOS | 5 238 685 696 B | APFS |
| 094-96441-094.dmg | Cryptex1,AppOS | 14 680 064 B | APFS |

### 10.3 Herramientas, todas sin root
| Herramienta | Origen y verificación |
|---|---|
| apfs-fuse | sgan81/apfs-fuse `66b86bd` (el mismo commit que usó DC28088; el de Fedora 2020 daba EIO con LZBITMAP), compilado con cmake. Probado como usuario sobre el dmg OS: `iPhone OS 26.6.2 23G90`, `/sbin/launchd` arm64e. Ojo: FUSE no acepta rutas con coma (`iPhone12,1`); Renegade usa enlaces `full/dmg-*.dmg` |
| hfsprogs 540.1, dropbear-bin 2022.83 | Debs de Ubuntu extraídos con `dpkg -x` en `toolchain/rootdev` (`mkfs.hfsplus`, `fsck.hfsplus`, `dropbearkey`) |
| ldid v2.1.5-procursus7 | Release de ProcursusTeam, SHA-256 igual al que fija `jailbreak.py` |
| berga-tools-v3 | Release de Bergamota (`berga_tools.py`: digest del zip y manifiesto de 34 archivos verificados) → `private/berga-tools-cache` |
| Clave SSH del teléfono | `~/.ssh/id_ed25519_sweet` (nueva y dedicada; Renegade instala la `.pub` en `authorized_keys`) |

### 10.4 Ejecución en seco
`RENEGADE_DRY_RUN=1 RENEGADE_TARGET=ios26 mkroot-full.py --size 24g --no-jb` muestra lo único que corre como root:
- `truncate` y `mkfs.hfsplus -s -v iOSRoot` sobre **un archivo** `ios26-root-full.img`.
- `losetup` de ese archivo y `mount -t hfsplus -o rw,force,nls=utf8`.
- `apfs-fuse` de los dmgs, `mount --bind`, `umount` y `fsck.hfsplus -f -n`.

Ningún comando toca un disco real.

Etapas: `copy`, `macho` (pacstrip + ldid), `cache` (dyld cache sin PAC y FIPS HMAC), `tweaks`, `seal` (dueños en el catálogo HFS+), `verify`, `simg`.

### 10.5 Construcción (ejecutada por el usuario con sudo)
1. **Primer intento**, `logs/ios26-root-build-20261203-223235.log`.
   - `copy` tardó 360 s y ocupó 18 GB.
   - `macho` reescribió y volvió a firmar 3202 Mach-O de 235 139 archivos.
   - `cache` tardó 40 s.
   - `tweaks` **falló**: `dropbearkey` salió con 127 porque faltaban `libtomcrypt.so.1` y `libtommath.so.1`.
   - Solución: se extrajeron `libtomcrypt1` y `libtommath1` en `toolchain/rootdev`, y el wrapper `toolchain/rootbin/dropbearkey` define `LD_LIBRARY_PATH`. El script admite `STAGES=` para reanudar.
2. **Reanudación** con `STAGES=tweaks,seal,verify,simg`, `logs/ios26-root-build-20261204-013616.log`: **`renegade rc=0`, EXIT CODE 0.**
   - `tweaks`:
     - usbnet `192.168.7.2/24`.
     - dropbear en el puerto 22, solo con clave (`authorized_keys` ← `id_ed25519_sweet.pub`; claves de host ed25519 y ecdsa).
     - CommCenter eliminado (no hay baseband).
     - 49 apps preparadas.
     - bergamota-gl para backboardd.
     - Prefs de SpringBoard y purplebuddy (SetupDone).
   - **9 funciones omitidas.** berga-tools-v3 no trae binarios para appreg, wallpaper, posterboard, netcfg, bergamotareboot, bergamotametrics, BlueTool, bergamotaprefs ni Crimson; se compilan en un Mac con Xcode. Consecuencias:
     - No hay registro de apps en el primer arranque.
     - El fondo se queda en Collections.
     - No hay GPU Metal.
   - `seal`: 465 827 registros del catálogo; 0 `missing_inode`. **`fsck.hfsplus -f -n`: "The volume iOSRoot appears to be OK"** (rc 0).
   - `verify`:
     - Están launchd, dyld, SpringBoard, xpcproxy, launchd.plist, la dyld cache (85 archivos) y `/bin/sh`.
     - Dueños: 0 discrepancias en 3000 rutas.
     - Identidad y flags CS sin cambios en 2970 Mach-O re-firmados.
     - Los 25 programas de boot-task existen.
     - Fixups encadenados: 0 problemas en 3398 Mach-O.
     - Cache: firmas válidas y nada pendiente de reescribir.
   - Dos comprobaciones de verify se saltaron porque solo funcionan en macOS: compresión HFS y `codesign -v`.
   - `simg`: 6 291 456 bloques de 4096 (24 GiB lógicos), 32 276 chunks, 17 489 MiB.

| Archivo | Tamaño | SHA-256 |
|---|---|---|
| `private/ios26-root/ios26-root-full.simg` (Android sparse, magic `ed26ff3a`) | 18 339 176 472 B | `98606f9a3040ceaa31024c4b493550af43afa74b3a2d9c3dfeea411139321aee` |

El `.img` en bruto quedó como archivo disperso de 0 bloques: lo consume la etapa simg. No hay nada montado y los archivos pertenecen a `element`. `hfsplus.ko` sigue cargado hasta que se reinicie WSL.

**Esto no valida el arranque:** solo comprueba la estructura del sistema de archivos y de los binarios en Linux.

### 10.6 Flasheo de `userdata` (2026-12-04, confirmado explícitamente por el usuario: "Sí, borra y flashea")
Script: `scripts/flash-ios26-root.sh`. Log: `logs/flash-ios26-root-20261204T071134Z.log`.
- **Comprobaciones previas** (solo lectura): producto `sweet`, desbloqueado, ABL (no fastbootd).
  - `partition-size:userdata` 0x1AC4BFB000 (107 GiB), tipo f2fs.
  - `max-download-size` 805 306 368 (768 MiB).
  - Coinciden con los valores de DC28088.
- **fastboot:** el 28.0.1-4986621 del paquete de Xiaomi. El de `C:\adb` (1.0.32, de 2015, 32 bits) no se usó.
- **Imagen:** copiada a `C:\vx-flash` y verificada con sha256 (`98606f9a…`) antes de enviarla. La copia se borró después.
- **Flasheo:** `fastboot flash userdata`, de 07:14:53 a 07:23:24 UTC (510 s).
  - 23/23 piezas sparse con *Sending* OKAY y 23/23 con *Writing* OKAY. 0 FAILED. **EXIT CODE 0.**
  - Android ya no está en `userdata`.
- **Solo se escribió `userdata`.** boot, recovery (OrangeFox), dtbo, vbmeta, persist, modem y bootloader no se tocaron.

### 10.7 Primer arranque de 26r8 (2026-12-04 07:25 UTC): pánico por un nombre de nodo del ADT
- `fastboot boot shim-boot-vx26-26r8.img` (b5449ac8…): `booting OKAY`. Log: `logs/fastboot-boot-26r8-*.log`.
- Webcam: CPUFREQ y FB funcionan, como en diag-ro. Final: `SWEET EARLY PANIC: IOFindBSDRoot: SWEET UFS root ufsroot0 unavailable: 6 @IOKitBSDInit.cpp:813`.
  - El error es ENXIO (6).
- **Causa (verificada en el código):**
  - `bsd/dev/sweet_ufs.c:1049` busca `SecureDTLookupEntry(NULL, "/sweet-ufs")`.
  - El ADT se había generado con el `mkadt.py` de Bergamota **HEAD** (11bca72). Ese código es posterior a `1e213d6` (2026-11-26, "Rename sweet to bergamota everywhere") y genera `/bergamota-ufs` y `/bergamota-fbcon`.
  - El kernel se compiló con Bergamota `37a7a7a` (2026-10-26, anterior al cambio de nombres), que usa `sweet-*`.
  - El 26r8 de DC28088 funcionó porque su kernel y su ADT eran los dos de antes del cambio de nombres.
  - El driver falla **antes** de tocar el UFS. Nada se montó ni se escribió en `userdata`, así que un reset forzado no afecta a la raíz.
- **Corrección** (`scripts/build-boot-images.sh`):
  - `adt.py`, `mkadt.py` y `mkpayload.py` salen de Bergamota en `TOOLS_REF=37a7a7a` (`git show`).
  - El script se detiene si al ADT le falta `/sweet-ufs` o `/sweet-fbcon`, o si contiene nodos `bergamota-*`.
  - Imágenes nuevas: ADT de 13 672 B, `shim-boot-vx26-26r8.img` 1033d7ee…, `diag-ro` 2240dd6b….
- Raíz: no hay que reconstruirla. bergamota-gl v3 usa internamente nombres `sweet_*`, compatibles con este kernel. `kern.bergamota_reboot_mode` solo aparece en los ajustes de iOS 18.

### 10.8 Segundo arranque de 26r8: **iOS 26.6.2 llega a la pantalla de bloqueo** (2026-12-04 07:29 UTC)
- Imagen corregida `shim-boot-vx26-26r8.img` (1033d7ee…): `booting OKAY`. Log: `logs/fastboot-boot-26r8b-*.log`.
- **+60 s:** la consola muestra que se montó la raíz y que launchd está en marcha.
  - Usuarios del sistema de `/etc/passwd` (`_backboardd`, `_mobilegestalthelper`, …).
  - `SWEET KQ launchd`; `exec containermanagerd`.
  - Trazas `SWEET ERR` de llamadas al sistema que devuelven error (diagnóstico del kernel, no pánicos). Ejemplos: `passd getattrlist e=2`, `containermanagerd crossarch_trap e=45`.
  - Fotograma: `logs/hw-26r8-20261204/frame-0730.jpg`.
- **+2 min:** la **pantalla de bloqueo de iOS 26** con reloj, "Wed Dec 31" y "Swipe up to open". Es la UI de SpringBoard/backboardd dibujada en el panel de sweet.
  - Fotograma: `logs/hw-26r8-20261204/lockscreen-0731.png` (orientado; `-raw.jpg` es el original).
- **Observado, no verificado:**
  - La fecha "Wed Dec 31" indica que el reloj está en la época Unix: no hay RTC ni hora de red.
  - No se ha probado el tacto, ni USB/SSH (a cpus=8 el USB no enumera, como en DC28088), ni la velocidad.
  - No hay log del arranque: solo la consola vista por la webcam.
- **A partir de aquí la raíz se ha montado en lectura y escritura.** Hay que evitar resets forzados y pasar fsck antes del siguiente arranque.

- **+4 min (07:33 UTC):** el usuario desliza hacia arriba y **el tacto funciona**: se abre la **pantalla de inicio** de iOS 26.
  - Se ven el Dock (Teléfono, Safari, Mensajes, Música), apps del sistema (Mail, Fotos, Calendario, FaceTime, Ajustes, App Store, Mapas, Salud…) y dos widgets en "Waiting…".
  - Fotograma: `logs/hw-26r8-20261204/homescreen-0733.png`.
- **07:34 UTC:** el usuario abre **Ajustes** y la app funciona.
  - Se ven Apple Account (invitación a iniciar sesión), Modo avión (interruptor), Wi-Fi, Batería, General, Accesibilidad, Cámara, Centro de control, Pantalla y brillo, Pantalla de inicio y biblioteca de apps, Buscar y Siri.
  - Los iconos de cada fila salen como cuadros grises, probablemente porque todavía no se habían cargado.
  - Fotograma: `logs/hw-26r8-20261204/settings-0734.png`.
- **07:36 UTC:** en **Ajustes → General → Información**:
  - Name: iPhone.
  - **iOS Version: 26.6.2.**
  - **Model Name: iPhone 11** (la identidad N104AP del ADT).
  - Model Number y Serial Number: N/A (no hay syscfg).
  - Songs, Videos y Photos: 0.
  - Capacity: "Zero KB". No hay datos de NAND/syscfg; es un fallo cosmético.
  - **Available: 5.92 GB.** Encaja con la imagen de 24 GiB y unos 18 GB usados; `df` al construirla daba 6.6 G libres.
  - Wi-Fi Address: N/A (no hay Wi-Fi).
  - Batería al 87 %.
  - Fotogramas: `logs/hw-26r8-20261204/general-0735.png` y `about-0736.png`.
  - Al primer toque en "About" la pantalla no cambió; al segundo sí, en menos de 5 s.

### 10.9 Pendiente
- Apagado limpio o, si no es posible, `fsck.hfsplus -n` desde OrangeFox antes de volver a arrancar.
- USB/SSH (`sweetusb`, cpus).
- Hora (RTC).
- Usar el espacio libre: la raíz mide 24 GiB y `userdata` 107 GiB. Hay que hacer crecer el HFS+ (Bergamota tiene `bergamotagrowroot`).


## 11. Arreglos tras la pantalla de inicio (2026-12-04): SSH, reinicio limpio, firmware, GPU y Bluetooth
Plan: igualar el 26cF de DC28088 (`RECETA-26cF.md`) con lo que funciona sin su userspace de macOS. Nuestro kernel ya incluye los parches 2000-2029. HakiOS no aporta drivers para sweet (AUDITORIA §1).

### 11.1 USB, SSH y log
- El teléfono enumera como CDC-ECM `1209:0001` ("Sweet iOS (USB Ethernet)"). Windows no tiene driver (código 28).
- **usbipd-win 5.3.0** (instalado por el usuario) lo pasa a WSL (BUSID 2-5, `--auto-attach`), donde lo maneja `cdc_ether`.
- `scripts/sweet-usbnet-up.sh` y `install-sweet-usbnet-udev.sh` (regla udev, se instala una vez) asignan 192.168.7.1/24.
- **SSH** `root@192.168.7.2` con `id_ed25519_sweet`. Host key ED25519 `SHA256:Kc8K+S7BEPYJTbSdCpBoPJDjoQvKVxRKC2dff0BLvJc`, aceptada por TOFU sobre el cable USB directo. Alias `sweet-ios`. Con OpenSSH 9 hace falta `scp -O`.
- Log en vivo por UDP:5140 (`scripts/sweet-log-recv.py`). El kernel solo reenvía los últimos 64 KiB al arrancar el hilo, así que se pierde el arranque si la interfaz aún no tiene IP.

### 11.2 Herramientas propias para iOS (`userspace/`, clang-20 + ld64.lld + iPhoneOS16.5 SDK, firmadas con ldid)
- **`vxreboot [normal|recovery|fastboot|query]`**: escribe `kern.sweet_reboot_mode`, hace `sync` y `reboot(RB_AUTOBOOT)`.
  - Probado: el log muestra `vfs_unmountall(system) … unmount(0) /`.
  - En OrangeFox, la cabecera HFSX de `userdata` tiene `attributes 0x80000100`: desmontado limpio sí, inconsistente no.
- **`vxdmesg`**: `proc_kmsgbuf`. El buffer del kernel es de 128 KiB.
- **Hora:** `date -u -s @EPOCH` por SSH en cada arranque. No hay RTC útil.

### 11.3 Firmware del propio teléfono (`scripts/pull-sweet-firmware.sh`, solo lectura desde OrangeFox)
- Se montan con `-o ro` `vendor` (erofs, dm-3), `modem` y `bluetooth` (vfat).
- Se copian 105 archivos con la lista de `pull-sweet-firmware.py` de DC28088 más `crbtfw21.tlv`/`crnv21.bin`. Todos coinciden con su sha256 en el teléfono.
- Destino: `private/sweet-firmware-20261204`, fuera de git.
- Fallos corregidos:
  - `adb shell` dentro de `while read` se comía la entrada; ahora usa `</dev/null`.
  - adb 1.0.32 rechaza comandos de más de ~4 KiB; ahora la lista se escribe en el teléfono y se usa `tar -T`.

### 11.4 Imágenes vx26a / vx26b (`scripts/build-boot-images-vx26.sh`)
- **vx26a** = 26r8 con estos cambios:
  - `serial=1` en vez de 3.
  - Sin `-noprogress`.
  - Pantalla de 26cF: `sweetfb_scale=2 sweetfb_hz=60 sweetfb_mdp=1 sweetfb_flip=1 sweetfb_hw=1 sweetfb_ec=3`.
  - `sweetamp=2 sweetcharge=2 sweetjetsamlimits=0 sweetfiles=1`.
  - Imagen: ac5df76b….
- **vx26b** = vx26a + `sweetbt=1 sweetbtfast=1 sweetbtibs=1 sweetbtsk=1 sweetgpu=9 sweetwptrkick=1`.
  - ADT `sweet-n104-2x-bg.adt`: `adt-add-bluetooth.py` y `sweet-adreno-firmware.py` de DC28088, con GMU, SQE y ZAP del teléfono.
  - Imagen: eeca99ff….
- **Omitidos a propósito**, porque necesitan userspace que no tenemos o están bloqueados: `sweetmtl/gles`, `sweetvaudio/haptic`, `sweetbb` + `/baseband`, `sweetsmmu*` + `/arm-io/wlan`, `sweetpmem`, `sweeticr/sbmps`.

### 11.5 Arranque de vx26b (07:49 UTC; `scripts/fastboot-boot-image.sh vx26b`)
- Aparece el logo de Apple y después arranca. `ps` muestra bluetoothd (PID estable), backboardd y SpringBoard.
- **Adreno 618 (kernel):**
  - `CP fence … submitted=29 completed=29 … value=0x618c0de`.
  - `DCVS perf index 6 (800000 kHz) … measured=800000 kHz`.
  - `NativeAdreno ABI + Metal discovery published on live A618 context`.
  - `GMU stage=9 finished errno=0; rendering unavailable`.
  - Falta el bundle Metal (grupo C); todo se sigue dibujando en la CPU.
- **Bluetooth (kernel):**
  - `BT fw setup complete (patch + NVM downloaded…)`.
  - HCI 10 / LMP 10, fabricante 0x001d.
  - `transport up: UART 3000000 baud`, con `com.apple.uart.bluetooth` registrado.
- **Cargador:** `SWEET CHARGER: mode 2, SDP 500 mA, max 2000 mA`.
- **Sin verificar:** si iOS muestra Bluetooth activo en Ajustes y encuentra dispositivos, y la fluidez de la pantalla.
- Logs: `logs/usb/dmesg-vx26b-20261204.txt(.2)` y `logs/fastboot-boot-vx26b-*.log`.

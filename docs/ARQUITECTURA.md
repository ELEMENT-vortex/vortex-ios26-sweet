# ARQUITECTURA — VORTEX-IOS26-SWEET

## 1. Decisión principal

**La base del port es la pista iOS 26 de DC28088/ios-sweet, no HakiOS ni un trabajo desde cero.**
Es la única con evidencia de iOS 26.6.2 hasta SpringBoard en un sweet real (ver AUDITORIA §2).
HakiOS se usa para dos cosas:
- **Infraestructura de compilación en Linux** para xnu-12377 (clang 20, ld64.lld, mig y tcsh de host, cabeceras sustitutas).
- **Banco de pruebas QEMU** para verificar el kernel sin teléfono.

Sus drivers de "parte" no son el hardware de sweet.

| Opción | Pros | Contras | Decisión |
|---|---|---|---|
| A. DC28088 (Bergamota 12377 + 2000-2029), shim + HFSX en `userdata` | Arranca en sweet [D]. GPU Metal A618, táctil, BT y audio en iOS 26 | Compila en macOS con Xcode 26 + KDK. Raíz HFSX sin journal, frágil ante resets | **Base** |
| B. HakiOS 12377 + paquete de placa sweet + UEFI | Compila en Linux. Pruebas de host y QEMU. Todo en RAM (no toca `userdata`) | Sin UEFI para SM7150, TLMM por tiles no soportado, drivers A660/GT9916/WCN6750 ajenos | Infraestructura y pruebas; paquete sweet preparado |
| C. hackios-sweet (iOS 16.5 APFS) | GPU A618 por etapas [D] | Es iOS 16 | Solo referencia |

## 2. Cadena de arranque objetivo

```
ABL stock (desbloqueado)            nada se graba en boot/dtbo/vbmeta
  └─ fastboot boot shim-boot.img     boot.img v2 temporal (C+asm de ios-sweet/shim)
      └─ shim: MMU propia, lee la FDT viva, carga el payload del ramdisk
          └─ XNU 12377 SWEET (arm64, sin PAC) + ADT (identidad N104AP/iPhone12,1, 414x896@2x) + boot-args
              ├─ /chosen/random-seed 256 B y kernel-ctrr-to-be-enabled=1   (exigido por 12377)
              ├─ GICv3 grupo 1 (vtimer INTID 19), PSCI smc, MPIDR Aff1=núcleo, 16K páginas
              └─ UFS propio → HFSX en userdata (rd=ufsroot0 ufsrw=1 rootrw=1)
                  └─ dyld + shared cache reescrito por Renegade (sin PAC, stubs BRAA→BR, HMAC FIPS)
                      └─ launchd → daemons → backboardd (Metal A618) → SpringBoard
```

**Riesgo para Android:** la raíz de iOS **sustituye a `userdata`**. Ese paso es destructivo y **no** se ejecutó.
Requiere la autorización explícita del usuario y una copia de seguridad previa (persist, modemst1/2, fsg, fsc, boot, dtbo, vbmeta).

Alternativa no destructiva, sin evaluar en hardware: la raíz en RAM al estilo HakiOS. Con sweet tiene un límite:
- Hay ~3,95 GiB útiles de RAM.
- La raíz de iOS 26 recortada ocupa más de 2,5 GB.

[I]

## 3. Kernel

- **Fuente:** `apple-oss-distributions/xnu` tag `xnu-12377.121.6` (commit `ac9718f`).
- **Serie** (reproducible con `scripts/validate-ios26-sweet-series.sh`, 302 parches):
  1. dxb `6639065` patches/26.0, sin `00_setup_coreentitlements.sh`.
  2. Bergamota `37a7a7a` `xnu/patches-12377`.
  3. DC28088 `a669078` `xnu/patches-12377`.
- **MACHINE_CONFIG=SWEET**, arm64 puro:
  - asm y pmap open-source (Bergamota 0006).
  - Sin `lib<SoC>.os.a` cerrada ni Tightbeam (0004).
  - Sin corecrypto: BearSSL y PRNG propio (0013, 0014, 0020…).
- **Sin PAC (Snapdragon 732G = ARMv8.2):**
  - El kernel se compila arm64. **En Linux hace falta `-mcpu=cortex-a55`**: el objetivo macOS hace que clang elija una CPU Apple y emita `xpaci`, LRCPC2 y MTE, que provocan *Undefined Instruction* en A55/A76 (BUILD-REPORT §2.6).
  - El userland arm64e se reescribe offline (Renegade/pacstrip).
  - El kernel carga arm64e como arm64 (0131, 0135) y emula FJCVTZS (0141; HakiOS tiene `a64emu.c`).
  - En 12377: slide de auth pointers sin ptrauth (1006) y shared region escribible sin TPRO (1004).
- **CPU/SMP:**
  - PSCI CPU_ON (0065, 0078 → 8 núcleos).
  - cpufreq SM7150 (2000).
  - AMP de A55/A76 aún no portado (0167/0248 diferidos).
- **Memoria:** banco alto `0x100000000` + `0xfcc00000` (~3,95 GiB), por encima de las carve-outs de Qualcomm. WCOMB como Normal NC (1001). DMA UFS por encima de 4 GiB (0034).
- **Device tree:** el shim lee la FDT de ABL y `tools/mkadt.py` genera el ADT, con `/product` copiado de un ADT real de iPhone. El ADT de N104AP sale de un IPSW legítimo y **no se redistribuye**.

## 4. Compilación

| Ruta | Dónde | Estado en esta sesión |
|---|---|---|
| Oficial: `xnu26.yml` (dxb + Xcode 26.1 + KDK 26.5) | GitHub Actions, macOS | No ejecutada: requiere publicar o hacer fork en GitHub, y eso necesita autorización |
| Linux, árbol HakiOS (BCM2837 genérico) | WSL2 | **Compila y enlaza** (ver BUILD-REPORT) |
| Linux, árbol SWEET (port de los cambios de build de HakiOS) | WSL2 | **Compila y enlaza** (exit 0) con `-mcpu=cortex-a55`. En QEMU llega a `SWEET EARLY 20` (BUILD-REPORT §2-3) |

El kernel enlazado con ld64.lld **no** está maquetado como el de ld64 de cctools. HakiOS advierte: "Do not boot it" en un teléfono. Por eso un binario de Linux no sustituye al de la CI de macOS hasta resolver el layout, sea con cctools ld64 vía theos o con `place-kernel.py`.

## 5. Paquete de placa sweet para HakiOS (`work/hakios-sweet`, rama `vortex/sweet-board`)
- Lo generó `tools/boards.py new sweet --soc sm7150` desde la DTB de base. Se extrajo de la **copia** local `BACKUPS/telefono-sweet-vortex2.0/boot-vortex-2.0-instalado.img`, que solo se leyó.
- Valores comprobados contra el port iOS 16 que funciona:
  - GIC 0x17a00000/0x17a60000, PSCI smc, `core-shift` 8, `small-cores` 0x3f.
  - UFS 0x1d84000.
  - SPMI 0xc440000/0xc40a000/0xe600000.
  - Botones PPID 0x008 / 0x4c1.
- Offsets de reloj de Linux v6.18 (`gcc-sm7150.c`, `dispcc-sm7150.c`): GCC_DISP_AHB 0x0b00c, MDSS GDSC 0x3000, MDSS AHB 0x2080.
- `features = <>`: ninguna, porque ninguna se ha visto funcionar con este kernel en sweet, como exige la política de HakiOS.
- **Limitación encontrada:** el TLMM de SM7150 va por tiles (NORTH/SOUTH/WEST) y el modelo `pins { tlmm }` de HakiOS supone GPIO n = base + 0x1000·n. Hace falta un modelo con tiles antes de usar sus drivers de parte.

## 6. Reglas de seguridad aplicadas
- No se conectó ni flasheó ningún dispositivo.
- No se modificó ningún repo previo de VORTEX: `KERNELS/` y `BACKUPS/` solo se leyeron.
- Ningún archivo de Apple ni de firmware de Qualcomm entra en git. La DTB extraída está en `~/VORTEX-IOS26/private/` y no se versiona.
- Nada se publicó en GitHub.

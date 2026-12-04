# AUDITORÍA — iOS 26 en Redmi Note 10 Pro (sweet, SM7150)

Fecha: 2026-12-03. Auditoría hecha en Ubuntu 24.04 (WSL2), sin acceso al teléfono.
Etiquetas: **[V]** lo verifiqué en esta sesión (código, `git`, compilación o prueba local).
**[D]** lo afirma la documentación o las NOTES de un repositorio; no lo verifiqué en hardware.
**[I]** es una inferencia mía.

## 1. Repositorios auditados [V]

Todos se clonaron en `~/VORTEX-IOS26/refs/` con `--filter=blob:none`. Ninguno se modificó: el trabajo propio está en `work/` y en `VORTEX-IOS26-SWEET/`.

| Repositorio | Rama (otras) | Commit auditado | Licencia | Qué es |
|---|---|---|---|---|
| dipa-studio/ios-sweet | main | `45263be` (2026-10-23) | MIT | iOS 16.7.16 (iPhone X) sobre xnu-8796 en sweet. HFS+ en `userdata`, shim con `fastboot boot`. Base de todo lo demás |
| DC28088/ios-sweet (fork del anterior) | main (codex/gpu-ui-0249) | `a669078` (2026-11-27) | sin archivo LICENSE (hereda MIT del upstream [I]) | **Es el único repo con iOS 26 en sweet.** Tiene la serie `xnu/patches-12377/2000-2029` y el workflow `xnu26.yml`. También contiene la pista iOS 16 (`xnu/patches/` hasta 0249) |
| DC28088/hackios-sweet | main (codex/hakios-refresh-20261029) | `ff94634` (2026-10-23); rama `8037149` | APSL-2.0 (+ LICENSE.userland) | HackiOS **iOS 16.5 APFS** (xnu-8796) portado a sweet. Su README dice: "No Sweet boot or GPU rendering has been established". Las NOTES de la rama dicen que las etapas 1-9 de la A618 se verificaron en hardware [D] |
| oosexgang/hakios-xnu-kernel | common (main, opencore, gpu-redwood, mtk, legacy-hackios) | `e72c3ed` (2026-12-03) | MIT + APSL-2.0 (`LICENSES/`) | **xnu-12377.121.6** genérico para Qualcomm. Se compila **en Linux**. Darwin 26.6.2 y 27.2 en renoir (SD780G). No trae paquete de sweet |
| oosexgang/xnu-opencore | main | `4a434f8` (2026-12-01) | sin licencia declarada | Kit tipo OpenCore: OpenDuet (UEFI propio) iniciado por ABL → loader.efi → XNU de HakiOS. Probado solo en redwood (SM7325) |
| ry-diffusion/Bergamota (fork de ios-sweet) | develop (`ios26`, `xnu11215`, `ios18`, +50) | `11bca72` (2026-11-28); serie usada: `37a7a7a` | MIT | Poco F1 (SDM845). iOS 18.7.8 sobre xnu-11215 y luego iOS 26.6.2 sobre **xnu-12377** (`xnu/patches-12377`, 267 parches + 4 scripts en `37a7a7a`). Su serie es la base del kernel iOS 26 de sweet |

Lecturas hechas: README.md, AGENTS.md y NOTES.md de cada repo (las 8.279 líneas de NOTES de DC28088 se resumieron con referencias de línea).
También se leyeron `docs/XNU12377_MIGRATION.md`, `IOS26_FEASIBILITY.md`, `IOS26_PORT.md` y `XNU11215_MIGRATION.md` de Bergamota, y `building.md`, `porting.md`, `darwin26-boot.md`, `drivers.md` y `kernel/patches/README.md` de HakiOS.

## 2. Qué código de iOS 26 existe realmente para sweet

1. **DC28088/ios-sweet `main` es el port real de iOS 26 en sweet** [D, con evidencia en git V]:
   - **Kernel:** xnu-12377.121.6 = dxb `6639065` (patches/26.0) + Bergamota `37a7a7a` `xnu/patches-12377` + DC28088 `xnu/patches-12377/2000-2029`. Lo compila `xnu26.yml` en runners macOS con Xcode 26.x y KDK 26.5 (`MACHINE_CONFIG=SWEET`, arm64 sin PAC).
   - **Userland:** iOS **26.6.2 (23G90)** con la identidad iPhone12,1 / N104AP, 414×896 @2x. NOTES L1854 y L1920.
   - **Primer home screen:** 2026-11-14 00:20 IST, imagen 26r8, kernel CI 43444092685. NOTES L1852-1857.
   - **Raíz:** HFSX de 24 GiB sin journal, hecha con Renegade de Bergamota (`mkroot-full.py --no-jb`, reescritura PAC del dyld cache y de cada Mach-O), flasheada en `userdata`. NOTES L561 y L1866-1887. APFS solo aparece como origen del IPSW.
   - **Estado al 2026-11-27 (entrada 26cJ):** kernel CI 45999742305 (parche 2029), Metal nativo en la Adreno 618 para backboardd, SpringBoard en CPU, 71-80 % de los frames a 60 fps al deslizar.
2. **Bergamota** no apunta a sweet: es para beryllium. Pero su serie 12377 conserva los drivers `sweet-*` del port iOS 16 (UFS, HFS, touch GENI/Goodix, PSCI, framebuffer) y fue ella la que dio el arranque iOS 26 en sweet sin cambios (NOTES DC L1853).
3. **HakiOS (hakios-xnu-kernel)** es otra base 12377, independiente y genérica. No tiene paquete sweet, su raíz es APFS en RAM y arranca con UEFI. Sus drivers de parte (GT9916 por SPI, A660, WCN6750, AW88261) **no son el hardware de sweet** [V `Documentation/drivers.md`].
4. **hackios-sweet** es iOS 16.5 (xnu-8796). No es iOS 26.

**Conclusión:** sí existe un port de iOS 26 que arranca en sweet hasta SpringBoard, en DC28088/ios-sweet. No hace falta empezar de cero. El trabajo útil es reproducirlo, auditarlo y continuarlo.

## 3. Diferencias iOS 16 → iOS 26 (xnu-8796 → 11215 → 12377)

| Área | iOS 16 (8796) | iOS 26 (12377.121.6) | Fuente |
|---|---|---|---|
| Fuente XNU | xnu-8796 (macOS 13.5) | xnu-12377.121.6 = macOS/iOS 26.5, la última publicada. El kernel 26.7.1 es 12377.162.13 y no está publicado | Bergamota XNU12377_MIGRATION §1 [D]; tag verificado al clonar [V] |
| Toolchain | Xcode 14/15 | Xcode 26.x + KDK 26.5 (solo cabeceras: `TrustCache/API.h`, CoreEntitlements V2). En Linux: clang ≥19 (`__builtin_clzg/ctzg`) | XNU12377_MIGRATION, HakiOS building.md [D]; clang 20 verificado en el build [V] |
| SPTM / TXM / exclaves | — | No hacen falta: el A13 (T8030) usa PPL. El pmap clásico `osfmk/arm/pmap` sigue en 12377 | IOS26_FEASIBILITY §1 [D] |
| Identidad | iPhone X (iPhone10,3, D22AP) | iOS 26 deja fuera el A12, así que el mínimo es iPhone12,1 (N104AP). Hace falta un ADT nuevo con `/product` de N104 | IOS26_FEASIBILITY [D] |
| Userland arm64e | iOS 16: el userland de iPhone X es arm64 sin PAC obligatorio | Todo es arm64e. Renegade/pacstrip reescribe RETAB, BRAA, BLRAA, LDRAA y PAC*/AUT* (5,56 M RETAB, 6,5 M BLRAA…) y FJCVTZS se emula (parche 0141). MTE (3.859 sitios) queda protegido por los caps; el kernel debe declarar que no hay MTE | IOS26_FEASIBILITY §2 [D] |
| Stubs del dyld cache | — | `TEXT_STUBS` con 105.678 `BRAA x16,x17`: launchd daba SIGILL hasta reescribirlos con `pacstrip_cache.py --stubs` | XNU12377_MIGRATION §2 [D] |
| Arranque 12377 | 64 bytes de seed | `/chosen/random-seed` de **256 bytes** (4×SHA-512) y `kernel-ctrr-to-be-enabled` obligatorio | XNU12377_MIGRATION §2 [D] |
| Memoria | — | WCOMB fuera de gDram pasa a Device-GRE, lo que da alignment fault en `bzero`. Lo corrige el parche 1001 (Normal non-cacheable) | ídem [D] |
| Shared region / dyld | — | `vm_protect(RW)` de `__TPRO_CONST` se rechaza en CPU sin TPRO (parche 1004). Slide v3/v5 de auth pointers solo con ptrauth (parche 1006) | ídem [D] |
| AMFI | — | op 0x66 (LWCR match), parche 1007 | ídem [D] |
| HID | Eventos de 104 bytes | La cola del kernel usa registros de **160 bytes** con doubles y un `IOHIDSystemQueueElement` por hijo (parches 1017 y 1018) | IOS26_PORT §4 [D] |
| launchd (Darwin 26) | — | Solo es "system service" un job cargado del volumen de sistema. `rd=md0` activa el entorno de restore. Hace falta el HMAC FIPS de corecrypto tras pacstrip y `persona.kb` | HakiOS darwin26-boot.md [D] |
| Syscalls | — | De 11215 a 12377 solo se añaden 67/68 `oslog_coproc*`, 164 `funmount` y el trap 63 | IOS26_FEASIBILITY §3 [D] |
| Exports y libs | — | `Private.Tightbeam.exports` desaparece. La `lib<SoC>.os.*.a` cerrada se fuerza para todo machine config (SWEET la omite). `amcc_rorgn_pv_ctrr.c` no está publicado | XNU12377_MIGRATION §2 [D] |
| Scheduler | parches AMP 0167/0248 | **Diferidos** en 12377: el scheduler perdió los campos que usaban | NOTES DC L1965-1969 [D] |

### Estado de los parches de sweet en 12377 [V]
`scripts/validate-ios26-sweet-series.sh` reproduce en Linux la etapa de parcheo de `xnu26.yml`:
- **302 parches aplican** sobre `xnu-12377.121.6`: 6 de dxb, 267 de Bergamota y 29 de DC28088.
- 2 de dxb se omiten (`link_kdk`, `remove_applefeatures_include`), los mismos que documenta Bergamota.
- Los 4 scripts de staging (libpthread-539.100.4, BearSSL, hfs-715.120.4, stub de CoreEntitlements) terminan con rc=0.
- Ningún parche `sweet-*` falla.

## 4. Mecanismos de arranque comparados

| Cadena | Repos | Estado en sweet |
|---|---|---|
| ABL (stock, desbloqueado) → `fastboot boot` shim (boot.img v2, C+asm) → XNU + ADT + boot-args | ios-sweet (dipa, DC28088) | **Arranca iOS 16 e iOS 26** [D]. No graba nada en las particiones de arranque, pero el root va en `userdata` |
| ABL → UEFI Mu-Silicium → xnuloader/loader.efi → XNU, todo desde RAM | HakiOS, hackios-sweet | En sweet: compila, pero no hay arranque establecido (README de hackios-sweet). No hay port de Mu-Silicium para SM7150 en estos repos [V] |
| ABL → OpenDuet (UEFI genérico) → loader.efi → XNU | xnu-opencore | Probado solo en redwood. En sweet no se ha probado [D] |
| ABL → Enxerto (bootloader propio en la partición boot) → XNU | Bergamota (beryllium) | No aplica a sweet: habría que grabar `boot`, cosa que este proyecto no permite |

**Decisión:** la cadena de referencia para sweet es la del shim de ios-sweet. Es la única con arranque observado y no graba las particiones de arranque.

## 5. Gaps de la auditoría
- Ninguna afirmación sobre el funcionamiento en hardware se verificó en esta sesión (no hubo teléfono). Todas salen de las NOTES de DC28088.
- El kernel SWEET publicado (artefactos de CI de DC28088) no se descargó: los artefactos de GitHub Actions caducan y no son reproducibles localmente. Se reprodujo el árbol fuente (§3).
- Ese árbol **sí compila y enlaza en Linux** [V] (BUILD-REPORT §2). Requiere `-mcpu=cortex-a55`: sin ese flag el kernel lleva `xpaci`, LRCPC2 y MTE, y falla en ARMv8.2 [V, QEMU]. El binario de Linux no es equivalente al de la CI (ld64.lld, sustitutos de KDK y cc_kext).

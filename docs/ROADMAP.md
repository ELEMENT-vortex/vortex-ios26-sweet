# ROADMAP — VORTEX iOS 26 sweet (ordenado por dependencia)

Leyenda: 🔒 necesita la autorización del usuario (teléfono, flash, publicación en GitHub o cuenta Apple). 🖥 se puede hacer en este PC sin el teléfono.

## Hito 0 — Reproducibilidad (sin teléfono)
1. 🖥 ✅ Clonar y fijar las referencias (`AUDITORIA.md §1`).
2. 🖥 ✅ Reproducir en Linux el árbol fuente del kernel iOS 26 de sweet. `validate-ios26-sweet-series.sh` aplica los 302 parches sin fallos.
3. 🖥 ✅ Toolchain sin root: LLVM 20, QEMU 8.2, autotools y SDK de cabeceras.
4. 🖥 ✅ Compilar el árbol SWEET en Linux: exit 0 y auditoría ISA limpia con `-mcpu=cortex-a55` (`BUILD-REPORT.md` §2). En QEMU llega a `SWEET EARLY 20` y se para en `sweet_spmi_init`, que es hardware real de sweet (§3). **No es candidato para el teléfono** por el layout de ld64.lld (paso 6).
5. 🔒 ✅ Kernel SWEET oficial compilado con `xnu26.yml` en el fork ELEMENT-vortex/ios-sweet (run 47244606501, KDK 26.5). sha256 `afe952db…`, ISA limpia; en QEMU llega igual que el de Linux (BUILD-REPORT §7.1). **Es el kernel candidato para el Hito 1.**
5b. 🖥 ✅ El binario de la CI pasó la auditoría ISA: 0 instrucciones no soportadas y 0 hints PAC.
6. 🖥 Fijar el layout del kernel de Linux, con cctools ld64 vía theos o con `place-kernel.py` de HakiOS. Después, comparar segmentos y símbolos con el binario de la CI (paso 5).

## Hito 1 — Próximo hito de arranque: reproducir el arranque iOS 26 en *este* sweet
Depende de 4 o 5.
7. 🖥 ✅ (BUILD-REPORT §8) Construir el ADT N104AP con `tools/mkadt.py --identity n104ap`. El ADT de iPhone12,1 debe sacarse de un IPSW legítimo descargado por el usuario y no se redistribuye.
8. 🖥 ✅ (BUILD-REPORT §10.5: rc 0, fsck OK, simg 18 GB) Construir la raíz iOS 26.6.2 (23G90) con Renegade en Linux (`renegade fetch` y `sudo -E renegade root`). Necesita sudo, apfs-fuse, hfsprogs y unos 25 GB libres. Lo ejecutó el usuario con sudo (`build-ios26-root-sudo.sh`).
9. 🖥 ✅ (BUILD-REPORT §8.3: `diag-ro` de solo lectura y `26r8`) Generar `shim-boot.img` con el shim de ios-sweet, el kernel, el ADT y los boot-args. Verificar el formato (cabecera boot v2, tamaños y que el payload esté dentro del ramdisk).
9b. 🔒 ✅ (BUILD-REPORT §9: llega a IOFindBSDRoot, `ufsroot0 unavailable`) Prueba no destructiva: `fastboot boot shim-boot-vx26-diag-ro.img`. Arranca en RAM, no escribe nada y verifica el kernel CI en hardware real hasta la espera de root.
10. 🔒 ✅ (BUILD-REPORT §8.4: 13 particiones verificadas) Copia de seguridad completa del teléfono: persist, modemst1/2, fsg, fsc, boot, dtbo, vbmeta y una copia de `userdata` si el usuario quiere conservar Android.
11. 🔒 ✅ (BUILD-REPORT §10.6 y §10.8: userdata flasheado; **iOS 26 llega a la pantalla de inicio; el tacto funciona**) Flashear la raíz en `userdata`, lo que **borra los datos de Android**, y ejecutar `fastboot boot shim-boot.img`, que es temporal. Usar siempre el `checkboot.sh` de DC28088: comprueba con fsck y no arranca si hay daño.

## Hito 2 — Robustez del port existente (según los bloqueos de las NOTES)
12. Raíz HFSX **sin journal**: se corrompe con resets forzados (NOTES L572-586). Evaluar raíz con journal o un fsck previo obligatorio.
13. Brillo: el servicio de backlight tumba CoreBrightness (L1471).
14. GPU: DCVS y contador de ocupación (L1424). MPS sin compilar (puntero a memoria en `air_to_nir`, L42-53). SpringBoard en GPU sin perder el reloj de la pantalla de bloqueo.
15. Rendimiento: portar AMP/scheduler (0167/0248) a la API de 12377 (L1965-1969). Hilo principal de SpringBoard (L1-11).

## Hito 3 — Conectividad (depende del Hito 1)
16. Wi-Fi: `wlan_pd` del módem se queda en UNINIT (L1100). Comparar la secuencia PD/servreg con la de iOS 16, que funciona.
17. Módem: el bucle NAS timeout/reset (L856). Instalar y probar el arreglo de 128 clientes QMI (2018 + wland 0010), que ya está compilado.
18. BT: el crash 1201 de bluetoothd (L1444).
19. Haptics: nodo `/product/haptics` en el ADT (L1767).
20. Sensores hacia iOS: rotación, brillo automático y proximidad.

## Hito 4 — Lo que no existe todavía
21. Micrófonos (codec de sweet, sin driver).
22. Cámaras (CAMSS de SM7150, sin driver).
23. GPS (GNSS por QMI LOC).
24. Suspensión profunda (`syssleep` de HakiOS es genérico y podría servir de base).

## Ruta HakiOS (paralela, opcional)
25. 🖥 Modelo de pines con tiles para el TLMM de SM7150 en `boards.py`/`board.h`, con prueba de host.
26. 🖥 Generación A618 en `adreno.c`, que hoy es A660. Puede portarse la secuencia de ios-sweet 0089-0106 (etapas 1-10 ya verificadas en hackios-sweet).
27. UEFI: no hay Mu-Silicium para SM7150. OpenDuet de xnu-opencore sin probar en sweet 🔒.

## Bloqueos actuales de este PC
- Sin `sudo`: no se pueden instalar paquetes del sistema (solucionado con `dpkg -x`) ni montar HFS+ o APFS para construir la raíz.
- Sin macOS ni KDK en local: el kernel SWEET de la CI se obtiene en GitHub Actions (fork autorizado). En Linux no se reproduce bit a bit. Las cabeceras del KDK son cerradas y se usan los sustitutos de HakiOS.
- Sin IPSW: la descarga de 6-8 GB de Apple y la extracción del ADT las tiene que iniciar el usuario. No se redistribuyen.

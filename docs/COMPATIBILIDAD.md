# COMPATIBILIDAD — controladores de sweet en iOS 26

Fecha: 2026-12-03. Ninguna línea de esta tabla se verificó en el teléfono durante esta sesión (no hubo acceso físico ni permiso para flashear).

**Fuentes:**
- NOTES.md de DC28088/ios-sweet en `a669078`; los números "L…" son líneas de ese archivo.
- README de DC28088 (estado iOS 16).
- `Documentation/drivers.md` de HakiOS.
- Código de los parches.

Clasificación pedida:
- **PROBADO-26**: observado funcionando en iOS 26 en un sweet real, según las NOTES.
- **IMPL-SIN-PRUEBA**: código existente, sin prueba en iOS 26.
- **SOLO-16**: funciona o existe solo en iOS 16.
- **PENDIENTE**: no existe código.
- **BLOQUEADO**: existe trabajo, pero un problema identificado impide avanzar.

"Compila" nunca equivale a "funciona".

| # | Componente | Estado iOS 26 | Evidencia | iOS 16 (referencia) | ¿HakiOS sirve? |
|---|---|---|---|---|---|
| 1a | Pantalla / framebuffer | **PROBADO-26** | Escalador QSEED3LITE, copia de 10,7 a 1,6 ms (L700); lock/wake (L657); vsync a 59,99 en panel de 120 Hz (L160-162). El zero-copy se queda en negro tras apagar y encender la pantalla y no se usa (L644). **Brillo BLOQUEADO:** `sweetfb_blsvc=1` tumba CoreBrightness (L1471-1473) | Funciona | Su `MiniIOMobileFramebuffer` es genérico, pero sweet ya tiene el de Bergamota (parche 2003) |
| 1b | Táctil Goodix GT9896 (I²C GENI, QUP SE7 0xa84000, 0x5d) | **PROBADO-26** | GT9896 seleccionado (L1936); desplazamiento con el dedo (L395, L192). Formato HID de 160 bytes (Bergamota 1017/1018) | Funciona | No: `goodix.c` de HakiOS es GT9916 por SPI y su modelo de pines no admite el TLMM por tiles de SM7150 [V] |
| 1c | Botones (PM6150 PON SID0, PM6150L GPIO2 SID4) | **PROBADO-26 (encendido)**; volumen IMPL-SIN-PRUEBA | "SWEET KEYS" con display off/on (L646); no hay evidencia del volumen en iOS 26 | Funciona | `buttons.c` (SPMI v5) sería apto; añadí los PPIDs de sweet al paquete. Sin probar |
| 2 | GPU Adreno 618 + Metal | **PROBADO-26 (parcial)** | A618 arriba (L1764-1777). Metal nativo AIR→NIR→ir3 dibuja la pantalla de bloqueo (L1642) y Liquid Glass (L482-491). Solo backboardd usa la GPU por defecto (L348). SpringBoard en GPU funcionó, pero se retiró porque desaparece el reloj de la pantalla de bloqueo (L2, L13-21). Kernels MPS no compilan (D8F18H…), solo se registran (L19-21). Reloj fijo a 800 MHz, sin DCVS (L1424-1426) | Metal funciona | No: `adreno.c` de HakiOS es A660/642L con GMU; la A618 usa otra generación de GMU |
| 3 | Wi-Fi WCN3990 | **BLOQUEADO** | `msm/modem/wlan_pd` se queda en UNINIT y `wlanmdsp.mbn` nunca se carga (L1100-1104, L1076-1081, L763-775) | Funciona (escaneo, WPA2, DHCP) | No (WCN6750/ath11k) |
| 4 | Bluetooth | **PROBADO-26** | PoweredOn tras xnu 2012 v3 (L1134-1150); "bluetooth works, and connects to devices" (L1099). bluetoothd entra en bucle de crash con razón 1201 al arrancar (L1444) | Funciona, incluido audio BT | `bt_host.c` es genérico; el UART de WCN3990 tendría que adaptarse |
| 5a | Audio altavoz (ADSP AFE/ADM, Awinic) | **PROBADO-26 con cortes** | "sound also works" (L1099); el HAL entrega 42k frames/s y se consumen 48k (L1243-1245) | Funciona | No (AW88261) |
| 5b | Micrófonos | **PENDIENTE** | No existe ni en iOS 16 (L2504; README L75) | No | `mic.c` es WCD938x; sweet usa otro codec [I] |
| 6 | Cámaras frontal y trasera | **PENDIENTE** | Solo se ajustó un flag de MobileGestalt (L1236-1239) | No | No (`camera-sm7325`) |
| 7 | Batería / cargador | **PROBADO-26 (parcial)** | "SWEET BATTERY … charging=1" (L968); el medidor de iOS marca 14 % cuando el real es 66 % (L569); los puertos de PC dan 500 mA SDP | Fuel gauge PM6150 y estado del cargador | `BoardBattery.cpp` es genérico; la fuente depende de la placa |
| 8 | Sensores (accel/gyro/luz/brújula; proximidad) | **IMPL-SIN-PRUEBA en iOS** (los datos llegan al DSP) | Los datos fluyen al nivel del DSP (L1491); no consta que funcionen la rotación ni el brillo automático; proximidad sin evidencia | Llegan a iOS, sin autorrotación | `ssc.c` es SSC/FastRPC del 7-series; con sweet sin probar |
| 9 | Módem / SIM / llamadas / SMS / datos | **BLOQUEADO** | SIM visible y módem arriba (L942, L910). ABM Mav20 arranca la banda base y luego NAS hace timeout, lo que entra en bucle de reset (L856-876). El arreglo de 128 clientes (xnu 2018 + wland 0010) está compilado pero no instalado (L834-845) | Llamadas sí; SMS y datos no | No |
| 10a | GPS | **PENDIENTE** | Solo "locationd opened gnss" (L1048) | No | No |
| 10b | Vibración | **IMPL-SIN-PRUEBA** | El autotest del driver vibró 3 veces, pero iOS no lo usa porque falta el nodo `/product/haptics` (L1767-1768) | Funciona | No (AW86927) |
| 10c | Suspensión | **PROBADO-26 (solo pantalla)** | Sleep y wake de pantalla (L657); no hay suspensión profunda. La profundidad de reposo de la CPU ralentiza el módem (L1110) | Solo pantalla | `psci_smp.c syssleep=1` es genérico y está visto en otro teléfono |
| — | CPU (6×A55 + 2×A76), cpufreq | **PROBADO-26** | Parche 2000: 1,3× en un núcleo y 1,9× en todos (L1840-1842); A76 a 2304 MHz, A55 a 1804,8 MHz (L250). Sin AMP: 0167/0248 diferidos y 2022 sin efecto (L292-299) | Funciona, con AMP | `cpufreq.c` (OSM) se podría adaptar [I] |
| — | UFS (driver propio) + raíz HFSX | **PROBADO-26** | La raíz monta en lectura y escritura. Leer el dispositivo raw en caliente lo colgó (L1835). Daño en HFS tras resets forzados en raíz sin journal, reparado 3 veces con permiso del usuario (L572-586, L96-119) | Funciona (HFS+ con journal) | HakiOS tiene su propio UFS, sin probar en SM7150 |
| — | SEP / Face ID / Apple ID / App Store | **BLOQUEADO (de raíz)** | No hay SEP; AppleKeyStore es un stub | Igual | Igual |

## Qué se puede reutilizar de iOS 16
Casi todo lo que funciona en iOS 26 ya **es** código de iOS 16 portado (series 0001-0251 de Bergamota con drivers `sweet-*`, más 2001 `sweet-ios16-drivers`).

**Aún sin portar a 12377** (cabecera de 2001, NOTES L1965-1969, L313, L1861):
- AMP / scheduler: 0167 y 0248.
- Hunks de scheduler de 0177-0179.
- Ruta de display propia: flip, copia GPU y potencia del panel (0126/0247). Se usa la de Bergamota.
- Cara IOKit de Wi-Fi: `MiniIONetworkStack` no se compila.

## Qué compiló en esta sesión
Ver `BUILD-REPORT.md`. Resumen: el kernel genérico de HakiOS (con y sin el paquete sweet) y el kernel SWEET iOS 26 completo en Linux. Este último tiene exit 0 y ISA limpia, y en QEMU llega hasta `sweet_spmi_init`, donde para por falta de SPMI. **Ninguno de ellos convierte en funcional un controlador** de esta tabla.

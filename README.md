# VORTEX-IOS26-SWEET

Base de desarrollo experimental de iOS 26 para Redmi Note 10 Pro (sweet). Documentos en `~/VORTEX-IOS26/*.md`.

| Script | Qué hace |
|---|---|
| `scripts/validate-ios26-sweet-series.sh` | Reproduce en Linux el árbol xnu-12377 SWEET de DC28088 (dxb 26.0 + Bergamota 12377 + DC 2000-2029) y valida que todos los parches apliquen |
| `scripts/build-hakios-kernel.sh` | Compila xnu-12377 de HakiOS en Linux sin root (LLVM 20, ld64.lld) |
| `scripts/build-sweet-ios26-linux.sh` | Experimento: compila el árbol SWEET en Linux con la infraestructura de HakiOS |
| `boards/sweet/` | Paquete de placa HakiOS para sweet (copia; origen: `work/hakios-sweet` rama `vortex/sweet-board`) |
| `patches/linux-build/` | Port a SWEET de los cambios de build-en-Linux de HakiOS (0001-build) |

Toolchain: `source ~/VORTEX-IOS26/toolchain/env.sh`. Nunca flashea ni toca el teléfono.

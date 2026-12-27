
**FortOS to C**

| Step | Written in | Lines | with code | Tokens |
|---|---|---:|---:|---:|
| seed | bytes | 53 | 35 | 107 |
| A1 | bytes | 164 | 120 | 405 |
| A2 | assembly for A1 | 514 | 452 | 2168 |
| F0 | assembly for A2 | 2238 | 2106 | 5611 |
| F1 | Fortran for F0 | 3812 | 3522 | 25999 |
| runtime | assembly for A2 | 428 | 399 | 1124 |
| ffc, C part | Fortran (Core) | 6959 | 6416 | 52112 |
| **all** | | 14168 | 13050 | 87526 |

**live-bootstrap to C**

| Step | Written in | Lines | with code | Tokens |
|---|---|---:|---:|---:|
| hex0 to hex2, catm, ELF | bytes | 1636 | 1003 | 2185 |
| M0 | bytes | 845 | 603 | 1056 |
| cc_amd64 | assembly for M0 | 5553 | 3944 | 16296 |
| M2-Planet, M2-Mesoplanet | C subset | 11609 | 9310 | 53405 |
| mescc-tools | C subset | 5005 | 3769 | 22493 |
| Mes, interpreter | C subset | 8506 | 6827 | 45828 |
| Mes, modules and MesCC | Scheme | 8297 | 6570 | 86797 |
| Nyacc, parser of MesCC | Scheme | 12751 | 8443 | 101226 |
| TinyCC 0.9.26 | C | 23834 | 19719 | 129075 |
| TinyCC 0.9.27 | C | 24399 | 20177 | 133581 |
| **all** | | 102435 | 80365 | 591942 |

**small compilers**

| Step | Written in | Lines | with code | Tokens |
|---|---|---:|---:|---:|
| F1 | Fortran subset | 3812 | 3522 | 25999 |
| fort1 | Fortran subset | 1846 | 1610 | 11443 |
| c1 | C subset | 1401 | 1290 | 9525 |
| g1 | Go subset | 1948 | 1818 | 9344 |
| r1 | Rust subset | 2083 | 1924 | 14728 |
| ada1 | Ada subset | 2008 | 1864 | 11136 |
| py1 | Python subset | 1521 | 1283 | 8099 |
| c4 | C subset | 528 | 487 | 6802 |
| M2-Planet | C subset | 8302 | 6688 | 39137 |

**C compilers without optimisation**

| Step | Written in | Lines | with code | Tokens |
|---|---|---:|---:|---:|
| ffc, C part | Fortran (Core) | 6959 | 6416 | 52112 |
| TinyCC 0.9.27, x86 part | C | 24399 | 20177 | 133581 |
| chibicc | C | 8916 | 6778 | 53608 |
| cproc, without its back end QBE | C | 8923 | 7980 | 59589 |

**larger languages**

| Step | Written in | Lines | with code | Tokens |
|---|---|---:|---:|---:|
| mrustc, Rust to C | C++ | 154158 | 131927 | 1143208 |
| Go 1.4, compiler, assembler, linker for x86-64 | C | 92602 | 73537 | 542569 |

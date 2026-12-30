# seedbench

Measured comparison of ways to a small, safe system that builds itself from a few bytes. FortOS, an operating
system, and [ffc](https://github.com/lazy-fortran/ffc), a compiler for Fortran and C, take the way through Fortran: 107 bytes of machine code → the
assemblers A1 and A2 → F0, a small Fortran compiler in assembly → F1, a compiler for a larger subset, written in Fortran → ffc and the kernel. [fortseed](https://github.com/lazy-fortran/fortseed) and
its sister repositories do the same for C, Go, Rust, Python and Ada. seedbench compares these ways in length, speed and safety, also with established compilers, and publishes where each loses.

## Results

**`fort1` in Fortran has about 20 % more tokens than its counterparts in C and Go, as many as in Ada, and fewer than in Rust.** `fort1`, `c2`, `g2`, `r2`, `ad2` and `py2` are compilers of the same kind and by the same authors, each written in the
subset that it translates. They write the assembly language of A2, and each translates itself to the same bytes. One program per language shows a tendency and no law. A token is a
name, a number, a text or a single other character, without comments. The last column is the same compiler built by gfortran, gcc, Go, rustc or GNAT, for `py2` it is CPython:

| Compiler | Lines with code | Tokens | Bytes of its program | Million cycles for its own source | Cycles per token | Million cycles, built by the usual compiler |
|---|---:|---:|---:|---:|---:|---:|
| F1 | 3522 | 25999 | 149946 | 43 | 1671 | 26 |
| fort1 | 1610 | 11443 | 59637 | 18 | 1616 | 10 |
| c2 | 1290 | 9525 | 46727 | 13 | 1411 | 5 |
| c2-checked | 1291 | 9528 | 57133 | 12 | 1288 | 4 |
| g2 | 1818 | 9344 | 59047 | 16 | 1741 | 7 |
| r2 | 1924 | 14728 | 74250 | 16 | 1102 | 9 |
| ad2 | 1864 | 11136 | 66690 | 12 | 1091 | 7 |
| py2 | 1283 | 8099 | 56350 | 24 | 3068 | 366 |

The languages demand different things, so the numbers count only together with the features:

| | F1 | fort1 | c2 | g2 | r2 | ad2 | py2 |
|---|---|---|---|---|---|---|---|
| index and division checked | yes | yes | with `#pragma checked` | yes | yes | yes | yes |
| overflow stops the program | no | no | no | no | no | yes | yes |
| variable without value | possible | possible | possible | always 0 | possible, `rustc` rejects it | possible | rejected |
| arguments compared with the procedure | yes | yes | yes | yes | yes | yes | yes |
| arrays as arguments | with length | with length | address | with length | with length, `&` or `&mut` | with length | with length |
| records | yes | yes | yes | yes | yes | yes | no |
| allocated memory | yes, use after freeing rejected | no | no | no | no | no | no |
| modules, initial values of arrays, sections, constants of 64 bits | yes | no | no | no | no | no | no |

F1 is 2.3 times as long as `fort1`. The additional features explain 6,700 of the 14,600 tokens in between:

| Part of F1 | Lines with code | Tokens |
|---|---:|---:|
| memory with allocate, deallocate, move_alloc | 77 | 479 |
| rule against freed memory | 139 | 974 |
| modules and interfaces | 138 | 880 |
| arrays with constant initial values | 149 | 1104 |
| sections of arrays and texts | 114 | 862 |
| numbers of 64 bits | 44 | 347 |
| intrinsic functions | 124 | 881 |
| select case, also with texts and ranges | 99 | 656 |
| checks left out where a loop proves them | 53 | 549 |
| **rest of F1** | 2585 | 19267 |

The rest is not divided further: single values as changeable arguments, assignment of whole texts, several units, and the structure of F1, which first turns the
whole source into a list of tokens. A shorter F1 is possible. In Go every index is checked by definition, for no more tokens than C without checks. `py2` is the shortest and strictest, but has no records.
If the aim were only the shortest safe chain, a subset of Go or Python would be the better choice.

**The way to a C compiler is about seven times shorter than the established one**, counted in tokens of hand-written source:

| Way to C | Lines with code | Tokens |
|---|---:|---:|
| FortOS to C | 13050 | 87526 |
| live-bootstrap to C | 80365 | 591942 |

[All parts](results/lines.md)

Both ends translate GCC 4.0.4. This compares two projects and not Fortran with C: live-bootstrap uses existing programs, Mes, Nyacc and two versions of TinyCC, which
do more than this step needs. It also runs on several processors, FortOS builds GCC only on x86-64.

**Programs of F1 are 5.3 times slower than those of `gcc -O2`, 3.4 times slower than those of `gfortran -O2` and 1.9 times slower than those of TinyCC**, which does not optimise either. Checks
of indexes cost nothing measurable in `c2`, 2 % in Clang, 5 % in Zig (with checks of overflow), 11 % in Go, 21 % in gfortran and 54 % in Ada (with overflow, mostly in the matrix product).
[Speed of five programs](results/speed.md) on a Ryzen 9 5950X, options in [compile.sh](speed/compile.sh). `words` counts words with a hash table. The numbers are the smallest of 12 rounds, but other
programs ran on the computer, so differences below 10 % mean little:

| Million processor cycles | sieve | heap sort | matrix product | SHA-256 | words | geometric mean, gcc-O2 = 1 |
|---|---:|---:|---:|---:|---:|---:|
| f1 | 2162 | 992 | 5544 | 4287 | 2898 | 5.25 |
| gfortran-O0 | 936 | 714 | 4486 | 3119 | 2998 | 3.77 |
| gfortran-O2 | 261 | 438 | 1162 | 1326 | 1875 | 1.55 |
| gfortran-O2-bounds | 278 | 445 | 2413 | 1280 | 2238 | 1.88 |
| flang-O2 | 281 | 418 | 964 | 386 | 1635 | 1.14 |
| lfortran-fast | 243 | 351 | 942 | 571 | 1340 | 1.11 |
| c2 | 2056 | 1093 | 5502 | 3658 | 2721 | 5.06 |
| c2-checked | 1942 | 1092 | 5590 | 3676 | 2817 | 5.06 |
| tcc | 678 | 604 | 3020 | 1898 | 2595 | 2.78 |
| gcc-O0 | 621 | 601 | 3064 | 1651 | 2529 | 2.64 |
| gcc-O2 | 221 | 378 | 885 | 393 | 1270 | 1.00 |
| clang-O2 | 268 | 339 | 909 | 368 | 1291 | 1.01 |
| clang-O2-bounds | 273 | 353 | 936 | 379 | 1268 | 1.03 |
| filc-O2 | 708 | 455 | 3846 | 725 | 1944 | 2.16 |
| rust-O | 300 | 354 | 937 | 404 | 1448 | 1.10 |
| go | 306 | 415 | 1065 | 569 | 1579 | 1.27 |
| go-unchecked | 264 | 359 | 982 | 539 | 1411 | 1.14 |
| zig-safe | 234 | 368 | 981 | 378 | 1519 | 1.06 |
| zig-fast | 248 | 326 | 975 | 360 | 1340 | 1.01 |
| ada-O2 | 258 | 453 | 2217 | 455 | 1531 | 1.37 |
| ada-O2-unchecked | 243 | 403 | 445 | 351 | 1374 | .89 |

**No planted error reaches foreign memory in programs of F1. Overflow and variables without a value pass.** 176 planted errors, each with a correct twin ([method](docs/SAFETY.md),
[options of the compilers](errors/compile.sh)). `stopped` is a message, `crashed` for example a segmentation fault. SPARK is told that the input is 0, which helps its proof:

| Variant | rejected | stopped | crashed | only a warning | not noticed | not possible or no error | correct programs rejected |
|---|---:|---:|---:|---:|---:|---:|---:|
| f1 | 64 | 96 | 3 | 0 | 11 | 2 | 0 |
| gfortran | 4 | 7 | 39 | 55 | 68 | 3 | 0 |
| gfortran-check | 4 | 161 | 3 | 0 | 5 | 3 | 0 |
| c2 | 3 | 0 | 48 | 0 | 72 | 53 | 0 |
| c2-checked | 4 | 106 | 3 | 0 | 10 | 53 | 1 |
| gcc | 2 | 7 | 34 | 34 | 98 | 1 | 0 |
| gcc-hardened | 2 | 106 | 17 | 14 | 36 | 1 | 0 |
| gcc-sanitize | 2 | 167 | 0 | 2 | 5 | 0 | 0 |
| filc | 1 | 118 | 0 | 18 | 38 | 1 | 0 |
| rust | 76 | 91 | 0 | 0 | 8 | 1 | 0 |
| rust-debug | 76 | 97 | 0 | 0 | 2 | 1 | 0 |
| go | 61 | 89 | 0 | 0 | 8 | 18 | 0 |
| zig | 63 | 96 | 1 | 0 | 15 | 1 | 0 |
| ada | 81 | 89 | 0 | 0 | 3 | 3 | 0 |
| spark | 173 | 0 | 0 | 0 | 0 | 3 | 1 |

Errors that the program did not notice, with or without a warning, of all that can be written in the language:

| Variant | index, text and section outside | freed memory | no memory or wrong size | variable without value | wrong number | wrong type or argument | stack |
|---|---:|---:|---:|---:|---:|---:|---:|
| f1 | 0 of 139 | 0 of 13 | 1 of 5 | 2 of 3 | 8 of 10 | 0 of 2 | 0 of 2 |
| gfortran | 105 of 139 | 4 of 13 | 4 of 5 | 3 of 3 | 7 of 10 | 0 of 2 | 0 of 1 |
| gfortran-check | 0 of 139 | 0 of 13 | 0 of 5 | 3 of 3 | 2 of 10 | 0 of 2 | 0 of 1 |
| c2 | 61 of 106 | 1 of 1 | - | 2 of 2 | 8 of 10 | 0 of 2 | 0 of 2 |
| c2-checked | 0 of 106 | 0 of 1 | - | 2 of 2 | 8 of 10 | 0 of 2 | 0 of 2 |
| gcc | 103 of 139 | 14 of 14 | 3 of 5 | 3 of 3 | 8 of 10 | 0 of 3 | 1 of 1 |
| gcc-hardened | 22 of 139 | 14 of 14 | 3 of 5 | 3 of 3 | 8 of 10 | 0 of 3 | 0 of 1 |
| gcc-sanitize | 0 of 139 | 2 of 14 | 0 of 5 | 3 of 3 | 2 of 10 | 0 of 3 | 0 of 2 |
| filc | 42 of 139 | 1 of 14 | 0 of 5 | 3 of 3 | 10 of 10 | 0 of 3 | 0 of 1 |
| rust | 0 of 139 | 0 of 14 | 0 of 5 | 0 of 2 | 7 of 10 | 0 of 3 | 1 of 2 |
| rust-debug | 0 of 139 | 0 of 14 | 0 of 5 | 0 of 2 | 2 of 10 | 0 of 3 | 0 of 2 |
| go | 0 of 139 | - | 0 of 5 | - | 8 of 10 | 0 of 3 | 0 of 1 |
| zig | 0 of 139 | 13 of 14 | 0 of 5 | 2 of 3 | 0 of 10 | 0 of 3 | 0 of 1 |
| ada | 0 of 139 | 0 of 14 | 0 of 5 | 3 of 3 | 0 of 8 | 0 of 3 | 0 of 1 |
| spark | 0 of 139 | 0 of 14 | 0 of 5 | 0 of 3 | 0 of 8 | 0 of 3 | 0 of 1 |

## Judgement

| Question | Answer |
|---|---|
| Is a bootstrap through Fortran longer than one through C? | The compiler is, by 20 % in tokens with nearly equal features. The whole way to C is shorter than live-bootstrap, but through its design |
| What does the Fortran of F1 lose against Rust? | detection of variables without value, of data races and in tests of overflow, a fast optimiser, a large community |
| What does it lose against SPARK? | proof instead of checks, and all of arithmetic |
| What is better than in C? | index checks, no pointers, no use of freed memory |
| Would a safe subset of C be simpler? | simpler to translate, as `c2` shows. But it has no arithmetic with pointers and needs a length for each, so existing C would have to be rewritten |
| What speaks for Fortran? | one language for kernel, compiler and numerical programs, with an ISO standard and several independent compilers that check the source |
| What speaks against it? | an argument is a reference, so a change of the variable elsewhere changes the argument. F1 is larger than it has to be, its programs run slower than those of TinyCC, few programmers know the language |

[Bootstrap paths of 20 languages](docs/BOOTSTRAP.md) shows which of them need C++ and which only C.

## Run it

```sh
./compare.sh            # downloads, builds, measures and writes results/ and this file, about an hour
errors/run.sh f1 rust   # planted errors for two variants
speed/run.sh 5          # speed with 5 rounds
```

Needed: x86-64 Linux with `gcc`, `gfortran`, `clang`, `rustc`, `go`, `zig`, `python3`, `perf`, `git`, `curl`, `make`, `patchelf`. Optional: `flang`, `lfortran`, `tcc`. GNAT, GNATprove and
Fil-C are downloaded. All downloads go to `build/`, with address, hash and licence in [sources.txt](sources.txt). F1 was measured as it was part of FortOS in December 2026, which is no longer public, so this part cannot be repeated from outside. This repository contains none of them.

| Folder | Content |
|---|---|
| `fortran` | the small compiler `fort1`, the base of a shorter F1. The others come from [cseed](https://github.com/lazy-fortran/cseed), [goseed](https://github.com/lazy-fortran/goseed), [rustseed](https://github.com/lazy-fortran/rustseed), [adaseed](https://github.com/lazy-fortran/adaseed) and [pyseed](https://github.com/lazy-fortran/pyseed) |
| `speed` | five programs in six languages, building and measuring |
| `errors` | templates of the planted errors |
| `lines` | list of the counted sources |
| `results` | last results of the scripts |

MIT licence.

# Bootstrap paths of languages

A compiler written in its own language needs an earlier compiler. The table names what a build from source starts from today. Statements
come from the linked pages, read in December 2026. A dash means that we have not looked for a path, `none` that the sources know of none.

| Language or compiler | Written in | Start of a build from source | Smallest known source-only path |
|---|---|---|---|
| GCC, C and C++ | C++ | a compiler for [C++14](https://gcc.gnu.org/install/prerequisites.html) | [live-bootstrap](https://github.com/fosslinux/live-bootstrap): 847 bytes in two programs, then Mes, TinyCC, GCC 4.0.4, 4.7.4, 10.5, 15.2 |
| LLVM, Clang, Flang | C++ | [GCC 7.4 or Clang 5](https://llvm.org/docs/GettingStarted.html) | through GCC |
| LFortran | C++ | [a C++ compiler, LLVM](https://docs.lfortran.org/en/installation/) | through GCC and LLVM |
| GNAT, Ada | Ada | [GNAT 5.4 or newer](https://gcc.gnu.org/install/prerequisites.html) | [none complete](https://bootstrapping.miraheze.org/wiki/Bootstrapping_Specific_Languages), proposed through the interpreter Ada/Ed in C |
| Rust | Rust | [the previous version as a downloaded program](https://github.com/rust-lang/rust/blob/master/src/bootstrap/README.md) | [mrustc](https://github.com/thepowersgang/mrustc) in C++14 builds version 1.90, then each version the next one |
| Go | Go | [Go of about a year before](https://go.dev/doc/install/source) | Go 1.4 in C, then 1.17, 1.20, 1.22 and so on |
| Zig | Zig | [a C compiler and a stored WebAssembly program of 637 kB](https://ziglang.org/news/goodbye-cpp/) | none without the stored program |
| Swift | C++, Swift | [a C++ compiler and Swift](https://github.com/swiftlang/swift/blob/main/docs/HowToGuides/GettingStarted.md) | - |
| D | D | [a D compiler](https://github.com/dlang/dmd) | [GDC of GCC 11 in C++, then newer ones](https://gcc.gnu.org/install/prerequisites.html) |
| Nim | Nim | [C written by an earlier version](https://github.com/nim-lang/Nim#compiling) | - |
| OCaml | OCaml | [bytecode stored with the source](https://github.com/ocaml/ocaml/blob/trunk/BOOTSTRAP.adoc) | [Camlboot](https://arxiv.org/abs/2202.09231) for version 4.07 |
| Haskell, GHC | Haskell | [GHC](https://github.com/ghc/ghc/blob/master/INSTALL.md) | [none known, an attempt through Hugs stopped](https://elephly.net/posts/2017-01-09-bootstrapping-haskell-part-1.html) |
| Java | Java, C++ | a JDK of the version before | [Jikes in C++, then older versions](https://bootstrapping.miraheze.org/wiki/Bootstrapping_Specific_Languages) |
| Free Pascal | Pascal | [the previous version](https://wiki.freepascal.org/Installing_the_Free_Pascal_Compiler) | none |
| Common Lisp, SBCL | Lisp, C | [another Common Lisp](https://github.com/sbcl/sbcl/blob/master/INSTALL) and a C compiler | through CLISP |
| Julia | C, C++, Lisp, Julia | [C and C++ compilers, gfortran, LLVM, Python, Perl](https://github.com/JuliaLang/julia/blob/master/doc/src/devdocs/build/build.md) | through GCC and LLVM |
| Python | C, Python | [a compiler for C11](https://docs.python.org/3/using/configure.html) | through a C compiler |
| Ruby | C, Ruby | [a C compiler](https://github.com/ruby/ruby/blob/master/doc/contributing/building_ruby.md). rustc only for YJIT | through a C compiler |
| Lua | C | [a compiler for ISO C](https://www.lua.org/manual/5.4/readme.html) | through a C compiler |
| FortOS, ffc | Fortran | [107 bytes](https://github.com/lazy-fortran/fortos/blob/main/design/CHAIN.md), under Linux with a starter of 463 bytes that offers it reading and writing | the same: seed, A1, A2, F0, F1, ffc |

## C or C++

| Needs | Languages |
|---|---|
| only a C compiler | Go (through 1.4), Lua, Python, Ruby, Nim and Zig with stored intermediate code |
| C++ | GCC since 4.8, LLVM and all languages on it (Flang, LFortran, Julia, Swift, the usual Rust), Java, Rust through mrustc, D through GDC 11 |
| itself, without a complete other path | Ada, Haskell, Free Pascal |

A chain without C++ reaches GCC up to version 4.7, which is written in C and translates C++. All later C++ follows from it. ffc translates GCC 4.0.4, and
FortOS has gone on from there to [GCC 15](https://github.com/lazy-fortran/fortos/blob/main/ROADMAP.md), so the languages of the second row follow without C++ code of our own.

# Safety of languages and compilers

F1 is the first compiler of [FortOS](https://github.com/lazy-fortran/fortos). It translates a subset of Fortran without pointers.

An error is noticed if the compiler rejects the program or if the program stops. It is not noticed if the program goes on with wrong
values or changed memory.

## Planted errors

`errors/run.sh` writes 176 programs with one error each in Fortran, C, the C subset of `c2`, Rust, Go, Zig and Ada, and the same programs without the error. The second
set shows that a compiler rejects the error and not the program. 128 programs combine a wrong index with four kinds of storage (global,
local, allocated, component), two types, reading and writing, four distances, and an index known to the compiler or not. 48 programs contain
the other errors. [errors.md](../results/errors.md) holds the results.

The rules stood before the first run:

- One program tests one error. Nothing in the source announces it.
- `rejected` is an error message of the compiler, `stopped` a message or a deliberate trap of the program, `crashed` an end by the processor, such as a
  segmentation fault. All three count as noticed, a warning does not.
- What a language cannot express has a column of its own. Go has a garbage collector and gives every variable a value, C2 has no
  allocated memory.
- 100 MB of local variables count as an error only where the program fails.

- `c2` with checks and SPARK reject one correct program each: a function that returns a pointer.

## Meaning of the numbers

| Compiler | Memory errors that pass | Reason |
|---|---|---|
| F1 | none | checks, freed arrays followed through calls. A wrong size after an overflow gives a smaller array, and its indexes are checked against that size |
| Rust, Go | none | checks, borrow checker or garbage collector. In one Rust program endless recursion ran on as a loop |
| SPARK | none, and no wrong numbers | proof before the first run |
| Ada, checks on | none here | `Unchecked_Deallocation` allows more than these programs show |
| Zig, safe mode | use of freed memory, address of a local variable | no rule for lifetimes |
| gfortran with all checks and sanitizers | none here | a tool for tests |
| gcc with sanitizers | writing to freed memory, only a warning | the compiler removes the write that nothing reads. Otherwise as above |
| Fil-C | index up to 15 bytes behind an array, index into the next component, address of a local variable | arrays are rounded to 16 bytes, a check covers the whole structure. The memory belongs to the same object, and the garbage collector keeps the local variable |
| gcc `-O2`, gfortran `-O2` | most | no checks |

SPARK knows here that the input is 0, because the contract of the input procedure says so. Without it the proof fails until the program tests its input.
That is the point of SPARK, but its correct programs would then differ from the others.

A list of records with indexes instead of pointers can still hold the index of a record that means something else by now. No memory outside the list is
reached, and no language here except SPARK with suitable contracts finds this error.

## Distance from F1 to Rust and SPARK

| Property | F1 | Rust | SPARK | How F1 can gain it |
|---|---|---|---|---|
| index inside the array | at run time | at run time | proved | proof for more loops, one rule each |
| no use of freed memory | rejected | rejected | proved | - |
| no use of a variable without value | not noticed | rejected | proved | flow analysis in F1, or in the parser of ffc |
| no overflow | not noticed | stops in debug mode | proved | one jump per operation |
| no data race | processes share no memory | rejected | proved | - |
| no wrong type, no missing argument | rejected | rejected | rejected | - |
| functional properties | not expressible | not expressible | proved with contracts | contracts as comments, checked by a tool |
| unsafe code | assembly in modules `*_ffi` | `unsafe` blocks | `SPARK_Mode => Off` | - |
| compiler to be trusted | 6,600 lines with everything below F1 | rustc and LLVM | GNAT, GCC, provers | - |

seL4 is the other extreme: 10,000 to 16,000 lines of C with a [proof in Isabelle](https://sel4.systems/About/FAQ.html) of the whole function, for some processors down to
the machine code. Its safety comes from the proof and not from C.

## C with rules

| Approach | Gives | Lacks |
|---|---|---|
| subset with lengths in the argument list (`c2` with `#pragma checked` here) | every index checked, no pointer arithmetic | memory from the heap would need a rule for freeing |
| [`-fbounds-safety`](https://clang.llvm.org/docs/BoundsSafety/index.html) | checked pointers through annotations | lifetimes. Clang offers only a part of it so far |
| [Fil-C](https://fil-c.org/) | all of C with checks and a garbage collector | speed, see [speed.md](../results/speed.md), and a small compiler |
| sanitizers | almost all errors in a test | use in the finished program |

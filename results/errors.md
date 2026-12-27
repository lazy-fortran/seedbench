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

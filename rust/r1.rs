// R1: translates a subset of Rust to A2, as F1 does with a subset of Fortran. Written in this subset.
//
// In the subset: usize, i64, bool, i32 and u8 as elements, arrays, structs, functions, constants, if, while, loop, for over a range,
// match with numbers. References to a struct and slices exist only as arguments. Without: heap, traits, generics, closures, enums,
// lifetimes, macros. No reference is ever stored, so none can outlive its value, and the rules of the borrow checker for two
// references at the same time, which R1 does not check, are not needed for the safety of memory. rustc checks them.
// Every index and every division is checked.
//
// The translated program: t6 = global variables, t7 = frame, values in t0, right side of an operator in t1. A slice is a pair:
// address in t0, length in t2. Arguments are pushed from left to right, 8 bytes each. The variables of main are global.
mod host;
use host::*;

const MAX_SOURCE: usize = 1000000;
const MAX_NAMES: usize = 20000;
const MAX_SYMBOLS: usize = 20000;
const MAX_HASHES: usize = 16384;
const MAX_TEXTS: usize = 100000;
const WINDOW: usize = 8;

// Tokens. A character c is c + 256, two characters c and d are c + 256 + 256*d
const END: usize = 0;
const NUMBER: usize = 1;
const TEXT: usize = 2;
const NAME: usize = 3;

// Classes of symbols
const VARIABLE: usize = 1;
const FUNCTION: usize = 2;
const CONSTANT: usize = 3;
const TYPE: usize = 4;
const FIELD: usize = 5;

// Types, and kinds of types
const UNIT: usize = 0;
const UNTYPED: usize = 1;
const I64: usize = 2;
const USIZE: usize = 3;
const I32: usize = 4;
const U8: usize = 5;
const BOOL: usize = 6;
const ARRAY: usize = 7;
const SLICE: usize = 8;
const STRUCT: usize = 9;
const REFERENCE: usize = 10;
const SECTION: usize = 11; // a[i..j] before & stands in front of it

// Words in the order in which they are entered
const W_MOD: usize = 1;
const W_USE: usize = 2;
const W_CONST: usize = 3;
const W_STRUCT: usize = 4;
const W_FN: usize = 5;
const W_LET: usize = 6;
const W_MUT: usize = 7;
const W_IF: usize = 8;
const W_ELSE: usize = 9;
const W_WHILE: usize = 10;
const W_LOOP: usize = 11;
const W_FOR: usize = 12;
const W_IN: usize = 13;
const W_MATCH: usize = 14;
const W_BREAK: usize = 15;
const W_CONTINUE: usize = 16;
const W_RETURN: usize = 17;
const W_AS: usize = 18;
const W_LEN: usize = 19;
const W_TRUE: usize = 20;
const W_FALSE: usize = 21;
const W_I64: usize = 22;
const W_USIZE: usize = 23;
const W_I32: usize = 24;
const W_U8: usize = 25;
const W_BOOL: usize = 26;
const W_B: usize = 27;
const W_OTHERWISE: usize = 28;
const W_MAIN: usize = 29;

// Instructions of A2
const SET: usize = 1;
const COPY: usize = 2;
const ADD: usize = 3;
const SUBTRACT: usize = 4;
const MULTIPLY: usize = 5;
const DIVIDE: usize = 6;
const REMAINDER: usize = 7;
const AND: usize = 8;
const OR: usize = 9;
const XOR: usize = 10;
const LEFT: usize = 11;
const RIGHT: usize = 12;
const EQUAL: usize = 13;
const NOT_EQUAL: usize = 14;
const LESS: usize = 15;
const LESS_EQUAL: usize = 16;
const GREATER: usize = 17;
const GREATER_EQUAL: usize = 18;
const ADD_NUMBER: usize = 19;
const LOAD8: usize = 20;
const LOAD32: usize = 21;
const LOAD64: usize = 22;
const STORE8: usize = 23;
const STORE32: usize = 24;
const STORE64: usize = 25;
const PUSH: usize = 26;
const POP: usize = 27;
const ADDRESS: usize = 28;
const STACK: usize = 29;

const THROUGH: usize = 8; // base of a place whose address stands in the frame at slot

// How a block or statement ends
const GOES_ON: usize = 0;
const NEVER: usize = 1;
const WITH_VALUE: usize = 2;

struct Compiler {
    source: [u8; MAX_SOURCE],
    length: usize,
    at: usize,
    line: usize,
    name_place: [i32; MAX_NAMES],
    name_length: [i32; MAX_NAMES],
    name_next: [i32; MAX_NAMES],
    name_symbol: [i32; MAX_NAMES],
    hash_name: [i32; MAX_HASHES],
    names: usize,
    symbols: usize,
    s_name: [i32; MAX_SYMBOLS],
    s_class: [i32; MAX_SYMBOLS],
    s_type: [i32; MAX_SYMBOLS],
    s_place: [i64; MAX_SYMBOLS],
    s_base: [i32; MAX_SYMBOLS],
    s_next: [i32; MAX_SYMBOLS],
    s_before: [i32; MAX_SYMBOLS],
    s_mutable: [bool; MAX_SYMBOLS],
    types: usize,
    t_kind: [i32; MAX_SYMBOLS],
    t_element: [i32; MAX_SYMBOLS],
    t_count: [i32; MAX_SYMBOLS], // elements of an array, 1 for a mutable reference
    t_size: [i32; MAX_SYMBOLS],
    t_field: [i32; MAX_SYMBOLS],
    kind: usize, // present token
    value: usize,
    text_length: usize,
    text: [u8; MAX_TEXTS],
    texts: usize,
    text_bytes: usize,
    text_first: [i32; MAX_SYMBOLS],
    text_size: [i32; MAX_SYMBOLS],
    x_place: bool, // expression: a place, or a value in t0
    x_mutable: bool,
    x_type: usize,
    x_base: usize,
    x_slot: i64,
    x_distance: i64,
    globals: i64,
    frame: i64,
    in_main: bool,
    labels: usize,
    return_label: usize,
    break_label: usize,
    continue_label: usize,
    has_break: bool,
    result: usize,
    waiting: usize,
    w_op: [usize; WINDOW],
    w_a: [usize; WINDOW],
    w_b: [usize; WINDOW],
    w_n: [i64; WINDOW],
    checks: usize,
    check_line: [i32; MAX_SYMBOLS],
    check_label: [i32; MAX_SYMBOLS],
}

fn say(s: &[u8]) {
    for i in 0..s.len() {
        put_error_byte(s[i] as usize);
    }
}

fn say_number(n: usize) {
    if n > 9 {
        say_number(n / 10);
    }
    put_error_byte(48 + n % 10);
}

fn fail(c: &Compiler, s: &[u8]) {
    say(b"line ");
    say_number(c.line);
    say(b": ");
    say(s);
    say(b", near: ");
    let mut i = c.at;
    while i < c.length && c.source[i] != 10 {
        put_error_byte(c.source[i] as usize);
        i += 1;
    }
    put_error_byte(10);
    stop(1);
}

fn limit(c: &Compiler, n: usize, most: usize) {
    if n >= most {
        fail(c, b"program too large");
    }
}

// ------ Output

fn out(s: &[u8]) {
    for i in 0..s.len() {
        put_byte(s[i] as usize);
    }
}

fn out_digit(d: usize) {
    if d > 9 {
        put_byte(87 + d);
    } else {
        put_byte(48 + d);
    }
}

fn out_hex(n: i64) {
    let mut shift = 60;
    while shift > 0 && (n >> shift) & 15 == 0 {
        shift -= 4;
    }
    while shift > 0 {
        out_digit(((n >> shift) & 15) as usize);
        shift -= 4;
    }
    out_digit((n & 15) as usize);
}

fn out_register(r: usize) {
    out(b" t");
    put_byte(48 + r);
}

fn out_label(n: usize) {
    out(b" l");
    out_hex(n as i64);
}

fn out_name(c: &Compiler, name: usize) {
    out(b"f_");
    for i in 0..c.name_length[name] as usize {
        put_byte(c.source[c.name_place[name] as usize + i] as usize);
    }
}

fn out_op(op: usize) {
    match op {
        SET => out(b"set"),
        COPY => out(b"copy"),
        ADD => out(b"add"),
        SUBTRACT => out(b"subtract"),
        MULTIPLY => out(b"multiply"),
        DIVIDE => out(b"divide"),
        REMAINDER => out(b"remainder"),
        AND => out(b"and"),
        OR => out(b"or"),
        XOR => out(b"xor"),
        LEFT => out(b"shift_left"),
        RIGHT => out(b"shift_right"),
        ADD_NUMBER => out(b"add_number"),
        LOAD8 => out(b"load8"),
        LOAD32 => out(b"load32"),
        LOAD64 => out(b"load64"),
        STORE8 => out(b"store8"),
        STORE32 => out(b"store32"),
        STORE64 => out(b"store64"),
        PUSH => out(b"push"),
        POP => out(b"pop"),
        ADDRESS => out(b"address"),
        STACK => out(b"stack_to"),
        _ => stop(3),
    }
}

fn out_comparison(op: usize) {
    match op {
        EQUAL | NOT_EQUAL => out(b"equal t0 t1"),
        LESS | GREATER_EQUAL => out(b"less t0 t1"),
        _ => out(b"less t1 t0\ncopy t0 t1"),
    }
    if op == NOT_EQUAL || op == LESS_EQUAL || op == GREATER_EQUAL {
        out(b"\nset t1 1\nxor t0 t1");
    }
}

fn out_instruction(c: &Compiler, i: usize) {
    let op = c.w_op[i];
    if op >= EQUAL && op <= GREATER_EQUAL {
        out_comparison(op);
    } else {
        out_op(op);
        out_register(c.w_a[i]);
        if op >= COPY && op <= RIGHT || op >= LOAD8 && op <= STORE64 {
            out_register(c.w_b[i]);
        }
        if op == ADDRESS {
            out(b" d");
            out_hex(c.w_n[i]);
        }
        if op == SET {
            put_byte(32);
            out_hex(c.w_n[i]);
        }
        if op == ADD_NUMBER || op >= LOAD8 && op <= STORE64 {
            put_byte(32);
            out_hex(c.w_n[i] & 4294967295);
        }
    }
    put_byte(10);
}

fn flush(c: &mut Compiler) {
    for i in 0..c.waiting {
        out_instruction(c, i);
    }
    c.waiting = 0;
}

fn move_waiting(c: &mut Compiler, from: usize, to: usize) {
    c.w_op[to] = c.w_op[from];
    c.w_a[to] = c.w_a[from];
    c.w_b[to] = c.w_b[from];
    c.w_n[to] = c.w_n[from];
}

fn instruction(c: &mut Compiler, op: usize, a: usize, b: usize, n: i64) {
    if c.waiting > 0 && a == 0 && b == 1 && (op == ADD || op == SUBTRACT) {
        let last = c.waiting - 1;
        if c.w_op[last] == SET && c.w_a[last] == 1 {
            c.w_op[last] = ADD_NUMBER; // a constant on the right
            c.w_a[last] = 0;
            if op == SUBTRACT {
                c.w_n[last] = -c.w_n[last];
            }
            return;
        }
    }
    if c.waiting == WINDOW {
        out_instruction(c, 0);
        c.waiting = WINDOW - 1;
        for i in 0..WINDOW - 1 {
            move_waiting(c, i + 1, i);
        }
    }
    let i = c.waiting;
    c.w_op[i] = op;
    c.w_a[i] = a;
    c.w_b[i] = b;
    c.w_n[i] = n;
    c.waiting += 1;
}

// A value was pushed, another one computed in t0: first to t0, second to t1. No push if the second one is simple
fn take_left(c: &mut Compiler) {
    let n = c.waiting;
    if n > 1 && c.w_a[n - 1] == 0 {
        let is_load = c.w_op[n - 1] >= LOAD8 && c.w_op[n - 1] <= LOAD64;
        if c.w_op[n - 2] == PUSH && c.w_a[n - 2] == 0 && (c.w_op[n - 1] == SET || is_load && c.w_b[n - 1] >= 6) {
            move_waiting(c, n - 1, n - 2);
            c.w_a[n - 2] = 1;
            c.waiting = n - 1;
            return;
        }
        if n > 2 && is_load && c.w_b[n - 1] == 3 && c.w_op[n - 2] == LOAD64 && c.w_a[n - 2] == 3 && c.w_op[n - 3] == PUSH && c.w_a[n - 3] == 0 {
            move_waiting(c, n - 2, n - 3);
            move_waiting(c, n - 1, n - 2);
            c.w_a[n - 2] = 1;
            c.waiting = n - 1;
            return;
        }
    }
    instruction(c, COPY, 1, 0, 0);
    instruction(c, POP, 0, 0, 0);
}

fn new_label(c: &mut Compiler) -> usize {
    c.labels += 1;
    c.labels
}

fn put_label(c: &mut Compiler, label: usize) {
    flush(c);
    out(b":l");
    out_hex(label as i64);
    put_byte(10);
}

fn line_with_label(c: &mut Compiler, s: &[u8], label: usize) {
    flush(c);
    out(s);
    out_label(label);
    put_byte(10);
}

fn jump(c: &mut Compiler, label: usize) {
    line_with_label(c, b"jump", label);
}

fn jump_if_zero(c: &mut Compiler, label: usize) {
    let mut op = 0;
    if c.waiting > 0 {
        op = c.w_op[c.waiting - 1];
    }
    if op >= EQUAL && op <= GREATER_EQUAL {
        c.waiting -= 1;
    }
    match op {
        EQUAL => line_with_label(c, b"jump_not_equal t0 t1", label),
        NOT_EQUAL => line_with_label(c, b"jump_equal t0 t1", label),
        LESS => line_with_label(c, b"jump_less_equal t1 t0", label),
        LESS_EQUAL => line_with_label(c, b"jump_less t1 t0", label),
        GREATER => line_with_label(c, b"jump_less_equal t0 t1", label),
        GREATER_EQUAL => line_with_label(c, b"jump_less t0 t1", label),
        _ => line_with_label(c, b"jump_is t0 0", label),
    }
}

// ------ Tokens

fn is_letter(b: u8) -> bool {
    b >= b'a' && b <= b'z' || b >= b'A' && b <= b'Z' || b == b'_'
}

fn is_digit(b: u8) -> bool {
    b >= b'0' && b <= b'9'
}

fn same(c: &Compiler, a: usize, b: usize, count: usize) -> bool {
    for i in 0..count {
        if c.source[a + i] != c.source[b + i] {
            return false;
        }
    }
    true
}

// The same number for the same name
fn find_name(c: &mut Compiler, place: usize, count: usize) -> usize {
    let mut hash = 0;
    for i in 0..count {
        hash = (hash * 31 + c.source[place + i] as usize) & (MAX_HASHES - 1);
    }
    let mut name = c.hash_name[hash] as usize;
    while name != 0 {
        if c.name_length[name] as usize == count && same(c, c.name_place[name] as usize, place, count) {
            return name;
        }
        name = c.name_next[name] as usize;
    }
    c.names += 1;
    name = c.names;
    limit(c, name, MAX_NAMES);
    c.name_place[name] = place as i32;
    c.name_length[name] = count as i32;
    c.name_next[name] = c.hash_name[hash];
    c.hash_name[hash] = name as i32;
    name
}

// In quotes, at is on it
fn character(c: &mut Compiler) -> usize {
    let mut b = c.source[c.at];
    c.at += 1;
    if b != b'\\' {
        return b as usize;
    }
    b = c.source[c.at];
    c.at += 1;
    if b == b'n' {
        return 10;
    }
    if b == b't' {
        return 9;
    }
    b as usize
}

fn skip(c: &mut Compiler) {
    while c.at < c.length {
        let b = c.source[c.at];
        if b == b'/' && c.source[c.at + 1] == b'/' {
            while c.source[c.at] != 10 {
                c.at += 1;
            }
        } else if b == b' ' || b == 10 || b == 9 || b == 13 {
            if b == 10 {
                c.line += 1;
            }
            c.at += 1;
        } else {
            return;
        }
    }
}

fn read_text(c: &mut Compiler) {
    c.at += 1;
    c.kind = TEXT;
    c.value = c.text_bytes;
    while c.source[c.at] != b'"' {
        limit(c, c.text_bytes + 1, MAX_TEXTS);
        c.text[c.text_bytes] = character(c) as u8;
        c.text_bytes += 1;
    }
    c.at += 1;
    c.text_length = c.text_bytes - c.value;
}

// Two characters that are one token
fn is_pair(b: u8, d: u8) -> bool {
    if d == b'=' {
        return b == b'=' || b == b'!' || b == b'<' || b == b'>' || b == b'+' || b == b'-';
    }
    if d == b'>' && (b == b'-' || b == b'=') {
        return true;
    }
    b == d && (b == b'&' || b == b'|' || b == b'<' || b == b'>' || b == b':' || b == b'.')
}

fn next(c: &mut Compiler) {
    skip(c);
    c.kind = END;
    c.value = 0;
    if c.at >= c.length {
        return;
    }
    let first = c.at;
    let b = c.source[first];
    if is_letter(b) {
        while is_letter(c.source[c.at]) || is_digit(c.source[c.at]) {
            c.at += 1;
        }
        c.value = find_name(c, first, c.at - first);
        c.kind = NAME;
        if c.value == W_B && c.source[c.at] == b'"' {
            read_text(c);
        } else if c.value == W_B && c.source[c.at] == b'\'' {
            c.at += 1;
            c.kind = NUMBER;
            c.value = character(c);
            c.at += 1;
        }
    } else if is_digit(b) {
        c.kind = NUMBER;
        while is_digit(c.source[c.at]) {
            c.value = c.value * 10 + c.source[c.at] as usize - 48;
            c.at += 1;
        }
    } else {
        c.at += 1;
        c.kind = b as usize + 256;
        if is_pair(b, c.source[c.at]) {
            c.kind += 256 * c.source[c.at] as usize;
            c.at += 1;
        }
    }
}

fn is(c: &Compiler, b: u8) -> bool {
    c.kind == b as usize + 256
}

fn is_two(c: &Compiler, b: u8, d: u8) -> bool {
    c.kind == b as usize + 256 + 256 * d as usize
}

fn is_word(c: &Compiler, word: usize) -> bool {
    c.kind == NAME && c.value == word
}

// True if this character stood here
fn take(c: &mut Compiler, b: u8) -> bool {
    let found = is(c, b);
    if found {
        next(c);
    }
    found
}

fn take_word(c: &mut Compiler, word: usize) -> bool {
    let found = is_word(c, word);
    if found {
        next(c);
    }
    found
}

fn expect(c: &mut Compiler, b: u8) {
    if !take(c, b) {
        say(b"missing: ");
        put_error_byte(b as usize);
        put_error_byte(10);
        fail(c, b"syntax");
    }
}

fn take_name(c: &mut Compiler) -> usize {
    let name = c.value;
    if c.kind != NAME || name <= W_OTHERWISE && name != W_B {
        fail(c, b"name expected");
    }
    next(c);
    name
}

// ------ Symbols and types

fn new_symbol(c: &mut Compiler, name: usize, class: usize, t: usize) -> usize {
    c.symbols += 1;
    let s = c.symbols;
    limit(c, s, MAX_SYMBOLS);
    c.s_name[s] = name as i32;
    c.s_class[s] = class as i32;
    c.s_type[s] = t as i32;
    c.s_place[s] = 0;
    c.s_base[s] = 7;
    c.s_next[s] = 0;
    c.s_before[s] = 0;
    c.s_mutable[s] = false;
    if class != FIELD {
        c.s_before[s] = c.name_symbol[name];
        c.name_symbol[name] = s as i32;
    }
    s
}

// The variables behind this number are no longer known
fn leave_scope(c: &mut Compiler, count: usize) {
    let mut s = c.symbols;
    while s > count {
        if c.s_class[s] as usize == VARIABLE {
            c.name_symbol[c.s_name[s] as usize] = c.s_before[s];
        }
        s -= 1;
    }
}

// The same number for the same type
fn new_type(c: &mut Compiler, kind: usize, element: usize, count: usize, size: usize) -> usize {
    if kind != STRUCT {
        for t in SECTION..c.types + 1 {
            if c.t_kind[t] as usize == kind && c.t_element[t] as usize == element && c.t_count[t] as usize == count {
                return t;
            }
        }
    }
    c.types += 1;
    let t = c.types;
    limit(c, t, MAX_SYMBOLS);
    c.t_kind[t] = kind as i32;
    c.t_element[t] = element as i32;
    c.t_count[t] = count as i32;
    c.t_size[t] = size as i32;
    t
}

fn kind_of(c: &Compiler, t: usize) -> usize {
    c.t_kind[t] as usize
}

fn size_of(c: &Compiler, t: usize) -> i64 {
    c.t_size[t] as i64
}

fn aligned(c: &Compiler, n: i64, t: usize) -> i64 {
    let mut size = size_of(c, t);
    if size > 4 {
        size = 8;
    }
    (n + size - 1) / size * size
}

// Sums and products from left to right, enough for the length of an array
fn constant(c: &mut Compiler) -> usize {
    let mut n = c.value;
    if c.kind == NAME {
        let s = c.name_symbol[c.value] as usize;
        if c.s_class[s] as usize != CONSTANT {
            fail(c, b"constant expected");
        }
        n = c.s_place[s] as usize;
    } else if c.kind != NUMBER {
        fail(c, b"constant expected");
    }
    next(c);
    if take(c, b'*') {
        return n * constant(c);
    }
    if take(c, b'+') {
        return n + constant(c);
    }
    n
}

fn read_type(c: &mut Compiler) -> usize {
    if take(c, b'[') {
        let element = read_type(c);
        expect(c, b';');
        let count = constant(c);
        expect(c, b']');
        return new_type(c, ARRAY, element, count, count * size_of(c, element) as usize);
    }
    if c.kind != NAME {
        fail(c, b"type expected");
    }
    let word = c.value;
    next(c);
    match word {
        W_I64 => return I64,
        W_USIZE => return USIZE,
        W_I32 => return I32,
        W_U8 => return U8,
        W_BOOL => return BOOL,
        _ => {}
    }
    let s = c.name_symbol[word] as usize;
    if c.s_class[s] as usize != TYPE {
        fail(c, b"type expected");
    }
    c.s_type[s] as usize
}

// The type of an argument may be a reference
fn argument_type(c: &mut Compiler) -> usize {
    if !take(c, b'&') {
        let t = read_type(c);
        if t > BOOL {
            fail(c, b"an array or struct is passed as a reference");
        }
        return t;
    }
    let mut mutable = 0;
    if take_word(c, W_MUT) {
        mutable = 1;
    }
    if take(c, b'[') {
        let element = read_type(c);
        expect(c, b']');
        return new_type(c, SLICE, element, mutable, 16);
    }
    let t = read_type(c);
    if kind_of(c, t) != STRUCT {
        fail(c, b"references exist only to structs and slices");
    }
    new_type(c, REFERENCE, t, mutable, 8)
}

fn struct_type(c: &mut Compiler) {
    let name = take_name(c);
    let t = new_type(c, STRUCT, 0, 0, 0);
    let mut size = 0;
    let mut last = 0;
    expect(c, b'{');
    while !take(c, b'}') {
        let field_name = take_name(c);
        let f = new_symbol(c, field_name, FIELD, 0);
        expect(c, b':');
        let field_type = read_type(c);
        size = aligned(c, size, field_type);
        c.s_type[f] = field_type as i32;
        c.s_place[f] = size;
        size += size_of(c, field_type);
        if last == 0 {
            c.t_field[t] = f as i32;
        } else {
            c.s_next[last] = f as i32;
        }
        last = f;
        if !is(c, b'}') {
            expect(c, b',');
        }
    }
    c.t_size[t] = ((size + 7) / 8 * 8) as i32;
    new_symbol(c, name, TYPE, t);
}

// ------ Expressions

fn value_of(c: &mut Compiler, t: usize) {
    c.x_place = false;
    c.x_type = t;
}

// The register with the address of the place, for the next instruction
fn base_of(c: &mut Compiler, base: usize, slot: i64) -> usize {
    if base != THROUGH {
        return base;
    }
    instruction(c, LOAD64, 3, 7, slot);
    3
}

fn load(c: &mut Compiler, t: usize) {
    let base = base_of(c, c.x_base, c.x_slot);
    match t {
        U8 | BOOL => instruction(c, LOAD8, 0, base, c.x_distance),
        I32 => instruction(c, LOAD32, 0, base, c.x_distance),
        _ => instruction(c, LOAD64, 0, base, c.x_distance),
    }
}

fn store(c: &mut Compiler, t: usize, base: usize, distance: i64) {
    match t {
        U8 | BOOL => instruction(c, STORE8, 0, base, distance),
        I32 => instruction(c, STORE32, 0, base, distance),
        _ => instruction(c, STORE64, 0, base, distance),
    }
}

fn to_value(c: &mut Compiler) {
    if !c.x_place {
        return;
    }
    if kind_of(c, c.x_type) == SLICE {
        instruction(c, LOAD64, 2, c.x_base, c.x_distance);
        instruction(c, LOAD64, 0, c.x_base, c.x_distance + 8);
    } else {
        if c.x_type > BOOL && kind_of(c, c.x_type) != REFERENCE {
            fail(c, b"an array or struct has no value here");
        }
        load(c, c.x_type);
    }
    c.x_place = false;
}

fn new_check(c: &mut Compiler) -> usize {
    if c.checks > 0 && c.check_line[c.checks - 1] as usize == c.line {
        return c.check_label[c.checks - 1] as usize;
    }
    limit(c, c.checks, MAX_SYMBOLS);
    let label = new_label(c);
    c.check_line[c.checks] = c.line as i32;
    c.check_label[c.checks] = label as i32;
    c.checks += 1;
    label
}

// Unless 0 <= a < b
fn jump_outside(c: &mut Compiler, a: usize, b: usize) {
    let label = new_check(c);
    flush(c);
    out(b"jump_outside");
    out_register(a);
    out_register(b);
    out_label(label);
    put_byte(10);
}

fn scale(c: &mut Compiler, size: i64) {
    let mut shift = 0;
    while 1 << shift < size {
        shift += 1;
    }
    if 1 << shift != size {
        instruction(c, SET, 1, 0, size);
        instruction(c, MULTIPLY, 0, 1, 0);
    } else if shift > 0 {
        instruction(c, SET, 1, 0, shift);
        instruction(c, LEFT, 0, 1, 0);
    }
}

fn index_value(c: &mut Compiler) {
    expression(c);
    to_value(c);
    if c.x_type != USIZE && c.x_type != UNTYPED {
        fail(c, b"an index is a usize");
    }
}

// [index] or [low..high] behind an array or slice
fn element(c: &mut Compiler) {
    let base = c.x_base;
    let slot = c.x_slot;
    let distance = c.x_distance;
    let t = c.x_type;
    let is_slice = kind_of(c, t) == SLICE;
    let count = c.t_count[t] as i64;
    let mutable = is_slice && count == 1 || !is_slice && c.x_mutable;
    let of = c.t_element[t] as usize;
    if !c.x_place || kind_of(c, t) != ARRAY && !is_slice {
        fail(c, b"no array");
    }
    if base == 0 {
        instruction(c, PUSH, 0, 0, 0);
    }
    index_value(c);
    if is_two(c, b'.', b'.') {
        section(c, base, slot, distance, t, mutable);
        return;
    }
    expect(c, b']');
    c.x_place = true;
    c.x_type = of;
    c.x_mutable = mutable;
    let last = c.waiting - 1;
    if !is_slice && base > 0 && c.w_op[last] == SET && c.w_a[last] == 0 {
        if c.w_n[last] >= count {
            fail(c, b"index outside the array");
        }
        c.x_base = base;
        c.x_slot = slot;
        c.x_distance = distance + c.w_n[last] * size_of(c, of);
        c.waiting = last;
        return;
    }
    if is_slice {
        instruction(c, LOAD64, 1, base, distance);
    } else {
        instruction(c, SET, 1, 0, count);
    }
    jump_outside(c, 0, 1);
    scale(c, size_of(c, of));
    c.x_distance = distance;
    if is_slice {
        instruction(c, LOAD64, 1, base, distance + 8);
        instruction(c, ADD, 0, 1, 0);
        c.x_distance = 0;
    } else {
        let mut register = 3;
        if base == 0 {
            instruction(c, POP, 3, 0, 0);
        } else {
            register = base_of(c, base, slot);
        }
        instruction(c, ADD, 0, register, 0);
    }
    c.x_base = 0;
}

// The first bound stands in t0
fn section(c: &mut Compiler, base: usize, slot: i64, distance: i64, t: usize, mutable: bool) {
    let is_slice = kind_of(c, t) == SLICE;
    if base == 0 {
        fail(c, b"in this subset a section belongs to a variable or field");
    }
    next(c);
    instruction(c, PUSH, 0, 0, 0);
    if is(c, b']') {
        if is_slice {
            instruction(c, LOAD64, 0, base, distance);
        } else {
            instruction(c, SET, 0, 0, c.t_count[t] as i64);
        }
    } else {
        index_value(c);
    }
    expect(c, b']');
    if is_slice {
        instruction(c, LOAD64, 4, base, distance);
    } else {
        instruction(c, SET, 4, 0, c.t_count[t] as i64);
    }
    instruction(c, ADD_NUMBER, 4, 0, 1);
    jump_outside(c, 0, 4);
    instruction(c, COPY, 2, 0, 0);
    instruction(c, ADD_NUMBER, 0, 0, 1);
    instruction(c, POP, 4, 0, 0);
    jump_outside(c, 4, 0);
    instruction(c, SUBTRACT, 2, 4, 0);
    instruction(c, COPY, 0, 4, 0);
    scale(c, size_of(c, c.t_element[t] as usize));
    if is_slice {
        instruction(c, LOAD64, 1, base, distance + 8);
        instruction(c, ADD, 0, 1, 0);
    } else {
        let register = base_of(c, base, slot);
        instruction(c, ADD, 0, register, 0);
        instruction(c, ADD_NUMBER, 0, 0, distance);
    }
    let mut count = 0;
    if mutable {
        count = 1;
    }
    let result = new_type(c, SECTION, c.t_element[t] as usize, count, 16);
    value_of(c, result);
}

fn field(c: &mut Compiler) {
    let mut t = c.x_type;
    if take_word(c, W_LEN) {
        expect(c, b'(');
        expect(c, b')');
        if kind_of(c, t) == SLICE {
            instruction(c, LOAD64, 0, c.x_base, c.x_distance);
        } else {
            if kind_of(c, t) != ARRAY {
                fail(c, b"no length");
            }
            instruction(c, SET, 0, 0, c.t_count[t] as i64);
        }
        value_of(c, USIZE);
        return;
    }
    if kind_of(c, t) == REFERENCE {
        c.x_mutable = c.t_count[t] == 1;
        c.x_base = THROUGH;
        c.x_slot = c.x_distance;
        c.x_distance = 0;
        t = c.t_element[t] as usize;
    }
    if !c.x_place || kind_of(c, t) != STRUCT {
        fail(c, b"no struct");
    }
    let mut f = c.t_field[t] as usize;
    while f != 0 && c.s_name[f] as usize != c.value {
        f = c.s_next[f] as usize;
    }
    if f == 0 {
        fail(c, b"unknown field");
    }
    next(c);
    c.x_type = c.s_type[f] as usize;
    c.x_distance += c.s_place[f];
}

fn refer(c: &mut Compiler) {
    let mutable = take_word(c, W_MUT);
    let mut count = 0;
    if mutable {
        count = 1;
    }
    primary(c);
    let t = c.x_type;
    let kind = kind_of(c, t);
    if kind == SECTION {
        if mutable && c.t_count[t] == 0 {
            fail(c, b"not mutable");
        }
    } else {
        if !c.x_place || mutable && !c.x_mutable {
            fail(c, b"no mutable variable");
        }
        let base = base_of(c, c.x_base, c.x_slot);
        if base != 0 {
            instruction(c, COPY, 0, base, 0);
        }
        if c.x_distance != 0 {
            instruction(c, ADD_NUMBER, 0, 0, c.x_distance);
        }
    }
    if kind == STRUCT {
        let reference = new_type(c, REFERENCE, t, count, 8);
        value_of(c, reference);
    } else {
        if kind == ARRAY {
            instruction(c, SET, 2, 0, c.t_count[t] as i64);
        } else if kind != SECTION {
            fail(c, b"references exist only to structs and slices");
        }
        let slice = new_type(c, SLICE, c.t_element[t] as usize, count, 16);
        value_of(c, slice);
    }
}

// The value of the expression to a variable or argument of this type
fn assignable(c: &Compiler, t: usize) {
    let from = c.x_type;
    let is_reference = kind_of(c, t) == SLICE || kind_of(c, t) == REFERENCE;
    if from == t || from == UNTYPED && t >= I64 && t <= U8 {
        return;
    }
    if is_reference && kind_of(c, from) == kind_of(c, t) && c.t_element[from] == c.t_element[t] && c.t_count[t] == 0 {
        return;
    }
    fail(c, b"wrong type");
}

fn call(c: &mut Compiler, s: usize) {
    let mut argument = c.s_next[s] as usize;
    let mut bytes = 0;
    while !take(c, b')') {
        if argument == 0 {
            fail(c, b"too many arguments");
        }
        expression(c);
        to_value(c);
        assignable(c, c.s_type[argument] as usize);
        instruction(c, PUSH, 0, 0, 0);
        bytes += 8;
        if kind_of(c, c.x_type) == SLICE {
            instruction(c, PUSH, 2, 0, 0);
            bytes += 8;
        }
        argument = c.s_next[argument] as usize;
        if !is(c, b')') {
            expect(c, b',');
        }
    }
    if argument != 0 {
        fail(c, b"argument missing");
    }
    flush(c);
    out(b"call ");
    out_name(c, c.s_name[s] as usize);
    put_byte(10);
    if bytes > 0 {
        out(b"drop ");
        out_hex(bytes);
        put_byte(10);
    }
    value_of(c, c.s_type[s] as usize);
}

fn convert(c: &mut Compiler, t: usize) {
    to_value(c);
    let from = c.x_type;
    if from > U8 || from == UNIT || t > U8 {
        fail(c, b"number expected");
    }
    if t == U8 && from != U8 {
        instruction(c, SET, 1, 0, 255);
        instruction(c, AND, 0, 1, 0);
    }
    if t == I32 && from != I32 && from != U8 {
        flush(c); // the low half with its sign
        out(b"push t0\nstack_to t1\nload32 t0 t1 0\ndrop 8\n");
    }
    value_of(c, t);
}

fn named(c: &mut Compiler, name: usize) {
    let s = c.name_symbol[name] as usize;
    if s == 0 {
        fail(c, b"unknown name");
    }
    match c.s_class[s] as usize {
        CONSTANT => {
            instruction(c, SET, 0, 0, c.s_place[s]);
            value_of(c, c.s_type[s] as usize);
        }
        FUNCTION => {
            expect(c, b'(');
            call(c, s);
        }
        TYPE => fail(c, b"a type has no value"),
        _ => {
            c.x_place = true;
            c.x_mutable = c.s_mutable[s];
            c.x_type = c.s_type[s] as usize;
            c.x_distance = c.s_place[s];
            c.x_base = c.s_base[s] as usize;
        }
    }
}

fn primary(c: &mut Compiler) {
    if c.kind == NUMBER {
        instruction(c, SET, 0, 0, c.value as i64);
        next(c);
        value_of(c, UNTYPED);
    } else if c.kind == TEXT {
        c.text_first[c.texts] = c.value as i32;
        c.text_size[c.texts] = c.text_length as i32;
        instruction(c, ADDRESS, 0, 0, c.texts as i64);
        instruction(c, SET, 2, 0, c.text_length as i64);
        c.texts += 1;
        limit(c, c.texts, MAX_SYMBOLS);
        next(c);
        let slice = new_type(c, SLICE, U8, 0, 16);
        value_of(c, slice);
    } else if take(c, b'(') {
        expression(c);
        expect(c, b')');
    } else if c.kind != NAME {
        fail(c, b"expression expected");
    } else if is_word(c, W_TRUE) || is_word(c, W_FALSE) {
        instruction(c, SET, 0, 0, W_FALSE as i64 - c.value as i64);
        next(c);
        value_of(c, BOOL);
    } else {
        let name = take_name(c);
        named(c, name);
    }
    while is(c, b'[') || is(c, b'.') {
        if take(c, b'.') {
            field(c);
        } else {
            next(c);
            element(c);
        }
    }
}

fn unary(c: &mut Compiler) {
    if take(c, b'-') {
        unary(c);
        to_value(c);
        if c.x_type != I64 && c.x_type != UNTYPED {
            fail(c, b"i64 expected");
        }
        instruction(c, COPY, 1, 0, 0);
        instruction(c, SET, 0, 0, 0);
        instruction(c, SUBTRACT, 0, 1, 0);
        value_of(c, I64);
    } else if take(c, b'!') {
        unary(c);
        needs_bool(c);
        instruction(c, SET, 1, 0, 0);
        instruction(c, EQUAL, 0, 1, 0);
    } else if take(c, b'&') {
        refer(c);
    } else {
        primary(c);
    }
    while take_word(c, W_AS) {
        let t = read_type(c);
        convert(c, t);
    }
}

fn needs_bool(c: &mut Compiler) {
    to_value(c);
    if c.x_type != BOOL {
        fail(c, b"bool expected");
    }
}

// Of the operator that stands here, 0 if there is none
fn level(c: &Compiler) -> usize {
    if is(c, b'*') || is(c, b'/') || is(c, b'%') {
        return 8;
    }
    if is(c, b'+') || is(c, b'-') {
        return 7;
    }
    if is_two(c, b'<', b'<') || is_two(c, b'>', b'>') {
        return 6;
    }
    if is(c, b'&') {
        return 5;
    }
    if is(c, b'|') {
        return 4;
    }
    if is_two(c, b'=', b'=') || is_two(c, b'!', b'=') || is(c, b'<') || is_two(c, b'<', b'=') || is(c, b'>') || is_two(c, b'>', b'=') {
        return 3;
    }
    if is_two(c, b'&', b'&') {
        return 2;
    }
    if is_two(c, b'|', b'|') {
        return 1;
    }
    0
}

fn operator(c: &mut Compiler) -> usize {
    let first = c.kind & 255;
    let second = c.kind / 256 - 1;
    next(c);
    if second == 61 {
        match first {
            60 => return LESS_EQUAL,
            62 => return GREATER_EQUAL,
            61 => return EQUAL,
            _ => return NOT_EQUAL,
        }
    }
    match first {
        42 => MULTIPLY,
        47 => DIVIDE,
        37 => REMAINDER,
        38 => AND,
        43 => ADD,
        45 => SUBTRACT,
        124 => OR,
        60 => {
            if second != 0 {
                return LEFT;
            }
            LESS
        }
        _ => {
            if second != 0 {
                return RIGHT;
            }
            GREATER
        }
    }
}

// && and ||: the second one only if the first one does not decide
fn shortcut(c: &mut Compiler, least: usize) {
    let behind = new_label(c);
    let second = new_label(c);
    needs_bool(c);
    next(c);
    jump_if_zero(c, second);
    if least == 2 {
        binary(c, 3);
        needs_bool(c);
        jump(c, behind);
        put_label(c, second);
        instruction(c, SET, 0, 0, 0);
    } else {
        instruction(c, SET, 0, 0, 1);
        jump(c, behind);
        put_label(c, second);
        binary(c, 2);
        needs_bool(c);
    }
    put_label(c, behind);
}

// The left value was pushed, the right one stands in t0
fn operate(c: &mut Compiler, op: usize, left: usize) {
    let is_shift = op == LEFT || op == RIGHT;
    let comparison = op >= EQUAL && op <= GREATER_EQUAL;
    let right = c.x_type;
    let mut t = left;
    if t == UNTYPED && !is_shift {
        t = right;
    } else if right != UNTYPED && right != t && !is_shift {
        fail(c, b"different types");
    }
    if t > BOOL || t == UNIT || t == BOOL && op != EQUAL && op != NOT_EQUAL {
        fail(c, b"no operator for this type");
    }
    if !comparison && t > USIZE {
        fail(c, b"in this subset only i64 and usize have arithmetic");
    }
    take_left(c);
    if op == DIVIDE || op == REMAINDER {
        let last = c.waiting - 1;
        if c.w_op[last] != SET || c.w_n[last] == 0 {
            let label = new_check(c);
            line_with_label(c, b"jump_is t1 0", label);
        }
    }
    instruction(c, op, 0, 1, 0);
    if comparison {
        t = BOOL;
    }
    value_of(c, t);
}

fn binary(c: &mut Compiler, least: usize) {
    unary(c);
    let mut l = level(c);
    while l >= least && l > 0 {
        if l < 3 {
            shortcut(c, l);
        } else {
            to_value(c);
            let left = c.x_type;
            let op = operator(c);
            instruction(c, PUSH, 0, 0, 0);
            binary(c, l + 1);
            to_value(c);
            operate(c, op, left);
        }
        l = level(c);
    }
}

fn expression(c: &mut Compiler) {
    binary(c, 1);
}

// ------ Statements

fn place_variable(c: &mut Compiler, s: usize, t: usize) {
    c.s_type[s] = t as i32;
    if c.in_main {
        c.globals = (c.globals + 7) / 8 * 8;
        c.s_place[s] = c.globals;
        c.s_base[s] = 6;
        c.globals += size_of(c, t);
    } else {
        c.frame = (c.frame + size_of(c, t) + 7) / 8 * 8;
        c.s_place[s] = -c.frame;
        if c.frame > 1000000 {
            fail(c, b"too many bytes of local variables");
        }
    }
}

fn fill_struct(c: &mut Compiler, t: usize, base: usize, distance: i64) {
    let mut f = c.t_field[t] as usize; // the fields in the order of the type
    expect(c, b'{');
    while f != 0 {
        if c.value != c.s_name[f] as usize {
            fail(c, b"in this subset the fields stand in the order of the type");
        }
        next(c);
        expect(c, b':');
        let of = c.s_type[f] as usize;
        if is(c, b'[') {
            filled_array(c, of, base, distance + c.s_place[f]);
        } else {
            expression(c);
            to_value(c);
            assignable(c, of);
            store(c, of, base, distance + c.s_place[f]);
        }
        f = c.s_next[f] as usize;
        if f != 0 {
            expect(c, b',');
        }
    }
    take(c, b',');
    expect(c, b'}');
}

// An array of known type: the number in front gets the type of the elements
fn filled_array(c: &mut Compiler, t: usize, base: usize, distance: i64) {
    next(c);
    let of = c.t_element[t] as usize;
    let count = c.t_count[t] as usize;
    if kind_of(c, t) != ARRAY {
        fail(c, b"wrong type");
    }
    expression(c);
    to_value(c);
    assignable(c, of);
    let last = c.waiting - 1;
    let is_zero = c.w_op[last] == SET && c.w_n[last] == 0;
    let top = new_label(c);
    let behind = new_label(c);
    expect(c, b';');
    if constant(c) != count {
        fail(c, b"wrong length");
    }
    expect(c, b']');
    if is_zero && c.in_main {
        c.waiting = last; // main starts once, with memory that contains 0
        return;
    }
    instruction(c, COPY, 1, base, 0);
    instruction(c, ADD_NUMBER, 1, 0, distance);
    instruction(c, SET, 2, 0, count as i64);
    put_label(c, top);
    store(c, of, 1, 0);
    instruction(c, ADD_NUMBER, 1, 0, size_of(c, of));
    instruction(c, ADD_NUMBER, 2, 0, -1);
    line_with_label(c, b"jump_is t2 0", behind);
    jump(c, top);
    put_label(c, behind);
}

// let mut name = value; the value may be an array or a struct
fn let_statement(c: &mut Compiler) {
    let mutable = take_word(c, W_MUT);
    let name = take_name(c);
    let mut t = UNTYPED;
    if take(c, b':') {
        t = read_type(c);
    }
    let s: usize;
    if t != UNTYPED && t <= BOOL && is(c, b';') {
        s = new_symbol(c, name, VARIABLE, t); // gets its value later. R1 starts with 0, rustc demands the assignment
        place_variable(c, s, t);
        c.s_mutable[s] = true;
        instruction(c, SET, 0, 0, 0);
        store(c, t, c.s_base[s] as usize, c.s_place[s]);
        return;
    }
    expect(c, b'=');
    if is(c, b'[') {
        if kind_of(c, t) != ARRAY {
            fail(c, b"in this subset an array is declared with its type");
        }
        s = new_symbol(c, name, VARIABLE, t);
        place_variable(c, s, t);
        filled_array(c, t, c.s_base[s] as usize, c.s_place[s]);
    } else if c.kind == NAME && c.s_class[c.name_symbol[c.value] as usize] as usize == TYPE {
        t = c.s_type[c.name_symbol[c.value] as usize] as usize;
        next(c);
        s = new_symbol(c, name, VARIABLE, t);
        place_variable(c, s, t);
        fill_struct(c, t, c.s_base[s] as usize, c.s_place[s]);
    } else {
        expression(c);
        to_value(c);
        if t == UNTYPED {
            t = c.x_type;
        }
        assignable(c, t);
        if t > BOOL || t == UNIT {
            fail(c, b"in this subset a reference is not stored");
        }
        s = new_symbol(c, name, VARIABLE, t);
        place_variable(c, s, t);
        store(c, t, c.s_base[s] as usize, c.s_place[s]);
    }
    c.s_mutable[s] = mutable;
}

// To the place in x. op = 0: =, otherwise += and so on
fn assign(c: &mut Compiler, op: usize) {
    let t = c.x_type;
    let mut base = c.x_base;
    let slot = c.x_slot;
    let distance = c.x_distance;
    if !c.x_place || !c.x_mutable || t > BOOL {
        fail(c, b"no mutable variable with a single value");
    }
    if base == 0 {
        instruction(c, PUSH, 0, 0, 0);
    }
    if op != 0 {
        to_value(c);
        instruction(c, PUSH, 0, 0, 0);
    }
    next(c);
    expression(c);
    to_value(c);
    if op != 0 {
        operate(c, op, t);
    }
    if t != UNTYPED || c.x_type > U8 {
        assignable(c, t);
    }
    if base == 0 {
        instruction(c, POP, 1, 0, 0);
        base = 1;
    }
    base = base_of(c, base, slot);
    store(c, t, base, distance);
    value_of(c, UNIT);
}

// How it ends. A block without a statement at its end has the value of its last expression
fn block(c: &mut Compiler) -> usize {
    let count = c.symbols;
    let mut end = GOES_ON;
    expect(c, b'{');
    while !is(c, b'}') {
        if c.kind == END {
            fail(c, b"} expected");
        }
        if end == WITH_VALUE {
            fail(c, b"; expected");
        }
        end = statement(c);
        if take(c, b';') && end == WITH_VALUE {
            end = GOES_ON;
        }
    }
    leave_scope(c, count);
    next(c);
    end
}

fn both_ends(c: &Compiler, a: usize, a_type: usize, b: usize) -> usize {
    if a == GOES_ON || b == GOES_ON {
        return GOES_ON;
    }
    if a == NEVER {
        return b;
    }
    if b == WITH_VALUE && a_type != c.x_type && a_type != UNTYPED && c.x_type != UNTYPED {
        fail(c, b"different types");
    }
    a
}

fn if_statement(c: &mut Compiler) -> usize {
    let mut behind = new_label(c);
    expression(c);
    needs_bool(c);
    jump_if_zero(c, behind);
    let end = block(c);
    let t = c.x_type;
    if !take_word(c, W_ELSE) {
        put_label(c, behind);
        return GOES_ON;
    }
    let other = behind;
    behind = new_label(c);
    jump(c, behind);
    put_label(c, other);
    let is_if = take_word(c, W_IF);
    let second: usize;
    if is_if {
        second = if_statement(c);
    } else {
        second = block(c);
    }
    put_label(c, behind);
    both_ends(c, end, t, second)
}

fn loop_statement(c: &mut Compiler, word: usize) -> usize {
    let count = c.symbols;
    let old_break = c.break_label;
    let old_continue = c.continue_label;
    let old_has = c.has_break;
    let top = new_label(c);
    let behind = new_label(c);
    let mut step = top;
    let mut counter = 0;
    c.has_break = false;
    if word == W_FOR {
        step = new_label(c);
        counter = range(c, top, behind);
    } else {
        put_label(c, top);
        if word == W_WHILE {
            expression(c);
            needs_bool(c);
            jump_if_zero(c, behind);
        }
    }
    c.break_label = behind;
    c.continue_label = step;
    block(c);
    if word == W_FOR {
        put_label(c, step);
        let base = c.s_base[counter] as usize;
        instruction(c, LOAD64, 0, base, c.s_place[counter]);
        instruction(c, ADD_NUMBER, 0, 0, 1);
        instruction(c, STORE64, 0, base, c.s_place[counter]);
    }
    jump(c, top);
    put_label(c, behind);
    let mut end = GOES_ON;
    if word == W_LOOP && !c.has_break {
        end = NEVER;
    }
    c.break_label = old_break;
    c.continue_label = old_continue;
    c.has_break = old_has;
    leave_scope(c, count);
    end
}

// for name in low..high: the upper bound stands in a variable without name
fn range(c: &mut Compiler, top: usize, behind: usize) -> usize {
    let name = take_name(c);
    if !take_word(c, W_IN) {
        fail(c, b"in expected");
    }
    binary(c, 4);
    to_value(c);
    let low = c.x_type;
    let counter = new_symbol(c, 0, VARIABLE, USIZE);
    place_variable(c, counter, USIZE);
    let base = c.s_base[counter] as usize;
    instruction(c, STORE64, 0, base, c.s_place[counter]);
    if !is_two(c, b'.', b'.') {
        fail(c, b".. expected");
    }
    next(c);
    binary(c, 4);
    to_value(c);
    let mut t = c.x_type;
    if t == UNTYPED {
        t = low;
    }
    if t == UNTYPED {
        t = USIZE;
    }
    if t != USIZE && t != I64 || low != UNTYPED && low != t {
        fail(c, b"usize expected");
    }
    let bound = new_symbol(c, 0, VARIABLE, t);
    place_variable(c, bound, t);
    instruction(c, STORE64, 0, base, c.s_place[bound]);
    c.s_type[counter] = t as i32;
    c.s_name[counter] = name as i32;
    c.s_before[counter] = c.name_symbol[name];
    c.name_symbol[name] = counter as i32;
    put_label(c, top);
    instruction(c, LOAD64, 0, base, c.s_place[counter]);
    instruction(c, LOAD64, 1, base, c.s_place[bound]);
    instruction(c, LESS, 0, 1, 0);
    jump_if_zero(c, behind);
    counter
}

fn match_statement(c: &mut Compiler) -> usize {
    let behind = new_label(c);
    expression(c);
    to_value(c);
    let t = c.x_type;
    if t > U8 || t == UNIT {
        fail(c, b"number expected");
    }
    let chosen = new_symbol(c, 0, VARIABLE, I64);
    place_variable(c, chosen, I64);
    let base = c.s_base[chosen] as usize;
    let place = c.s_place[chosen];
    instruction(c, STORE64, 0, base, place);
    let mut end = NEVER;
    let mut end_type = UNTYPED;
    let mut complete = false;
    expect(c, b'{');
    while !take(c, b'}') {
        let other = new_label(c);
        if complete {
            fail(c, b"_ is the last case");
        }
        if take_word(c, W_OTHERWISE) {
            complete = true;
        } else {
            let body = new_label(c);
            let mut more = true;
            while more {
                let n = constant(c);
                instruction(c, LOAD64, 0, base, place);
                instruction(c, SET, 1, 0, n as i64);
                instruction(c, EQUAL, 0, 1, 0);
                more = take(c, b'|');
                if more {
                    let following = new_label(c);
                    jump_if_zero(c, following);
                    jump(c, body);
                    put_label(c, following);
                } else {
                    jump_if_zero(c, other);
                }
            }
            put_label(c, body);
        }
        if !is_two(c, b'=', b'>') {
            fail(c, b"=> expected");
        }
        next(c);
        let has_block = is(c, b'{');
        let case_end = statement(c);
        if !has_block && !is(c, b'}') {
            expect(c, b',');
        } else {
            take(c, b',');
        }
        end = both_ends(c, end, end_type, case_end);
        if case_end == WITH_VALUE {
            end_type = c.x_type;
        }
        jump(c, behind);
        put_label(c, other);
    }
    if !complete {
        fail(c, b"_ is missing");
    }
    put_label(c, behind);
    if end == WITH_VALUE {
        value_of(c, end_type);
    }
    end
}

fn return_statement(c: &mut Compiler) {
    if c.result != UNIT {
        expression(c);
        to_value(c);
        assignable(c, c.result);
    }
    jump(c, c.return_label);
}

fn statement(c: &mut Compiler) -> usize {
    if is(c, b'{') {
        return block(c);
    }
    let mut word = 0;
    if c.kind == NAME && c.value < W_AS {
        word = c.value;
        next(c);
    }
    match word {
        W_LET => let_statement(c),
        W_IF => return if_statement(c),
        W_WHILE | W_LOOP | W_FOR => return loop_statement(c, word),
        W_MATCH => return match_statement(c),
        W_BREAK => {
            c.has_break = true;
            jump(c, c.break_label);
        }
        W_CONTINUE => jump(c, c.continue_label),
        W_RETURN => {
            return_statement(c);
            return NEVER;
        }
        _ => {
            expression(c);
            if is(c, b'=') {
                assign(c, 0);
            } else if is_two(c, b'+', b'=') {
                assign(c, ADD);
            } else if is_two(c, b'-', b'=') {
                assign(c, SUBTRACT);
            }
            if c.x_type != UNIT {
                to_value(c);
                return WITH_VALUE;
            }
        }
    }
    GOES_ON
}

// ------ Program

fn write_checks(c: &mut Compiler) {
    for i in 0..c.checks {
        put_label(c, c.check_label[i] as usize);
        instruction(c, SET, 3, 0, c.check_line[i] as i64);
        flush(c);
        out(b"call x_outside\n");
    }
    c.checks = 0;
}

fn write_texts(c: &Compiler, first: usize) {
    for i in first..c.texts {
        out(b":d");
        out_hex(i as i64);
        put_byte(10);
        for j in 0..c.text_size[i] as usize {
            let b = c.text[c.text_first[i] as usize + j] as usize;
            out_digit(b >> 4);
            out_digit(b & 15);
            put_byte(32);
        }
        out(b"00\n");
    }
}

// The arguments become symbols of this class
fn signature(c: &mut Compiler, function: usize, class: usize) {
    let first = c.symbols + 1;
    let mut last = function;
    let mut place = 16;
    expect(c, b'(');
    while !take(c, b')') {
        let mutable = take_word(c, W_MUT);
        let name = take_name(c);
        let s = new_symbol(c, name, class, 0);
        expect(c, b':');
        let t = argument_type(c);
        c.s_type[s] = t as i32;
        c.s_mutable[s] = mutable;
        c.s_next[last] = s as i32;
        last = s;
        place += size_of(c, t) + 7;
        place = place / 8 * 8;
        if !is(c, b')') {
            expect(c, b',');
        }
    }
    for s in first..c.symbols + 1 {
        place -= (size_of(c, c.s_type[s] as usize) + 7) / 8 * 8;
        c.s_place[s] = place; // the last argument stands at t7 + 16
    }
    c.s_type[function] = UNIT as i32;
    if is_two(c, b'-', b'>') {
        next(c);
        let t = read_type(c);
        if t > BOOL {
            fail(c, b"in this subset a result is a single value");
        }
        c.s_type[function] = t as i32;
    }
}

fn function_body(c: &mut Compiler, s: usize) {
    c.at = c.s_place[s] as usize;
    c.line = c.s_before[s] as usize;
    next(c);
    let count = c.symbols;
    let arguments = new_symbol(c, 0, FIELD, 0);
    signature(c, arguments, VARIABLE);
    c.result = c.s_type[arguments] as usize;
    c.in_main = c.s_name[s] as usize == W_MAIN;
    c.frame = 0;
    let first_text = c.texts;
    let body = new_label(c);
    c.return_label = new_label(c);
    put_label(c, body);
    let end = block(c);
    if c.result != UNIT {
        if end == GOES_ON {
            fail(c, b"the result is missing");
        }
        if end == WITH_VALUE {
            assignable(c, c.result);
        }
    }
    put_label(c, c.return_label);
    out(b"stack_from t7\npop t7\nreturn\n:");
    out_name(c, c.s_name[s] as usize);
    out(b"\npush t7\nstack_to t7\nreserve ");
    out_hex(c.frame);
    put_byte(10);
    jump(c, body);
    write_checks(c);
    write_texts(c, first_text);
    leave_scope(c, count);
}

fn skip_block(c: &mut Compiler) {
    let mut depth = 1;
    expect(c, b'{');
    while depth > 0 {
        if is(c, b'{') {
            depth += 1;
        }
        if is(c, b'}') {
            depth -= 1;
        }
        if c.kind == END {
            fail(c, b"} expected");
        }
        next(c);
    }
}

fn declaration(c: &mut Compiler) {
    let word = c.value;
    if c.kind != NAME || word > W_FN {
        fail(c, b"declaration expected");
    }
    if word == W_FN {
        next(c);
        let name = take_name(c);
        let s = new_symbol(c, name, FUNCTION, 0);
        c.s_place[s] = c.at as i64 - 1; // the bodies follow when all functions are known
        c.s_before[s] = c.line as i32;
        signature(c, s, FIELD);
        let used_texts = c.text_bytes;
        skip_block(c);
        c.text_bytes = used_texts;
        return;
    }
    next(c);
    if word == W_STRUCT {
        struct_type(c);
    } else if word == W_CONST {
        let name = take_name(c);
        expect(c, b':');
        let t = read_type(c);
        expect(c, b'=');
        let s = new_symbol(c, name, CONSTANT, t);
        c.s_place[s] = constant(c) as i64;
        expect(c, b';');
    } else {
        while !take(c, b';') {
            next(c); // mod host; use host::*;
        }
    }
}

// In the order of the constants, a blank behind each
fn enter_words(c: &mut Compiler, s: &[u8]) {
    let mut place = MAX_SOURCE - 300;
    let mut first = place;
    for i in 0..s.len() {
        c.source[place] = s[i];
        if s[i] == b' ' {
            find_name(c, first, place - first);
            first = place + 1;
        }
        place += 1;
    }
}

// Of the host
fn outside_function(c: &mut Compiler, s: &[u8], argument: usize, result: usize) {
    let place = MAX_SOURCE - 120 + 20 * c.symbols;
    for i in 0..s.len() {
        c.source[place + i] = s[i];
    }
    let name = find_name(c, place, s.len());
    let f = new_symbol(c, name, FUNCTION, result);
    if argument != UNIT {
        c.s_next[f] = new_symbol(c, 0, FIELD, argument) as i32;
    }
    c.s_place[f] = -1;
}

fn translate(c: &mut Compiler) {
    let mut b = get_byte();
    while b >= 0 {
        limit(c, c.length, MAX_SOURCE - 400);
        c.source[c.length] = b as u8;
        c.length += 1;
        b = get_byte();
    }
    c.source[c.length] = 10;
    c.line = 1;
    c.globals = 512; // table of operations and memory of the runtime
    enter_words(c, b"mod use const struct fn let mut if else while loop for in match break continue return as len true false i64 usize i32 u8 bool b _ main ");
    c.types = SECTION;
    for t in 0..SECTION {
        c.t_size[t] = 8;
    }
    c.t_size[I32] = 4;
    c.t_size[U8] = 1;
    c.t_size[BOOL] = 1;
    outside_function(c, b"get_byte", UNIT, I64);
    outside_function(c, b"put_byte", USIZE, UNIT);
    outside_function(c, b"put_error_byte", USIZE, UNIT);
    outside_function(c, b"stop", USIZE, UNIT);
    out(b"jump memory\n:start\ncall f_main\nset t0 0\nload64 t1 t6 0\nload64 t1 t1 20\ncall_address t1\n");
    next(c);
    while c.kind != END {
        declaration(c);
    }
    for s in 1..c.symbols + 1 {
        if c.s_class[s] as usize == FUNCTION && c.s_place[s] >= 0 {
            function_body(c, s);
        }
    }
    flush(c);
    out(b":memory\ncopy t5 t0\nset t0 ");
    out_hex(c.globals);
    out(b"\nload64 t1 t5 18\ncall_address t1\ncopy t6 t0\nstore64 t5 t6 0\njump start\n");
    stop(0);
}

fn main() {
    let mut c = Compiler {
        source: [0; MAX_SOURCE],
        length: 0,
        at: 0,
        line: 0,
        name_place: [0; MAX_NAMES],
        name_length: [0; MAX_NAMES],
        name_next: [0; MAX_NAMES],
        name_symbol: [0; MAX_NAMES],
        hash_name: [0; MAX_HASHES],
        names: 0,
        symbols: 0,
        s_name: [0; MAX_SYMBOLS],
        s_class: [0; MAX_SYMBOLS],
        s_type: [0; MAX_SYMBOLS],
        s_place: [0; MAX_SYMBOLS],
        s_base: [0; MAX_SYMBOLS],
        s_next: [0; MAX_SYMBOLS],
        s_before: [0; MAX_SYMBOLS],
        s_mutable: [false; MAX_SYMBOLS],
        types: 0,
        t_kind: [0; MAX_SYMBOLS],
        t_element: [0; MAX_SYMBOLS],
        t_count: [0; MAX_SYMBOLS],
        t_size: [0; MAX_SYMBOLS],
        t_field: [0; MAX_SYMBOLS],
        kind: 0,
        value: 0,
        text_length: 0,
        text: [0; MAX_TEXTS],
        texts: 0,
        text_bytes: 0,
        text_first: [0; MAX_SYMBOLS],
        text_size: [0; MAX_SYMBOLS],
        x_place: false,
        x_mutable: false,
        x_type: 0,
        x_base: 0,
        x_slot: 0,
        x_distance: 0,
        globals: 0,
        frame: 0,
        in_main: false,
        labels: 0,
        return_label: 0,
        break_label: 0,
        continue_label: 0,
        has_break: false,
        result: 0,
        waiting: 0,
        w_op: [0; WINDOW],
        w_a: [0; WINDOW],
        w_b: [0; WINDOW],
        w_n: [0; WINDOW],
        checks: 0,
        check_line: [0; MAX_SYMBOLS],
        check_label: [0; MAX_SYMBOLS],
    };
    translate(&mut c);
}

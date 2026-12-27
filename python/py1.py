# py1: translates a subset of Python to A2, as F1 does with a subset of Fortran. Written in this subset.
#
# In the subset: int, bool, bytes as an argument, lists and bytearrays of constant length as variables of the module, functions with
# types, if, while, for over range. A name in capital letters is a constant. Without: classes, dictionaries, lists that grow,
# exceptions, texts, closures. A list has no second name, except as an argument. A variable is known only in the block in which it
# got its first value, so none can be read without a value. Checked while the program runs: every index, every division, the
# range of int, which has 32 bits here instead of any length. A negative index stops the program, in Python it counts from the end.
#
# The translated program: t6 = variables of the module, t7 = frame, values in t0, right side of an operator in t1. A list as an
# argument is a pair: address in t0, length in t2. Arguments are pushed from left to right, 8 bytes each, a pair as address and length.
from host import get_byte, put_byte, put_error_byte, stop

MAX_SOURCE = 1000000
MAX_NAMES = 20000
MAX_SYMBOLS = 20000
MAX_HASHES = 16384
MAX_TEXTS = 100000
WINDOW = 6

# Tokens. A character c is c + 256, two characters c and d are c + 256 + 256 * d
AT_END = 0
A_NUMBER = 1
A_TEXT = 2
A_NAME = 3
A_LINE_END = 4
A_LETTER = 5  # "c" behind ord

# Classes of symbols
A_GLOBAL = 1
A_LOCAL = 2
A_FUNCTION = 3
A_CONSTANT = 4

# Types. A list has the type of its elements + 4, as an argument + 8
NO_TYPE = 0
T_INT = 1
T_BOOL = 2
T_BYTE = 3
T_LIST = 4
T_OPEN = 8

# Words in the order in which they are entered
W_FROM = 1
W_DEF = 2
W_GLOBAL = 3
W_IF = 4
W_ELIF = 5
W_ELSE = 6
W_WHILE = 7
W_FOR = 8
W_IN = 9
W_BREAK = 10
W_CONTINUE = 11
W_RETURN = 12
W_PASS = 13
W_AND = 14
W_OR = 15
W_NOT = 16
W_FALSE = 17
W_TRUE = 18
W_NONE = 19
W_RANGE = 20
W_LEN = 21
W_ORD = 22
W_INT = 23
W_BOOL = 24
W_BYTES = 25
W_BYTEARRAY = 26
W_LIST = 27

# Instructions of A2
I_SET = 1
I_COPY = 2
I_ADD = 3
I_SUBTRACT = 4
I_MULTIPLY = 5
I_DIVIDE = 6
I_REMAINDER = 7
I_EQUAL = 8
I_NOT_EQUAL = 9
I_LESS = 10
I_LESS_EQUAL = 11
I_GREATER = 12
I_GREATER_EQUAL = 13
I_ADD_NUMBER = 14
I_LOAD8 = 15
I_LOAD32 = 16
I_LOAD64 = 17
I_STORE8 = 18
I_STORE32 = 19
I_STORE64 = 20
I_PUSH = 21
I_POP = 22
I_ADDRESS = 23

source = bytearray(MAX_SOURCE)
length = 0
at = 0
line = 1
indent = 0  # of the present line
parentheses = 0  # inside of them a line end means nothing
name_place = [0] * MAX_NAMES
name_length = [0] * MAX_NAMES
name_next = [0] * MAX_NAMES
name_symbol = [0] * MAX_NAMES
hash_name = [0] * MAX_HASHES
names = 0

symbols = 0
s_name = [0] * MAX_SYMBOLS
s_class = [0] * MAX_SYMBOLS
s_type = [0] * MAX_SYMBOLS
s_place = [0] * MAX_SYMBOLS
s_count = [0] * MAX_SYMBOLS
s_next = [0] * MAX_SYMBOLS
s_before = [0] * MAX_SYMBOLS
s_owner = [0] * MAX_SYMBOLS  # the function that may change this variable

kind = 0  # present token
value = 0
text_length = 0
text = bytearray(MAX_TEXTS)
texts = 0
texts_written = 0
text_bytes = 0
text_first = [0] * MAX_SYMBOLS
text_size = [0] * MAX_SYMBOLS

x_place = False  # expression: a place, or a value in t0
x_symbol = 0
x_type = 0
x_base = 0
x_distance = 0

globals_size = 512  # behind the table of operations and the memory of the runtime
frame = 0
labels = 0
return_label = 0
break_label = 0
continue_label = 0
present = 0  # function
waiting = 0
op_of = [0] * WINDOW
a_of = [0] * WINDOW
b_of = [0] * WINDOW
n_of = [0] * WINDOW
checks = 0
check_line = [0] * MAX_SYMBOLS
check_label = [0] * MAX_SYMBOLS


def say(s: bytes) -> None:
    for i in range(len(s)):
        put_error_byte(s[i])


def say_number(n: int) -> None:
    if n > 9:
        say_number(n // 10)
    put_error_byte(48 + n % 10)


def fail(s: bytes) -> None:
    say(b"line ")
    say_number(line)
    say(b": ")
    say(s)
    say(b", near: ")
    i = at
    while source[i] != 10:
        put_error_byte(source[i])
        i = i + 1
    put_error_byte(10)
    stop(1)


def limit(n: int, most: int) -> None:
    if n >= most:
        fail(b"program too large")


# ------ Output


def out_text(s: bytes) -> None:
    for i in range(len(s)):
        put_byte(s[i])


def out_line(s: bytes) -> None:
    out_text(s)
    put_byte(10)


def out_digit(d: int) -> None:
    if d > 9:
        put_byte(87 + d)
    else:
        put_byte(48 + d)


def out_hex(n: int) -> None:  # not negative
    if n > 15:
        out_hex(n // 16)
    out_digit(n % 16)


def out_signed(n: int, wide: bool) -> None:  # as 32 or 64 bits
    if n >= 0:
        out_hex(n)
        return
    if wide:
        out_text(b"ffffffff")
    rest = -(n + 1)
    part = 268435456
    while part > 0:
        out_digit(15 - rest // part)
        rest = rest % part
        part = part // 16


def out_register(r: int) -> None:
    out_text(b" t")
    put_byte(48 + r)


def out_label(n: int) -> None:
    out_text(b" l")
    out_hex(n)


def out_name(name: int) -> None:
    out_text(b"f_")
    for i in range(name_length[name]):
        put_byte(source[name_place[name] + i])


def out_op(op: int) -> None:
    if op == I_SET:
        out_text(b"set")
    elif op == I_COPY:
        out_text(b"copy")
    elif op == I_ADD:
        out_text(b"add")
    elif op == I_SUBTRACT:
        out_text(b"subtract")
    elif op == I_MULTIPLY:
        out_text(b"multiply")
    elif op == I_DIVIDE:
        out_text(b"divide")
    elif op == I_REMAINDER:
        out_text(b"remainder")
    elif op == I_ADD_NUMBER:
        out_text(b"add_number")
    elif op == I_LOAD8:
        out_text(b"load8")
    elif op == I_LOAD32:
        out_text(b"load32")
    elif op == I_LOAD64:
        out_text(b"load64")
    elif op == I_STORE8:
        out_text(b"store8")
    elif op == I_STORE32:
        out_text(b"store32")
    elif op == I_STORE64:
        out_text(b"store64")
    elif op == I_PUSH:
        out_text(b"push")
    elif op == I_POP:
        out_text(b"pop")
    else:
        out_text(b"address")


def out_comparison(op: int) -> None:
    if op <= I_NOT_EQUAL:
        out_line(b"equal t0 t1")
    elif op == I_LESS or op == I_GREATER_EQUAL:
        out_line(b"less t0 t1")
    else:
        out_line(b"less t1 t0")
        out_line(b"copy t0 t1")
    if op == I_NOT_EQUAL or op == I_LESS_EQUAL or op == I_GREATER_EQUAL:
        out_line(b"set t1 1")
        out_line(b"xor t0 t1")


def is_comparison(op: int) -> bool:
    return op >= I_EQUAL and op <= I_GREATER_EQUAL


def out_instruction(i: int) -> None:
    op = op_of[i]
    if is_comparison(op):
        out_comparison(op)
        return
    out_op(op)
    out_register(a_of[i])
    if op >= I_COPY and op <= I_REMAINDER or op >= I_LOAD8 and op <= I_STORE64:
        out_register(b_of[i])
    if op == I_ADDRESS:
        out_text(b" d")
        out_hex(n_of[i])
    if op == I_SET or op >= I_ADD_NUMBER and op <= I_STORE64:
        put_byte(32)
        out_signed(n_of[i], op == I_SET)
    put_byte(10)


def flush() -> None:
    global waiting
    for i in range(waiting):
        out_instruction(i)
    waiting = 0


def move_waiting(start: int, to: int) -> None:
    op_of[to] = op_of[start]
    a_of[to] = a_of[start]
    b_of[to] = b_of[start]
    n_of[to] = n_of[start]


def last_sets(r: int) -> bool:  # the last instruction puts a constant into register r
    return waiting > 0 and op_of[waiting - 1] == I_SET and a_of[waiting - 1] == r


def instruction(op: int, a: int, b: int, n: int) -> None:
    global waiting
    if a == 0 and b == 1 and (op == I_ADD or op == I_SUBTRACT) and last_sets(1):  # a constant on the right
        op_of[waiting - 1] = I_ADD_NUMBER
        a_of[waiting - 1] = 0
        if op == I_SUBTRACT:
            n_of[waiting - 1] = -n_of[waiting - 1]
        return
    if waiting == WINDOW:
        out_instruction(0)
        waiting = WINDOW - 1
        for i in range(waiting):
            move_waiting(i + 1, i)
    op_of[waiting] = op
    a_of[waiting] = a
    b_of[waiting] = b
    n_of[waiting] = n
    waiting = waiting + 1


# A value was pushed, another one computed in t0: first to t0, second to t1. No push if the second one is simple
def take_left() -> None:
    global waiting
    if waiting > 1:
        i = waiting - 1
        op = op_of[i]
        if op_of[i - 1] == I_PUSH and a_of[i - 1] == 0 and a_of[i] == 0:
            if op == I_SET or op >= I_LOAD8 and op <= I_LOAD64 and b_of[i] >= 6:
                move_waiting(i, i - 1)
                a_of[i - 1] = 1
                waiting = i
                return
    instruction(I_COPY, 1, 0, 0)
    instruction(I_POP, 0, 0, 0)


def new_label() -> int:
    global labels
    labels = labels + 1
    return labels


def put_label(label: int) -> None:
    flush()
    out_text(b":l")
    out_hex(label)
    put_byte(10)


def line_with_label(s: bytes, label: int) -> None:
    flush()
    out_text(s)
    out_label(label)
    put_byte(10)


def jump(label: int) -> None:
    line_with_label(b"jump", label)


def jump_if_false(label: int) -> None:
    global waiting
    op = 0
    if waiting > 0:
        op = op_of[waiting - 1]
    if is_comparison(op):
        waiting = waiting - 1
    if op == I_EQUAL:
        line_with_label(b"jump_not_equal t0 t1", label)
    elif op == I_NOT_EQUAL:
        line_with_label(b"jump_equal t0 t1", label)
    elif op == I_LESS:
        line_with_label(b"jump_less_equal t1 t0", label)
    elif op == I_LESS_EQUAL:
        line_with_label(b"jump_less t1 t0", label)
    elif op == I_GREATER:
        line_with_label(b"jump_less_equal t0 t1", label)
    elif op == I_GREATER_EQUAL:
        line_with_label(b"jump_less t0 t1", label)
    else:
        line_with_label(b"jump_is t0 0", label)


# ------ Tokens


def is_digit(c: int) -> bool:
    return c >= ord("0") and c <= ord("9")


def is_letter(c: int) -> bool:
    return c >= ord("a") and c <= ord("z") or c >= ord("A") and c <= ord("Z") or c == ord("_")


def same(a: int, b: int, count: int) -> bool:
    for i in range(count):
        if source[a + i] != source[b + i]:
            return False
    return True


def find_name(place: int, count: int) -> int:  # the same number for the same name
    global names
    hash_value = 0
    for i in range(count):
        hash_value = (hash_value * 31 + source[place + i]) % MAX_HASHES
    name = hash_name[hash_value]
    while name != 0:
        if name_length[name] == count and same(name_place[name], place, count):
            return name
        name = name_next[name]
    names = names + 1
    limit(names, MAX_NAMES)
    name_place[names] = place
    name_length[names] = count
    name_next[names] = hash_name[hash_value]
    hash_name[hash_value] = names
    return names


def skip() -> None:  # blanks and comments, and at the start of a line all empty lines
    global at, line, indent
    at_start = kind == A_LINE_END or kind == AT_END
    if at_start:
        indent = 0
    while at < length:
        c = source[at]
        if c == ord("#"):
            while source[at] != 10:
                at = at + 1
        elif c == 10:
            if not at_start and parentheses == 0:
                return
            line = line + 1
            at = at + 1
            if at_start:
                indent = 0
        elif c == 32:
            at = at + 1
            if at_start:
                indent = indent + 1
        else:
            return
    indent = 0


def read_text() -> None:  # with \n \\ \"
    global at, kind, value, text_bytes, text_length
    kind = A_TEXT
    value = text_bytes
    at = at + 1
    while source[at] != ord("\""):
        c = source[at]
        if c == 10:
            fail(b"text without end")
        if c == ord("\\"):
            at = at + 1
            c = source[at]
            if c == ord("n"):
                c = 10
            elif c != ord("\\") and c != ord("\""):
                fail(b"unknown sign behind \\")
        text[text_bytes] = c
        text_bytes = text_bytes + 1
        limit(text_bytes, MAX_TEXTS)
        at = at + 1
    at = at + 1
    text_length = text_bytes - value


def is_pair(c: int, d: int) -> bool:  # two characters that are one token
    if d == ord("="):
        return c == ord("=") or c == ord("!") or c == ord("<") or c == ord(">")
    return c == ord("/") and d == ord("/") or c == ord("-") and d == ord(">")


def next_token() -> None:
    global at, line, kind, value, parentheses
    if kind == A_LINE_END:
        line = line + 1
        at = at + 1
    skip()
    kind = AT_END
    value = 0
    if at >= length:
        return
    c = source[at]
    first = at
    if c == ord("b") and source[at + 1] == ord("\""):  # b"text"
        at = at + 1
        read_text()
    elif c == ord("\""):
        read_text()
        kind = A_LETTER
    elif is_letter(c):
        while is_letter(source[at]) or is_digit(source[at]):
            at = at + 1
        kind = A_NAME
        value = find_name(first, at - first)
    elif is_digit(c):
        kind = A_NUMBER
        while is_digit(source[at]):
            value = value * 10 + (source[at] - 48)
            at = at + 1
    elif c == 10:
        kind = A_LINE_END
    else:
        kind = c + 256
        at = at + 1
        if is_pair(c, source[at]):
            kind = kind + 256 * source[at]
            at = at + 1
        if c == ord("(") or c == ord("["):
            parentheses = parentheses + 1
        if c == ord(")") or c == ord("]"):
            parentheses = parentheses - 1


def is_char(c: int) -> bool:
    return kind == c + 256


def is_two(c: int, d: int) -> bool:
    return kind == c + 256 + 256 * d


def is_word(word: int) -> bool:
    return kind == A_NAME and value == word


def take_char(c: int) -> bool:  # goes on if it stands here
    if not is_char(c):
        return False
    next_token()
    return True


def take_word(word: int) -> bool:
    if not is_word(word):
        return False
    next_token()
    return True


def expect(c: int) -> None:
    if not is_char(c):
        say(b"missing: ")
        put_error_byte(c)
        put_error_byte(10)
        fail(b"syntax")
    next_token()


def expect_word(word: int) -> None:
    if not is_word(word):
        say(b"missing: ")
        for i in range(name_length[word]):
            put_error_byte(source[name_place[word] + i])
        put_error_byte(10)
        fail(b"syntax")
    next_token()


def end_of_line() -> None:
    if kind != A_LINE_END and kind != AT_END:
        fail(b"end of the line expected")
    next_token()


def skip_line() -> None:
    while kind != A_LINE_END and kind != AT_END:
        next_token()
    next_token()


def new_name() -> int:
    name = value
    if kind != A_NAME or name <= W_LIST:
        fail(b"name expected")
    next_token()
    return name


# ------ Symbols and types


def new_symbol(name: int, new_class: int, new_type: int) -> int:
    global symbols
    symbols = symbols + 1
    limit(symbols, MAX_SYMBOLS)
    s_name[symbols] = name
    s_class[symbols] = new_class
    s_type[symbols] = new_type
    if name != 0:
        s_before[symbols] = name_symbol[name]
        name_symbol[name] = symbols
    return symbols


def leave_scope(count: int) -> None:  # the variables behind this number are no longer known
    for s in range(symbols, count, -1):
        if s_name[s] != 0:
            name_symbol[s_name[s]] = s_before[s]
            s_name[s] = 0


def element_size(of_type: int) -> int:
    if of_type % 4 == T_INT:
        return 4
    return 1


def is_scalar(of_type: int) -> bool:
    return of_type == T_INT or of_type == T_BOOL


def argument_bytes(of_type: int) -> int:
    if of_type > T_OPEN:
        return 16
    return 8


def simple_constant() -> int:
    if take_char(ord("-")):
        return -simple_constant()
    n = value
    if kind == A_NAME:
        if value == W_ORD:
            return character()
        s = name_symbol[value]
        if s == 0 or s_class[s] != A_CONSTANT:
            fail(b"constant expected")
        n = s_place[s]
    elif kind != A_NUMBER:
        fail(b"constant expected")
    next_token()
    return n


def constant_value() -> int:  # at most one operator, enough for the length of a list
    n = simple_constant()
    if take_char(ord("*")):
        return n * simple_constant()
    if take_char(ord("+")):
        return n + simple_constant()
    if take_char(ord("-")):
        return n - simple_constant()
    return n


def character() -> int:  # ord("c")
    next_token()
    expect(ord("("))
    if kind != A_LETTER or text_length != 1:
        fail(b"ord needs one constant character")
    n = text[value]
    next_token()
    expect(ord(")"))
    return n


def type_name() -> int:  # int, bool, bytes, bytearray, list[int], list[bool] or None
    word = value
    if kind != A_NAME:
        fail(b"type expected")
    next_token()
    if word == W_INT:
        return T_INT
    if word == W_BOOL:
        return T_BOOL
    if word == W_NONE:
        return NO_TYPE
    if word == W_BYTES:
        return T_OPEN
    if word == W_BYTEARRAY:
        return T_OPEN + T_BYTE
    if word != W_LIST:
        fail(b"type expected")
    expect(ord("["))
    element_type = type_name()
    if not is_scalar(element_type):
        fail(b"int or bool expected")
    expect(ord("]"))
    return T_OPEN + element_type


# ------ Expressions


def value_of(new_type: int) -> None:
    global x_place, x_type
    x_place = False
    x_type = new_type


def load(of_type: int, base: int, distance: int) -> None:
    if element_size(of_type) == 4:
        instruction(I_LOAD32, 0, base, distance)
    else:
        instruction(I_LOAD8, 0, base, distance)


def store(of_type: int, base: int, distance: int) -> None:
    if element_size(of_type) == 4:
        instruction(I_STORE32, 0, base, distance)
    else:
        instruction(I_STORE8, 0, base, distance)


def to_value() -> None:  # a list becomes a pair
    global x_place, x_type
    if not x_place:
        return
    x_place = False
    if x_type < T_LIST:
        load(x_type, x_base, x_distance)
        if x_type == T_BYTE:
            x_type = T_INT
    elif x_type >= T_OPEN:
        instruction(I_LOAD64, 2, x_base, x_distance)
        instruction(I_LOAD64, 0, x_base, x_distance + 8)
    else:
        instruction(I_COPY, 0, x_base, 0)
        instruction(I_ADD_NUMBER, 0, 0, x_distance)
        instruction(I_SET, 2, 0, s_count[x_symbol])


def new_check() -> int:
    global checks
    if checks > 0 and check_line[checks - 1] == line:
        return check_label[checks - 1]
    limit(checks, MAX_SYMBOLS)
    check_line[checks] = line
    check_label[checks] = new_label()
    checks = checks + 1
    return labels


def expect_type(wanted: int) -> None:
    to_value()
    if x_type != wanted:
        fail(b"wrong type")


def check_range() -> None:  # the value in t0 is an int of 32 bits
    instruction(I_COPY, 1, 0, 0)
    instruction(I_ADD_NUMBER, 1, 0, 2147483647)
    instruction(I_ADD_NUMBER, 1, 0, 1)
    flush()
    out_line(b"set t2 100000000")
    line_with_label(b"jump_outside t1 t2", new_check())


def element() -> None:  # [index] behind a list
    global waiting, x_place, x_symbol, x_type, x_base, x_distance
    base = x_base
    distance = x_distance
    of_type = x_type
    s = x_symbol
    size = element_size(of_type)
    if of_type == T_OPEN:
        size = 1
    next_token()
    expression()
    expect_type(T_INT)
    expect(ord("]"))
    x_place = True
    x_symbol = s
    x_type = of_type % 4
    if of_type == T_OPEN:
        x_type = T_BYTE
    x_base = 0
    x_distance = 0
    if of_type >= T_OPEN:
        instruction(I_LOAD64, 1, base, distance)
    elif last_sets(0):
        if n_of[waiting - 1] < 0 or n_of[waiting - 1] >= s_count[s]:
            fail(b"index outside the list")
        x_distance = distance + n_of[waiting - 1] * size
        x_base = base
        waiting = waiting - 1
        return
    else:
        instruction(I_SET, 1, 0, s_count[s])
        x_distance = distance
    line_with_label(b"jump_outside t0 t1", new_check())
    if size > 1:
        instruction(I_SET, 1, 0, size)
        instruction(I_MULTIPLY, 0, 1, 0)
    if of_type >= T_OPEN:
        instruction(I_LOAD64, 1, base, distance + 8)
        instruction(I_ADD, 0, 1, 0)
    else:
        instruction(I_ADD, 0, base, 0)


def argument(s: int) -> None:
    global texts
    wanted = s_type[s]
    if kind == A_TEXT:
        if wanted != T_OPEN:
            fail(b"wrong type")
        texts = texts + 1
        limit(texts, MAX_SYMBOLS)
        text_first[texts] = value
        text_size[texts] = text_length
        instruction(I_ADDRESS, 0, 0, texts)
        instruction(I_PUSH, 0, 0, 0)
        instruction(I_SET, 0, 0, text_length)
        instruction(I_PUSH, 0, 0, 0)
        next_token()
        return
    expression()
    to_value()
    if x_type != wanted and (x_type <= T_LIST or x_type + 4 != wanted):
        fail(b"wrong type")
    instruction(I_PUSH, 0, 0, 0)
    if wanted >= T_OPEN:
        instruction(I_PUSH, 2, 0, 0)


def call(s: int) -> None:
    a = s_next[s]
    count = 0
    expect(ord("("))
    while not is_char(ord(")")):
        if a == 0:
            fail(b"too many arguments")
        argument(a)
        count = count + argument_bytes(s_type[a])
        a = s_next[a]
        if a != 0:
            expect(ord(","))
    next_token()
    if a != 0:
        fail(b"argument missing")
    flush()
    out_text(b"call ")
    out_name(s_place[s])
    put_byte(10)
    if count > 0:
        out_text(b"drop ")
        out_hex(count)
        put_byte(10)
    value_of(s_type[s])


def named(s: int) -> None:
    global x_place, x_symbol, x_type, x_base, x_distance
    if s == 0:
        fail(b"this name has no value here")
    if s_class[s] == A_CONSTANT:
        instruction(I_SET, 0, 0, s_place[s])
        value_of(T_INT)
    elif s_class[s] == A_FUNCTION:
        call(s)
    else:
        x_place = True
        x_symbol = s
        x_type = s_type[s]
        x_distance = s_place[s]
        x_base = 7
        if s_class[s] == A_GLOBAL:
            x_base = 6


def primary() -> None:
    if kind == A_NUMBER:
        instruction(I_SET, 0, 0, value)
        value_of(T_INT)
        next_token()
    elif take_char(ord("(")):
        expression()
        to_value()
        expect(ord(")"))
    elif kind != A_NAME:
        fail(b"expression expected")
    elif is_word(W_TRUE) or is_word(W_FALSE):
        instruction(I_SET, 0, 0, value - W_FALSE)
        value_of(T_BOOL)
        next_token()
    elif is_word(W_ORD):
        instruction(I_SET, 0, 0, character())
        value_of(T_INT)
    elif take_word(W_LEN):
        expect(ord("("))
        expression()
        if x_type < T_LIST:
            fail(b"wrong type")
        to_value()
        instruction(I_COPY, 0, 2, 0)
        value_of(T_INT)
        expect(ord(")"))
    else:
        named(name_symbol[new_name()])
        if x_place and is_char(ord("[")):
            if x_type < T_LIST:
                fail(b"no list")
            element()


def level() -> int:  # of the operator that stands here, 0 if there is none
    if is_word(W_OR):
        return 1
    if is_word(W_AND):
        return 2
    if is_two(ord("="), ord("=")) or is_two(ord("!"), ord("=")) or is_two(ord("<"), ord("=")) or is_two(ord(">"), ord("=")):
        return 4
    if is_char(ord("<")) or is_char(ord(">")):
        return 4
    if is_char(ord("+")) or is_char(ord("-")):
        return 5
    if is_char(ord("*")) or is_two(ord("/"), ord("/")) or is_char(ord("%")):
        return 6
    return 0


def operator() -> int:
    op = I_REMAINDER
    if is_char(ord("*")):
        op = I_MULTIPLY
    elif is_two(ord("/"), ord("/")):
        op = I_DIVIDE
    elif is_char(ord("+")):
        op = I_ADD
    elif is_char(ord("-")):
        op = I_SUBTRACT
    elif is_char(ord("<")):
        op = I_LESS
    elif is_char(ord(">")):
        op = I_GREATER
    elif is_two(ord("="), ord("=")):
        op = I_EQUAL
    elif is_two(ord("!"), ord("=")):
        op = I_NOT_EQUAL
    elif is_two(ord("<"), ord("=")):
        op = I_LESS_EQUAL
    elif is_two(ord(">"), ord("=")):
        op = I_GREATER_EQUAL
    next_token()
    return op


# In Python the remainder has the sign of the right side and the quotient is rounded down. A2 rounds towards 0
def divide(op: int) -> None:
    behind = new_label()
    flush()
    if op == I_DIVIDE:
        out_line(b"copy t2 t0")
        out_line(b"divide t0 t1")
        out_line(b"remainder t2 t1")
    else:
        out_line(b"remainder t0 t1")
        out_line(b"copy t2 t0")
    line_with_label(b"jump_is t2 0", behind)
    out_line(b"xor t2 t1")
    out_line(b"set t3 0")
    line_with_label(b"jump_less_equal t3 t2", behind)
    if op == I_DIVIDE:
        out_line(b"set t1 ffffffffffffffff")
    out_line(b"add t0 t1")
    put_label(behind)


def operate(op: int) -> None:  # the left value was pushed, the right one stands in t0
    expect_type(T_INT)
    take_left()
    if op == I_DIVIDE or op == I_REMAINDER:
        if not last_sets(1) or n_of[waiting - 1] == 0:
            line_with_label(b"jump_is t1 0", new_check())
        divide(op)
    else:
        instruction(op, 0, 1, 0)
    if is_comparison(op):
        value_of(T_BOOL)
    elif op != I_REMAINDER:
        check_range()


def logical_operator(least: int) -> None:  # the second value only if the first one does not decide
    is_and = is_word(W_AND)
    next_token()
    expect_type(T_BOOL)
    behind = new_label()
    second = new_label()
    jump_if_false(second)
    if is_and:
        binary(least)
        expect_type(T_BOOL)
        jump(behind)
        put_label(second)
        instruction(I_SET, 0, 0, 0)
    else:
        instruction(I_SET, 0, 0, 1)
        jump(behind)
        put_label(second)
        binary(least)
        expect_type(T_BOOL)
    put_label(behind)


def binary(least: int) -> None:  # operators of this level and higher ones
    if least <= 3 and take_word(W_NOT):
        binary(4)
        expect_type(T_BOOL)
        instruction(I_SET, 1, 0, 0)
        instruction(I_EQUAL, 0, 1, 0)
    elif take_char(ord("-")):
        binary(7)
        expect_type(T_INT)
        if last_sets(0):
            n_of[waiting - 1] = -n_of[waiting - 1]
        else:
            instruction(I_COPY, 1, 0, 0)
            instruction(I_SET, 0, 0, 0)
            instruction(I_SUBTRACT, 0, 1, 0)
            check_range()
    else:
        primary()
    here = level()
    while here >= least and here > 0:
        if here <= 2:
            logical_operator(here + 1)
        else:
            expect_type(T_INT)  # so a < b < c is rejected, which means something else in Python
            op = operator()
            instruction(I_PUSH, 0, 0, 0)
            binary(here + 1)
            operate(op)
        here = level()


def expression() -> None:
    binary(1)


# ------ Statements


def block(outer: int) -> None:  # behind : more to the right than the line before
    count = symbols
    expect(ord(":"))
    end_of_line()
    inner = indent
    if inner <= outer or kind == AT_END:
        fail(b"block expected")
    while indent == inner and kind != AT_END:
        statement(inner)
    if indent > inner:
        fail(b"wrong indentation")
    leave_scope(count)


def condition(label: int) -> None:
    expression()
    expect_type(T_BOOL)
    jump_if_false(label)


def if_statement(inner: int) -> None:
    behind = new_label()
    other = new_label()
    next_token()
    condition(other)
    block(inner)
    jump(behind)
    put_label(other)
    while indent == inner and take_word(W_ELIF):
        other = new_label()
        condition(other)
        block(inner)
        jump(behind)
        put_label(other)
    if indent == inner and take_word(W_ELSE):
        block(inner)
    put_label(behind)


def new_slot() -> int:  # 8 bytes in the frame
    global frame
    frame = frame + 8
    if frame > 1000000:
        fail(b"too many bytes of local variables")
    return -frame


def loop_block(inner: int, continue_at: int, break_at: int) -> None:
    global break_label, continue_label
    old_break = break_label
    old_continue = continue_label
    break_label = break_at
    continue_label = continue_at
    block(inner)
    break_label = old_break
    continue_label = old_continue


def while_statement(inner: int) -> None:
    top = new_label()
    behind = new_label()
    next_token()
    put_label(top)
    condition(behind)
    loop_block(inner, top, behind)
    jump(top)
    put_label(behind)


def for_statement(inner: int) -> None:  # for i in range(last), range(first, last) or range(first, last, step)
    count = symbols
    counter = new_slot()
    bound = new_slot()
    top = new_label()
    ahead = new_label()
    behind = new_label()
    step = 1
    next_token()
    name = new_name()
    if name_symbol[name] != 0:
        fail(b"the variable of the loop has a value already")
    expect_word(W_IN)
    expect_word(W_RANGE)
    expect(ord("("))
    expression()
    expect_type(T_INT)
    if take_char(ord(",")):
        instruction(I_STORE64, 0, 7, counter)
        expression()
        expect_type(T_INT)
        if take_char(ord(",")):
            instruction(I_STORE64, 0, 7, bound)
            step = constant_value()
        else:
            instruction(I_STORE64, 0, 7, bound)
    else:
        instruction(I_STORE64, 0, 7, bound)
        instruction(I_SET, 0, 0, 0)
        instruction(I_STORE64, 0, 7, counter)
    expect(ord(")"))
    if step == 0:
        fail(b"step 0")
    s = new_symbol(name, A_LOCAL, T_INT)
    s_place[s] = counter
    s_owner[s] = 0
    put_label(top)
    instruction(I_LOAD64, 0, 7, counter)
    instruction(I_LOAD64, 1, 7, bound)
    if step > 0:
        instruction(I_LESS, 0, 1, 0)
    else:
        instruction(I_GREATER, 0, 1, 0)
    jump_if_false(behind)
    loop_block(inner, ahead, behind)
    put_label(ahead)
    instruction(I_LOAD64, 0, 7, counter)
    instruction(I_ADD_NUMBER, 0, 0, step)
    instruction(I_STORE64, 0, 7, counter)
    jump(top)
    put_label(behind)
    leave_scope(count)


def assign_element() -> None:
    of_type = x_type
    base = x_base
    distance = x_distance
    if s_type[x_symbol] == T_OPEN:
        fail(b"bytes cannot be changed")
    if base == 0:
        instruction(I_PUSH, 0, 0, 0)
    expect(ord("="))
    expression()
    if of_type == T_BYTE:
        expect_type(T_INT)
        instruction(I_SET, 1, 0, 256)
        line_with_label(b"jump_outside t0 t1", new_check())
    else:
        expect_type(of_type)
    if base == 0:
        instruction(I_POP, 1, 0, 0)
        base = 1
    store(of_type, base, distance)


def assignment(name: int) -> None:  # name = value in a function
    next_token()
    expression()
    to_value()
    if not is_scalar(x_type):
        fail(b"int or bool expected")
    s = name_symbol[name]
    if s == 0:
        s = new_symbol(name, A_LOCAL, x_type)
        s_place[s] = new_slot()
        s_owner[s] = present
    if s_owner[s] != present:
        fail(b"global is missing, or the name is no variable")
    if s_type[s] != x_type:
        fail(b"wrong type")
    if s_class[s] == A_GLOBAL:
        store(x_type, 6, s_place[s])
    else:
        store(x_type, 7, s_place[s])


def name_statement() -> None:  # assignment or call
    name = value
    if source[at] == 32 and source[at + 1] == ord("=") and source[at + 2] == 32:
        new_name()
        assignment(name)
        return
    primary()
    if x_place:
        if x_type > T_BYTE or s_type[x_symbol] < T_LIST:
            fail(b"element of a list expected")
        assign_element()
    elif s_class[name_symbol[name]] != A_FUNCTION:
        fail(b"statement expected")


def return_statement() -> None:
    if s_type[present] != NO_TYPE:
        expression()
        expect_type(s_type[present])
    jump(return_label)


def global_statement() -> None:
    next_token()
    s = name_symbol[new_name()]
    while True:
        if s == 0 or s_class[s] != A_GLOBAL or not is_scalar(s_type[s]):
            fail(b"variable of the module expected")
        s_owner[s] = present
        if not take_char(ord(",")):
            return
        s = name_symbol[new_name()]


def statement(inner: int) -> None:
    if is_word(W_IF):
        if_statement(inner)
        return
    if is_word(W_WHILE):
        while_statement(inner)
        return
    if is_word(W_FOR):
        for_statement(inner)
        return
    if take_word(W_RETURN):
        return_statement()
    elif take_word(W_BREAK) and break_label != 0:
        jump(break_label)
    elif take_word(W_CONTINUE) and continue_label != 0:
        jump(continue_label)
    elif is_word(W_GLOBAL):
        global_statement()
    elif not take_word(W_PASS):
        name_statement()
    end_of_line()


# ------ Program


def write_checks() -> None:
    global checks
    for i in range(checks):
        put_label(check_label[i])
        instruction(I_SET, 3, 0, check_line[i])
        flush()
        out_line(b"call x_outside")
    checks = 0


def write_texts() -> None:
    global texts_written
    for i in range(texts_written + 1, texts + 1):
        out_text(b":d")
        out_hex(i)
        put_byte(10)
        for j in range(text_size[i]):
            out_digit(text[text_first[i] + j] // 16)
            out_digit(text[text_first[i] + j] % 16)
            put_byte(32)
        out_line(b"00")
    texts_written = texts


def heading(s: int) -> None:  # name(argument: type, ...) -> type, the arguments become known
    last = s
    place = 16
    next_token()
    expect(ord("("))
    first = symbols + 1
    while not is_char(ord(")")):
        name = new_name()
        expect(ord(":"))
        a = new_symbol(name, A_LOCAL, type_name())
        if s_type[a] == NO_TYPE:
            fail(b"type expected")
        s_owner[a] = 0
        s_next[last] = a
        last = a
        place = place + argument_bytes(s_type[a])
        if not take_char(ord(",")):
            break
    expect(ord(")"))
    if not is_two(ord("-"), ord(">")):
        fail(b"-> and the type of the result expected")
    next_token()
    s_type[s] = type_name()
    if s_type[s] > T_BOOL:
        fail(b"a result is an int, a bool or None")
    for i in range(first, last + 1):
        place = place - argument_bytes(s_type[i])
        s_place[i] = place  # the last argument stands at t7 + 16


def find_functions() -> None:  # enters all of them, so that calls can stand before them
    while kind != AT_END:
        if indent == 0 and take_word(W_DEF):
            if value <= W_LIST or name_symbol[value] != 0:
                fail(b"new name expected")
            s = new_symbol(value, A_FUNCTION, NO_TYPE)
            s_place[s] = value
            heading(s)
            leave_scope(s)
        skip_line()


def function() -> None:
    global frame, present, return_label
    next_token()
    count = symbols
    name = value
    s = name_symbol[name]
    if s_class[s] != A_FUNCTION:
        fail(b"declared twice")
    present = s
    frame = 0
    around = new_label()
    start = new_label()
    return_label = new_label()
    jump(around)
    heading(s)
    put_label(start)
    block(0)
    if s_type[s] != NO_TYPE:
        jump(new_check())  # a function that ends without a result
    put_label(return_label)
    out_line(b"stack_from t7")
    out_line(b"pop t7")
    out_line(b"return")
    put_byte(58)
    out_name(name)
    put_byte(10)
    out_line(b"push t7")
    out_line(b"stack_to t7")
    out_text(b"reserve ")
    out_hex(frame)
    put_byte(10)
    jump(start)
    write_checks()
    write_texts()
    put_label(around)
    leave_scope(count)
    present = 0


def module_variable() -> None:  # NAME = constant, name = value, name = [value] * count, name = bytearray(count)
    global globals_size
    is_constant = source[at - 1] < ord("a") and source[at - 1] != ord("_")
    name = new_name()
    if name_symbol[name] != 0:
        fail(b"the variables of the module get their first value once")
    expect(ord("="))
    if is_constant:
        c = new_symbol(name, A_CONSTANT, T_INT)
        s_place[c] = constant_value()
        return
    globals_size = (globals_size + 7) // 8 * 8
    if take_word(W_BYTEARRAY):
        expect(ord("("))
        s = new_symbol(name, A_GLOBAL, T_LIST + T_BYTE)
        s_count[s] = constant_value()
        expect(ord(")"))
        s_place[s] = globals_size
        globals_size = globals_size + s_count[s]
    elif take_char(ord("[")):
        t = new_symbol(name, A_GLOBAL, T_LIST + T_INT)
        if is_word(W_FALSE):
            s_type[t] = T_LIST + T_BOOL
        elif kind != A_NUMBER or value != 0:
            fail(b"the first values in a list are 0 or False")
        next_token()  # the memory of a new process is 0
        expect(ord("]"))
        expect(ord("*"))
        s_count[t] = constant_value()
        s_place[t] = globals_size
        globals_size = globals_size + s_count[t] * element_size(s_type[t])
    else:
        expression()
        to_value()
        if not is_scalar(x_type):
            fail(b"int or bool expected")
        store(x_type, 6, globals_size)
        v = new_symbol(name, A_GLOBAL, x_type)
        s_place[v] = globals_size
        globals_size = globals_size + 8


def enter_words(s: bytes, place: int) -> None:  # in the order of the constants, a blank behind each
    first = place
    for i in range(len(s)):
        source[place + i] = s[i]
        if s[i] == 32:
            find_name(first, place + i - first)
            first = place + i + 1


def outside_function(s: bytes, place: int, has_argument: bool, result: int) -> None:  # of the host
    enter_words(s, place)
    f = new_symbol(names, A_FUNCTION, result)
    s_place[f] = names
    if has_argument:
        s_next[f] = new_symbol(0, A_LOCAL, T_INT)


def go_to_start() -> None:
    global at, line, kind, indent, parentheses
    at = 0
    line = 1
    kind = AT_END
    indent = 0
    parentheses = 0
    next_token()


def main() -> None:
    global length
    b = get_byte()
    while b >= 0:
        limit(length, MAX_SOURCE - 600)
        source[length] = b
        length = length + 1
        b = get_byte()
    source[length] = 10
    enter_words(b"from def global if elif else while for in break continue return pass and or not False True None ", MAX_SOURCE - 500)
    enter_words(b"range len ord int bool bytes bytearray list ", MAX_SOURCE - 400)
    outside_function(b"get_byte ", MAX_SOURCE - 350, False, T_INT)
    outside_function(b"put_byte ", MAX_SOURCE - 330, True, NO_TYPE)
    outside_function(b"put_error_byte ", MAX_SOURCE - 310, True, NO_TYPE)
    outside_function(b"stop ", MAX_SOURCE - 290, True, NO_TYPE)
    go_to_start()
    find_functions()
    out_line(b"jump memory")
    out_line(b":start")
    go_to_start()
    while kind != AT_END:
        if indent != 0:
            fail(b"wrong indentation")
        if is_word(W_FROM):
            skip_line()
        elif is_word(W_DEF):
            function()
        elif kind == A_NAME and name_symbol[value] != 0:
            name_statement()  # main()
            end_of_line()
        else:
            module_variable()
            end_of_line()
    flush()
    out_line(b"set t0 0")
    out_line(b"push t0")
    out_line(b"call f_stop")
    write_checks()
    write_texts()
    flush()
    out_line(b":memory")
    out_line(b"copy t5 t0")
    out_text(b"set t0 ")
    out_hex(globals_size)
    put_byte(10)
    out_line(b"load64 t1 t5 18")
    out_line(b"call_address t1")
    out_line(b"copy t6 t0")
    out_line(b"store64 t5 t6 0")
    out_line(b"stack_to t7")
    out_line(b"jump start")
    stop(0)


main()

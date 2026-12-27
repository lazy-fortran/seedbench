/* C1: translates a subset of C to A2, as F1 does with a subset of Fortran. Written in this subset.
   The translated program: t6 = global variables, t7 = frame, values in t0, right side of an operator in t1.
   Arguments are pushed from left to right, 8 bytes each.

   With the option in the first line of the input,  #pragma checked  , every index is checked, and what cannot be checked
   is rejected: arithmetic with pointers, an index on a pointer without a length. A length is written as in C99:
   int sum(int n, int a[n]), and in a struct as   int size; int *item COUNTED(size);   */

enum { SOURCE = 4000000, NAMES = 20000, SYMBOLS = 40000, HASHES = 16384, TEXTS = 200000, WINDOW = 6, STRUCTS = 500 };
enum { K_NUMBER = 1, K_TEXT, K_NAME, K_END };
enum { C_GLOBAL = 1, C_LOCAL, C_FUNCTION, C_CONSTANT, C_STRUCT, C_FIELD };
enum { VOID = 0, CHAR = 8, INT = 16, LONG = 24, STRUCT = 32 };   /* 8*base + number of stars */
enum { W_ENUM = 1, W_STRUCT, W_VOID, W_CHAR, W_INT, W_LONG, W_IF, W_ELSE, W_WHILE, W_FOR, W_SWITCH, W_CASE, W_DEFAULT,
       W_BREAK, W_CONTINUE, W_RETURN, W_SIZEOF, W_COUNTED, W_LAST };
enum { I_SET = 1, I_COPY, I_ADD, I_SUBTRACT, I_MULTIPLY, I_DIVIDE, I_REMAINDER, I_AND, I_OR, I_XOR, I_LEFT, I_RIGHT,
       I_EQUAL, I_NOT_EQUAL, I_LESS, I_LESS_EQUAL, I_GREATER, I_GREATER_EQUAL, I_ADD_NUMBER, I_LOAD8, I_LOAD32, I_LOAD64,
       I_STORE8, I_STORE32, I_STORE64, I_PUSH, I_POP, I_ADDRESS, I_STACK };

int get_byte();
void put_byte(int byte);
void put_error_byte(int byte);
void stop(int status);

char source[SOURCE];
int length, at, checked;
int name_place[NAMES], name_length[NAMES], name_next[NAMES], name_symbol[NAMES], hash_name[HASHES], names;

int symbols, s_name[SYMBOLS], s_class[SYMBOLS], s_type[SYMBOLS], s_place[SYMBOLS], s_before[SYMBOLS];
int s_count[SYMBOLS];                  /* elements of an array, 0 if it is none. Function: number of arguments */
int s_delta[SYMBOLS], s_counted[SYMBOLS];   /* where the length stands, seen from the pointer */
int s_next[SYMBOLS];                   /* next field or argument */
int structs, struct_size[STRUCTS], struct_field[STRUCTS];

int kind, text_length, line, ahead;    /* present token */
long value;
char text[TEXTS];
int texts, text_first[SYMBOLS], text_size[SYMBOLS], text_bytes;

int x_type, x_place, x_base, x_distance, x_bound, x_counted, x_delta;     /* expression: a value in t0 or a place */
int globals, frame, labels, return_label, break_label, continue_label;
int waiting, w_op[WINDOW], w_a[WINDOW], w_b[WINDOW];
long w_n[WINDOW];
int checks, check_line[SYMBOLS], check_label[SYMBOLS];

void say(int n, char s[n])
{
  int i;
  for (i = 0; i < n - 1; i = i + 1) put_error_byte(s[i]);
}

void say_number(int n)
{
  if (n > 9) say_number(n / 10);
  put_error_byte('0' + n % 10);
}

void error(int n, char s[n])
{
  int i;
  say(sizeof("line "), "line ");
  say_number(line);
  say(sizeof(": "), ": ");
  say(n, s);
  say(sizeof(", near: "), ", near: ");
  for (i = at; i < length && source[i] != 10; i = i + 1) put_error_byte(source[i]);
  put_error_byte(10);
  stop(1);
}

void limit(int n, int most)
{
  if (n >= most) error(sizeof("program too large"), "program too large");
}

/* ------ Output */

void out(int n, char s[n])
{
  int i;
  for (i = 0; i < n - 1; i = i + 1) put_byte(s[i]);
}

void out_digit(int d)
{
  if (d > 9) put_byte('a' + d - 10); else put_byte('0' + d);
}

void out_hex(long n)
{
  int shift;
  shift = 60;
  while (shift > 0 && ((n >> shift) & 15) == 0) shift = shift - 4;
  while (shift >= 0) {
    out_digit((n >> shift) & 15);
    shift = shift - 4;
  }
}

void out_register(int r)
{
  out(sizeof(" t"), " t");
  put_byte('0' + r);
}

void out_label(int n)
{
  out(sizeof(" l"), " l");
  out_hex(n);
}

void out_name(int name)
{
  int i;
  out(sizeof(" f_"), " f_");
  for (i = 0; i < name_length[name]; i = i + 1) put_byte(source[name_place[name] + i]);
}

void out_op(int op)
{
  switch (op) {
  case I_SET: out(sizeof("set"), "set"); break;
  case I_COPY: out(sizeof("copy"), "copy"); break;
  case I_ADD: out(sizeof("add"), "add"); break;
  case I_SUBTRACT: out(sizeof("subtract"), "subtract"); break;
  case I_MULTIPLY: out(sizeof("multiply"), "multiply"); break;
  case I_DIVIDE: out(sizeof("divide"), "divide"); break;
  case I_REMAINDER: out(sizeof("remainder"), "remainder"); break;
  case I_AND: out(sizeof("and"), "and"); break;
  case I_OR: out(sizeof("or"), "or"); break;
  case I_XOR: out(sizeof("xor"), "xor"); break;
  case I_LEFT: out(sizeof("shift_left"), "shift_left"); break;
  case I_RIGHT: out(sizeof("shift_right"), "shift_right"); break;
  case I_ADD_NUMBER: out(sizeof("add_number"), "add_number"); break;
  case I_LOAD8: out(sizeof("load8"), "load8"); break;
  case I_LOAD32: out(sizeof("load32"), "load32"); break;
  case I_LOAD64: out(sizeof("load64"), "load64"); break;
  case I_STORE8: out(sizeof("store8"), "store8"); break;
  case I_STORE32: out(sizeof("store32"), "store32"); break;
  case I_STORE64: out(sizeof("store64"), "store64"); break;
  case I_PUSH: out(sizeof("push"), "push"); break;
  case I_POP: out(sizeof("pop"), "pop"); break;
  case I_ADDRESS: out(sizeof("address"), "address"); break;
  case I_STACK: out(sizeof("stack_to"), "stack_to"); break;
  }
}

void out_comparison(int op)
{
  if (op == I_EQUAL || op == I_NOT_EQUAL) out(sizeof("equal t0 t1"), "equal t0 t1");
  if (op == I_LESS || op == I_GREATER_EQUAL) out(sizeof("less t0 t1"), "less t0 t1");
  if (op == I_LESS_EQUAL || op == I_GREATER) out(sizeof("less_equal t0 t1"), "less_equal t0 t1");
  if (op == I_NOT_EQUAL || op == I_GREATER || op == I_GREATER_EQUAL) out(sizeof("\nset t1 1\nxor t0 t1"), "\nset t1 1\nxor t0 t1");
}

void out_instruction(int i)
{
  int op;
  op = w_op[i];
  if (op >= I_EQUAL && op <= I_GREATER_EQUAL) {
    out_comparison(op);
  } else {
    out_op(op);
    out_register(w_a[i]);
    if (op == I_COPY || op <= I_RIGHT && op >= I_ADD || op >= I_LOAD8 && op <= I_STORE64) out_register(w_b[i]);
    if (op == I_ADDRESS) out(sizeof(" d"), " d");
    if (op == I_SET || op == I_ADD_NUMBER || op >= I_LOAD8 && op <= I_STORE64) put_byte(' ');
    if (op == I_SET) out_hex(w_n[i]);
    if (op == I_ADD_NUMBER || op >= I_LOAD8 && op <= I_STORE64 || op == I_ADDRESS) out_hex(w_n[i] & 4294967295);
  }
  put_byte(10);
}

void flush()
{
  int i;
  for (i = 0; i < waiting; i = i + 1) out_instruction(i);
  waiting = 0;
}

void instruction(int op, int a, int b, long n)
{
  int i;
  if (waiting > 0 && a == 0 && b == 1 && w_op[waiting - 1] == I_SET && w_a[waiting - 1] == 1) {
    if (op == I_ADD || op == I_SUBTRACT) {           /* a constant on the right */
      w_op[waiting - 1] = I_ADD_NUMBER;
      w_a[waiting - 1] = 0;
      if (op == I_SUBTRACT) w_n[waiting - 1] = 0 - w_n[waiting - 1];
      return;
    }
  }
  if (waiting == WINDOW) {
    out_instruction(0);
    waiting = WINDOW - 1;
    for (i = 0; i < waiting; i = i + 1) {
      w_op[i] = w_op[i + 1];
      w_a[i] = w_a[i + 1];
      w_b[i] = w_b[i + 1];
      w_n[i] = w_n[i + 1];
    }
  }
  w_op[waiting] = op;
  w_a[waiting] = a;
  w_b[waiting] = b;
  w_n[waiting] = n;
  waiting = waiting + 1;
}

/* A value was pushed, another one computed in t0: first to t0, second to t1. No push if the second one is simple */
void take_left()
{
  int last, pushed;
  last = waiting - 1;
  pushed = waiting > 1;
  if (pushed) pushed = w_op[last - 1] == I_PUSH && w_a[last - 1] == 0 && w_a[last] == 0;
  if (pushed) pushed = w_op[last] == I_SET || w_op[last] == I_ADDRESS || w_op[last] >= I_LOAD8 && w_op[last] <= I_LOAD64 && w_b[last] >= 6;
  if (pushed) {
    w_op[last - 1] = w_op[last];
    w_a[last - 1] = 1;
    w_b[last - 1] = w_b[last];
    w_n[last - 1] = w_n[last];
    waiting = last;
  } else {
    instruction(I_COPY, 1, 0, 0);
    instruction(I_POP, 0, 0, 0);
  }
}

int new_label()
{
  labels = labels + 1;
  return labels;
}

void put_label(int label)
{
  flush();
  put_byte(':');
  put_byte('l');
  out_hex(label);
  put_byte(10);
}

void jump(int label)
{
  flush();
  out(sizeof("jump"), "jump");
  out_label(label);
  put_byte(10);
}

void jump_if_zero(int label)
{
  int op;
  op = 0;
  if (waiting > 0) op = w_op[waiting - 1];
  if (op >= I_EQUAL && op <= I_GREATER_EQUAL) waiting = waiting - 1;
  flush();
  switch (op) {
  case I_EQUAL: out(sizeof("jump_not_equal t0 t1"), "jump_not_equal t0 t1"); break;
  case I_NOT_EQUAL: out(sizeof("jump_equal t0 t1"), "jump_equal t0 t1"); break;
  case I_LESS: out(sizeof("jump_less_equal t1 t0"), "jump_less_equal t1 t0"); break;
  case I_LESS_EQUAL: out(sizeof("jump_less t1 t0"), "jump_less t1 t0"); break;
  case I_GREATER: out(sizeof("jump_less_equal t0 t1"), "jump_less_equal t0 t1"); break;
  case I_GREATER_EQUAL: out(sizeof("jump_less t0 t1"), "jump_less t0 t1"); break;
  default: out(sizeof("jump_is t0 0"), "jump_is t0 0");
  }
  out_label(label);
  put_byte(10);
}

/* ------ Tokens */

int is_letter(int c)
{
  return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '_';
}

int is_digit(int c)
{
  return c >= '0' && c <= '9';
}

int find_name(int place, int count)    /* the same number for the same name */
{
  int hash, i, name, same;
  hash = 0;
  for (i = 0; i < count; i = i + 1) hash = (hash * 31 + source[place + i]) & (HASHES - 1);
  for (name = hash_name[hash]; name != 0; name = name_next[name]) {
    same = name_length[name] == count;
    for (i = 0; same && i < count; i = i + 1) same = source[name_place[name] + i] == source[place + i];
    if (same) return name;
  }
  names = names + 1;
  limit(names, NAMES);
  name_place[names] = place;
  name_length[names] = count;
  name_next[names] = hash_name[hash];
  hash_name[hash] = names;
  return names;
}

int character()                        /* in quotes, at is on it */
{
  int c;
  c = source[at];
  at = at + 1;
  if (c != '\\') return c;
  c = source[at];
  at = at + 1;
  if (c == 'n') return 10;
  if (c == 't') return 9;
  if (c == '0') return 0;
  return c;
}

void skip()                            /* blanks, comments and lines with # */
{
  int c;
  while (at < length) {
    c = source[at];
    if (c == 10) line = line + 1;
    if (c == '#') {
      while (source[at] != 10) at = at + 1;
    } else if (c == '/' && source[at + 1] == '*') {
      at = at + 2;
      while (source[at] != '*' || source[at + 1] != '/') {
        if (source[at] == 10) line = line + 1;
        at = at + 1;
        limit(at, length);
      }
      at = at + 2;
    } else if (c == ' ' || c == 10 || c == 9 || c == 13) {
      at = at + 1;
    } else {
      return;
    }
  }
}

void next()
{
  int c, first;
  skip();
  kind = K_END;
  value = 0;
  if (at >= length) return;
  c = source[at];
  first = at;
  if (is_letter(c)) {
    while (is_letter(source[at]) || is_digit(source[at])) at = at + 1;
    kind = K_NAME;
    value = find_name(first, at - first);
    return;
  }
  if (is_digit(c)) {
    kind = K_NUMBER;
    while (is_digit(source[at])) {
      value = value * 10 + source[at] - '0';
      at = at + 1;
    }
    return;
  }
  at = at + 1;
  if (c == '\'') {
    kind = K_NUMBER;
    value = character();
    at = at + 1;
    return;
  }
  if (c == '"') {
    kind = K_TEXT;
    value = text_bytes;
    while (source[at] != '"') {
      limit(text_bytes + 1, TEXTS);
      text[text_bytes] = character();
      text_bytes = text_bytes + 1;
    }
    at = at + 1;
    text[text_bytes] = 0;
    text_bytes = text_bytes + 1;
    text_length = text_bytes - value;
    return;
  }
  kind = c + 256;
  if (source[at] == '=' && (c == '=' || c == '!' || c == '<' || c == '>')
      || source[at] == c && (c == '&' || c == '|' || c == '<' || c == '>') || c == '-' && source[at] == '>') {
    kind = kind + 256 * source[at];
    at = at + 1;
  }
}

int is(int c)
{
  return kind == c + 256;
}

int is_two(int c, int d)
{
  return kind == c + 256 + 256 * d;
}

int is_word(int word)
{
  return kind == K_NAME && value == word;
}

int take(int c)                        /* 1 if this character stood here */
{
  if (kind != c + 256) return 0;
  next();
  return 1;
}

void expect(int c)
{
  if (take(c)) return;
  say(sizeof("missing: "), "missing: ");
  put_error_byte(c);
  put_error_byte(10);
  error(sizeof("syntax"), "syntax");
}

/* ------ Symbols and types */

int new_symbol(int name, int class, int type)
{
  symbols = symbols + 1;
  limit(symbols, SYMBOLS);
  s_name[symbols] = name;
  s_class[symbols] = class;
  s_type[symbols] = type;
  s_place[symbols] = 0;
  s_count[symbols] = 0;
  s_counted[symbols] = 0;
  s_next[symbols] = 0;
  s_before[symbols] = 0;
  if (class != C_FIELD) {
    s_before[symbols] = name_symbol[name];
    name_symbol[name] = symbols;
  }
  return symbols;
}

void leave_scope(int count)            /* the symbols behind this number are no longer known */
{
  int s;
  for (s = symbols; s > count; s = s - 1) if (s_class[s] == C_LOCAL) name_symbol[s_name[s]] = s_before[s];
}

int is_pointer(int type)
{
  return (type & 7) != 0;
}

int size_of(int type)
{
  if (is_pointer(type)) return 8;
  if (type == CHAR) return 1;
  if (type == INT) return 4;
  if (type == LONG) return 8;
  if (type >= STRUCT) return struct_size[(type - STRUCT) / 8];
  return 1;
}

int is_type()
{
  return kind == K_NAME && value >= W_STRUCT && value <= W_LONG;
}

int constant()                         /* number, name of a constant, sum and product of them */
{
  int n, s, minus;
  minus = take('-');
  n = 0;
  if (kind == K_NUMBER) {
    n = value;
  } else {
    if (kind != K_NAME) error(sizeof("constant expected"), "constant expected");
    s = name_symbol[value];
    if (s_class[s] != C_CONSTANT) error(sizeof("constant expected"), "constant expected");
    n = s_place[s];
  }
  next();
  if (minus) return 0 - n;
  return n;
}

int struct_named(int name)
{
  int s;
  s = name_symbol[name];
  if (s == 0 || s_class[s] != C_STRUCT) error(sizeof("unknown struct"), "unknown struct");
  return STRUCT + 8 * s_place[s];
}

int base_type()
{
  int word, type;
  if (!is_type()) error(sizeof("type expected"), "type expected");
  word = value;
  next();
  if (word == W_STRUCT) {
    type = struct_named(value);
    next();
  } else {
    type = (word - W_VOID) * 8;
  }
  return type;
}

int aligned(int n, int type)
{
  int size;
  size = size_of(type);
  if (size > 4) size = 8;
  return (n + size - 1) / size * size;
}

/* stars, name and length. The number of elements comes back in s_count of the new symbol */
int declarator(int base, int class)
{
  int s, type;
  type = base;
  while (take('*')) type = type + 1;
  if (kind != K_NAME || value <= W_LAST) error(sizeof("name expected"), "name expected");
  s = new_symbol(value, class, type);
  next();
  if (take('[')) {
    s_count[s] = constant();
    expect(']');
  }
  return s;
}

int total_size(int s)
{
  if (s_count[s] > 0) return s_count[s] * size_of(s_type[s]);
  return size_of(s_type[s]);
}

int field_named(int first, int name)
{
  int f;
  for (f = first; f != 0; f = s_next[f]) if (s_name[f] == name) return f;
  error(sizeof("unknown field"), "unknown field");
  return 0;
}

void struct_definition(int name)
{
  int s, type, f, last, size, number;
  number = structs;
  structs = structs + 1;
  limit(structs, STRUCTS);
  s = new_symbol(name, C_STRUCT, 0);
  s_place[s] = number;
  size = 0;
  last = 0;
  struct_field[number] = 0;
  while (!take('}')) {
    type = base_type();
    while (!take(';')) {
      f = declarator(type, C_FIELD);
      size = aligned(size, s_type[f]);
      s_place[f] = size;
      size = size + total_size(f);
      if (last == 0) struct_field[number] = f; else s_next[last] = f;
      last = f;
      if (is_word(W_COUNTED)) {
        next();
        expect('(');
        s_counted[f] = 1;
        s_delta[f] = s_place[field_named(struct_field[number], value)] - s_place[f];
        next();
        expect(')');
      }
      take(',');
    }
  }
  struct_size[number] = (size + 7) / 8 * 8;
  expect(';');
}

/* ------ Expressions */

void expression();
void assignment();
void unary();

void forget_bound()
{
  x_bound = 0;
  x_counted = 0;
}

void value_of_type(int type)
{
  x_place = 0;
  x_type = type;
  forget_bound();
}

void place_address(int r)
{
  if (x_base != r) instruction(I_COPY, r, x_base, 0);
  if (x_distance != 0) instruction(I_ADD_NUMBER, r, 0, x_distance);
}

void load(int r, int type, int base, int distance)
{
  int op;
  op = I_LOAD64;
  if (type == CHAR) op = I_LOAD8;
  if (type == INT) op = I_LOAD32;
  instruction(op, r, base, distance);
}

void value_in_t0()                     /* an array becomes the address of its first element, a struct its address */
{
  if (!x_place) return;
  x_place = 0;
  if (x_bound > 0) {
    place_address(0);
    x_type = x_type + 1;
  } else if (x_type >= STRUCT && !is_pointer(x_type)) {
    place_address(0);
  } else {
    load(0, x_type, x_base, x_distance);
  }
}

int new_check()
{
  if (checks > 0 && check_line[checks - 1] == line) return check_label[checks - 1];
  limit(checks, SYMBOLS);
  check_line[checks] = line;
  check_label[checks] = new_label();
  checks = checks + 1;
  return check_label[checks - 1];
}

void scale(int size)
{
  int shift;
  if (size == 1) return;
  shift = 1;
  while ((1 << shift) < size) shift = shift + 1;
  if ((1 << shift) == size) {
    instruction(I_SET, 1, 0, shift);
    instruction(I_LEFT, 0, 1, 0);
  } else {
    instruction(I_SET, 1, 0, size);
    instruction(I_MULTIPLY, 0, 1, 0);
  }
}

void load_bound(int r, int base, int distance, int bound, int delta)
{
  if (bound > 0) instruction(I_SET, r, 0, bound);
  else instruction(I_LOAD32, r, base, distance + delta);
}

void element()                         /* [index] behind an array or a pointer */
{
  int base, distance, bound, counted, delta, type, is_array, label;
  is_array = x_bound > 0 && x_place;
  if (!x_place) {
    x_base = 0;
    x_distance = 0;
  }
  if (checked && !is_array && !x_counted) error(sizeof("index on a pointer without length"), "index on a pointer without length");
  if (!is_array && !is_pointer(x_type)) error(sizeof("no array"), "no array");
  base = x_base;
  distance = x_distance;
  bound = x_bound;
  counted = x_place;
  delta = x_delta;
  type = x_type;
  if (base == 0) instruction(I_PUSH, 0, 0, 0);
  expression();
  value_in_t0();
  if (is_pointer(x_type)) error(sizeof("index"), "index");
  expect(']');
  if (base == 0) {
    instruction(I_POP, 3, 0, 0);
    base = 3;
  }
  if (checked) {
    load_bound(1, base, distance, bound, delta);
    label = new_check();
    flush();
    out(sizeof("jump_outside t0 t1"), "jump_outside t0 t1");
    out_label(label);
    put_byte(10);
  }
  if (!is_array) type = type - 1;
  scale(size_of(type));
  if (is_array) {
    instruction(I_ADD, 0, base, 0);
  } else {
    if (counted) load(1, LONG, base, distance); else instruction(I_COPY, 1, base, 0);
    instruction(I_ADD, 0, 1, 0);
    distance = 0;
  }
  x_place = 1;
  x_type = type;
  x_base = 0;
  x_distance = distance;
  forget_bound();
}

void use_field(int name)               /* the place is a struct */
{
  int f;
  if (x_type < STRUCT || is_pointer(x_type) || x_bound > 0) error(sizeof("no struct"), "no struct");
  f = field_named(struct_field[(x_type - STRUCT) / 8], name);
  if (!x_place) {
    x_place = 1;
    x_base = 0;
    x_distance = 0;
  }
  x_type = s_type[f];
  x_distance = x_distance + s_place[f];
  x_bound = s_count[f];
  x_counted = s_counted[f];
  x_delta = s_delta[f];
}

/* A dummy argument with a length n gets an array with at least n elements. n was pushed before */
void check_length(int behind)
{
  int label;
  if (x_bound == 0 && !x_counted) error(sizeof("the length of this argument is not known"), "the length of this argument is not known");
  load_bound(4, x_base, x_distance, x_bound, x_delta);
  instruction(I_ADD_NUMBER, 4, 0, 1);
  instruction(I_STACK, 5, 0, 0);
  instruction(I_LOAD64, 5, 5, behind);
  label = new_check();
  flush();
  out(sizeof("jump_outside t5 t4"), "jump_outside t5 t4");
  out_label(label);
  put_byte(10);
}

void call(int s)
{
  int count, argument, name, wanted;
  name = s_name[s];
  argument = s_next[s];
  wanted = s_count[s];
  count = 0;
  while (!take(')')) {
    assignment();
    if (count == wanted) error(sizeof("too many arguments"), "too many arguments");
    if (checked && s_counted[argument]) check_length(s_delta[argument] - 8);
    value_in_t0();
    if (is_pointer(s_type[argument]) != is_pointer(x_type)) error(sizeof("type of the argument"), "type of the argument");
    if (is_pointer(x_type) && s_type[argument] != x_type) error(sizeof("type of the argument"), "type of the argument");
    instruction(I_PUSH, 0, 0, 0);
    argument = s_next[argument];
    count = count + 1;
    if (!is(')')) expect(',');
  }
  if (count != wanted) error(sizeof("argument missing"), "argument missing");
  flush();
  out(sizeof("call"), "call");
  out_name(name);
  put_byte(10);
  if (count > 0) {
    out(sizeof("drop "), "drop ");
    out_hex(8 * count);
    put_byte(10);
  }
  value_of_type(s_type[s]);
}

void named(int s)
{
  if (s == 0) error(sizeof("unknown name"), "unknown name");
  if (s_class[s] == C_CONSTANT) {
    instruction(I_SET, 0, 0, s_place[s]);
    value_of_type(INT);
    return;
  }
  if (s_class[s] == C_FUNCTION) {
    expect('(');
    call(s);
    return;
  }
  x_place = 1;
  x_type = s_type[s];
  x_base = 7;
  if (s_class[s] == C_GLOBAL) x_base = 6;
  x_distance = s_place[s];
  x_bound = s_count[s];
  x_counted = s_counted[s];
  x_delta = s_delta[s];
}

void primary()
{
  int name, type;
  if (kind == K_NUMBER) {
    type = INT;
    if (value > 2147483647) type = LONG;
    instruction(I_SET, 0, 0, value);
    next();
    value_of_type(type);
  } else if (kind == K_TEXT) {
    text_first[texts] = value;
    text_size[texts] = text_length;
    instruction(I_ADDRESS, 0, 0, texts);
    texts = texts + 1;
    limit(texts, SYMBOLS);
    next();
    value_of_type(CHAR + 1);
    x_bound = text_length;             /* a value with a bound: may be an argument, not indexed */
  } else if (take('(')) {
    expression();
    expect(')');
  } else if (is_word(W_SIZEOF)) {
    next();
    expect('(');
    if (kind == K_TEXT) {
      instruction(I_SET, 0, 0, text_length);
      text_bytes = value;
      next();
    } else {
      instruction(I_SET, 0, 0, size_of(base_type()));
    }
    expect(')');
    value_of_type(INT);
  } else {
    if (kind != K_NAME) error(sizeof("expression expected"), "expression expected");
    name = value;
    next();
    named(name_symbol[name]);
  }
  while (is('[') || is('.') || is_two('-', '>')) {
    if (take('[')) {
      element();
    } else {
      if (!is('.')) {
        value_in_t0();
        if (!is_pointer(x_type)) error(sizeof("no pointer"), "no pointer");
        x_type = x_type - 1;
        x_place = 0;
      }
      next();
      use_field(value);
      next();
    }
  }
}

void unary()
{
  if (take('-')) {
    unary();
    value_in_t0();
    instruction(I_COPY, 1, 0, 0);
    instruction(I_SET, 0, 0, 0);
    instruction(I_SUBTRACT, 0, 1, 0);
    if (waiting > 3 && w_op[waiting - 4] == I_SET && w_a[waiting - 4] == 0) {     /* a negative number */
      w_n[waiting - 4] = 0 - w_n[waiting - 4];
      waiting = waiting - 3;
    }
    value_of_type(INT);
  } else if (take('!')) {
    unary();
    value_in_t0();
    instruction(I_SET, 1, 0, 0);
    instruction(I_EQUAL, 0, 1, 0);
    value_of_type(INT);
  } else if (take('&')) {
    unary();
    if (!x_place) error(sizeof("no variable"), "no variable");
    if (x_bound > 0) error(sizeof("address of an array"), "address of an array");
    place_address(0);
    value_of_type(x_type + 1);
  } else if (take('*')) {
    unary();
    value_in_t0();
    if (!is_pointer(x_type)) error(sizeof("no pointer"), "no pointer");
    value_of_type(x_type - 1);
    x_place = 1;
    x_base = 0;
    x_distance = 0;
  } else {
    primary();
  }
}

int binary_op()                        /* 16 * level + something, 0 if there is none here */
{
  if (is('*') || is('/') || is('%')) return 10;
  if (is('+') || is('-')) return 9;
  if (is_two('<', '<') || is_two('>', '>')) return 8;
  if (is('<') || is('>') || is_two('<', '=') || is_two('>', '=')) return 7;
  if (is_two('=', '=') || is_two('!', '=')) return 6;
  if (is('&')) return 5;
  if (is('^')) return 4;
  if (is('|')) return 3;
  if (is_two('&', '&')) return 2;
  if (is_two('|', '|')) return 1;
  return 0;
}

int op_of(int c)
{
  if (c == '*' + 256) return I_MULTIPLY;
  if (c == '/' + 256) return I_DIVIDE;
  if (c == '%' + 256) return I_REMAINDER;
  if (c == '+' + 256) return I_ADD;
  if (c == '-' + 256) return I_SUBTRACT;
  if (c == '&' + 256) return I_AND;
  if (c == '|' + 256) return I_OR;
  if (c == '^' + 256) return I_XOR;
  if (c == '<' + 256) return I_LESS;
  if (c == '>' + 256) return I_GREATER;
  if (c == '<' + 256 + 256 * '<') return I_LEFT;
  if (c == '>' + 256 + 256 * '>') return I_RIGHT;
  if (c == '<' + 256 + 256 * '=') return I_LESS_EQUAL;
  if (c == '>' + 256 + 256 * '=') return I_GREATER_EQUAL;
  if (c == '=' + 256 + 256 * '=') return I_EQUAL;
  return I_NOT_EQUAL;
}

void binary(int least);

void shortcut(int is_or, int level)    /* && and ||: the second one only if the first one does not decide */
{
  int behind, second;
  behind = new_label();
  second = new_label();
  next();
  if (is_or) {
    jump_if_zero(second);
    instruction(I_SET, 0, 0, 1);
    jump(behind);
    put_label(second);
    binary(level + 1);
    value_in_t0();
    instruction(I_SET, 1, 0, 0);
    instruction(I_NOT_EQUAL, 0, 1, 0);
  } else {
    jump_if_zero(second);
    binary(level + 1);
    value_in_t0();
    instruction(I_SET, 1, 0, 0);
    instruction(I_NOT_EQUAL, 0, 1, 0);
    jump(behind);
    put_label(second);
    instruction(I_SET, 0, 0, 0);
  }
  put_label(behind);
  value_of_type(INT);
}

void binary(int least)
{
  int level, c, op, type, right;
  unary();
  level = binary_op();
  while (level >= least && level > 0) {
    value_in_t0();
    if (level < 3) {
      shortcut(level == 1, level);
    } else {
      c = kind;
      type = x_type;
      next();
      instruction(I_PUSH, 0, 0, 0);
      binary(level + 1);
      value_in_t0();
      op = op_of(c);
      right = x_type;
      if (is_pointer(type) || is_pointer(x_type)) {
        if (op != I_EQUAL && op != I_NOT_EQUAL) {
          if (checked) error(sizeof("arithmetic with a pointer"), "arithmetic with a pointer");
          if (op != I_ADD && op != I_SUBTRACT || is_pointer(x_type)) error(sizeof("pointer"), "pointer");
          scale(size_of(type - 1));
        }
      }
      take_left();
      instruction(op, 0, 1, 0);
      if (level == 6 || level == 7 || !is_pointer(type) && type != LONG) type = INT;
      if (level != 6 && level != 7 && level != 8 && right == LONG && !is_pointer(type)) type = LONG;
      value_of_type(type);
    }
    level = binary_op();
  }
}

void assignment()
{
  int type, base, distance, op;
  binary(1);
  if (!is('=')) return;
  next();
  if (!x_place || x_bound > 0) error(sizeof("no variable on the left"), "no variable on the left");
  if (checked && is_pointer(x_type)) error(sizeof("assignment of a pointer"), "assignment of a pointer");
  type = x_type;
  base = x_base;
  distance = x_distance;
  if (type >= STRUCT && !is_pointer(type)) error(sizeof("assignment of a struct"), "assignment of a struct");
  if (base == 0) instruction(I_PUSH, 0, 0, 0);
  assignment();
  value_in_t0();
  if (is_pointer(type) && type != x_type) error(sizeof("wrong type"), "wrong type");
  if (base == 0) {
    instruction(I_POP, 1, 0, 0);
    base = 1;
  }
  op = I_STORE64;
  if (type == CHAR) op = I_STORE8;
  if (type == INT) op = I_STORE32;
  instruction(op, 0, base, distance);
  value_of_type(type);
}

void expression()
{
  assignment();
}

/* ------ Statements */

void statement();

void condition(int label)              /* jumps if it is false */
{
  expect('(');
  expression();
  value_in_t0();
  expect(')');
  jump_if_zero(label);
}

void if_statement()
{
  int behind, other;
  behind = new_label();
  condition(behind);
  statement();
  if (is_word(W_ELSE)) {
    next();
    other = behind;
    behind = new_label();
    jump(behind);
    put_label(other);
    statement();
  }
  put_label(behind);
}

void for_statement()                   /* the last part stands behind the first test and before the statement */
{
  int top, body, step, behind, old_break, old_continue;
  old_break = break_label;
  old_continue = continue_label;
  top = new_label();
  body = new_label();
  step = new_label();
  behind = new_label();
  expect('(');
  expression();
  expect(';');
  put_label(top);
  expression();
  value_in_t0();
  jump_if_zero(behind);
  jump(body);
  expect(';');
  put_label(step);
  expression();
  jump(top);
  expect(')');
  put_label(body);
  break_label = behind;
  continue_label = step;
  statement();
  jump(step);
  put_label(behind);
  break_label = old_break;
  continue_label = old_continue;
}

void while_statement()
{
  int top, behind, old_break, old_continue;
  old_break = break_label;
  old_continue = continue_label;
  top = new_label();
  behind = new_label();
  put_label(top);
  condition(behind);
  break_label = behind;
  continue_label = top;
  statement();
  jump(top);
  put_label(behind);
  break_label = old_break;
  continue_label = old_continue;
}

void switch_statement()                /* the value stands in the frame. Each case jumps over the comparison of the next one */
{
  int slot, next_case, body, behind, old_break, is_open;
  old_break = break_label;
  behind = new_label();
  break_label = behind;
  expect('(');
  expression();
  value_in_t0();
  expect(')');
  frame = frame + 8;
  slot = 0 - frame;
  instruction(I_STORE64, 0, 7, slot);
  expect('{');
  next_case = new_label();
  is_open = 0;
  while (!take('}')) {
    if (is_word(W_CASE) || is_word(W_DEFAULT)) {
      body = new_label();
      if (is_open) jump(body);
      put_label(next_case);
      next_case = new_label();
      if (is_word(W_CASE)) {
        next();
        instruction(I_LOAD64, 0, 7, slot);
        instruction(I_SET, 1, 0, constant());
        instruction(I_EQUAL, 0, 1, 0);
        jump_if_zero(next_case);
      } else {
        next();
      }
      expect(':');
      put_label(body);
      is_open = 1;
    } else {
      statement();
    }
  }
  put_label(next_case);
  put_label(behind);
  break_label = old_break;
}

void local_variables()
{
  int type, s;
  type = base_type();
  while (!take(';')) {
    s = declarator(type, C_LOCAL);
    frame = (frame + total_size(s) + 7) / 8 * 8;
    s_place[s] = 0 - frame;
    if (checked && is_pointer(s_type[s])) error(sizeof("local pointer"), "local pointer");
    take(',');
  }
}

void statement()
{
  int count, word;
  word = 0;
  if (kind == K_NAME) word = value;
  if (take('{')) {
    count = symbols;
    while (is_type()) local_variables();
    while (!take('}')) statement();
    leave_scope(count);
  } else if (take(';')) {
    return;
  } else if (word >= W_IF && word <= W_RETURN) {
    next();
    if (word == W_IF) if_statement();
    if (word == W_WHILE) while_statement();
    if (word == W_FOR) for_statement();
    if (word == W_SWITCH) switch_statement();
    if (word == W_BREAK) jump(break_label);
    if (word == W_CONTINUE) jump(continue_label);
    if (word == W_RETURN && !is(';')) {
      expression();
      value_in_t0();
      if (checked && is_pointer(x_type)) error(sizeof("a pointer as result"), "a pointer as result");
    }
    if (word == W_RETURN) jump(return_label);
    if (word >= W_BREAK) expect(';');
  } else {
    expression();
    expect(';');
  }
}

/* ------ Program */

void write_checks()
{
  int i;
  for (i = 0; i < checks; i = i + 1) {
    put_label(check_label[i]);
    instruction(I_SET, 3, 0, check_line[i]);
    flush();
    out(sizeof("call x_outside\n"), "call x_outside\n");
  }
  checks = 0;
}

void write_texts(int first)
{
  int i, j;
  for (i = first; i < texts; i = i + 1) {
    out(sizeof(":d"), ":d");
    out_hex(i);
    put_byte(10);
    for (j = 0; j < text_size[i]; j = j + 1) {
      out_digit((text[text_first[i] + j] >> 4) & 15);
      out_digit(text[text_first[i] + j] & 15);
      put_byte(' ');
    }
    put_byte(10);
  }
}

int arguments(int function)            /* returns their number. The last one stands at t7 + 16 */
{
  int count, last, s, type, name, n;
  count = 0;
  last = function;
  while (!take(')')) {
    type = base_type();
    if (is(')') && type == VOID) {
      next();
      return 0;
    }
    while (take('*')) type = type + 1;
    name = value;
    next();
    s = new_symbol(name, C_LOCAL, type);
    if (take('[')) {                   /* a[n], n stands before it */
      n = name_symbol[value];
      if (kind != K_NAME || n <= function || s_class[n] != C_LOCAL) error(sizeof("length of an argument"), "length of an argument");
      s_type[s] = type + 1;
      s_counted[s] = 1;
      s_delta[s] = 8 * (s - n);
      next();
      expect(']');
    }
    s_next[last] = s;
    last = s;
    count = count + 1;
    if (!is(')')) expect(',');
  }
  return count;
}

void function(int s, int name)
{
  int count, body, i, a, first_text;
  count = symbols;
  s_count[s] = arguments(s);
  if (take(';')) {
    leave_scope(count);
    return;
  }
  i = s_count[s];
  for (a = s_next[s]; a != 0; a = s_next[a]) {
    i = i - 1;
    s_place[a] = 16 + 8 * i;
  }
  frame = 0;
  first_text = texts;
  body = new_label();
  return_label = new_label();
  put_label(body);
  if (!is('{')) expect('{');
  statement();
  put_label(return_label);
  out(sizeof("stack_from t7\npop t7\nreturn\n:"), "stack_from t7\npop t7\nreturn\n:");
  out(sizeof("f_"), "f_");
  for (i = 0; i < name_length[name]; i = i + 1) put_byte(source[name_place[name] + i]);
  out(sizeof("\npush t7\nstack_to t7\nreserve "), "\npush t7\nstack_to t7\nreserve ");
  if (frame > 1000000) error(sizeof("too many bytes of local variables"), "too many bytes of local variables");
  out_hex(frame);
  put_byte(10);
  jump(body);
  flush();
  write_checks();
  write_texts(first_text);
  leave_scope(count);
}

void constants()                       /* enum { A, B = 5 }; */
{
  int next_value, s;
  next_value = 0;
  expect('{');
  while (!take('}')) {
    s = new_symbol(value, C_CONSTANT, INT);
    next();
    if (take('=')) next_value = constant();
    s_place[s] = next_value;
    next_value = next_value + 1;
    take(',');
  }
  expect(';');
}

void outside_functions()
{
  int type, s, name, stars;
  if (is_word(W_ENUM)) {
    next();
    constants();
    return;
  }
  if (is_word(W_STRUCT)) {
    next();
    name = value;
    next();
    if (take('{')) {
      struct_definition(name);
      return;
    }
    type = struct_named(name);
  } else {
    type = base_type();
  }
  stars = 0;
  while (take('*')) stars = stars + 1;
  name = value;
  next();
  if (take('(')) {
    s = name_symbol[name];
    if (s == 0) s = new_symbol(name, C_FUNCTION, type + stars);
    function(s, name);
    return;
  }
  while (1) {
    s = new_symbol(name, C_GLOBAL, type + stars);
    if (checked && stars > 0) error(sizeof("global pointer"), "global pointer");
    if (take('[')) {
      s_count[s] = constant();
      expect(']');
    }
    globals = aligned(globals, s_type[s]);
    s_place[s] = globals;
    globals = globals + total_size(s);
    if (take(';')) return;
    expect(',');
    stars = 0;
    while (take('*')) stars = stars + 1;
    name = value;
    next();
  }
}

void enter_words(int n, char s[n])     /* in the order of W_..., a blank behind each */
{
  int i, first, place;
  place = SOURCE - 200;
  first = place;
  for (i = 0; i < n - 1; i = i + 1) {
    source[place] = s[i];
    if (s[i] == ' ') {
      find_name(first, place - first);
      first = place + 1;
    }
    place = place + 1;
  }
}

int main()
{
  int c;
  c = get_byte();
  while (c >= 0) {
    limit(length, SOURCE - 300);
    source[length] = c;
    length = length + 1;
    c = get_byte();
  }
  source[length] = 10;
  line = 1;
  globals = 512;                       /* table of operations and memory of the runtime */
  enter_words(sizeof("enum struct void char int long if else while for switch case default break continue return sizeof COUNTED "),
              "enum struct void char int long if else while for switch case default break continue return sizeof COUNTED ");
  at = 0;
  if (source[0] == '#' && source[8] == 'c' && source[9] == 'h') checked = 1;
  out(sizeof("jump memory\n:start\ncall f_main\nset t0 0\nload64 t1 t6 0\nload64 t1 t1 20\ncall_address t1\n"),
      "jump memory\n:start\ncall f_main\nset t0 0\nload64 t1 t6 0\nload64 t1 t1 20\ncall_address t1\n");
  next();
  while (kind != K_END) outside_functions();
  flush();
  out(sizeof(":memory\ncopy t5 t0\nset t0 "), ":memory\ncopy t5 t0\nset t0 ");
  out_hex(globals);
  out(sizeof("\nload64 t1 t5 18\ncall_address t1\ncopy t6 t0\nstore64 t5 t6 0\njump start\n"),
      "\nload64 t1 t5 18\ncall_address t1\ncopy t6 t0\nstore64 t5 t6 0\njump start\n");
  return 0;
}

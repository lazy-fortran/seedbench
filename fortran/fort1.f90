! fort1: translates a subset of Fortran to A2, with the same features as the compilers of the other languages here. Written in this
! subset. F1 of FortOS translates more.
!
! In the subset: one program with constants, types, variables and internal procedures. Integers of 32 bits, characters, logicals, texts
! as arguments, arrays, records, if, do, select case. Without: allocate, pointers, modules, sections, names of several units. Words of
! the language are not names. An array of unknown length exists only as an argument, a single value is always intent(in). Checked while
! the program runs: every index and every division.
!
! The translated program: t6 = variables of the program, t7 = frame, values in t0, right side of an operator in t1. An array or text as
! an argument is a pair: address in t0, length in t2. Arguments are pushed from left to right, 8 bytes each, a pair as address and length.
program fort1
  implicit none
  integer, external :: get_byte
  external :: put_byte, put_error_byte, stop_program

  integer, parameter :: MAX_SOURCE = 1000000, MAX_NAMES = 20000, MAX_SYMBOLS = 20000, MAX_HASHES = 16384, MAX_TEXTS = 100000
  integer, parameter :: WINDOW = 6

  ! Tokens. A character c is c + 256, two characters c and d are c + 256 + 256 * d
  integer, parameter :: AT_END = 0, A_NUMBER = 1, A_TEXT = 2, A_NAME = 3, A_LINE_END = 4
  ! Classes of symbols
  integer, parameter :: A_GLOBAL = 1, A_LOCAL = 2, A_PROCEDURE = 3, A_CONSTANT = 4, A_TYPE = 5, A_FIELD = 6
  ! Types, and kinds of types
  integer, parameter :: NO_TYPE = 0, T_INTEGER = 1, T_CHARACTER = 2, T_LOGICAL = 3, T_ARRAY = 4, T_OPEN = 5
  integer, parameter :: T_RECORD = 6, T_TEXT = 7

  ! Words in the order in which they are entered
  integer, parameter :: W_PROGRAM = 1, W_IMPLICIT = 2, W_NONE = 3, W_EXTERNAL = 4, W_PARAMETER = 5, W_TYPE = 6, W_INTENT = 7
  integer, parameter :: W_IN = 8, W_INOUT = 9, W_OUT = 10, W_CONTAINS = 11, W_SUBROUTINE = 12, W_FUNCTION = 13, W_RECURSIVE = 14
  integer, parameter :: W_RESULT = 15, W_END = 16, W_IF = 17, W_THEN = 18, W_ELSE = 19, W_DO = 20, W_WHILE = 21, W_SELECT = 22
  integer, parameter :: W_CASE = 23, W_DEFAULT = 24, W_EXIT = 25, W_RETURN = 26, W_CALL = 27, W_INTEGER = 28, W_CHARACTER = 29
  integer, parameter :: W_LOGICAL = 30, W_LEN = 31, W_SIZE = 32, W_MOD = 33, W_IACHAR = 34, W_ACHAR = 35, W_LAST = 35
  integer, parameter :: W_AND = 36, W_OR = 37, W_NOT = 38, W_NEQV = 39, W_TRUE = 40, W_FALSE = 41

  ! Instructions of A2
  integer, parameter :: I_SET = 1, I_COPY = 2, I_ADD = 3, I_SUBTRACT = 4, I_MULTIPLY = 5, I_DIVIDE = 6, I_REMAINDER = 7
  integer, parameter :: I_EQUAL = 8, I_NOT_EQUAL = 9, I_LESS = 10, I_LESS_EQUAL = 11, I_GREATER = 12, I_GREATER_EQUAL = 13
  integer, parameter :: I_ADD_NUMBER = 14, I_LOAD8 = 15, I_LOAD32 = 16, I_LOAD64 = 17, I_STORE8 = 18, I_STORE32 = 19, I_STORE64 = 20
  integer, parameter :: I_PUSH = 21, I_POP = 22, I_ADDRESS = 23

  character :: source(MAX_SOURCE)
  integer :: length = 0, at = 1, line = 1, byte = 0, word_place = 0
  integer :: name_place(MAX_NAMES), name_length(MAX_NAMES), name_next(MAX_NAMES), name_symbol(MAX_NAMES) = 0
  integer :: hash_name(MAX_HASHES) = 0, names = 0

  integer :: symbols = 0, s_name(MAX_SYMBOLS), s_class(MAX_SYMBOLS), s_type(MAX_SYMBOLS), s_place(MAX_SYMBOLS)
  integer :: s_next(MAX_SYMBOLS), s_before(MAX_SYMBOLS), s_body(MAX_SYMBOLS), s_line(MAX_SYMBOLS)
  logical :: s_fixed(MAX_SYMBOLS)                   ! an argument or variable of a loop, not to be changed

  integer :: types = 0, t_kind(MAX_SYMBOLS), t_element(MAX_SYMBOLS), t_low(MAX_SYMBOLS), t_count(MAX_SYMBOLS), t_size(MAX_SYMBOLS)
  integer :: t_field(MAX_SYMBOLS)

  integer :: kind = 0, value = 0, text_length = 0   ! present token
  character :: text(MAX_TEXTS)
  integer :: texts = 0, texts_written = 0, text_bytes = 0, text_first(MAX_SYMBOLS), text_size(MAX_SYMBOLS)

  logical :: x_place = .false., x_fixed = .false.   ! expression: a place, or a value in t0
  integer :: x_type = 0, x_base = 0, x_distance = 0

  integer :: globals = 512                          ! behind the table of operations and the memory of the runtime
  integer :: frame = 0, labels = 0, return_label = 0, exit_label = 0, waiting = 0
  integer :: op_of(WINDOW), a_of(WINDOW), b_of(WINDOW), n_of(WINDOW)
  integer :: checks = 0, check_line(MAX_SYMBOLS), check_label(MAX_SYMBOLS)

  byte = get_byte()
  do while (byte >= 0)
    call limit(length, MAX_SOURCE - 600)
    length = length + 1
    source(length) = achar(byte)
    byte = get_byte()
  end do
  source(length + 1) = achar(10)
  call enter_words()
  call new_type(T_INTEGER, 0, 0, 0, 4)
  call new_type(T_CHARACTER, 0, 0, 0, 1)
  call new_type(T_LOGICAL, 0, 0, 0, 1)
  call new_type(T_OPEN, T_CHARACTER, 1, 0, 16)      ! number 4: text of unknown length
  t_kind(types) = T_TEXT
  call next_token()
  call translate_program()

contains

  subroutine say(s)
    character(len=*), intent(in) :: s
    integer :: i

    do i = 1, len(s)
      call put_error_byte(iachar(s(i:i)))
    end do
  end subroutine say

  recursive subroutine say_number(n)
    integer, intent(in) :: n

    if (n > 9) call say_number(n / 10)
    call put_error_byte(48 + mod(n, 10))
  end subroutine say_number

  subroutine fail(s)
    character(len=*), intent(in) :: s
    integer :: i

    call say('line ')
    call say_number(line)
    call say(': ')
    call say(s)
    call say(', near: ')
    i = at
    do while (iachar(source(i)) /= 10)
      call put_error_byte(iachar(source(i)))
      i = i + 1
    end do
    call put_error_byte(10)
    call stop_program(1)
  end subroutine fail

  subroutine limit(n, most)
    integer, intent(in) :: n, most

    if (n >= most) call fail('program too large')
  end subroutine limit

  ! ------ Output

  subroutine out_text(s)
    character(len=*), intent(in) :: s
    integer :: i

    do i = 1, len(s)
      call put_byte(iachar(s(i:i)))
    end do
  end subroutine out_text

  subroutine out_line(s)
    character(len=*), intent(in) :: s

    call out_text(s)
    call put_byte(10)
  end subroutine out_line

  subroutine out_digit(d)
    integer, intent(in) :: d

    if (d > 9) then
      call put_byte(87 + d)
    else
      call put_byte(48 + d)
    end if
  end subroutine out_digit

  recursive subroutine out_hex(n)                   ! not negative
    integer, intent(in) :: n

    if (n > 15) call out_hex(n / 16)
    call out_digit(mod(n, 16))
  end subroutine out_hex

  subroutine out_signed(n, wide)                    ! as 32 or 64 bits
    integer, intent(in) :: n
    logical, intent(in) :: wide
    integer :: rest, part

    if (n >= 0) then
      call out_hex(n)
      return
    end if
    if (wide) call out_text('ffffffff')
    rest = -(n + 1)
    part = 268435456
    do while (part > 0)
      call out_digit(15 - rest / part)
      rest = mod(rest, part)
      part = part / 16
    end do
  end subroutine out_signed

  subroutine out_register(r)
    integer, intent(in) :: r

    call out_text(' t')
    call put_byte(48 + r)
  end subroutine out_register

  subroutine out_label(n)
    integer, intent(in) :: n

    call out_text(' l')
    call out_hex(n)
  end subroutine out_label

  subroutine out_name(name)
    integer, intent(in) :: name
    integer :: i

    call out_text('f_')
    do i = 0, name_length(name) - 1
      call put_byte(iachar(source(name_place(name) + i)))
    end do
  end subroutine out_name

  subroutine out_op(op)
    integer, intent(in) :: op

    select case (op)
    case (I_SET)
      call out_text('set')
    case (I_COPY)
      call out_text('copy')
    case (I_ADD)
      call out_text('add')
    case (I_SUBTRACT)
      call out_text('subtract')
    case (I_MULTIPLY)
      call out_text('multiply')
    case (I_DIVIDE)
      call out_text('divide')
    case (I_REMAINDER)
      call out_text('remainder')
    case (I_ADD_NUMBER)
      call out_text('add_number')
    case (I_LOAD8)
      call out_text('load8')
    case (I_LOAD32)
      call out_text('load32')
    case (I_LOAD64)
      call out_text('load64')
    case (I_STORE8)
      call out_text('store8')
    case (I_STORE32)
      call out_text('store32')
    case (I_STORE64)
      call out_text('store64')
    case (I_PUSH)
      call out_text('push')
    case (I_POP)
      call out_text('pop')
    case default
      call out_text('address')
    end select
  end subroutine out_op

  subroutine out_comparison(op)
    integer, intent(in) :: op

    select case (op)
    case (I_EQUAL, I_NOT_EQUAL)
      call out_line('equal t0 t1')
    case (I_LESS, I_GREATER_EQUAL)
      call out_line('less t0 t1')
    case default
      call out_line('less t1 t0')
      call out_line('copy t0 t1')
    end select
    if (op == I_NOT_EQUAL .or. op == I_LESS_EQUAL .or. op == I_GREATER_EQUAL) then
      call out_line('set t1 1')
      call out_line('xor t0 t1')
    end if
  end subroutine out_comparison

  subroutine out_instruction(i)
    integer, intent(in) :: i
    integer :: op

    op = op_of(i)
    if (op >= I_EQUAL .and. op <= I_GREATER_EQUAL) then
      call out_comparison(op)
      return
    end if
    call out_op(op)
    call out_register(a_of(i))
    if (op >= I_COPY .and. op <= I_REMAINDER .or. op >= I_LOAD8 .and. op <= I_STORE64) call out_register(b_of(i))
    if (op == I_ADDRESS) then
      call out_text(' d')
      call out_hex(n_of(i))
    end if
    if (op == I_SET .or. op >= I_ADD_NUMBER .and. op <= I_STORE64) then
      call put_byte(32)
      call out_signed(n_of(i), op == I_SET)
    end if
    call put_byte(10)
  end subroutine out_instruction

  subroutine flush_window()
    integer :: i

    do i = 1, waiting
      call out_instruction(i)
    end do
    waiting = 0
  end subroutine flush_window

  subroutine move_waiting(from, to)
    integer, intent(in) :: from, to

    op_of(to) = op_of(from)
    a_of(to) = a_of(from)
    b_of(to) = b_of(from)
    n_of(to) = n_of(from)
  end subroutine move_waiting

  function last_sets(r) result(yes)                 ! the last instruction puts a constant into register r
    integer, intent(in) :: r
    logical :: yes

    yes = .false.
    if (waiting > 0) yes = op_of(waiting) == I_SET .and. a_of(waiting) == r
  end function last_sets

  subroutine instruction(op, a, b, n)
    integer, intent(in) :: op, a, b, n
    integer :: i

    if (a == 0 .and. b == 1 .and. (op == I_ADD .or. op == I_SUBTRACT)) then
      if (last_sets(1)) then                        ! a constant on the right
        op_of(waiting) = I_ADD_NUMBER
        a_of(waiting) = 0
        if (op == I_SUBTRACT) n_of(waiting) = -n_of(waiting)
        return
      end if
    end if
    if (waiting == WINDOW) then
      call out_instruction(1)
      waiting = WINDOW - 1
      do i = 1, waiting
        call move_waiting(i + 1, i)
      end do
    end if
    waiting = waiting + 1
    op_of(waiting) = op
    a_of(waiting) = a
    b_of(waiting) = b
    n_of(waiting) = n
  end subroutine instruction

  ! A value was pushed, another one computed in t0: first to t0, second to t1. No push if the second one is simple
  subroutine take_left()
    integer :: op

    if (waiting > 1) then
      op = op_of(waiting)
      if (op_of(waiting - 1) == I_PUSH .and. a_of(waiting - 1) == 0 .and. a_of(waiting) == 0 &
        .and. (op == I_SET .or. op >= I_LOAD8 .and. op <= I_LOAD64 .and. b_of(waiting) >= 6)) then
        call move_waiting(waiting, waiting - 1)
        waiting = waiting - 1
        a_of(waiting) = 1
        return
      end if
    end if
    call instruction(I_COPY, 1, 0, 0)
    call instruction(I_POP, 0, 0, 0)
  end subroutine take_left

  function new_label() result(label)
    integer :: label

    labels = labels + 1
    label = labels
  end function new_label

  subroutine put_label(label)
    integer, intent(in) :: label

    call flush_window()
    call out_text(':l')
    call out_hex(label)
    call put_byte(10)
  end subroutine put_label

  subroutine line_with_label(s, label)
    character(len=*), intent(in) :: s
    integer, intent(in) :: label

    call flush_window()
    call out_text(s)
    call out_label(label)
    call put_byte(10)
  end subroutine line_with_label

  subroutine jump(label)
    integer, intent(in) :: label

    call line_with_label('jump', label)
  end subroutine jump

  subroutine jump_if_false(label)
    integer, intent(in) :: label
    integer :: op

    op = 0
    if (waiting > 0) op = op_of(waiting)
    if (op >= I_EQUAL .and. op <= I_GREATER_EQUAL) waiting = waiting - 1
    select case (op)
    case (I_EQUAL)
      call line_with_label('jump_not_equal t0 t1', label)
    case (I_NOT_EQUAL)
      call line_with_label('jump_equal t0 t1', label)
    case (I_LESS)
      call line_with_label('jump_less_equal t1 t0', label)
    case (I_LESS_EQUAL)
      call line_with_label('jump_less t1 t0', label)
    case (I_GREATER)
      call line_with_label('jump_less_equal t0 t1', label)
    case (I_GREATER_EQUAL)
      call line_with_label('jump_less t0 t1', label)
    case default
      call line_with_label('jump_is t0 0', label)
    end select
  end subroutine jump_if_false

  ! ------ Tokens

  function lower(c) result(r)
    character, intent(in) :: c
    character :: r

    r = c
    if (c >= 'A' .and. c <= 'Z') r = achar(iachar(c) + 32)
  end function lower

  function is_digit(c) result(yes)
    character, intent(in) :: c
    logical :: yes

    yes = c >= '0' .and. c <= '9'
  end function is_digit

  function is_letter(c) result(yes)
    character, intent(in) :: c
    logical :: yes

    yes = c >= 'a' .and. c <= 'z' .or. c >= 'A' .and. c <= 'Z' .or. c == '_'
  end function is_letter

  function same(a, b, count) result(yes)
    integer, intent(in) :: a, b, count
    logical :: yes
    integer :: i

    yes = .true.
    do i = 0, count - 1
      if (lower(source(a + i)) /= lower(source(b + i))) yes = .false.
    end do
  end function same

  ! The same number for the same name, in capital or small letters
  function find_name(place, count) result(name)
    integer, intent(in) :: place, count
    integer :: name, hash, i

    hash = 0
    do i = 0, count - 1
      hash = mod(hash * 31 + iachar(lower(source(place + i))), MAX_HASHES)
    end do
    name = hash_name(hash + 1)
    do while (name /= 0)
      if (name_length(name) == count) then
        if (same(name_place(name), place, count)) return
      end if
      name = name_next(name)
    end do
    names = names + 1
    call limit(names, MAX_NAMES)
    name = names
    do i = 0, count - 1
      source(place + i) = lower(source(place + i))
    end do
    name_place(name) = place
    name_length(name) = count
    name_next(name) = hash_name(hash + 1)
    hash_name(hash + 1) = name
  end function find_name

  subroutine skip()                                 ! blanks and comments, line ends only behind a line end or &
    logical :: more
    character :: c

    more = kind == AT_END .or. kind == A_LINE_END
    do while (at <= length)
      c = source(at)
      if (c == '!') then
        do while (iachar(source(at)) /= 10)
          at = at + 1
        end do
      else if (c == '&') then
        more = .true.
        at = at + 1
      else if (iachar(c) == 10) then
        if (.not. more) return
        line = line + 1
        at = at + 1
      else if (iachar(c) <= 32) then
        at = at + 1
      else
        return
      end if
    end do
  end subroutine skip

  subroutine read_text(quote)                       ! the quote twice is one character
    character, intent(in) :: quote

    kind = A_TEXT
    value = text_bytes + 1
    do
      at = at + 1
      if (iachar(source(at)) == 10) call fail('text without end')
      if (source(at) == quote) then
        at = at + 1
        if (source(at) /= quote) exit
      end if
      text_bytes = text_bytes + 1
      call limit(text_bytes, MAX_TEXTS)
      text(text_bytes) = source(at)
    end do
    text_length = text_bytes - value + 1
  end subroutine read_text

  function is_pair(c, d) result(yes)                ! two characters that are one token
    character, intent(in) :: c, d
    logical :: yes

    yes = d == '=' .and. (c == '=' .or. c == '/' .or. c == '<' .or. c == '>') .or. c == ':' .and. d == ':'
  end function is_pair

  subroutine next_token()
    character :: c
    integer :: first

    if (kind == A_LINE_END) line = line + 1
    call skip()
    kind = AT_END
    value = 0
    if (at > length) return
    c = source(at)
    first = at
    if (c == '.') at = at + 1                       ! .and.
    if (is_letter(source(at))) then
      do while (is_letter(source(at)) .or. is_digit(source(at)))
        at = at + 1
      end do
      if (c == '.') at = at + 1
      kind = A_NAME
      value = find_name(first, at - first)
      return
    end if
    if (is_digit(c)) then
      kind = A_NUMBER
      do while (is_digit(source(at)))
        value = value * 10 + iachar(source(at)) - 48
        at = at + 1
      end do
    else if (c == '''' .or. c == '"') then
      call read_text(c)
    else
      at = first + 1
      kind = iachar(c) + 256
      if (is_pair(c, source(at))) then
        kind = kind + 256 * iachar(source(at))
        at = at + 1
      end if
      if (iachar(c) == 10) kind = A_LINE_END
    end if
  end subroutine next_token

  function is_char(c) result(yes)
    character, intent(in) :: c
    logical :: yes

    yes = kind == iachar(c) + 256
  end function is_char

  function is_two(c, d) result(yes)
    character, intent(in) :: c, d
    logical :: yes

    yes = kind == iachar(c) + 256 + 256 * iachar(d)
  end function is_two

  function is_word(word) result(yes)
    integer, intent(in) :: word
    logical :: yes

    yes = kind == A_NAME .and. value == word
  end function is_word

  function take_char(c) result(yes)                 ! goes on if it stands here
    character, intent(in) :: c
    logical :: yes

    yes = is_char(c)
    if (yes) call next_token()
  end function take_char

  function take_word(word) result(yes)
    integer, intent(in) :: word
    logical :: yes

    yes = is_word(word)
    if (yes) call next_token()
  end function take_word

  subroutine expect(c)
    character, intent(in) :: c

    if (.not. is_char(c)) then
      call say('missing: ')
      call put_error_byte(iachar(c))
      call put_error_byte(10)
      call fail('syntax')
    end if
    call next_token()
  end subroutine expect

  subroutine expect_word(word)
    integer, intent(in) :: word
    integer :: i

    if (.not. is_word(word)) then
      call say('missing: ')
      do i = 0, name_length(word) - 1
        call put_error_byte(iachar(source(name_place(word) + i)))
      end do
      call put_error_byte(10)
      call fail('syntax')
    end if
    call next_token()
  end subroutine expect_word

  subroutine end_of_line()
    if (kind /= A_LINE_END .and. kind /= AT_END) call fail('end of the line expected')
    call next_token()
  end subroutine end_of_line

  subroutine skip_line()
    do while (kind /= A_LINE_END .and. kind /= AT_END)
      call next_token()
    end do
    call next_token()
  end subroutine skip_line

  function new_name() result(name)
    integer :: name

    name = value
    if (kind /= A_NAME .or. name <= W_FALSE) call fail('name expected')
    call next_token()
  end function new_name

  subroutine go_to(place, new_line)
    integer, intent(in) :: place, new_line

    at = place
    line = new_line
    kind = AT_END
    call next_token()
  end subroutine go_to

  ! ------ Symbols and types

  subroutine new_symbol(name, class, tp)
    integer, intent(in) :: name, class, tp

    symbols = symbols + 1
    call limit(symbols, MAX_SYMBOLS)
    s_name(symbols) = name
    s_class(symbols) = class
    s_type(symbols) = tp
    s_place(symbols) = 0
    s_next(symbols) = 0
    s_before(symbols) = 0
    s_fixed(symbols) = .false.
    if (class /= A_FIELD .and. name /= 0) then
      s_before(symbols) = name_symbol(name)
      name_symbol(name) = symbols
    end if
  end subroutine new_symbol

  subroutine leave_scope(count)                     ! the symbols behind this number are no longer known
    integer, intent(in) :: count
    integer :: s

    s = symbols
    do while (s > count)
      if (s_class(s) /= A_FIELD .and. s_name(s) /= 0) name_symbol(s_name(s)) = s_before(s)
      s = s - 1
    end do
  end subroutine leave_scope

  subroutine new_type(new_kind, element, low, count, bytes)
    integer, intent(in) :: new_kind, element, low, count, bytes

    types = types + 1
    call limit(types, MAX_SYMBOLS)
    t_kind(types) = new_kind
    t_element(types) = element
    t_low(types) = low
    t_count(types) = count
    t_size(types) = bytes
    t_field(types) = 0
  end subroutine new_type

  function aligned(n, tp) result(r)
    integer, intent(in) :: n, tp
    integer :: r, bytes

    bytes = t_size(tp)
    if (bytes > 4) bytes = 8
    r = (n + bytes - 1) / bytes * bytes
  end function aligned

  function rounded(n) result(r)
    integer, intent(in) :: n
    integer :: r

    r = (n + 7) / 8 * 8
  end function rounded

  recursive function simple_constant() result(n)
    integer :: n, s

    if (take_char('-')) then
      n = -simple_constant()
      return
    end if
    n = value
    if (kind == A_NAME) then
      s = name_symbol(value)
      if (s == 0) call fail('constant expected')
      if (s_class(s) /= A_CONSTANT) call fail('constant expected')
      n = s_place(s)
    else if (kind == A_TEXT .and. text_length == 1) then
      n = iachar(text(value))
    else if (kind /= A_NUMBER) then
      call fail('constant expected')
    end if
    call next_token()
  end function simple_constant

  function constant_value() result(n)               ! at most one operator, enough for the length of an array
    integer :: n

    n = simple_constant()
    if (take_char('*')) then
      n = n * simple_constant()
    else if (take_char('+')) then
      n = n + simple_constant()
    else if (take_char('-')) then
      n = n - simple_constant()
    end if
  end function constant_value

  function type_name() result(tp)                 ! integer, logical, character, character(len=*), type(name)
    integer :: tp, word, s

    word = value
    call next_token()
    select case (word)
    case (W_INTEGER)
      tp = T_INTEGER
    case (W_LOGICAL)
      tp = T_LOGICAL
    case (W_CHARACTER)
      tp = T_CHARACTER
      if (take_char('(')) then
        call expect_word(W_LEN)
        call expect('=')
        call expect('*')
        call expect(')')
        tp = 4
      end if
    case default
      call expect('(')
      s = name_symbol(new_name())
      if (s == 0) call fail('unknown type')
      if (s_class(s) /= A_TYPE) call fail('unknown type')
      tp = s_type(s)
      call expect(')')
    end select
  end function type_name

  function is_scalar(tp) result(yes)
    integer, intent(in) :: tp
    logical :: yes

    yes = tp >= T_INTEGER .and. tp <= T_LOGICAL
  end function is_scalar

  function is_declaration() result(yes)
    logical :: yes

    yes = is_word(W_INTEGER) .or. is_word(W_CHARACTER) .or. is_word(W_LOGICAL) .or. is_word(W_TYPE)
  end function is_declaration

  function with_bounds(tp) result(r)              ! (n), (low:high), (:) or nothing behind a name
    integer, intent(in) :: tp
    integer :: r, low, high

    r = tp
    if (.not. take_char('(')) return
    if (tp == 4) call fail('no arrays of texts')
    if (take_char(':')) then
      call new_type(T_OPEN, tp, 1, 0, 16)
    else
      low = 1
      high = constant_value()
      if (take_char(':')) then
        low = high
        high = constant_value()
      end if
      if (high < low) call fail('array without elements')
      call new_type(T_ARRAY, tp, low, high - low + 1, (high - low + 1) * t_size(tp))
    end if
    r = types
    call expect(')')
  end function with_bounds

  subroutine type_definition()                      ! type :: name, components, end type name
    integer :: tp, bytes, last, base, name

    call next_token()
    if (.not. is_two(':', ':')) call fail(':: expected')
    call next_token()
    name = new_name()
    call end_of_line()
    call new_type(T_RECORD, 0, 0, 0, 0)
    tp = types
    bytes = 0
    last = 0
    do while (.not. is_word(W_END))
      if (.not. is_declaration()) call fail('component expected')
      base = type_name()
      if (.not. is_two(':', ':')) call fail(':: expected')
      do
        call next_token()
        call new_symbol(new_name(), A_FIELD, 0)
        s_type(symbols) = with_bounds(base)
        if (t_size(s_type(symbols)) == 16 .and. t_count(s_type(symbols)) == 0) call fail('only an argument has unknown length')
        bytes = aligned(bytes, s_type(symbols))
        s_place(symbols) = bytes
        bytes = bytes + t_size(s_type(symbols))
        if (last == 0) then
          t_field(tp) = symbols
        else
          s_next(last) = symbols
        end if
        last = symbols
        if (.not. is_char(',')) exit
      end do
      call end_of_line()
    end do
    call next_token()
    call expect_word(W_TYPE)
    if (new_name() /= name) call fail('the name of the type is expected')
    call end_of_line()
    t_size(tp) = rounded(bytes)
    call new_symbol(name, A_TYPE, tp)
  end subroutine type_definition

  ! ------ Expressions

  subroutine value_of(tp)
    integer, intent(in) :: tp

    x_place = .false.
    x_type = tp
  end subroutine value_of

  subroutine load(tp, base, distance)
    integer, intent(in) :: tp, base, distance

    if (tp == T_INTEGER) then
      call instruction(I_LOAD32, 0, base, distance)
    else
      call instruction(I_LOAD8, 0, base, distance)
    end if
  end subroutine load

  subroutine store(tp, base, distance)
    integer, intent(in) :: tp, base, distance

    if (tp == T_INTEGER) then
      call instruction(I_STORE32, 0, base, distance)
    else
      call instruction(I_STORE8, 0, base, distance)
    end if
  end subroutine store

  subroutine to_value()                             ! an array becomes a pair
    if (.not. x_place) return
    x_place = .false.
    if (is_scalar(x_type)) then
      call load(x_type, x_base, x_distance)
      return
    end if
    select case (t_kind(x_type))
    case (T_OPEN, T_TEXT)
      call instruction(I_LOAD64, 2, x_base, x_distance)
      call instruction(I_LOAD64, 0, x_base, x_distance + 8)
    case (T_ARRAY)
      if (x_base /= 0) call instruction(I_COPY, 0, x_base, 0)
      call instruction(I_ADD_NUMBER, 0, 0, x_distance)
      call instruction(I_SET, 2, 0, t_count(x_type))
    case default
      call fail('a record has no value here')
    end select
  end subroutine to_value

  function new_check() result(label)
    integer :: label

    if (checks > 0) then
      label = check_label(checks)
      if (check_line(checks) == line) return
    end if
    checks = checks + 1
    call limit(checks, MAX_SYMBOLS)
    label = new_label()
    check_line(checks) = line
    check_label(checks) = label
  end function new_check

  subroutine expect_type(tp)
    integer, intent(in) :: tp

    call to_value()
    if (x_type /= tp) call fail('wrong type')
  end subroutine expect_type

  subroutine same_end(first)                        ! i:i) behind a text, both parts must be the same
    integer, intent(in) :: first
    integer :: count

    count = at - 1 - first
    if (.not. is_char(':')) call fail('of a text only one character: i:i')
    if (.not. same(first, at, count)) call fail('of a text only one character: i:i')
    at = at + count
    call next_token()
  end subroutine same_end

  recursive subroutine element()                    ! behind the parenthesis after an array
    integer :: base, distance, tp, of_type, first
    logical :: fixed

    base = x_base
    distance = x_distance
    tp = x_type
    fixed = x_fixed
    of_type = t_element(tp)
    if (base == 0) call instruction(I_PUSH, 0, 0, 0)
    first = at
    call next_token()
    call expression()
    call expect_type(T_INTEGER)
    if (t_kind(tp) == T_TEXT) call same_end(first)
    call expect(')')
    x_place = .true.
    x_type = of_type
    x_fixed = fixed
    if (last_sets(0) .and. t_kind(tp) == T_ARRAY .and. base > 0) then
      if (n_of(waiting) < t_low(tp) .or. n_of(waiting) >= t_low(tp) + t_count(tp)) call fail('index outside the array')
      x_distance = distance + (n_of(waiting) - t_low(tp)) * t_size(of_type)
      x_base = base
      waiting = waiting - 1
      return
    end if
    if (t_low(tp) /= 0) call instruction(I_ADD_NUMBER, 0, 0, -t_low(tp))
    if (base == 0) then
      call instruction(I_POP, 3, 0, 0)
      base = 3
    end if
    if (t_kind(tp) == T_ARRAY) then
      call instruction(I_SET, 1, 0, t_count(tp))
    else
      call instruction(I_LOAD64, 1, base, distance)
    end if
    call line_with_label('jump_outside t0 t1', new_check())
    if (t_size(of_type) > 1) then
      call instruction(I_SET, 1, 0, t_size(of_type))
      call instruction(I_MULTIPLY, 0, 1, 0)
    end if
    if (t_kind(tp) == T_ARRAY) then
      call instruction(I_ADD, 0, base, 0)
    else
      call instruction(I_LOAD64, 1, base, distance + 8)
      call instruction(I_ADD, 0, 1, 0)
      distance = 0
    end if
    x_base = 0
    x_distance = distance
  end subroutine element

  subroutine field()
    integer :: f

    if (t_kind(x_type) /= T_RECORD) call fail('no record')
    f = t_field(x_type)
    do while (f /= 0)
      if (s_name(f) == value) exit
      f = s_next(f)
    end do
    if (f == 0) call fail('unknown component')
    call next_token()
    x_type = s_type(f)
    x_distance = x_distance + s_place(f)
  end subroutine field

  subroutine push_text()                            ! the text of the present token as a pair
    texts = texts + 1
    call limit(texts, MAX_SYMBOLS)
    text_first(texts) = value
    text_size(texts) = text_length
    call instruction(I_ADDRESS, 0, 0, texts)
    call instruction(I_PUSH, 0, 0, 0)
    call instruction(I_SET, 0, 0, text_length)
    call instruction(I_PUSH, 0, 0, 0)
    call next_token()
  end subroutine push_text

  recursive subroutine argument(s)
    integer, intent(in) :: s
    integer :: tp

    tp = s_type(s)
    if (tp == 4 .and. kind == A_TEXT) then
      call push_text()
      return
    end if
    call expression()
    if (.not. s_fixed(s) .and. (.not. x_place .or. x_fixed)) call fail('a variable is expected')
    call to_value()
    call instruction(I_PUSH, 0, 0, 0)
    if (t_kind(tp) == T_OPEN) then
      if (is_scalar(x_type) .or. x_type == NO_TYPE) call fail('array expected')
      if (t_element(x_type) /= t_element(tp) .or. t_kind(x_type) == T_TEXT) call fail('wrong type')
      call instruction(I_PUSH, 2, 0, 0)
    else
      if (x_type /= tp) call fail('wrong type')
      if (tp == 4) call instruction(I_PUSH, 2, 0, 0)
    end if
  end subroutine argument

  recursive subroutine call_procedure(s)            ! ( follows
    integer, intent(in) :: s
    integer :: a, bytes

    a = s_next(s)
    bytes = 0
    call expect('(')
    do while (.not. is_char(')'))
      if (a == 0) call fail('too many arguments')
      call argument(a)
      bytes = bytes + rounded(t_size(s_type(a)))
      a = s_next(a)
      if (a /= 0) call expect(',')
    end do
    call next_token()
    if (a /= 0) call fail('argument missing')
    call flush_window()
    call out_text('call ')
    call out_name(s_name(s))
    call put_byte(10)
    if (bytes > 0) then
      call out_text('drop ')
      call out_hex(bytes)
      call put_byte(10)
    end if
    call value_of(s_type(s))
  end subroutine call_procedure

  recursive subroutine intrinsic_function()         ! len, size, mod, iachar, achar
    integer :: word

    word = value
    call next_token()
    call expect('(')
    call expression()
    select case (word)
    case (W_LEN, W_SIZE)
      if (x_type <= T_LOGICAL .or. (t_kind(x_type) == T_TEXT .neqv. word == W_LEN)) call fail('wrong type')
      call to_value()
      call instruction(I_COPY, 0, 2, 0)
      call value_of(T_INTEGER)
    case (W_IACHAR)
      call expect_type(T_CHARACTER)
      call value_of(T_INTEGER)
    case (W_ACHAR)
      call expect_type(T_INTEGER)
      call instruction(I_SET, 1, 0, 256)
      call line_with_label('jump_outside t0 t1', new_check())
      call value_of(T_CHARACTER)
    case default
      call expect_type(T_INTEGER)
      call instruction(I_PUSH, 0, 0, 0)
      call expect(',')
      call expression()
      call to_value()
      call operate(I_REMAINDER, T_INTEGER, .false.)
    end select
    call expect(')')
  end subroutine intrinsic_function

  recursive subroutine named(s)
    integer, intent(in) :: s

    if (s == 0) call fail('unknown name')
    select case (s_class(s))
    case (A_CONSTANT)
      call instruction(I_SET, 0, 0, s_place(s))
      call value_of(T_INTEGER)
    case (A_PROCEDURE)
      call call_procedure(s)
    case (A_TYPE)
      call fail('a type has no value')
    case default
      x_place = .true.
      x_type = s_type(s)
      x_fixed = s_fixed(s)
      x_distance = s_place(s)
      x_base = 7
      if (s_class(s) == A_GLOBAL) x_base = 6
    end select
  end subroutine named

  recursive subroutine primary()
    if (kind == A_NUMBER) then
      call instruction(I_SET, 0, 0, value)
      call value_of(T_INTEGER)
      call next_token()
    else if (kind == A_TEXT) then
      if (text_length /= 1) call fail('a longer text is only an argument')
      call instruction(I_SET, 0, 0, iachar(text(value)))
      call value_of(T_CHARACTER)
      call next_token()
    else if (take_char('(')) then
      call expression()
      call to_value()
      call expect(')')
    else if (kind /= A_NAME) then
      call fail('expression expected')
    else if (value == W_TRUE .or. value == W_FALSE) then
      call instruction(I_SET, 0, 0, W_FALSE - value)
      call value_of(T_LOGICAL)
      call next_token()
    else if (value >= W_LEN .and. value <= W_LAST) then
      call intrinsic_function()
    else
      call named(name_symbol(new_name()))
      do while (x_place)
        if (is_char('(')) then
          if (is_scalar(x_type)) call fail('no array')
          if (t_kind(x_type) == T_RECORD) call fail('no array')
          call element()
        else if (is_char('%')) then
          call next_token()
          call field()
        else
          exit
        end if
      end do
    end if
  end subroutine primary

  function level() result(r)                        ! of the operator that stands here, 0 if there is none
    integer :: r

    r = 0
    if (is_word(W_NEQV)) r = 1
    if (is_word(W_OR)) r = 2
    if (is_word(W_AND)) r = 3
    if (is_two('=', '=') .or. is_two('/', '=') .or. is_two('<', '=') .or. is_two('>', '=')) r = 5
    if (is_char('<') .or. is_char('>')) r = 5
    if (is_char('+') .or. is_char('-')) r = 6
    if (is_char('*') .or. is_char('/')) r = 7
  end function level

  function operator_here() result(op)
    integer :: op

    op = I_GREATER_EQUAL
    if (is_char('*')) op = I_MULTIPLY
    if (is_char('/')) op = I_DIVIDE
    if (is_char('+')) op = I_ADD
    if (is_char('-')) op = I_SUBTRACT
    if (is_char('<')) op = I_LESS
    if (is_char('>')) op = I_GREATER
    if (is_two('=', '=')) op = I_EQUAL
    if (is_two('/', '=') .or. is_word(W_NEQV)) op = I_NOT_EQUAL
    if (is_two('<', '=')) op = I_LESS_EQUAL
    call next_token()
  end function operator_here

  subroutine operate(op, left, is_neqv)             ! left was pushed, the right value stands in t0
    integer, intent(in) :: op, left
    logical, intent(in) :: is_neqv
    logical :: compares, is_safe

    compares = op >= I_EQUAL .and. op <= I_GREATER_EQUAL
    if (left /= x_type .or. .not. is_scalar(left)) call fail('different types')
    if (left == T_LOGICAL .neqv. is_neqv) call fail('wrong type')
    if (.not. compares .and. left /= T_INTEGER) call fail('wrong type')
    call take_left()
    if (op == I_DIVIDE .or. op == I_REMAINDER) then
      is_safe = .false.
      if (last_sets(1)) is_safe = n_of(waiting) /= 0
      if (.not. is_safe) call line_with_label('jump_is t1 0', new_check())
    end if
    call instruction(op, 0, 1, 0)
    if (compares) then
      call value_of(T_LOGICAL)
    else
      call value_of(T_INTEGER)
    end if
  end subroutine operate

  recursive subroutine logical_operator(least)      ! the second value only if the first one does not decide
    integer, intent(in) :: least
    integer :: behind, second
    logical :: is_and

    is_and = is_word(W_AND)
    call next_token()
    call expect_type(T_LOGICAL)
    behind = new_label()
    second = new_label()
    call jump_if_false(second)
    if (is_and) then
      call binary(least)
      call expect_type(T_LOGICAL)
      call jump(behind)
      call put_label(second)
      call instruction(I_SET, 0, 0, 0)
    else
      call instruction(I_SET, 0, 0, 1)
      call jump(behind)
      call put_label(second)
      call binary(least)
      call expect_type(T_LOGICAL)
    end if
    call put_label(behind)
  end subroutine logical_operator

  recursive subroutine binary(least)                ! operators of this level and higher ones
    integer, intent(in) :: least
    integer :: l, op, left

    if (least <= 4 .and. is_word(W_NOT)) then
      call next_token()
      call binary(5)
      call expect_type(T_LOGICAL)
      call instruction(I_SET, 1, 0, 0)
      call instruction(I_EQUAL, 0, 1, 0)
    else if (least <= 6 .and. is_char('-')) then
      call next_token()
      call binary(7)
      call expect_type(T_INTEGER)
      if (last_sets(0)) then
        n_of(waiting) = -n_of(waiting)
      else
        call instruction(I_COPY, 1, 0, 0)
        call instruction(I_SET, 0, 0, 0)
        call instruction(I_SUBTRACT, 0, 1, 0)
      end if
    else
      call primary()
    end if
    l = level()
    do while (l >= least .and. l > 0)
      if (l == 2 .or. l == 3) then
        call logical_operator(l + 1)
      else
        call to_value()
        left = x_type
        op = operator_here()
        call instruction(I_PUSH, 0, 0, 0)
        call binary(l + 1)
        call to_value()
        call operate(op, left, l == 1)
      end if
      l = level()
    end do
  end subroutine binary

  recursive subroutine expression()
    call binary(1)
  end subroutine expression

  ! ------ Statements

  recursive subroutine statements()                 ! until end, else, case or contains
    do while (.not. (is_word(W_END) .or. is_word(W_ELSE) .or. is_word(W_CASE) .or. is_word(W_CONTAINS)))
      if (is_word(W_IF)) then
        call if_statement()
      else if (is_word(W_DO)) then
        call do_statement()
      else if (is_word(W_SELECT)) then
        call select_statement()
      else
        call simple_statement()
      end if
      call end_of_line()
    end do
  end subroutine statements

  recursive subroutine condition(label)             ! in parentheses
    integer, intent(in) :: label

    call expect('(')
    call expression()
    call expect_type(T_LOGICAL)
    call expect(')')
    call jump_if_false(label)
  end subroutine condition

  recursive subroutine if_statement()
    integer :: behind, other

    behind = new_label()
    do
      call next_token()                             ! if
      other = new_label()
      call condition(other)
      if (.not. is_word(W_THEN)) then
        call simple_statement()
        call put_label(other)
        return
      end if
      call next_token()
      call end_of_line()
      call statements()
      call jump(behind)
      call put_label(other)
      if (.not. take_word(W_ELSE)) exit
      if (.not. is_word(W_IF)) then
        call end_of_line()
        call statements()
        exit
      end if
    end do
    call put_label(behind)
    call expect_word(W_END)
    call expect_word(W_IF)
  end subroutine if_statement

  function new_slot() result(place)                 ! 8 bytes in the frame
    integer :: place

    frame = frame + 8
    place = -frame
  end function new_slot

  subroutine case_values(slot, tp, other)         ! (value, ...), jumps to other if none fits
    integer, intent(in) :: slot, tp, other
    integer :: within, more

    within = new_label()
    call expect('(')
    do
      if (kind == A_TEXT .neqv. tp == T_CHARACTER) call fail('wrong type')
      call instruction(I_LOAD64, 0, 7, slot)
      call instruction(I_SET, 1, 0, constant_value())
      call instruction(I_EQUAL, 0, 1, 0)
      if (.not. take_char(',')) exit
      more = new_label()
      call jump_if_false(more)
      call jump(within)
      call put_label(more)
    end do
    call expect(')')
    call jump_if_false(other)
    call put_label(within)
  end subroutine case_values

  recursive subroutine select_statement()
    integer :: behind, slot, other, tp

    behind = new_label()
    slot = new_slot()
    call next_token()
    call expect_word(W_CASE)
    call expect('(')
    call expression()
    call to_value()
    call expect(')')
    call end_of_line()
    tp = x_type
    if (tp /= T_INTEGER .and. tp /= T_CHARACTER) call fail('number or character expected')
    call instruction(I_STORE64, 0, 7, slot)
    do while (take_word(W_CASE))
      other = new_label()
      if (.not. take_word(W_DEFAULT)) call case_values(slot, tp, other)
      call end_of_line()
      call statements()
      call jump(behind)
      call put_label(other)
    end do
    call put_label(behind)
    call expect_word(W_END)
    call expect_word(W_SELECT)
  end subroutine select_statement

  recursive subroutine counted_loop(top)            ! i = first, last or i = first, last, step
    integer, intent(in) :: top
    integer :: s, slot, step

    s = name_symbol(new_name())
    if (s == 0) call fail('unknown name')
    if (s_class(s) > A_LOCAL .or. s_type(s) /= T_INTEGER .or. s_fixed(s)) call fail('integer variable expected')
    slot = new_slot()
    step = 1
    call expect('=')
    call expression()
    call expect_type(T_INTEGER)
    call named(s)
    call store(T_INTEGER, x_base, x_distance)
    call expect(',')
    call expression()
    call expect_type(T_INTEGER)
    call instruction(I_STORE64, 0, 7, slot)
    if (take_char(',')) step = constant_value()
    if (step == 0) call fail('step 0')
    call put_label(top)
    call named(s)
    call to_value()
    call instruction(I_LOAD64, 1, 7, slot)
    if (step > 0) then
      call instruction(I_LESS_EQUAL, 0, 1, 0)
    else
      call instruction(I_GREATER_EQUAL, 0, 1, 0)
    end if
    call jump_if_false(exit_label)
    call end_of_line()
    s_fixed(s) = .true.
    call statements()
    s_fixed(s) = .false.
    call named(s)
    call to_value()
    call instruction(I_ADD_NUMBER, 0, 0, step)
    call named(s)
    call store(T_INTEGER, x_base, x_distance)
  end subroutine counted_loop

  recursive subroutine do_statement()
    integer :: old_exit, top

    old_exit = exit_label
    exit_label = new_label()
    top = new_label()
    call next_token()
    if (kind == A_NAME .and. value /= W_WHILE) then
      call counted_loop(top)
    else
      call put_label(top)
      if (take_word(W_WHILE)) call condition(exit_label)
      call end_of_line()
      call statements()
    end if
    call jump(top)
    call put_label(exit_label)
    exit_label = old_exit
    call expect_word(W_END)
    call expect_word(W_DO)
  end subroutine do_statement

  recursive subroutine assignment()
    integer :: tp, base, distance

    call primary()
    if (.not. x_place .or. x_fixed) call fail('no variable that may change on the left')
    if (.not. is_scalar(x_type)) call fail('only single values can be assigned')
    tp = x_type
    base = x_base
    distance = x_distance
    if (base == 0) call instruction(I_PUSH, 0, 0, 0)
    call expect('=')
    call expression()
    call expect_type(tp)
    if (base == 0) then
      call instruction(I_POP, 1, 0, 0)
      base = 1
    end if
    call store(tp, base, distance)
  end subroutine assignment

  recursive subroutine simple_statement()
    integer :: s

    if (take_word(W_EXIT)) then
      if (exit_label == 0) call fail('exit outside of a loop')
      call jump(exit_label)
    else if (take_word(W_RETURN)) then
      call jump(return_label)
    else if (take_word(W_CALL)) then
      s = name_symbol(new_name())
      if (s == 0) call fail('unknown subroutine')
      if (s_class(s) /= A_PROCEDURE .or. s_type(s) /= NO_TYPE) call fail('no subroutine')
      call call_procedure(s)
    else
      call assignment()
    end if
  end subroutine simple_statement

  ! ------ Program

  subroutine write_checks()
    integer :: i

    do i = 1, checks
      call put_label(check_label(i))
      call instruction(I_SET, 3, 0, check_line(i))
      call flush_window()
      call out_line('call x_outside')
    end do
    checks = 0
  end subroutine write_checks

  subroutine write_texts()
    integer :: i, j, code

    do i = texts_written + 1, texts
      call out_text(':d')
      call out_hex(i)
      call put_byte(10)
      do j = 0, text_size(i) - 1
        code = iachar(text(text_first(i) + j))
        call out_digit(code / 16)
        call out_digit(mod(code, 16))
        call put_byte(32)
      end do
      call out_line('00')
    end do
    texts_written = texts
  end subroutine write_texts

  subroutine constants()                            ! name = value, ...
    integer :: name

    do
      call next_token()
      name = new_name()
      call expect('=')
      call new_symbol(name, A_CONSTANT, T_INTEGER)
      s_place(symbols) = constant_value()
      if (.not. is_char(',')) exit
    end do
    call end_of_line()
  end subroutine constants

  subroutine initial_value(tp)                    ! of the variable that was entered last
    integer, intent(in) :: tp

    if (.not. take_char('=')) return
    if (s_class(symbols) /= A_GLOBAL) call fail('only variables of the program have a first value')
    if (is_scalar(tp)) then
      call binary(6)
      call expect_type(tp)
      call store(tp, 6, s_place(symbols))
    else
      if (kind /= A_NUMBER .or. value /= 0 .or. t_element(tp) /= T_INTEGER) call fail('the first value of an array is 0')
      call next_token()                             ! the memory of a new process is 0
    end if
  end subroutine initial_value

  subroutine one_variable(class, base, has_intent, fixed)
    integer, intent(in) :: class, base
    logical, intent(in) :: has_intent, fixed
    integer :: name, s, tp

    name = new_name()
    tp = with_bounds(base)
    s = name_symbol(name)
    if (has_intent) then
      if (s == 0) call fail('no argument')
      if (s_class(s) /= A_LOCAL .or. s_type(s) /= NO_TYPE) call fail('no argument')
      if (t_kind(tp) == T_ARRAY .or. t_kind(tp) == T_RECORD) call fail('an array as an argument has unknown length')
      if (is_scalar(tp) .and. .not. fixed) call fail('a single value as an argument is intent(in)')
      s_type(s) = tp
      s_fixed(s) = fixed
      return
    end if
    if (t_kind(tp) == T_OPEN .or. t_kind(tp) == T_TEXT) call fail('only an argument has unknown length')
    call new_symbol(name, class, tp)
    if (class == A_GLOBAL) then
      globals = aligned(globals, tp)
      s_place(symbols) = globals
      globals = globals + t_size(tp)
    else
      frame = rounded(frame + t_size(tp))
      s_place(symbols) = -frame
    end if
    if (frame > 1000000) call fail('too many bytes of local variables')
    call initial_value(tp)
  end subroutine one_variable

  subroutine declaration(class)
    integer, intent(in) :: class
    integer :: base
    logical :: has_intent, fixed

    has_intent = .false.
    fixed = .false.
    base = type_name()
    if (take_char(',')) then
      if (is_word(W_EXTERNAL)) then                 ! the procedures of the host are known
        call skip_line()
        return
      end if
      if (take_word(W_PARAMETER)) then
        if (base /= T_INTEGER) call fail('constants are integers')
        if (.not. is_two(':', ':')) call fail(':: expected')
        call constants()
        return
      end if
      call expect_word(W_INTENT)
      call expect('(')
      has_intent = .true.
      fixed = is_word(W_IN)
      if (value < W_IN .or. value > W_OUT) call fail('in, out or inout expected')
      call next_token()
      call expect(')')
    end if
    if (.not. is_two(':', ':')) call fail(':: expected')
    do
      call next_token()
      call one_variable(class, base, has_intent, fixed)
      if (.not. is_char(',')) exit
    end do
    call end_of_line()
  end subroutine declaration

  subroutine procedure_head(s, last)                ! arguments and local variables, last = first symbol of them - 1
    integer, intent(in) :: s, last
    integer :: a, place

    a = s
    call expect('(')
    do while (.not. is_char(')'))
      call new_symbol(new_name(), A_LOCAL, NO_TYPE)
      s_next(a) = symbols
      a = symbols
      if (.not. take_char(',')) exit
    end do
    call expect(')')
    if (take_word(W_RESULT)) then
      call expect('(')
      s_place(s) = new_name()
      call expect(')')
    end if
    call end_of_line()
    do while (is_declaration())
      call declaration(A_LOCAL)
    end do
    place = 16                                      ! the last argument stands at t7 + 16
    do while (a > last)
      if (s_type(a) == NO_TYPE) call fail('argument without type')
      s_place(a) = place
      place = place + rounded(t_size(s_type(a)))
      a = a - 1
    end do
    if (s_place(s) /= 0) then
      a = name_symbol(s_place(s))
      if (a <= last) call fail('result without type')
      if (.not. is_scalar(s_type(a))) call fail('a result is a single value')
      s_type(s) = s_type(a)
    end if
  end subroutine procedure_head

  subroutine find_procedures()                      ! enters all of them, so that calls can stand before them
    integer :: s
    logical :: is_function

    do while (.not. is_word(W_END))
      if (is_word(W_RECURSIVE)) call next_token()
      is_function = is_word(W_FUNCTION)
      if (.not. is_function .and. .not. is_word(W_SUBROUTINE)) call fail('procedure expected')
      call next_token()
      if (value <= W_FALSE) call fail('name expected')
      if (name_symbol(value) /= 0) call fail('declared twice')
      call new_symbol(value, A_PROCEDURE, NO_TYPE)
      s = symbols
      s_body(s) = at
      s_line(s) = line
      call next_token()
      call procedure_head(s, s)
      if (is_function .neqv. s_type(s) /= NO_TYPE) call fail('a function has a result, a subroutine none')
      call leave_scope(s)
      do
        if (kind == AT_END) call fail('end of the procedure is missing')
        if (take_word(W_END)) then
          if (is_word(W_SUBROUTINE) .or. is_word(W_FUNCTION)) exit
        end if
        call skip_line()
      end do
      call skip_line()
    end do
  end subroutine find_procedures

  subroutine procedure_body(s)
    integer, intent(in) :: s
    integer :: start, count

    call go_to(s_body(s), s_line(s))
    count = symbols
    frame = 0
    start = new_label()
    return_label = new_label()
    s_place(s) = 0
    call procedure_head(s, count)
    call put_label(start)
    call statements()
    call expect_word(W_END)
    call next_token()
    if (value /= s_name(s)) call fail('the name of the procedure is expected')
    call put_label(return_label)
    if (s_place(s) /= 0) then
      call named(name_symbol(s_place(s)))
      call to_value()
    end if
    call flush_window()
    call out_line('stack_from t7')
    call out_line('pop t7')
    call out_line('return')
    call put_byte(58)
    call out_name(s_name(s))
    call put_byte(10)
    call out_line('push t7')
    call out_line('stack_to t7')
    call out_text('reserve ')
    call out_hex(frame)
    call put_byte(10)
    call jump(start)
    call write_checks()
    call write_texts()
    call leave_scope(count)
  end subroutine procedure_body

  subroutine enter_words()                          ! in the order of the constants
    word_place = MAX_SOURCE - 500
    call enter_list('program implicit none external parameter type intent in inout out contains subroutine function ')
    call enter_list('recursive result ')
    call enter_list('end if then else do while select case default exit return call integer character logical ')
    call enter_list('len size mod iachar achar ')
    call enter_list('.and. .or. .not. .neqv. .true. .false. ')
    call outside_procedure('get_byte ', .false., T_INTEGER)
    call outside_procedure('put_byte ', .true., NO_TYPE)
    call outside_procedure('put_error_byte ', .true., NO_TYPE)
    call outside_procedure('stop_program ', .true., NO_TYPE)
  end subroutine enter_words

  subroutine enter_list(list)                       ! a blank behind each word
    character(len=*), intent(in) :: list
    integer :: i, first, name

    first = word_place
    do i = 1, len(list)
      source(word_place) = list(i:i)
      if (list(i:i) == ' ') then
        name = find_name(first, word_place - first)
        first = word_place + 1
      end if
      word_place = word_place + 1
    end do
  end subroutine enter_list

  subroutine outside_procedure(name, has_argument, tp)     ! of the host
    character(len=*), intent(in) :: name
    logical, intent(in) :: has_argument
    integer, intent(in) :: tp

    call enter_list(name)
    call new_symbol(names, A_PROCEDURE, tp)
    s_body(symbols) = 0
    if (has_argument) then
      call new_symbol(0, A_LOCAL, T_INTEGER)
      s_fixed(symbols) = .true.
      s_next(symbols - 1) = symbols
    end if
  end subroutine outside_procedure

  ! First values of variables, then the statements of the program. Its frame is known only at the end
  subroutine translate_program()
    integer :: name, start, place, place_line, main_frame, s

    call expect_word(W_PROGRAM)
    name = new_name()
    call end_of_line()
    call expect_word(W_IMPLICIT)
    call expect_word(W_NONE)
    call end_of_line()
    call out_line('jump memory')
    start = new_label()
    call put_label(start)
    do while (is_declaration() .or. is_word(W_EXTERNAL))
      if (is_word(W_EXTERNAL)) then
        call skip_line()
      else if (is_word(W_TYPE) .and. source(at) /= '(') then
        call type_definition()
      else
        call declaration(A_GLOBAL)
      end if
    end do
    place = at - name_length(value)
    place_line = line
    do while (.not. is_word(W_CONTAINS))
      if (kind == AT_END) call fail('contains is missing')
      call skip_line()
    end do
    call skip_line()
    call find_procedures()
    call go_to(place, place_line)
    frame = 0
    return_label = new_label()
    call statements()
    if (.not. is_word(W_CONTAINS)) call fail('contains expected')
    call put_label(return_label)
    call out_line('set t0 0')
    call out_line('push t0')
    call out_line('call f_stop')
    main_frame = frame
    call write_checks()
    call write_texts()
    do s = 1, symbols
      if (s_class(s) == A_PROCEDURE) then
        if (s_body(s) /= 0) call procedure_body(s)
      end if
    end do
    call flush_window()
    call out_line(':memory')
    call out_line('copy t5 t0')
    call out_text('set t0 ')
    call out_hex(globals)
    call put_byte(10)
    call out_line('load64 t1 t5 18')
    call out_line('call_address t1')
    call out_line('copy t6 t0')
    call out_line('store64 t5 t6 0')
    call out_line('stack_to t7')
    call out_text('reserve ')
    call out_hex(main_frame)
    call put_byte(10)
    call jump(start)
    call out_line(':f_stop_program')
    call out_line('jump f_stop')
    call stop_program(0)
  end subroutine translate_program
end program fort1

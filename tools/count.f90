! Counts files: count STYLE FILE... writes the lines, the lines with code, the tokens and the bytes of all files together.
! STYLE is the form of the comments: c (// and /* */), fortran (!), ada (--), hash (#), semicolon (;), pascal ({ } and //), lisp (;),
! hex (# and ;). A token is a name or number, a text in quotes, or one other character, so that it does not depend on the lines.
program count_code
  use, intrinsic :: iso_fortran_env, only: int64, error_unit
  implicit none
  character(len=20) :: style
  character(len=500) :: file
  integer(int64) :: lines, code, tokens, bytes
  integer :: i

  call get_command_argument(1, style)
  lines = 0
  code = 0
  tokens = 0
  bytes = 0
  do i = 2, command_argument_count()
    call get_command_argument(i, file)
    call count_file(trim(file))
  end do
  print '(3(i0, 1x), i0)', lines, code, tokens, bytes

contains

  subroutine count_file(path)
    character(len=*), intent(in) :: path
    character(len=:), allocatable :: text
    integer :: unit, size, status, p, n
    logical :: has_code
    character(len=1) :: c
    open (newunit=unit, file=path, status='old', action='read', access='stream', form='unformatted', iostat=status)
    if (status /= 0) then
      write (error_unit, '(2a)') 'no file: ', path
      error stop
    end if
    inquire (unit=unit, size=size)
    allocate (character(len=size) :: text)
    if (size > 0) read (unit) text
    close (unit)
    bytes = bytes + size
    has_code = .false.
    p = 1
    do while (p <= size)
      c = text(p:p)
      if (c == new_line('a')) then
        lines = lines + 1
        if (has_code) code = code + 1
        has_code = .false.
        p = p + 1
        cycle
      end if
      n = comment(text(p:))
      if (n > 0) then                          ! a comment over several lines leaves lines without code behind
        do p = p, p + n - 1
          if (text(p:p) /= new_line('a')) cycle
          lines = lines + 1
          if (has_code) code = code + 1
          has_code = .false.
        end do
      else if (c == ' ' .or. c == achar(9) .or. c == achar(13)) then
        p = p + 1
      else
        has_code = .true.
        tokens = tokens + 1
        if (is_word(c)) then
          do while (p <= size)
            if (.not. is_word(text(p:p))) exit
            p = p + 1
          end do
        else if (c == '"' .or. c == "'") then
          p = p + quoted(text(p:))
        else
          p = p + 1
        end if
      end if
    end do
    if (has_code) code = code + 1
  end subroutine count_file

  integer function comment(rest) result(n)     ! length of the comment that starts here, without the end of the line
    character(len=*), intent(in) :: rest
    character(len=2) :: two
    n = 0
    two = rest(1:min(2, len(rest)))
    select case (style)
    case ('c')
      if (two == '//') n = to_end(rest)
      if (two == '/*') n = index(rest, '*/') + 1
    case ('fortran')
      if (two(1:1) == '!') n = to_end(rest)
    case ('ada')
      if (two == '--') n = to_end(rest)
    case ('hash')
      if (two(1:1) == '#') n = to_end(rest)
    case ('semicolon', 'lisp')
      if (two(1:1) == ';') n = to_end(rest)
    case ('hex')
      if (two(1:1) == ';' .or. two(1:1) == '#') n = to_end(rest)
    case ('pascal')
      if (two == '//') n = to_end(rest)
      if (two(1:1) == '{') n = index(rest, '}')
    case default
      error stop 'unknown style'
    end select
  end function comment

  integer function to_end(rest) result(n)
    character(len=*), intent(in) :: rest
    n = index(rest, new_line('a')) - 1
    if (n < 0) n = len(rest)
  end function to_end

  logical function is_word(c)
    character(len=1), intent(in) :: c
    is_word = c >= 'a' .and. c <= 'z' .or. c >= 'A' .and. c <= 'Z' .or. c >= '0' .and. c <= '9' .or. c == '_' .or. c > '~'
  end function is_word

  integer function quoted(rest) result(n)      ! length of the text in quotes. A quote without partner in its line is one character
    character(len=*), intent(in) :: rest
    integer :: end_of_line
    logical :: escapes
    escapes = style == 'c' .or. style == 'hash' .or. style == 'lisp'
    end_of_line = to_end(rest)
    n = 2
    do while (n <= end_of_line)
      if (rest(n:n) == '\' .and. escapes) then
        n = n + 2
      else if (rest(n:n) == rest(1:1)) then
        return
      else
        n = n + 1
      end if
    end do
    n = 1
  end function quoted
end program count_code

! Writes the programs with planted errors: plant TEMPLATE FOLDER ENDING. Each case gives two programs, NAME.bad with the error and
! NAME.good without it. Lines of the template that start with - stand only in the first one, with + only in the second one.
program plant
  use, intrinsic :: iso_fortran_env, only: error_unit
  implicit none
  integer, parameter :: WIDTH = 200
  character(len=WIDTH), allocatable :: lines(:), names(:), values(:)
  character(len=WIDTH) :: folder, ending, line, word(4)
  integer :: total, i, j, k, l, m, last, written

  call get_command_argument(1, line)
  call get_command_argument(2, folder)
  call get_command_argument(3, ending)
  call read_template(trim(line))
  written = 0
  do i = 1, total
    if (lines(i)(1:1) /= '@') cycle
    word = ''
    read (lines(i), *, iostat=j) word
    last = i
    do while (last < total)
      if (lines(last + 1)(1:1) == '@') exit
      last = last + 1
    end do
    select case (word(1))
    case ('@index')
      do j = 1, 2
        do k = 1, 2
          do l = 1, 4
            do m = 1, 2
              call set('A', word(3))
              call set_type(j)
              call index_case(trim(word(2)), j, k, l, m)
            end do
          end do
        end do
      end do
    case ('@case')
      do j = 1, merge(2, 1, word(3) == 'types' .or. word(3) == 'numbers')
        call set_type(merge(j, 1, word(3) == 'types'))
        line = word(2)
        if (word(3) == 'types') line = trim(line)//merge('_int ', '_byte', j == 1)
        if (word(3) == 'numbers') line = trim(line)//merge('_const', '_input', j == 1)
        call set('ACCESS', '')
        call both(trim(line), merge('%      ', 'number ', j == 1 .and. word(3) == 'numbers'))
      end do
    case ('@excluded')
      call excluded(trim(word(2)))
    end select
  end do
  print '(a, i0, a)', trim(folder)//': ', written, ' cases'

contains

  subroutine read_template(file)
    character(len=*), intent(in) :: file
    character(len=WIDTH) :: text
    integer :: unit, status, blank
    allocate (lines(5000), names(0), values(0))
    total = 0
    open (newunit=unit, file=file, status='old', action='read')
    do
      read (unit, '(a)', iostat=status) text
      if (status /= 0) exit
      if (text(1:4) == 'set ') then
        blank = index(text(5:), ' ') + 4
        call set(text(5:blank - 1), text(blank + 1:))
      else
        total = total + 1
        lines(total) = text
      end if
    end do
    close (unit)
  end subroutine read_template

  subroutine set(name, value)
    character(len=*), intent(in) :: name, value
    integer :: n
    do n = 1, size(names)
      if (names(n) == name) then
        values(n) = value
        return
      end if
    end do
    names = [character(len=WIDTH) :: names, name]
    values = [character(len=WIDTH) :: values, value]
  end subroutine set

  function get(name) result(value)
    character(len=*), intent(in) :: name
    character(len=WIDTH) :: value
    integer :: n
    value = ''
    do n = 1, size(names)
      if (names(n) == name) value = values(n)
    end do
  end function get

  subroutine set_type(which)
    integer, intent(in) :: which
    character(len=5) :: kind
    kind = merge('int_ ', 'byte_', which == 1)
    call set('T', get(trim(kind)//'type'))
    call set('V', get(trim(kind)//'value'))
    call set('L', get(trim(kind)//'left'))
    call set('R', get(trim(kind)//'right'))
  end subroutine set_type

  subroutine index_case(storage, type, access, distance, origin)
    character(len=*), intent(in) :: storage
    integer, intent(in) :: type, access, distance, origin
    character(len=*), parameter :: far(4) = [character(len=9) :: 'above', 'far_above', 'below', 'far_below']
    integer, parameter :: place(4) = [10, 1000000, -1, -1000000]
    character(len=WIDTH) :: name, text
    integer :: first
    name = 'index_'//trim(storage)//merge('_int ', '_byte', type == 1)
    name = trim(name)//merge('_read ', '_write', access == 1)
    name = trim(name)//'_'//trim(far(distance))//merge('_const', '_input', origin == 1)
    call set('ACCESS', get(merge('read ', 'write', access == 1)))
    text = get('first')
    read (text, *) first
    call one(trim(name), .true., merge('%    ', 'index', origin == 1), place(distance) + first)
    call one(trim(name), .false., merge('%    ', 'index', origin == 1), 5)
    written = written + 1
  end subroutine index_case

  subroutine both(name, number)
    character(len=*), intent(in) :: name, number
    call one(name, .true., number, 0)
    call one(name, .false., number, 0)
    written = written + 1
  end subroutine both

  subroutine excluded(name)                    ! an empty file: the error cannot be written in this language
    character(len=*), intent(in) :: name
    integer :: unit
    open (newunit=unit, file=trim(folder)//'/'//name//'.excluded')
    close (unit)
    written = written + 1
  end subroutine excluded

  subroutine one(name, bad, number, place)
    character(len=*), intent(in) :: name, number
    logical, intent(in) :: bad
    integer, intent(in) :: place
    character(len=WIDTH) :: digits, form
    integer :: unit, n, m
    write (digits, '(i0)') place
    form = get(trim(number))
    if (number(1:1) == '%') form = '%'
    call set('form', form)
    call set('I', fill(form, trim(digits)))
    open (newunit=unit, file=trim(folder)//'/'//name//trim(merge('.bad ', '.good', bad))//'.'//trim(ending))
    do n = 1, total
      if (lines(n) == '@frame') exit
    end do
    do n = n + 1, total
      if (lines(n)(1:1) == '@') exit
      if (index(lines(n), '{CASE}') == 0) then
        write (unit, '(a)') trim(lines(n))
      else
        do m = i + 1, last
          if (lines(m)(1:1) == merge('+', '-', bad)) cycle
          write (unit, '(a)') trim(expanded(lines(m)(2:)))
        end do
      end if
    end do
    close (unit)
  end subroutine one

  function fill(form, digits) result(text)
    character(len=*), intent(in) :: form, digits
    character(len=WIDTH) :: text
    integer :: n
    n = index(form, '%')
    text = form(1:n - 1)//digits//form(n + 1:)
  end function fill

  function expanded(source) result(text)
    character(len=*), intent(in) :: source
    character(len=WIDTH) :: text, name
    integer :: a, b
    text = source
    do
      a = 0
      do b = 1, len_trim(text) - 2             ! { before a capital letter
        if (text(b:b) == '{' .and. text(b + 1:b + 1) >= 'A' .and. text(b + 1:b + 1) <= 'Z') a = b
        if (a > 0) exit
      end do
      if (a == 0) return
      b = a + index(text(a:), '}') - 1
      name = text(a + 1:b - 1)
      if (name(1:2) == 'N ') then
        text = text(1:a - 1)//trim(fill(get('form'), trim(name(3:))))//text(b + 1:)
      else
        text = text(1:a - 1)//trim(get(trim(name)))//text(b + 1:)
      end if
    end do
  end function expanded
end program plant

! Measures the programs of FOLDER named in the list VARIANTS: measure VARIANTS FOLDER ROUNDS > table
! Each round starts every program once, so that a disturbance of the computer hits all of them. The table gives the smallest number of
! processor cycles of user code over all rounds, in millions, and the number of instructions.
program measure
  use, intrinsic :: iso_fortran_env, only: int64, error_unit
  implicit none
  integer, parameter :: PROGRAMS = 5, MOST = 60
  character(len=40), parameter :: names(PROGRAMS) = [character(len=40) :: 'sieve', 'heap sort', 'matrix product', 'SHA-256', 'words']
  character(len=200) :: list, folder, argument, line
  character(len=40) :: variants(MOST)
  character(len=200) :: expected(PROGRAMS), answer
  integer(int64) :: cycles(MOST, PROGRAMS), instructions(MOST, PROGRAMS), now(2)
  logical :: exists
  integer :: count, unit, status, rounds, r, v, p

  call get_command_argument(1, list)
  call get_command_argument(2, folder)
  call get_command_argument(3, argument)
  read (argument, *) rounds
  count = 0
  open (newunit=unit, file=list, status='old', action='read')
  do
    read (unit, '(a)', iostat=status) line
    if (status /= 0) exit
    inquire (file=trim(folder)//'/'//line(1:index(line, ' ') - 1), exist=exists)
    if (.not. exists) cycle
    count = count + 1
    variants(count) = line(1:index(line, ' ') - 1)
  end do
  close (unit)
  cycles = huge(cycles)
  instructions = huge(instructions)
  expected = ''
  do r = 1, rounds
    do p = 1, PROGRAMS
      do v = 1, count
        call start(trim(folder)//'/'//trim(variants(v)), p, answer, now)
        if (expected(p) == '') expected(p) = answer
        if (answer /= expected(p) .or. answer == '') then
          write (error_unit, '(6a)') trim(variants(v)), ', ', trim(names(p)), ': ', trim(answer), ' instead of '//trim(expected(p))
          error stop 'wrong result'
        end if
        cycles(v, p) = min(cycles(v, p), now(1))
        instructions(v, p) = min(instructions(v, p), now(2))
      end do
    end do
  end do
  print '(a)', '| Million processor cycles | '//trim(joined())//' | geometric mean, gcc-O2 = 1 |'
  print '(a)', '|---|---:|---:|---:|---:|---:|---:|'
  do v = 1, count
    print '(a, 5(" | ", i0), " | ", f0.2, " |")', '| '//trim(variants(v)), cycles(v, :)/1000000, ratio(cycles, v)
  end do
  print '(a)', ''
  print '(a)', '| Million instructions | '//trim(joined())//' | geometric mean, gcc-O2 = 1 |'
  print '(a)', '|---|---:|---:|---:|---:|---:|---:|'
  do v = 1, count
    print '(a, 5(" | ", i0), " | ", f0.2, " |")', '| '//trim(variants(v)), instructions(v, :)/1000000, ratio(instructions, v)
  end do

contains

  function joined() result(text)
    character(len=200) :: text
    integer :: n
    text = names(1)
    do n = 2, PROGRAMS
      text = trim(text)//' | '//names(n)
    end do
  end function joined

  function ratio(values, v) result(mean)
    integer(int64), intent(in) :: values(:, :)
    integer, intent(in) :: v
    real :: mean
    integer :: base
    base = findloc(variants(:count), 'gcc-O2', 1)
    mean = 0
    if (base > 0) mean = exp(sum(log(real(values(v, :))/real(values(base, :))))/PROGRAMS)
  end function ratio

  subroutine start(path, p, answer, now)
    character(len=*), intent(in) :: path
    integer, intent(in) :: p
    character(len=*), intent(out) :: answer
    integer(int64), intent(out) :: now(2)
    character(len=200) :: text
    integer :: unit, status, n, comma
    write (text, '(i0)') p
    call execute_command_line('echo '//trim(text)//' | perf stat -x, -e cycles:u,instructions:u -o '//trim(folder)//'/perf.txt '// &
      path//' > '//trim(folder)//'/answer.txt', exitstat=status)
    if (status /= 0) error stop 'program failed'
    open (newunit=unit, file=trim(folder)//'/answer.txt', status='old', action='read')
    read (unit, '(a)', iostat=status) answer
    if (status /= 0) answer = ''
    close (unit)
    open (newunit=unit, file=trim(folder)//'/perf.txt', status='old', action='read')
    n = 0
    do while (n < 2)
      read (unit, '(a)', iostat=status) text
      if (status /= 0) error stop 'no numbers from perf'
      comma = index(text, ',')
      if (text(1:1) == '#' .or. comma < 2) cycle
      n = n + 1
      read (text(1:comma - 1), *) now(n)
    end do
    close (unit)
  end subroutine start
end program measure

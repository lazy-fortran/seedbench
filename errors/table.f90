! Writes the table of all results: table VARIANTS FOLDER. FOLDER holds errors-VARIANT.txt
program table
  implicit none
  integer, parameter :: GROUPS = 7, PLANTED = 176
  character(len=60), parameter :: titles(GROUPS) = [character(len=60) :: 'index, text and section outside', 'freed memory', &
    'no memory or wrong size', 'variable without value', 'wrong number', 'wrong type or argument', 'stack']
  character(len=200) :: list, folder, line
  character(len=40) :: name, which, result, variant
  integer :: variants, unit, status, errors(GROUPS), unnoticed(GROUPS), counts(7), good(3), g, total, other

  call get_command_argument(1, list)
  call get_command_argument(2, folder)
  open (newunit=variants, file=list, status='old', action='read')
  print '(a)', '| Variant | rejected | stopped | crashed | only a warning | not noticed | not possible or no error | correct programs rejected |'
  print '(a)', '|---|---:|---:|---:|---:|---:|---:|---:|'
  do
    read (variants, '(a)', iostat=status) line
    if (status /= 0) exit
    read (line, *) variant
    call read_results()
    if (total > 0) print '(a, 7(i0, a))', '| '//trim(variant)//' | ', counts(1), ' | ', counts(2), ' | ', counts(3), ' | ', counts(4), &
      ' | ', counts(5), ' | ', PLANTED - sum(counts(1:5)), ' | ', good(1), ' |'
  end do
  rewind (variants)
  print '(a)', ''
  print '(a)', 'Errors that the program did not notice, with or without a warning, of all that can be written in the language:'
  print '(a)', ''
  write (*, '(a)', advance='no') '| Variant |'
  do g = 1, GROUPS
    write (*, '(a)', advance='no') ' '//trim(titles(g))//' |'
  end do
  print '(a)', ''
  print '(a)', '|---|'//repeat('---:|', GROUPS)
  do
    read (variants, '(a)', iostat=status) line
    if (status /= 0) exit
    read (line, *) variant
    call read_results()
    if (total == 0) cycle
    write (*, '(a)', advance='no') '| '//trim(variant)//' |'
    do g = 1, GROUPS
      if (errors(g) == 0) then
        write (*, '(a)', advance='no') ' - |'
      else
        write (*, '(a, i0, a, i0, a)', advance='no') ' ', unnoticed(g), ' of ', errors(g), ' |'
      end if
    end do
    print '(a)', ''
  end do

contains

  subroutine read_results()
    errors = 0
    unnoticed = 0
    counts = 0
    good = 0
    total = 0
    open (newunit=unit, file=trim(folder)//'/errors-'//trim(variant)//'.txt', status='old', action='read', iostat=other)
    if (other /= 0) return
    do
      read (unit, *, iostat=other) name, which, result
      if (other /= 0) exit
      if (which == 'good') then
        if (result == 'rejected' .or. result == 'stopped') good(1) = good(1) + 1
        cycle
      end if
      total = total + 1
      g = group(name)
      if (result /= 'excluded' .and. result /= 'works') errors(g) = errors(g) + 1
      select case (result)
      case ('rejected')
        counts(1) = counts(1) + 1
      case ('stopped')
        counts(2) = counts(2) + 1
      case ('crashed')
        counts(3) = counts(3) + 1
      case ('warned')
        counts(4) = counts(4) + 1
        unnoticed(g) = unnoticed(g) + 1
      case ('silent', 'hangs')
        counts(5) = counts(5) + 1
        unnoticed(g) = unnoticed(g) + 1
      case ('excluded')
        counts(6) = counts(6) + 1
      case ('works')
        counts(7) = counts(7) + 1
      case default
        error stop 'unknown result'
      end select
    end do
    close (unit)
  end subroutine read_results

  integer function group(name) result(g)
    character(len=*), intent(in) :: name
    character(len=8) :: start
    start = name
    select case (start(1:5))
    case ('index', 'text_', 'wrong', 'secti', 'loop_')
      g = 1
    case ('freed', 'grown', 'compo', 'local')
      g = 2
    case ('null_', 'empty', 'negat', 'size_')
      g = 3
    case ('unset')
      g = 4
    case ('add_o', 'multi', 'divis', 'shift', 'narro')
      g = 5
    case ('argum', 'type_')
      g = 6
    case ('recur', 'large')
      g = 7
    case default
      error stop 'unknown case'
    end select
  end function group
end program table

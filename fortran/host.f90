! The operations of the other small compilers for a build with gfortran
function get_byte() result(byte)
  use, intrinsic :: iso_c_binding, only: c_int
  implicit none
  integer :: byte
  interface
    function getchar() bind(c) result(r)
      import :: c_int
      integer(c_int) :: r
    end function getchar
  end interface

  byte = getchar()
end function get_byte

subroutine put_byte(byte)
  use, intrinsic :: iso_c_binding, only: c_int
  implicit none
  integer, intent(in) :: byte
  integer(c_int) :: ignored
  interface
    function putchar(c) bind(c) result(r)
      import :: c_int
      integer(c_int), value :: c
      integer(c_int) :: r
    end function putchar
  end interface

  ignored = putchar(byte)
end subroutine put_byte

subroutine put_error_byte(byte)
  use, intrinsic :: iso_fortran_env, only: error_unit
  implicit none
  integer, intent(in) :: byte

  if (byte == 10) then
    write (error_unit, '(a)') ''
  else
    write (error_unit, '(a)', advance='no') achar(byte)
  end if
end subroutine put_error_byte

subroutine stop_program(status)
  use, intrinsic :: iso_c_binding, only: c_int
  implicit none
  integer, intent(in) :: status
  interface
    subroutine exit_process(status) bind(c, name='exit')
      import :: c_int
      integer(c_int), value :: status
    end subroutine exit_process
  end interface

  call exit_process(status)
end subroutine stop_program

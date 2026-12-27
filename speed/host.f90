! The three operations of Core for other Fortran compilers
subroutine get_byte(byte)
  use, intrinsic :: iso_c_binding, only: c_int
  implicit none
  integer, intent(out) :: byte
  interface
    integer(c_int) function getchar() bind(c)
      import :: c_int
    end function getchar
  end interface
  byte = getchar()
end subroutine get_byte

subroutine put_byte(byte)
  use, intrinsic :: iso_c_binding, only: c_int
  implicit none
  integer, intent(in) :: byte
  interface
    integer(c_int) function putchar(c) bind(c)
      import :: c_int
      integer(c_int), value :: c
    end function putchar
  end interface
  integer(c_int) :: ignored
  ignored = putchar(int(byte, c_int))
end subroutine put_byte

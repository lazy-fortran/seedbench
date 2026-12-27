! Five programs, chosen by the first character of the input. The files in the other languages do the same steps.
module programs
  use, intrinsic :: iso_fortran_env, only: int64
  implicit none
  private
  public :: put_number, primes, sort, matrix, sha256, words

  external :: put_byte

contains

  recursive subroutine put_number(n)
    integer, intent(in) :: n
    if (n > 9) call put_number(n/10)
    call put_byte(ichar('0') + mod(n, 10))
  end subroutine put_number

  subroutine primes(sieve, count)
    integer, intent(inout) :: sieve(:)
    integer, intent(out) :: count
    integer :: i, j
    do i = 1, size(sieve)
      sieve(i) = 1
    end do
    count = 0
    do i = 2, size(sieve)
      if (sieve(i) == 1) then
        count = count + 1
        j = i + i
        do while (j <= size(sieve))
          sieve(j) = 0
          j = j + i
        end do
      end if
    end do
  end subroutine primes

  subroutine sink(a, first, last)              ! part of the heap sort
    integer, intent(inout) :: a(:)
    integer, intent(in) :: first, last
    integer :: parent, child, value
    parent = first
    value = a(parent)
    do
      child = 2*parent
      if (child > last) exit
      if (child < last) then
        if (a(child + 1) > a(child)) child = child + 1
      end if
      if (a(child) <= value) exit
      a(parent) = a(child)
      parent = child
    end do
    a(parent) = value
  end subroutine sink

  subroutine sort(a, check)
    integer, intent(inout) :: a(:)
    integer, intent(out) :: check
    integer :: i, value
    integer(int64) :: random
    random = 1
    do i = 1, size(a)
      random = mod(random*48271_int64, 2147483647_int64)
      a(i) = int(random)
    end do
    do i = size(a)/2, 1, -1
      call sink(a, i, size(a))
    end do
    do i = size(a), 2, -1
      value = a(1)
      a(1) = a(i)
      a(i) = value
      call sink(a, 1, i - 1)
    end do
    check = 0
    do i = 1, size(a)
      check = mod(check*31 + mod(a(i), 1000), 1000003)
    end do
  end subroutine sort

  subroutine matrix(n, a, b, c, check)
    integer, intent(in) :: n
    integer, intent(inout) :: a(:), b(:), c(:)
    integer, intent(out) :: check
    integer :: i, j, k, sum
    do i = 1, n*n
      a(i) = mod(i, 10)
      b(i) = mod(i, 7)
    end do
    do i = 0, n - 1
      do j = 0, n - 1
        sum = 0
        do k = 0, n - 1
          sum = sum + a(i*n + k + 1)*b(k*n + j + 1)
        end do
        c(i*n + j + 1) = sum
      end do
    end do
    check = 0
    do i = 1, n*n
      check = mod(check*31 + c(i), 1000003)
    end do
  end subroutine matrix

  function rotate(x, n) result(r)     ! 32 bits to the right
    integer(int64), intent(in) :: x
    integer, intent(in) :: n
    integer(int64) :: r
    r = ior(ishft(x, -n), iand(ishft(x, 32 - n), 4294967295_int64))
  end function rotate

  subroutine constants(k, h)                   ! first 32 bits of the roots of the first primes, computed with integers
    integer(int64), intent(inout) :: k(:), h(:)
    integer :: n, prime, i, known(64)
    logical :: is_prime
    n = 0
    prime = 1
    do while (n < 64)
      prime = prime + 1
      is_prime = .true.
      do i = 1, n
        if (mod(prime, known(i)) == 0) is_prime = .false.
      end do
      if (is_prime) then
        n = n + 1
        known(n) = prime
        k(n) = root(prime, 3)
        if (n <= 8) h(n) = root(prime, 2)
      end if
    end do
  end subroutine constants

  function root(prime, power) result(fraction)
    integer, intent(in) :: prime, power
    integer(int64) :: fraction
    integer(int64) :: whole, digit, x(3), y(6), z(9)
    integer :: bit
    whole = 1                                  ! the root as whole + fraction/2**32, bit by bit
    do while (power_of(whole + 1, power) <= prime)
      whole = whole + 1
    end do
    fraction = 0
    do bit = 31, 0, -1
      digit = ishft(1_int64, bit)
      fraction = fraction + digit
      call split(whole, fraction, x)
      call multiply(x, 3, x, 3, y)
      if (power == 2) then
        if (y(5) + 65536*y(6) >= prime) fraction = fraction - digit
      else
        call multiply(y, 6, x, 3, z)
        if (z(7) + 65536*z(8) >= prime) fraction = fraction - digit
      end if
    end do
  end function root

  function power_of(x, power) result(p)
    integer(int64), intent(in) :: x
    integer, intent(in) :: power
    integer(int64) :: p
    p = x*x
    if (power == 3) p = p*x
  end function power_of

  subroutine split(whole, fraction, x)         ! into digits of 16 bits
    integer(int64), intent(in) :: whole, fraction
    integer(int64), intent(inout) :: x(:)
    x(1) = iand(fraction, 65535_int64)
    x(2) = ishft(fraction, -16)
    x(3) = whole
  end subroutine split

  subroutine multiply(a, n, b, m, c)
    integer(int64), intent(in) :: a(:), b(:)
    integer, intent(in) :: n, m
    integer(int64), intent(inout) :: c(:)
    integer :: i, j
    integer(int64) :: carry
    do i = 1, n + m
      c(i) = 0
    end do
    do i = 1, n
      carry = 0
      do j = 1, m
        carry = carry + c(i + j - 1) + a(i)*b(j)
        c(i + j - 1) = iand(carry, 65535_int64)
        carry = ishft(carry, -16)
      end do
      c(i + m) = carry
    end do
  end subroutine multiply

  subroutine sha256(text, length)              ! text has room for the end of the last block
    character(len=1), intent(inout) :: text(:)
    integer, intent(in) :: length
    integer(int64) :: k(64), h(8), w(64), s(8), one, two, bits
    integer :: total, block, i
    call constants(k, h)
    total = (length + 72)/64*64
    text(length + 1) = achar(128)
    do i = length + 2, total
      text(i) = achar(0)
    end do
    bits = 8*int(length, int64)
    do i = 0, 7
      text(total - i) = achar(int(iand(ishft(bits, -8*i), 255_int64)))
    end do
    do block = 0, total - 64, 64
      do i = 1, 16
        w(i) = ior(ior(ishft(int(ichar(text(block + 4*i - 3)), int64), 24), ishft(int(ichar(text(block + 4*i - 2)), int64), 16)), &
          ior(ishft(int(ichar(text(block + 4*i - 1)), int64), 8), int(ichar(text(block + 4*i)), int64)))
      end do
      do i = 17, 64
        one = ieor(ieor(rotate(w(i - 15), 7), rotate(w(i - 15), 18)), ishft(w(i - 15), -3))
        two = ieor(ieor(rotate(w(i - 2), 17), rotate(w(i - 2), 19)), ishft(w(i - 2), -10))
        w(i) = iand(w(i - 16) + one + w(i - 7) + two, 4294967295_int64)
      end do
      do i = 1, 8
        s(i) = h(i)
      end do
      do i = 1, 64
        one = ieor(ieor(rotate(s(5), 6), rotate(s(5), 11)), rotate(s(5), 25))
        one = one + s(8) + k(i) + w(i) + ieor(iand(s(5), s(6)), iand(4294967295_int64 - s(5), s(7)))
        two = ieor(ieor(rotate(s(1), 2), rotate(s(1), 13)), rotate(s(1), 22))
        two = two + ieor(ieor(iand(s(1), s(2)), iand(s(1), s(3))), iand(s(2), s(3)))
        s(8) = s(7)
        s(7) = s(6)
        s(6) = s(5)
        s(5) = iand(s(4) + one, 4294967295_int64)
        s(4) = s(3)
        s(3) = s(2)
        s(2) = s(1)
        s(1) = iand(one + two, 4294967295_int64)
      end do
      do i = 1, 8
        h(i) = iand(h(i) + s(i), 4294967295_int64)
      end do
    end do
    do block = 1, 8
      do i = 28, 0, -4
        call put_digit(int(iand(ishft(h(block), -i), 15_int64)))
      end do
    end do
  end subroutine sha256

  subroutine put_digit(n)
    integer, intent(in) :: n
    if (n < 10) then
      call put_byte(ichar('0') + n)
    else
      call put_byte(ichar('a') + n - 10)
    end if
  end subroutine put_digit

  subroutine make_text(text)                   ! words of 2 to 5 letters, a blank behind each
    character(len=1), intent(inout) :: text(:)
    integer(int64) :: random
    integer :: i, left
    random = 1
    left = 3
    do i = 1, size(text)
      random = mod(random*48271_int64, 2147483647_int64)
      if (left == 0) then
        text(i) = ' '
        left = 2 + int(mod(random, 4_int64))
      else
        text(i) = achar(97 + int(mod(random/16, 12_int64)))
        left = left - 1
      end if
    end do
  end subroutine make_text

  subroutine words(text, head, next, first, length, different, longest)     ! names in a hash table, as a compiler keeps them
    character(len=1), intent(inout) :: text(:)
    integer, intent(inout) :: head(:), next(:), first(:), length(:)
    integer, intent(out) :: different, longest
    integer :: i, start, hash, name, chain
    call make_text(text)
    do i = 1, size(head)
      head(i) = 0
    end do
    different = 0
    longest = 0
    i = 1
    do while (i <= size(text))
      start = i
      hash = 0
      do while (i <= size(text))
        if (text(i) == ' ') exit
        hash = iand(hash*31 + ichar(text(i)), 65535)
        i = i + 1
      end do
      name = head(hash + 1)
      chain = 0
      do while (name /= 0)
        chain = chain + 1
        if (length(name) == i - start) then
          if (same(text, first(name), start, i - start)) exit
        end if
        name = next(name)
      end do
      if (name == 0) then
        different = different + 1
        first(different) = start
        length(different) = i - start
        next(different) = head(hash + 1)
        head(hash + 1) = different
      end if
      longest = max(longest, chain)
      i = i + 1
    end do
  end subroutine words

  function same(text, a, b, n) result(equal)
    character(len=1), intent(in) :: text(:)
    integer, intent(in) :: a, b, n
    logical :: equal
    integer :: i
    equal = .false.
    do i = 0, n - 1
      if (text(a + i) /= text(b + i)) return
    end do
    equal = .true.
  end function same
end module programs

program speed
  use programs, only: put_number, primes, sort, matrix, sha256, words
  implicit none
  integer :: choice, result, second, i
  integer, allocatable :: a(:), b(:), c(:), d(:)
  character(len=1), allocatable :: text(:)
  external :: get_byte, put_byte

  call get_byte(choice)
  select case (achar(choice))
  case ('1')
    allocate (a(5000000))
    do i = 1, 5
      call primes(a, result)
    end do
    call put_number(result)
  case ('2')
    allocate (a(1000000))
    call sort(a, result)
    call put_number(result)
  case ('3')
    allocate (a(360000), b(360000), c(360000))
    do i = 1, 2
      call matrix(600, a, b, c, result)
    end do
    call put_number(result)
  case ('4')
    allocate (text(20000100))
    do i = 1, size(text)
      text(i) = achar(iand(i, 127))
    end do
    call sha256(text, 20000000)
  case ('5')
    allocate (text(20000000), a(65536), b(3000000), c(3000000), d(3000000))
    call words(text, a, b, c, d, result, second)
    call put_number(result)
    call put_byte(ichar(' '))
    call put_number(second)
  end select
  call put_byte(10)
end program speed

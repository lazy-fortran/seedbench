// The five programs of core.f90 in Go
package main

import (
	"fmt"
	"os"
)

func primes(sieve []int32) int {
	n := len(sieve)
	for i := range sieve {
		sieve[i] = 1
	}
	count := 0
	for i := 2; i <= n; i++ {
		if sieve[i-1] == 1 {
			count++
			for j := i + i; j <= n; j += i {
				sieve[j-1] = 0
			}
		}
	}
	return count
}

func sink(a []int32, first, last int) {
	parent := first
	value := a[parent-1]
	for {
		child := 2 * parent
		if child > last {
			break
		}
		if child < last && a[child] > a[child-1] {
			child++
		}
		if a[child-1] <= value {
			break
		}
		a[parent-1] = a[child-1]
		parent = child
	}
	a[parent-1] = value
}

func sort(a []int32) int32 {
	n := len(a)
	random := int64(1)
	for i := range a {
		random = random * 48271 % 2147483647
		a[i] = int32(random)
	}
	for i := n / 2; i >= 1; i-- {
		sink(a, i, n)
	}
	for i := n; i >= 2; i-- {
		a[0], a[i-1] = a[i-1], a[0]
		sink(a, 1, i-1)
	}
	check := int32(0)
	for _, x := range a {
		check = (check*31 + x%1000) % 1000003
	}
	return check
}

func matrix(n int, a, b, c []int32) int32 {
	for i := 0; i < n*n; i++ {
		a[i] = int32(i+1) % 10
		b[i] = int32(i+1) % 7
	}
	for i := 0; i < n; i++ {
		for j := 0; j < n; j++ {
			sum := int32(0)
			for k := 0; k < n; k++ {
				sum += a[i*n+k] * b[k*n+j]
			}
			c[i*n+j] = sum
		}
	}
	check := int32(0)
	for _, x := range c[:n*n] {
		check = (check*31 + x) % 1000003
	}
	return check
}

func rotate(x int64, n int) int64 {
	return x>>n | x<<(32-n)&4294967295
}

func powerOf(x int64, power int) int64 {
	if power == 3 {
		return x * x * x
	}
	return x * x
}

func multiply(a, b, c []int64) {
	for i := range c {
		c[i] = 0
	}
	for i := range a {
		carry := int64(0)
		for j := range b {
			carry += c[i+j] + a[i]*b[j]
			c[i+j] = carry & 65535
			carry >>= 16
		}
		c[i+len(b)] = carry
	}
}

func root(prime int64, power int) int64 {
	whole := int64(1)
	for powerOf(whole+1, power) <= prime {
		whole++
	}
	fraction := int64(0)
	for bit := 31; bit >= 0; bit-- {
		digit := int64(1) << bit
		fraction += digit
		x := [3]int64{fraction & 65535, fraction >> 16, whole}
		var y [6]int64
		multiply(x[:], x[:], y[:])
		if power == 2 {
			if y[4]+65536*y[5] >= prime {
				fraction -= digit
			}
		} else {
			var z [9]int64
			multiply(y[:], x[:], z[:])
			if z[6]+65536*z[7] >= prime {
				fraction -= digit
			}
		}
	}
	return fraction
}

func constants(k, h []int64) {
	var known []int64
	for prime := int64(2); len(known) < len(k); prime++ {
		isPrime := true
		for _, p := range known {
			if prime%p == 0 {
				isPrime = false
			}
		}
		if isPrime {
			k[len(known)] = root(prime, 3)
			if len(known) < len(h) {
				h[len(known)] = root(prime, 2)
			}
			known = append(known, prime)
		}
	}
}

func sha256(text []byte, length int) {
	var k, w [64]int64
	var h [8]int64
	constants(k[:], h[:])
	total := (length + 72) / 64 * 64
	text[length] = 128
	for i := length + 1; i < total; i++ {
		text[i] = 0
	}
	bits := int64(length) * 8
	for i := 0; i < 8; i++ {
		text[total-i-1] = byte(bits >> (8 * i) & 255)
	}
	for block := 0; block < total; block += 64 {
		for i := 0; i < 16; i++ {
			w[i] = int64(text[block+4*i])<<24 | int64(text[block+4*i+1])<<16 | int64(text[block+4*i+2])<<8 | int64(text[block+4*i+3])
		}
		for i := 16; i < 64; i++ {
			one := rotate(w[i-15], 7) ^ rotate(w[i-15], 18) ^ w[i-15]>>3
			two := rotate(w[i-2], 17) ^ rotate(w[i-2], 19) ^ w[i-2]>>10
			w[i] = (w[i-16] + one + w[i-7] + two) & 4294967295
		}
		s := h
		for i := 0; i < 64; i++ {
			one := rotate(s[4], 6) ^ rotate(s[4], 11) ^ rotate(s[4], 25)
			one += s[7] + k[i] + w[i] + (s[4]&s[5] ^ (4294967295-s[4])&s[6])
			two := rotate(s[0], 2) ^ rotate(s[0], 13) ^ rotate(s[0], 22)
			two += s[0]&s[1] ^ s[0]&s[2] ^ s[1]&s[2]
			s[7] = s[6]
			s[6] = s[5]
			s[5] = s[4]
			s[4] = (s[3] + one) & 4294967295
			s[3] = s[2]
			s[2] = s[1]
			s[1] = s[0]
			s[0] = (one + two) & 4294967295
		}
		for i := range h {
			h[i] = (h[i] + s[i]) & 4294967295
		}
	}
	for _, x := range h {
		fmt.Printf("%08x", x)
	}
}

func makeText(text []byte) {
	random := int64(1)
	left := int64(3)
	for i := range text {
		random = random * 48271 % 2147483647
		if left == 0 {
			text[i] = ' '
			left = 2 + random%4
		} else {
			text[i] = byte(97 + random/16%12)
			left--
		}
	}
}

func same(text []byte, a, b, n int) bool {
	for i := 0; i < n; i++ {
		if text[a+i] != text[b+i] {
			return false
		}
	}
	return true
}

func words(text []byte, head, next, first, length []int32) (int, int) {
	makeText(text)
	for i := range head {
		head[i] = 0
	}
	different, longest := 0, 0
	for i := 0; i < len(text); i++ {
		start := i
		hash := 0
		for i < len(text) && text[i] != ' ' {
			hash = (hash*31 + int(text[i])) & 65535
			i++
		}
		name := head[hash]
		chain := 0
		for name != 0 {
			chain++
			if int(length[name-1]) == i-start && same(text, int(first[name-1]), start, i-start) {
				break
			}
			name = next[name-1]
		}
		if name == 0 {
			first[different] = int32(start)
			length[different] = int32(i - start)
			next[different] = head[hash]
			different++
			head[hash] = int32(different)
		}
		longest = max(longest, chain)
	}
	return different, longest
}

func main() {
	choice := make([]byte, 1)
	os.Stdin.Read(choice)
	switch choice[0] {
	case '1':
		a := make([]int32, 5000000)
		result := 0
		for i := 0; i < 5; i++ {
			result = primes(a)
		}
		fmt.Print(result)
	case '2':
		fmt.Print(sort(make([]int32, 1000000)))
	case '3':
		a, b, c := make([]int32, 360000), make([]int32, 360000), make([]int32, 360000)
		result := int32(0)
		for i := 0; i < 2; i++ {
			result = matrix(600, a, b, c)
		}
		fmt.Print(result)
	case '4':
		text := make([]byte, 20000100)
		for i := range text {
			text[i] = byte((i + 1) & 127)
		}
		sha256(text, 20000000)
	case '5':
		n := 3000000
		different, longest := words(make([]byte, 20000000), make([]int32, 65536), make([]int32, n), make([]int32, n), make([]int32, n))
		fmt.Print(different, " ", longest)
	}
	fmt.Println()
}

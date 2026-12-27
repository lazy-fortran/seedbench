/* The five programs of core.f90 in the subset of C that C2 translates, with and without checks */
int get_byte();
void put_byte(int byte);

enum { NUMBERS = 5000000, SQUARE = 360000, BYTES = 20000100, LETTERS = 20000000, WORDS = 3000000, VALUES = 1000000, HASHES = 65536 };
int one[NUMBERS], two[WORDS], three[WORDS], four[HASHES];
char text[BYTES];

void put_number(int n)
{
  if (n > 9) put_number(n / 10);
  put_byte('0' + n % 10);
}

int primes(int size, int sieve[size])
{
  int i, j, count;
  for (i = 0; i < size; i = i + 1) sieve[i] = 1;
  count = 0;
  for (i = 2; i <= size; i = i + 1) {
    if (sieve[i - 1] == 1) {
      count = count + 1;
      for (j = i + i; j <= size; j = j + i) sieve[j - 1] = 0;
    }
  }
  return count;
}

void sink(int size, int a[size], int first, int last)
{
  int parent, child, value;
  parent = first;
  value = a[parent - 1];
  while (1) {
    child = 2 * parent;
    if (child > last) break;
    if (child < last && a[child] > a[child - 1]) child = child + 1;
    if (a[child - 1] <= value) break;
    a[parent - 1] = a[child - 1];
    parent = child;
  }
  a[parent - 1] = value;
}

int sort(int size, int a[size])
{
  int i, value, check;
  long random;
  random = 1;
  for (i = 0; i < size; i = i + 1) {
    random = random * 48271 % 2147483647;
    a[i] = random;
  }
  for (i = size / 2; i >= 1; i = i - 1) sink(size, a, i, size);
  for (i = size; i >= 2; i = i - 1) {
    value = a[0];
    a[0] = a[i - 1];
    a[i - 1] = value;
    sink(size, a, 1, i - 1);
  }
  check = 0;
  for (i = 0; i < size; i = i + 1) check = (check * 31 + a[i] % 1000) % 1000003;
  return check;
}

int matrix(int n, int size, int a[size], int b[size], int c[size])
{
  int i, j, k, sum, check;
  for (i = 0; i < n * n; i = i + 1) {
    a[i] = (i + 1) % 10;
    b[i] = (i + 1) % 7;
  }
  for (i = 0; i < n; i = i + 1) {
    for (j = 0; j < n; j = j + 1) {
      sum = 0;
      for (k = 0; k < n; k = k + 1) sum = sum + a[i * n + k] * b[k * n + j];
      c[i * n + j] = sum;
    }
  }
  check = 0;
  for (i = 0; i < n * n; i = i + 1) check = (check * 31 + c[i]) % 1000003;
  return check;
}

long rotate(long x, int n)
{
  return x >> n | x << 32 - n & 4294967295;
}

long power_of(long x, int power)
{
  if (power == 3) return x * x * x;
  return x * x;
}

void split(long whole, long fraction, int size, long x[size])
{
  x[0] = fraction & 65535;
  x[1] = fraction >> 16;
  x[2] = whole;
}

void multiply(int n, long a[n], int m, long b[m], int size, long c[size])
{
  int i, j;
  long carry;
  for (i = 0; i < size; i = i + 1) c[i] = 0;
  for (i = 0; i < n; i = i + 1) {
    carry = 0;
    for (j = 0; j < m; j = j + 1) {
      carry = carry + c[i + j] + a[i] * b[j];
      c[i + j] = carry & 65535;
      carry = carry >> 16;
    }
    c[i + m] = carry;
  }
}

long root(int prime, int power)
{
  long whole, fraction, digit, x[3], y[6], z[9];
  int bit;
  whole = 1;
  while (power_of(whole + 1, power) <= prime) whole = whole + 1;
  fraction = 0;
  for (bit = 31; bit >= 0; bit = bit - 1) {
    digit = 1;
    digit = digit << bit;
    fraction = fraction + digit;
    split(whole, fraction, 3, x);
    multiply(3, x, 3, x, 6, y);
    if (power == 2) {
      if (y[4] + 65536 * y[5] >= prime) fraction = fraction - digit;
    } else {
      multiply(6, y, 3, x, 9, z);
      if (z[6] + 65536 * z[7] >= prime) fraction = fraction - digit;
    }
  }
  return fraction;
}

void constants(int n, long k[n], int m, long h[m])
{
  int found, prime, i, is_prime, known[64];
  found = 0;
  prime = 1;
  while (found < n) {
    prime = prime + 1;
    is_prime = 1;
    for (i = 0; i < found; i = i + 1) if (prime % known[i] == 0) is_prime = 0;
    if (is_prime) {
      known[found] = prime;
      k[found] = root(prime, 3);
      if (found < m) h[found] = root(prime, 2);
      found = found + 1;
    }
  }
}

void put_digit(int n)
{
  if (n < 10) put_byte('0' + n);
  else put_byte('a' + n - 10);
}

void sha256(int size, char text[size], int length)
{
  long k[64], h[8], w[64], s[8], one, two, bits;
  int total, block, i;
  constants(64, k, 8, h);
  total = (length + 72) / 64 * 64;
  text[length] = 128;
  for (i = length + 1; i < total; i = i + 1) text[i] = 0;
  bits = length;
  bits = bits * 8;
  for (i = 0; i < 8; i = i + 1) text[total - i - 1] = bits >> 8 * i & 255;
  for (block = 0; block < total; block = block + 64) {
    for (i = 0; i < 16; i = i + 1) {
      one = text[block + 4 * i] & 255;
      w[i] = one << 24 | (text[block + 4 * i + 1] & 255) << 16 | (text[block + 4 * i + 2] & 255) << 8 | text[block + 4 * i + 3] & 255;
    }
    for (i = 16; i < 64; i = i + 1) {
      one = rotate(w[i - 15], 7) ^ rotate(w[i - 15], 18) ^ w[i - 15] >> 3;
      two = rotate(w[i - 2], 17) ^ rotate(w[i - 2], 19) ^ w[i - 2] >> 10;
      w[i] = w[i - 16] + one + w[i - 7] + two & 4294967295;
    }
    for (i = 0; i < 8; i = i + 1) s[i] = h[i];
    for (i = 0; i < 64; i = i + 1) {
      one = rotate(s[4], 6) ^ rotate(s[4], 11) ^ rotate(s[4], 25);
      one = one + s[7] + k[i] + w[i] + (s[4] & s[5] ^ 4294967295 - s[4] & s[6]);
      two = rotate(s[0], 2) ^ rotate(s[0], 13) ^ rotate(s[0], 22);
      two = two + (s[0] & s[1] ^ s[0] & s[2] ^ s[1] & s[2]);
      s[7] = s[6];
      s[6] = s[5];
      s[5] = s[4];
      s[4] = s[3] + one & 4294967295;
      s[3] = s[2];
      s[2] = s[1];
      s[1] = s[0];
      s[0] = one + two & 4294967295;
    }
    for (i = 0; i < 8; i = i + 1) h[i] = h[i] + s[i] & 4294967295;
  }
  for (block = 0; block < 8; block = block + 1) for (i = 28; i >= 0; i = i - 4) put_digit(h[block] >> i & 15);
}

void make_text(int size, char text[size])
{
  long random;
  int i, left;
  random = 1;
  left = 3;
  for (i = 0; i < size; i = i + 1) {
    random = random * 48271 % 2147483647;
    if (left == 0) {
      text[i] = ' ';
      left = 2 + random % 4;
    } else {
      text[i] = 97 + random / 16 % 12;
      left = left - 1;
    }
  }
}

int same(int size, char text[size], int a, int b, int n)
{
  int i;
  for (i = 0; i < n; i = i + 1) if (text[a + i] != text[b + i]) return 0;
  return 1;
}

void words(int size, char text[size], int hashes, int head[hashes], int n, int next[n], int first[n], int length[n])
{
  int different, longest, i, start, hash, name, chain;
  make_text(size, text);
  for (i = 0; i < hashes; i = i + 1) head[i] = 0;
  different = 0;
  longest = 0;
  for (i = 0; i < size; i = i + 1) {
    start = i;
    hash = 0;
    while (i < size && text[i] != ' ') {
      hash = hash * 31 + text[i] & 65535;
      i = i + 1;
    }
    name = head[hash];
    chain = 0;
    while (name != 0) {
      chain = chain + 1;
      if (length[name - 1] == i - start && same(size, text, first[name - 1], start, i - start)) break;
      name = next[name - 1];
    }
    if (name == 0) {
      first[different] = start;
      length[different] = i - start;
      next[different] = head[hash];
      different = different + 1;
      head[hash] = different;
    }
    if (chain > longest) longest = chain;
  }
  put_number(different);
  put_byte(' ');
  put_number(longest);
}

int main()
{
  int choice, i, result;
  choice = get_byte();
  if (choice == '1') {
    for (i = 0; i < 5; i = i + 1) result = primes(NUMBERS, one);
    put_number(result);
  }
  if (choice == '2') put_number(sort(VALUES, one));
  if (choice == '3') {
    for (i = 0; i < 2; i = i + 1) result = matrix(600, SQUARE, one, two, three);
    put_number(result);
  }
  if (choice == '4') {
    for (i = 0; i < BYTES; i = i + 1) text[i] = i + 1 & 127;
    sha256(BYTES, text, 20000000);
  }
  if (choice == '5') words(LETTERS, text, HASHES, four, WORDS, one, two, three);
  put_byte(10);
  return 0;
}

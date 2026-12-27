// The five programs of core.f90 in safe Rust
use std::io::{Read, Write};

fn primes(sieve: &mut [i32]) -> i32 {
    let n = sieve.len();
    sieve.fill(1);
    let mut count = 0;
    for i in 2..=n {
        if sieve[i - 1] == 1 {
            count += 1;
            for j in (i + i..=n).step_by(i) {
                sieve[j - 1] = 0;
            }
        }
    }
    count
}

fn sink(a: &mut [i32], first: usize, last: usize) {
    let mut parent = first;
    let value = a[parent - 1];
    loop {
        let mut child = 2 * parent;
        if child > last {
            break;
        }
        if child < last && a[child] > a[child - 1] {
            child += 1;
        }
        if a[child - 1] <= value {
            break;
        }
        a[parent - 1] = a[child - 1];
        parent = child;
    }
    a[parent - 1] = value;
}

fn sort(a: &mut [i32]) -> i32 {
    let n = a.len();
    let mut random = 1i64;
    for x in a.iter_mut() {
        random = random * 48271 % 2147483647;
        *x = random as i32;
    }
    for i in (1..=n / 2).rev() {
        sink(a, i, n);
    }
    for i in (2..=n).rev() {
        a.swap(0, i - 1);
        sink(a, 1, i - 1);
    }
    a.iter().fold(0, |check, x| (check * 31 + x % 1000) % 1000003)
}

fn matrix(n: usize, a: &mut [i32], b: &mut [i32], c: &mut [i32]) -> i32 {
    for i in 0..n * n {
        a[i] = (i as i32 + 1) % 10;
        b[i] = (i as i32 + 1) % 7;
    }
    for i in 0..n {
        for j in 0..n {
            let mut sum = 0;
            for k in 0..n {
                sum += a[i * n + k] * b[k * n + j];
            }
            c[i * n + j] = sum;
        }
    }
    c[..n * n].iter().fold(0, |check, x| (check * 31 + x) % 1000003)
}

fn rotate(x: i64, n: i32) -> i64 {
    x >> n | x << (32 - n) & 4294967295
}

fn power_of(x: i64, power: i32) -> i64 {
    if power == 3 { x * x * x } else { x * x }
}

fn multiply(a: &[i64], b: &[i64], c: &mut [i64]) {
    c.fill(0);
    for i in 0..a.len() {
        let mut carry = 0;
        for j in 0..b.len() {
            carry += c[i + j] + a[i] * b[j];
            c[i + j] = carry & 65535;
            carry >>= 16;
        }
        c[i + b.len()] = carry;
    }
}

fn root(prime: i64, power: i32) -> i64 {
    let mut whole = 1;
    while power_of(whole + 1, power) <= prime {
        whole += 1;
    }
    let mut fraction = 0;
    for bit in (0..32).rev() {
        let digit = 1i64 << bit;
        fraction += digit;
        let x = [fraction & 65535, fraction >> 16, whole];
        let mut y = [0; 6];
        multiply(&x, &x, &mut y);
        if power == 2 {
            if y[4] + 65536 * y[5] >= prime {
                fraction -= digit;
            }
        } else {
            let mut z = [0; 9];
            multiply(&y, &x, &mut z);
            if z[6] + 65536 * z[7] >= prime {
                fraction -= digit;
            }
        }
    }
    fraction
}

fn constants(k: &mut [i64], h: &mut [i64]) {
    let mut known: Vec<i64> = Vec::new();
    let mut prime = 1;
    while known.len() < k.len() {
        prime += 1;
        if known.iter().all(|p| prime % p != 0) {
            k[known.len()] = root(prime, 3);
            if known.len() < h.len() {
                h[known.len()] = root(prime, 2);
            }
            known.push(prime);
        }
    }
}

fn sha256(text: &mut [u8], length: usize) -> String {
    let (mut k, mut h) = ([0i64; 64], [0i64; 8]);
    constants(&mut k, &mut h);
    let total = (length + 72) / 64 * 64;
    text[length] = 128;
    text[length + 1..total].fill(0);
    let bits = length as i64 * 8;
    for i in 0..8 {
        text[total - i - 1] = (bits >> (8 * i) & 255) as u8;
    }
    let mut w = [0i64; 64];
    for block in (0..total).step_by(64) {
        for i in 0..16 {
            w[i] = (text[block + 4 * i] as i64) << 24
                | (text[block + 4 * i + 1] as i64) << 16
                | (text[block + 4 * i + 2] as i64) << 8
                | text[block + 4 * i + 3] as i64;
        }
        for i in 16..64 {
            let one = rotate(w[i - 15], 7) ^ rotate(w[i - 15], 18) ^ w[i - 15] >> 3;
            let two = rotate(w[i - 2], 17) ^ rotate(w[i - 2], 19) ^ w[i - 2] >> 10;
            w[i] = w[i - 16] + one + w[i - 7] + two & 4294967295;
        }
        let mut s = h;
        for i in 0..64 {
            let mut one = rotate(s[4], 6) ^ rotate(s[4], 11) ^ rotate(s[4], 25);
            one += s[7] + k[i] + w[i] + (s[4] & s[5] ^ 4294967295 - s[4] & s[6]);
            let mut two = rotate(s[0], 2) ^ rotate(s[0], 13) ^ rotate(s[0], 22);
            two += s[0] & s[1] ^ s[0] & s[2] ^ s[1] & s[2];
            s[7] = s[6];
            s[6] = s[5];
            s[5] = s[4];
            s[4] = s[3] + one & 4294967295;
            s[3] = s[2];
            s[2] = s[1];
            s[1] = s[0];
            s[0] = one + two & 4294967295;
        }
        for i in 0..8 {
            h[i] = h[i] + s[i] & 4294967295;
        }
    }
    h.iter().map(|x| format!("{x:08x}")).collect()
}

fn make_text(text: &mut [u8]) {
    let mut random = 1i64;
    let mut left = 3;
    for c in text.iter_mut() {
        random = random * 48271 % 2147483647;
        if left == 0 {
            *c = b' ';
            left = 2 + random % 4;
        } else {
            *c = (97 + random / 16 % 12) as u8;
            left -= 1;
        }
    }
}

fn same(text: &[u8], a: usize, b: usize, n: usize) -> bool {
    for i in 0..n {
        if text[a + i] != text[b + i] {
            return false;
        }
    }
    true
}

fn words(text: &mut [u8], head: &mut [i32], next: &mut [i32], first: &mut [i32], length: &mut [i32]) -> (i32, i32) {
    make_text(text);
    head.fill(0);
    let (mut different, mut longest) = (0, 0);
    let mut i = 0;
    while i < text.len() {
        let start = i;
        let mut hash = 0;
        while i < text.len() && text[i] != b' ' {
            hash = hash * 31 + text[i] as usize & 65535;
            i += 1;
        }
        let mut name = head[hash] as usize;
        let mut chain = 0;
        while name != 0 {
            chain += 1;
            if length[name - 1] as usize == i - start && same(text, first[name - 1] as usize, start, i - start) {
                break;
            }
            name = next[name - 1] as usize;
        }
        if name == 0 {
            first[different] = start as i32;
            length[different] = (i - start) as i32;
            next[different] = head[hash];
            different += 1;
            head[hash] = different as i32;
        }
        longest = longest.max(chain);
        i += 1;
    }
    (different as i32, longest)
}

fn main() {
    let mut choice = [0u8];
    std::io::stdin().read_exact(&mut choice).unwrap();
    let result = match choice[0] {
        b'1' => {
            let mut a = vec![0; 5000000];
            (0..5).map(|_| primes(&mut a)).last().unwrap().to_string()
        }
        b'2' => sort(&mut vec![0; 1000000]).to_string(),
        b'3' => {
            let (mut a, mut b, mut c) = (vec![0; 360000], vec![0; 360000], vec![0; 360000]);
            (0..2).map(|_| matrix(600, &mut a, &mut b, &mut c)).last().unwrap().to_string()
        }
        b'4' => {
            let mut text: Vec<u8> = (1..=20000100).map(|i| (i & 127) as u8).collect();
            sha256(&mut text, 20000000)
        }
        _ => {
            let n = 3000000;
            let r = words(&mut vec![0; 20000000], &mut vec![0; 65536], &mut vec![0; n], &mut vec![0; n], &mut vec![0; n]);
            format!("{} {}", r.0, r.1)
        }
    };
    writeln!(std::io::stdout(), "{result}").unwrap();
}

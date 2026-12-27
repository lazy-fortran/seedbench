// The five programs of core.f90 in Zig
const std = @import("std");
const c = struct {
    extern "c" fn printf(format: [*:0]const u8, ...) c_int;
    extern "c" fn putchar(byte: c_int) c_int;
    extern "c" fn getchar() c_int;
};

fn primes(sieve: []i32) i32 {
    const n = sieve.len;
    @memset(sieve, 1);
    var count: i32 = 0;
    var i: usize = 2;
    while (i <= n) : (i += 1) {
        if (sieve[i - 1] == 1) {
            count += 1;
            var j = i + i;
            while (j <= n) : (j += i) sieve[j - 1] = 0;
        }
    }
    return count;
}

fn sink(a: []i32, first: usize, last: usize) void {
    var parent = first;
    const value = a[parent - 1];
    while (true) {
        var child = 2 * parent;
        if (child > last) break;
        if (child < last and a[child] > a[child - 1]) child += 1;
        if (a[child - 1] <= value) break;
        a[parent - 1] = a[child - 1];
        parent = child;
    }
    a[parent - 1] = value;
}

fn sort(a: []i32) i32 {
    var random: i64 = 1;
    for (a) |*x| {
        random = @rem(random * 48271, 2147483647);
        x.* = @intCast(random);
    }
    var i = a.len / 2;
    while (i >= 1) : (i -= 1) sink(a, i, a.len);
    i = a.len;
    while (i >= 2) : (i -= 1) {
        const value = a[0];
        a[0] = a[i - 1];
        a[i - 1] = value;
        sink(a, 1, i - 1);
    }
    var check: i32 = 0;
    for (a) |x| check = @rem(check * 31 + @rem(x, 1000), 1000003);
    return check;
}

fn matrix(n: usize, a: []i32, b: []i32, d: []i32) i32 {
    for (0..n * n) |i| {
        a[i] = @intCast((i + 1) % 10);
        b[i] = @intCast((i + 1) % 7);
    }
    for (0..n) |i| {
        for (0..n) |j| {
            var sum: i32 = 0;
            for (0..n) |k| sum += a[i * n + k] * b[k * n + j];
            d[i * n + j] = sum;
        }
    }
    var check: i32 = 0;
    for (d[0 .. n * n]) |x| check = @rem(check * 31 + x, 1000003);
    return check;
}

fn rotate(x: i64, n: u5) i64 {
    return x >> n | x << (@as(u6, 32) - n) & 4294967295;
}

fn powerOf(x: i64, power: i32) i64 {
    return if (power == 3) x * x * x else x * x;
}

fn multiply(a: []const i64, b: []const i64, r: []i64) void {
    @memset(r, 0);
    for (a, 0..) |x, i| {
        var carry: i64 = 0;
        for (b, 0..) |y, j| {
            carry += r[i + j] + x * y;
            r[i + j] = carry & 65535;
            carry >>= 16;
        }
        r[i + b.len] = carry;
    }
}

fn root(prime: i64, power: i32) i64 {
    var whole: i64 = 1;
    while (powerOf(whole + 1, power) <= prime) whole += 1;
    var fraction: i64 = 0;
    var digit: i64 = 1 << 31;
    while (digit > 0) : (digit >>= 1) {
        fraction += digit;
        const x = [3]i64{ fraction & 65535, fraction >> 16, whole };
        var y: [6]i64 = undefined;
        multiply(&x, &x, &y);
        if (power == 2) {
            if (y[4] + 65536 * y[5] >= prime) fraction -= digit;
        } else {
            var z: [9]i64 = undefined;
            multiply(&y, &x, &z);
            if (z[6] + 65536 * z[7] >= prime) fraction -= digit;
        }
    }
    return fraction;
}

fn constants(k: []i64, h: []i64) void {
    var known: [64]i64 = undefined;
    var found: usize = 0;
    var prime: i64 = 1;
    while (found < k.len) {
        prime += 1;
        var is_prime = true;
        for (known[0..found]) |p| {
            if (@rem(prime, p) == 0) is_prime = false;
        }
        if (is_prime) {
            known[found] = prime;
            k[found] = root(prime, 3);
            if (found < h.len) h[found] = root(prime, 2);
            found += 1;
        }
    }
}

fn sha256(text: []u8, length: usize) void {
    var k: [64]i64 = undefined;
    var h: [8]i64 = undefined;
    var w: [64]i64 = undefined;
    constants(&k, &h);
    const total = (length + 72) / 64 * 64;
    text[length] = 128;
    @memset(text[length + 1 .. total], 0);
    var bits = length * 8;
    for (0..8) |i| {
        text[total - i - 1] = @intCast(bits & 255);
        bits >>= 8;
    }
    var block: usize = 0;
    while (block < total) : (block += 64) {
        for (0..16) |i| {
            w[i] = @as(i64, text[block + 4 * i]) << 24 | @as(i64, text[block + 4 * i + 1]) << 16 |
                @as(i64, text[block + 4 * i + 2]) << 8 | text[block + 4 * i + 3];
        }
        for (16..64) |i| {
            const one = rotate(w[i - 15], 7) ^ rotate(w[i - 15], 18) ^ w[i - 15] >> 3;
            const two = rotate(w[i - 2], 17) ^ rotate(w[i - 2], 19) ^ w[i - 2] >> 10;
            w[i] = (w[i - 16] + one + w[i - 7] + two) & 4294967295;
        }
        var s = h;
        for (0..64) |i| {
            var one = rotate(s[4], 6) ^ rotate(s[4], 11) ^ rotate(s[4], 25);
            one += s[7] + k[i] + w[i] + ((s[4] & s[5]) ^ ((4294967295 - s[4]) & s[6]));
            var two = rotate(s[0], 2) ^ rotate(s[0], 13) ^ rotate(s[0], 22);
            two += (s[0] & s[1]) ^ (s[0] & s[2]) ^ (s[1] & s[2]);
            s[7] = s[6];
            s[6] = s[5];
            s[5] = s[4];
            s[4] = (s[3] + one) & 4294967295;
            s[3] = s[2];
            s[2] = s[1];
            s[1] = s[0];
            s[0] = (one + two) & 4294967295;
        }
        for (0..8) |i| h[i] = (h[i] + s[i]) & 4294967295;
    }
    for (h) |x| _ = c.printf("%08lx", x);
}

fn makeText(text: []u8) void {
    var random: i64 = 1;
    var left: i64 = 3;
    for (text) |*x| {
        random = @rem(random * 48271, 2147483647);
        if (left == 0) {
            x.* = ' ';
            left = 2 + @rem(random, 4);
        } else {
            x.* = @intCast(97 + @rem(@divTrunc(random, 16), 12));
            left -= 1;
        }
    }
}

fn same(text: []const u8, a: usize, b: usize, n: usize) bool {
    for (0..n) |i| {
        if (text[a + i] != text[b + i]) return false;
    }
    return true;
}

fn words(text: []u8, head: []i32, next: []i32, first: []i32, length: []i32) void {
    makeText(text);
    @memset(head, 0);
    var different: usize = 0;
    var longest: i32 = 0;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const start = i;
        var hash: usize = 0;
        while (i < text.len and text[i] != ' ') : (i += 1) hash = (hash * 31 + text[i]) & 65535;
        var name: usize = @intCast(head[hash]);
        var chain: i32 = 0;
        while (name != 0) {
            chain += 1;
            if (length[name - 1] == i - start and same(text, @intCast(first[name - 1]), start, i - start)) break;
            name = @intCast(next[name - 1]);
        }
        if (name == 0) {
            first[different] = @intCast(start);
            length[different] = @intCast(i - start);
            next[different] = head[hash];
            different += 1;
            head[hash] = @intCast(different);
        }
        longest = @max(longest, chain);
    }
    _ = c.printf("%d %d", @as(c_int, @intCast(different)), longest);
}

pub fn main() !void {
    const heap = std.heap.c_allocator;
    switch (c.getchar()) {
        '1' => {
            const a = try heap.alloc(i32, 5000000);
            var result: i32 = 0;
            for (0..5) |_| result = primes(a);
            _ = c.printf("%d", result);
        },
        '2' => _ = c.printf("%d", sort(try heap.alloc(i32, 1000000))),
        '3' => {
            const a = try heap.alloc(i32, 360000);
            const b = try heap.alloc(i32, 360000);
            const d = try heap.alloc(i32, 360000);
            var result: i32 = 0;
            for (0..2) |_| result = matrix(600, a, b, d);
            _ = c.printf("%d", result);
        },
        '4' => {
            const text = try heap.alloc(u8, 20000100);
            for (text, 1..) |*x, i| x.* = @intCast(i & 127);
            sha256(text, 20000000);
        },
        else => {
            const n = 3000000;
            words(try heap.alloc(u8, 20000000), try heap.alloc(i32, 65536), try heap.alloc(i32, n), try heap.alloc(i32, n), try heap.alloc(i32, n));
        },
    }
    _ = c.putchar('\n');
}

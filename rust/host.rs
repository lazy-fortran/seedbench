// The four operations of R1 for a build with rustc
use std::cell::RefCell;
use std::io::{BufReader, Read, Stdin, Write};

thread_local! {
    static IN: RefCell<BufReader<Stdin>> = RefCell::new(BufReader::new(std::io::stdin()));
    static OUT: RefCell<Vec<u8>> = const { RefCell::new(Vec::new()) };
}

pub fn get_byte() -> i64 {
    let mut byte = [0u8];
    IN.with_borrow_mut(|f| if f.read(&mut byte).unwrap() == 0 { -1 } else { byte[0] as i64 })
}

pub fn put_byte(byte: usize) {
    OUT.with_borrow_mut(|o| o.push(byte as u8));
}

pub fn put_error_byte(byte: usize) {
    std::io::stderr().write_all(&[byte as u8]).unwrap();
}

pub fn stop(status: usize) {
    OUT.with_borrow(|o| std::io::stdout().write_all(o)).unwrap();
    std::process::exit(status as i32);
}

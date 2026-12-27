"""The four operations of py1 for a run with CPython"""
import sys

written = bytearray()


def get_byte() -> int:
    byte = sys.stdin.buffer.read(1)
    return byte[0] if byte else -1


def put_byte(byte: int) -> None:
    written.append(byte)


def put_error_byte(byte: int) -> None:
    sys.stderr.buffer.write(bytes([byte]))


def stop(status: int) -> None:
    sys.stdout.buffer.write(written)
    sys.stdout.buffer.flush()
    sys.stderr.flush()
    sys.exit(status)

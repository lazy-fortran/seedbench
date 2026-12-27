// The four operations of G1 for a build with the Go compiler
package main

import (
	"bufio"
	"os"
)

var in = bufio.NewReader(os.Stdin)
var outside = bufio.NewWriter(os.Stdout)

func get_byte() int {
	b, err := in.ReadByte()
	if err != nil {
		return -1
	}
	return int(b)
}

func put_byte(b int) { outside.WriteByte(byte(b)) }

func put_error_byte(b int) { os.Stderr.Write([]byte{byte(b)}) }

func stop(status int) {
	outside.Flush()
	os.Exit(status)
}

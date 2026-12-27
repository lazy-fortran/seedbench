/* The three operations of C1 for a build with another compiler */
#include <stdio.h>
#include <stdlib.h>
int get_byte(void) { return getchar(); }
void put_byte(int byte) { putchar(byte); }
void put_error_byte(int byte) { fputc(byte, stderr); }
void stop(int status) { fflush(stdout); exit(status); }

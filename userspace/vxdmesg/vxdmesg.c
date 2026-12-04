/* vxdmesg: print XNU's kernel message buffer (what dmesg shows on macOS), via libproc proc_kmsgbuf(). Root only. */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
int proc_kmsgbuf(void *buffer, uint32_t buffersize);
int main(void)
{
	uint32_t sz = 4u << 20;
	char *b = malloc(sz);
	if (!b) return 1;
	int n = proc_kmsgbuf(b, sz);
	if (n <= 0) { perror("proc_kmsgbuf"); return 1; }
	fwrite(b, 1, (size_t)n, stdout);
	return 0;
}

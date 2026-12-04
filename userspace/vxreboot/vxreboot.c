/*
 * vxreboot: clean reboot of iOS on sweet (no reboot/sysctl tools in the Renegade root).
 *   vxreboot [normal|recovery|fastboot]      default: normal
 *   vxreboot query                           print kern.sweet_reboot_mode, do nothing
 * Sets kern.sweet_reboot_mode (bsd/dev/sweet_reboot.c: PON/IMEM reboot reason, so ABL lands in recovery or
 * fastboot), calls sync(), then reboot(RB_AUTOBOOT): XNU syncs and unmounts the file systems and
 * sweet_reboot flushes the UFS cache (SYNCHRONIZE CACHE) before resetting. Root only.
 */
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/sysctl.h>
#define RB_AUTOBOOT 0   /* sys/reboot.h is not in the iOS SDK */

int reboot(int howto);

int main(int argc, char **argv)
{
	const char *mode = argc > 1 ? argv[1] : "normal";
	if (!strcmp(mode, "query")) {
		char q[32] = {0};
		size_t ql = sizeof(q) - 1;
		if (sysctlbyname("kern.sweet_reboot_mode", q, &ql, NULL, 0) != 0) {
			perror("sysctl kern.sweet_reboot_mode");
			return 1;
		}
		printf("kern.sweet_reboot_mode: %s\n", q);
		return 0;
	}
	if (strcmp(mode, "normal") && strcmp(mode, "recovery") && strcmp(mode, "fastboot") && strcmp(mode, "bootloader")) {
		fprintf(stderr, "usage: vxreboot [normal|recovery|fastboot]\n");
		return 2;
	}
	if (sysctlbyname("kern.sweet_reboot_mode", NULL, NULL, (void *)mode, strlen(mode) + 1) != 0) {
		perror("sysctl kern.sweet_reboot_mode");
		return 1;
	}
	char cur[32] = {0};
	size_t len = sizeof(cur) - 1;
	sysctlbyname("kern.sweet_reboot_mode", cur, &len, NULL, 0);
	printf("reboot mode: %s\n", cur);
	sync();
	sleep(1);
	sync();
	printf("rebooting\n");
	fflush(stdout);
	reboot(RB_AUTOBOOT);
	perror("reboot");
	return 1;
}

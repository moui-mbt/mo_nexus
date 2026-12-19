#include "moonbit.h"

#include <sys/types.h>
#include <unistd.h>

/*
 * The host's own OS pid. `host.status` and `host.json` carry it so operators
 * and discovering clients see the process the launcher recorded in host.pid.
 * The pid is always positive on POSIX targets.
 */
MOONBIT_FFI_EXPORT
int32_t monexus_host_process_pid(void) {
  return (int32_t)getpid();
}

#ifndef FANDECK_AUTH_H
#define FANDECK_AUTH_H

#include <stddef.h>
#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Runs `toolPath` as root using the deprecated-but-functional Authorization
/// Services helper-execution API. The caller owns *pipeOut and must read it to
/// EOF, then call fclose(). Returns 0 on success or the Authorization status.
int fandeck_run_as_admin(const char *toolPath,
                         char *const argv[],
                         FILE **pipeOut,
                         char *errorBuffer,
                         size_t errorBufferSize);

#ifdef __cplusplus
}
#endif

#endif

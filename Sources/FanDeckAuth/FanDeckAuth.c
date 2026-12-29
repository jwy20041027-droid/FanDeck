#include "FanDeckAuth.h"
#include <Security/Authorization.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>

typedef OSStatus (*FanDeckAXPFunction)(AuthorizationRef,
                                       const char *,
                                       AuthorizationFlags,
                                       char *const *,
                                       FILE **);

static void fandeck_set_error(char *buffer, size_t size, const char *text) {
    if (buffer == NULL || size == 0) { return; }
    snprintf(buffer, size, "%s", text);
}

int fandeck_run_as_admin(const char *toolPath,
                         char *const argv[],
                         FILE **pipeOut,
                         char *errorBuffer,
                         size_t errorBufferSize) {
    if (pipeOut != NULL) { *pipeOut = NULL; }
    if (toolPath == NULL) {
        fandeck_set_error(errorBuffer, errorBufferSize, "缺少助手路径");
        return errAuthorizationInvalidPointer;
    }

    AuthorizationRef auth = NULL;
    OSStatus status = AuthorizationCreate(NULL, kAuthorizationEmptyEnvironment,
                                          kAuthorizationFlagDefaults, &auth);
    if (status != errAuthorizationSuccess) {
        char message[256];
        snprintf(message, sizeof message,
                 "无法创建授权会话（AuthorizationCreate=%d）", (int)status);
        fandeck_set_error(errorBuffer, errorBufferSize, message);
        return (int)status;
    }

    dlerror();
    FanDeckAXPFunction execute = (FanDeckAXPFunction)dlsym(RTLD_DEFAULT, "AuthorizationExecuteWithPrivileges");
    if (execute == NULL) {
        const char *dlsymError = dlerror();
        char message[300];
        snprintf(message, sizeof message, "系统不提供管理员执行接口（%s）",
                 dlsymError != NULL ? dlsymError : "unknown");
        fandeck_set_error(errorBuffer, errorBufferSize, message);
        AuthorizationFree(auth, kAuthorizationFlagDefaults);
        return -1;
    }

    FILE *pipe = NULL;
    status = execute(auth, toolPath, kAuthorizationFlagDefaults, argv, &pipe);
    AuthorizationFree(auth, kAuthorizationFlagDefaults);

    if (status != errAuthorizationSuccess) {
        char message[256];
        snprintf(message, sizeof message, "管理员授权未完成（%d）", (int)status);
        fandeck_set_error(errorBuffer, errorBufferSize, message);
        if (pipe != NULL) { fclose(pipe); }
        return (int)status;
    }
    if (pipeOut != NULL) { *pipeOut = pipe; }
    return 0;
}

#pragma once
#include <stdint.h>
#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif
#ifdef __cplusplus
extern "C" {
#endif
typedef void (*C84MegaCallback)(void *context, int error, const char *result);
void *c84mega_create(const char *appKey, const char *cacheDirectory);
void c84mega_destroy(void *client);
void c84mega_login(void *client, const char *email, const char *password, const char *code, C84MegaCallback callback, void *context);
void c84mega_resume(void *client, const char *session, C84MegaCallback callback, void *context);
void c84mega_fetch(void *client, C84MegaCallback callback, void *context);
void c84mega_mkdir(void *client, const char *parent, const char *name, C84MegaCallback callback, void *context);
int64_t c84mega_size(void *client, const char *path);
void c84mega_list(void *client, const char *after, int32_t limit, C84MegaCallback callback, void *context);
void c84mega_upload(void *client, const char *local, const char *parent, const char *name, C84MegaCallback callback, void *context);
void c84mega_download(void *client, const char *path, const char *local, int64_t expectedSize, C84MegaCallback callback, void *context);
// Only an exact, unversioned file in the connection-test namespace, by upload handle.
void c84mega_remove_probe(void *client, const char *filename, uint64_t handle, C84MegaCallback callback, void *context);
void c84mega_cancel(void *client);
#ifdef __cplusplus
}
#endif

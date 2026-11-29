// libghost_mpv.so: the seven libmpv functions media_kit_video's plugin calls, passed on to whichever libmpv this
// computer has. The plugin is built against one libmpv and asks for it by that name: libmpv.so.1 where it was built on
// Ubuntu 22.04, which Ubuntu 24.04, Debian 13 and Fedora no longer have (they have libmpv.so.2), so the app would not
// start there ("error while loading shared libraries: libmpv.so.1", Ubuntu 24.04, 2026-11-29). linux/CMakeLists.txt
// points the plugin at this library in place of libmpv.so.N, and this finds libmpv when the plugin first draws a
// video.
//
// libmpv 2 removed old functions and kept these seven as they were, so either one serves. The library chosen is the
// one media_kit's Dart side already opened (media_kit/lib/src/player/native/core/native_library.dart tries libmpv.so,
// libmpv.so.2, libmpv.so.1, in that order), so the player and its pictures come from the same libmpv. It opens one
// itself, in that same order, only where none is open yet.
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

namespace {

const char* const kNames[] = {"libmpv.so", "libmpv.so.2", "libmpv.so.1"};

void* handle = nullptr;
const char* opened = nullptr;

void* Libmpv() {
  if (handle != nullptr) return handle;
  for (const char* name : kNames) {
    handle = dlopen(name, RTLD_LAZY | RTLD_NOLOAD);
    if (handle != nullptr) {
      opened = name;
      return handle;
    }
  }
  for (const char* name : kNames) {
    handle = dlopen(name, RTLD_LAZY);
    if (handle != nullptr) {
      opened = name;
      return handle;
    }
  }
  return nullptr;
}

void* Find(const char* symbol) {
  void* lib = Libmpv();
  void* fn = lib != nullptr ? dlsym(lib, symbol) : nullptr;
  if (fn == nullptr) {
    fprintf(stderr, "ghost_mpv: no %s (%s); install libmpv2 or libmpv1\n", symbol,
            lib != nullptr ? opened : "no libmpv.so, libmpv.so.2 or libmpv.so.1 found");
    abort();
  }
  return fn;
}

}  // namespace

#define GHOST_MPV_EXPORT extern "C" __attribute__((visibility("default")))

// Which libmpv it found, opening one if it has not yet: for the build's own check (.github/workflows/linux.yml).
GHOST_MPV_EXPORT const char* ghost_mpv_library() {
  return Libmpv() != nullptr ? opened : nullptr;
}

GHOST_MPV_EXPORT int mpv_get_property(void* ctx, const char* name, int format, void* data) {
  static auto fn = reinterpret_cast<int (*)(void*, const char*, int, void*)>(Find("mpv_get_property"));
  return fn(ctx, name, format, data);
}

GHOST_MPV_EXPORT void mpv_free_node_contents(void* node) {
  static auto fn = reinterpret_cast<void (*)(void*)>(Find("mpv_free_node_contents"));
  fn(node);
}

GHOST_MPV_EXPORT int mpv_set_option_string(void* ctx, const char* name, const char* data) {
  static auto fn = reinterpret_cast<int (*)(void*, const char*, const char*)>(Find("mpv_set_option_string"));
  return fn(ctx, name, data);
}

GHOST_MPV_EXPORT int mpv_render_context_create(void** res, void* mpv, void* params) {
  static auto fn = reinterpret_cast<int (*)(void**, void*, void*)>(Find("mpv_render_context_create"));
  return fn(res, mpv, params);
}

GHOST_MPV_EXPORT void mpv_render_context_free(void* ctx) {
  static auto fn = reinterpret_cast<void (*)(void*)>(Find("mpv_render_context_free"));
  fn(ctx);
}

GHOST_MPV_EXPORT int mpv_render_context_render(void* ctx, void* params) {
  static auto fn = reinterpret_cast<int (*)(void*, void*)>(Find("mpv_render_context_render"));
  return fn(ctx, params);
}

GHOST_MPV_EXPORT void mpv_render_context_set_update_callback(void* ctx, void (*callback)(void*), void* callback_ctx) {
  static auto fn = reinterpret_cast<void (*)(void*, void (*)(void*), void*)>(
      Find("mpv_render_context_set_update_callback"));
  fn(ctx, callback, callback_ctx);
}

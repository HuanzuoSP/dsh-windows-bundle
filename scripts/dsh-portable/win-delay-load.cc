// MinGW-w64 counterpart of the vendored node-gyp delay-load hook used by
// apps/desktop/native/shared-texture/win-delay-load.cc (which is MSVC-only).
// Redirects the addon's delay-loaded "node.exe" import to the current process
// image so the addon works when the Electron host is renamed.
#define HOST_BINARY "node.exe"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <windows.h>
#include <delayimp.h>
#include <string.h>

static FARPROC WINAPI load_exe_hook(unsigned int event, DelayLoadInfo* info) {
  HMODULE m;
  if (event != dliNotePreLoadLibrary) return NULL;
  if (_stricmp(info->szDll, HOST_BINARY) != 0) return NULL;
  m = GetModuleHandle(TEXT("libnode.dll"));
  if (m == NULL) m = GetModuleHandle(NULL);
  return (FARPROC)m;
}

extern "C" PfnDliHook __pfnDliNotifyHook2 = load_exe_hook;

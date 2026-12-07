# Aften 0.0.8 (vendored for NFS_SURROUND=ac3)
A/52 (Dolby Digital / AC-3) encoder by Justin Ruggles, Prakash Punnoor et al. LGPL 2.1 (see COPYING).
Source: https://downloads.sourceforge.net/project/aften/aften/0.0.8/aften-0.0.8.tar.bz2
(sha256 87cc847233bb92fbd5bed49e2cdd6932bb58504aeaefbfd20ecfbeb9532f0c0a). Only libaften/ + common.h + bswap.h kept.
Local changes (LGPL notice):
- config.h written by hand (no SIMD, single thread).
- libaften/cpu_caps.h: no-op apply_simd_restrictions() for builds without SIMD (upstream left it undeclared).
- coupling.c/.h removed (not in upstream's own build list).
Built as the static library nfs_aften (tools/wiiu/tekken/runtime/CMakeLists.txt).
- libaften/aften.h: `AFTEN_STATIC` (set by runtime/CMakeLists.txt) skips __declspec(dllimport) so the static library links on Windows.

# MSYS2 Runtime Corresponding Source

The patched MSYS2 runtime in this bundle corresponds to the source archive
published with the same DSH 雨霁 release. The release includes the archive as
a separate asset named:

```text
msys2-runtime-sources-<runtimeVersion>-<shortRuntimeCommit>.tar.gz
```

The archive is generated from the locked build inputs and contains:

- the pinned `MSYS2-packages/msys2-runtime` recipe;
- the generated build recipe with the DSH patch and PKGBUILD checksum;
- the Cygwin/MSYS2 runtime source downloaded by `makepkg` into `source-cache/`;
- the DSH runtime patch and the build scripts used to produce the runtime.

The runtime and Cygwin source are licensed under GPL-3.0-or-later; the full
license text is included at `LICENSES/MSYS2-runtime/GPL-3.0-or-later.txt`.
Upstream sources:

- https://github.com/msys2/MSYS2-packages
- https://github.com/cygwin/cygwin

This is a community distribution of a patched runtime and is not an official
MSYS2 release.

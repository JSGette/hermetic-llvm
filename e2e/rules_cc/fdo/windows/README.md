# Windows FdoTrain regression checks

The MSVC tests verify physical, generated runfiles (a DLL, a directory
artifact, and regular/root symlink targets) in IR and post-inlining CS training.
The workload's own inputs remain explicit. Source runfiles are not added as
physical inputs.

The MinGW runtime target builds **unmodified Ninja 1.13.1** and uses its actual
`-t msvc -e` path. A compiler probe stands in for Clang: it succeeds only if
its installed SDK contains a sibling include tree. The program's runfiles
map a generated `bin/clang.exe` under `install/bin/clang.exe`; the workload
supplies a complete installation and puts it on PATH. The analysis test
asserts that the incomplete compiler remains a runfile but is not a direct
FdoTrain input, and that the workload's complete SDK is an explicit input.

From `e2e/rules_cc` on a Linux host with Bazel 9.3.2 and the MSVC dependencies
available:

```sh
bazel test \
  --repo_env=BAZEL_MSVC_RUNTIME_VISUAL_STUDIO_EULA=1 \
  --repo_env=BAZEL_WINDOWS_SDK_EULA=1 \
  //fdo/windows:msvc_ir_inputs_test \
  //fdo/windows:msvc_cs_inputs_test \
  //fdo/windows:mingw_ninja_inputs_test
```

On a Windows x64 worker, use the matching target and execution platform
(choose `windows_aarch64_msvc` for ARM64 MSVC):

```sh
bazel build \
  --host_platform=@llvm//platforms:windows_x86_64_msvc \
  --platforms=@llvm//platforms:windows_x86_64_msvc \
  --repo_env=BAZEL_MSVC_RUNTIME_VISUAL_STUDIO_EULA=1 \
  --repo_env=BAZEL_WINDOWS_SDK_EULA=1 \
  --features=-dynamic_link_msvcrt --features=static_link_msvcrt \
  //fdo/windows:msvc_ir //fdo/windows:msvc_cs
```

For the Ninja runtime replay, use an **isolated** Windows x64 action worker
with the GNU ABI and only declared inputs staged:

```sh
bazel build \
  --host_platform=@llvm//platforms:windows_x86_64 \
  --platforms=@llvm//platforms:windows_x86_64 \
  //fdo/windows:mingw_ninja_ir
```

A non-isolated local execroot can expose the adjacent compiler irrespective
of the declared input set, so the MinGW runtime replay is not a reliable
local no-sandbox check. The analysis test gates CI independently of that
execution environment. The compiler probe models SDK layout and search
order, not Clang's actual header search implementation.

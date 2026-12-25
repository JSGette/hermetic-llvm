"""Runfiles and action assertions for Windows training regressions."""

load("@bazel_lib//lib:copy_file.bzl", "COPY_FILE_TOOLCHAINS", "copy_file_action")
load("@bazel_skylib//lib:unittest.bzl", "analysistest")

def _mapped_data_impl(ctx):
    return [DefaultInfo(runfiles = ctx.runfiles(
        symlinks = {ctx.attr.symlink_name: ctx.file.symlink},
        root_symlinks = {ctx.attr.root_symlink_name: ctx.file.root_symlink} if ctx.file.root_symlink else {},
    ))]

mapped_data = rule(
    implementation = _mapped_data_impl,
    attrs = {
        "symlink": attr.label(mandatory = True, allow_single_file = True),
        "symlink_name": attr.string(mandatory = True),
        "root_symlink": attr.label(allow_single_file = True),
        "root_symlink_name": attr.string(),
    },
)

def _sdk_impl(ctx):
    # The same compiler probe is used for both layouts. Only install/bin has headers.
    compiler = ctx.actions.declare_file("install/bin/clang.exe")
    copy_file_action(ctx, ctx.executable.compiler, compiler)
    header = ctx.actions.declare_file("install/x86_64-w64-mingw32/include/stdio.h")
    ctx.actions.write(header, "SDK marker")
    env = ctx.outputs.env
    ctx.actions.write(env, "PATH=" + compiler.dirname.replace("/", "\\") + "\000\000")
    return [DefaultInfo(files = depset([compiler, header, env]))]

sdk = rule(
    implementation = _sdk_impl,
    attrs = {
        "compiler": attr.label(executable = True, cfg = "target", mandatory = True),
        "env": attr.output(mandatory = True),
    },
    toolchains = COPY_FILE_TOOLCHAINS,
)

def _adjacent_compiler_impl(ctx):
    out = ctx.actions.declare_file("bin/clang.exe")
    copy_file_action(ctx, ctx.executable.compiler, out)
    return [DefaultInfo(files = depset([out]))]

adjacent_compiler = rule(
    implementation = _adjacent_compiler_impl,
    attrs = {"compiler": attr.label(executable = True, cfg = "target", mandatory = True)},
    toolchains = COPY_FILE_TOOLCHAINS,
)

_TrainActionsInfo = provider(
    doc = "Training actions and the program runfiles they consume.",
    fields = ["actions", "runfiles_targets"],
)

def _training_actions_impl(target, ctx):
    actions = [a for a in target.actions if a.mnemonic == "FdoTrain"]
    runfiles_targets = []
    program = getattr(ctx.rule.attr, "program", None)
    if program:
        [program] = program
        runfiles = program[DefaultInfo].default_runfiles
        runfiles_targets = [
            s.target_file.path
            for s in runfiles.symlinks.to_list() + runfiles.root_symlinks.to_list()
        ]
    collection = getattr(ctx.rule.attr, "collection", None)
    if collection:
        actions.extend(collection[_TrainActionsInfo].actions)
        runfiles_targets.extend(collection[_TrainActionsInfo].runfiles_targets)
    return [_TrainActionsInfo(actions = actions, runfiles_targets = runfiles_targets)]

_training_actions = aspect(
    implementation = _training_actions_impl,
    attr_aspects = ["collection"],
)

def _training_inputs_impl(ctx):
    env = analysistest.begin(ctx)
    info = analysistest.target_under_test(env)[_TrainActionsInfo]
    actions = info.actions
    if len(actions) != 1:
        fail("Expected one FdoTrain action, got %d" % len(actions))
    action = actions[0]
    paths = [f.path for f in action.inputs.to_list()]
    exe = action.argv[0].replace("\\", "/")
    if not exe.endswith(ctx.attr.executable_suffix):
        fail("Unexpected training executable: %s" % exe)

    if exe.endswith("/bin/ninja.exe"):
        # An explicit compiler path would bypass the SDK search under test.
        args = [arg.replace("\\", "/") for arg in action.argv[1:]]
        env_files = [path for path in paths if path.endswith("/sdk.env")]
        if len(env_files) != 1 or args != ["-t", "msvc", "-e", env_files[0], "--", "clang.exe"]:
            fail("Expected Ninja to resolve clang.exe through the workload PATH, got %s" % args)

    # Match exact physical paths, not a path under the implicit runfiles tree.
    root = exe.removesuffix(ctx.attr.executable_suffix)
    for path in ctx.attr.mapped:
        if root + path not in info.runfiles_targets:
            fail("Fixture is missing mapped runfile %s" % (root + path))
    for path in ctx.attr.present:
        if root + path not in paths:
            fail("Missing direct FdoTrain input: %s; inputs: %s" % (root + path, paths))
    for path in ctx.attr.absent:
        if root + path in paths:
            fail("Unexpected direct FdoTrain input: %s" % (root + path))
    for path in ctx.attr.absent_source:
        if path in paths:
            fail("Unexpected direct source runfile input: %s" % path)
    for suffix in ctx.attr.input_suffixes:
        if not any([p.endswith(suffix) and ".runfiles/" not in p for p in paths]):
            fail("Missing explicit workload input %s" % suffix)
    return analysistest.end(env)

def _settings(platform):
    return {
        "//command_line_option:platforms": [str(Label(platform))],
        "//command_line_option:extra_execution_platforms": [
            str(Label("@platforms//host")),
            str(Label(platform)),
        ],
        "//command_line_option:modify_execution_info": [],
    }

_ATTRS = {
    "executable_suffix": attr.string(mandatory = True),
    "present": attr.string_list(),
    "mapped": attr.string_list(),
    "absent": attr.string_list(),
    "absent_source": attr.string_list(),
    "input_suffixes": attr.string_list(),
}

msvc_training_inputs_test = analysistest.make(
    _training_inputs_impl,
    attrs = _ATTRS,
    config_settings = _settings("@llvm//platforms:windows_x86_64_msvc"),
    extra_target_under_test_aspects = [_training_actions],
)

mingw_training_inputs_test = analysistest.make(
    _training_inputs_impl,
    attrs = _ATTRS,
    config_settings = _settings("@llvm//platforms:windows_x86_64"),
    extra_target_under_test_aspects = [_training_actions],
)

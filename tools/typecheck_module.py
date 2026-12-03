#!/usr/bin/env python3
"""Checks that one Swift module of the app compiles, in seconds instead of the quarter of an hour a full build takes.

Bazel writes the exact swiftc command of every module it built to `bazel-bin/<module>/<Name>.swiftmodule-0.params`.
This replays that command with `-typecheck`, on the sources as they are now (new files in the same folders count).
It needs one successful build of the app first, and it does not touch Bazel's outputs.

    python3 tools/typecheck_module.py Swiftgram/SGSettingsUI
    python3 tools/typecheck_module.py submodules/Display --emit              # writes a fresh Display.swiftmodule
    python3 tools/typecheck_module.py submodules/AvatarNode --overlay Display # uses the fresh Display module first
    python3 tools/typecheck_module.py <module> --overlay Display --auto        # also emits modules whose interface is gone

A module that depends on a module you changed has to be checked with `--overlay <Name>` after `<Name> --emit`, or it
still sees the old interface. Only modules built as a single Swift library with a params file are supported.
"""
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRATCH = Path(tempfile.gettempdir()) / "ayugram-typecheck"


def run(*args: str) -> str:
    return subprocess.check_output(args, text=True).strip()


def check(module: str, emit: bool, overlays: list, auto: bool, depth: int = 0) -> tuple:
    """Returns (exit code, error lines, full output). With auto, a module whose Swift interface is missing from Bazel's
    outputs (an interrupted build deletes them) is emitted first and the check is retried."""
    name = module.rsplit("/", 1)[-1]

    bin_link = ROOT / "bazel-bin"
    if not bin_link.exists():
        sys.exit("bazel-bin is missing: build the app once first")
    bin_directory = Path(os.path.realpath(bin_link))
    execroot = bin_directory.parents[2]  # <execroot>/bazel-out/<config>/bin
    config = "/".join(bin_directory.parts[-3:])
    params = bin_directory / module / f"{name}.swiftmodule-0.params"
    if not params.exists():
        sys.exit(f"no swiftc params for {module}: {params}")

    sdk = run("xcrun", "--sdk", "iphoneos", "--show-sdk-path")
    developer = run("xcode-select", "-p")
    lines = params.read_text().split("\n")

    drop_with_argument = {"-output-file-map", "-emit-module-path", "-emit-const-values-path", "-debug-prefix-map", "-file-prefix-map", "-num-threads", "-file-compilation-dir", "-module-cache-path"}
    drop_flag = {"-emit-object", "-Osize", "-Os", "-g", "-static", "-disable-sandbox", "-avoid-emit-module-source-info", "-no-verify-emitted-module-interface"}
    drop_frontend = {"-no-clang-module-breadcrumbs", "-internalize-at-link", "-no-serialize-debugging-options", "-color-diagnostics", "-const-gather-protocols-file"}

    kept = []
    index = 0
    while index < len(lines):
        line = lines[index]
        if line == "":
            index += 1
        elif line == "-Xcc":
            kept += [line, lines[index + 1]]
            index += 2
        elif line in drop_with_argument:
            index += 2
        elif line in drop_flag or line.startswith("-Xwrapped-swift="):
            index += 1
        elif line == "-Xfrontend" and index + 1 < len(lines) and lines[index + 1] in drop_frontend:
            index += 4 if lines[index + 1] == "-const-gather-protocols-file" else 2
        else:
            kept.append(line.replace("__BAZEL_XCODE_SDKROOT__", sdk).replace("__BAZEL_XCODE_DEVELOPER_DIR__", developer))
            index += 1

    # The sources: the ones Bazel compiled (a path with a space comes quoted), plus new .swift files in the same folders.
    def bare(line: str) -> str:
        return line.strip("\"'")

    known = [line for line in kept if not line.startswith("-") and bare(line).endswith(".swift")]
    # Files deleted since the build are still in Bazel's params.
    gone = [line for line in known if not (execroot / bare(line)).exists()]
    known = [line for line in known if line not in gone]
    kept = [line for line in kept if line not in gone]
    known_paths = {bare(line) for line in known}
    fresh = []
    for folder in sorted({os.path.dirname(bare(line)) for line in known}):
        directory = execroot / folder
        if directory.is_dir():
            for entry in sorted(os.listdir(directory)):
                path = f"{folder}/{entry}"
                if entry.endswith(".swift") and path not in known_paths:
                    fresh.append(f'"{path}"' if " " in path else path)
    kept = [line for line in kept if line not in known] + known + fresh

    SCRATCH.mkdir(parents=True, exist_ok=True)
    module_cache = SCRATCH / "modcache"
    module_cache.mkdir(exist_ok=True)
    first_include = next((i for i, line in enumerate(kept) if line.startswith("-I")), 0)
    kept[first_include:first_include] = [f"-I{SCRATCH / overlay}" for overlay in overlays]
    kept += ["-module-cache-path", str(module_cache)]
    if emit:
        target = SCRATCH / name
        target.mkdir(exist_ok=True)
        kept += ["-emit-module", "-emit-module-path", str(target / f"{name}.swiftmodule")]
    else:
        kept += ["-typecheck"]
    params_file = SCRATCH / f"{name}.params"
    def quoted(line: str) -> str:
        # swiftc reads the file with its own rules: one argument per line is Bazel's, so a path with a space needs quotes.
        if " " in line and not (line.startswith('"') and line.endswith('"')):
            return '"' + line.replace("\\", "\\\\").replace('"', '\\"') + '"'
        return line

    params_file.write_text("\n".join(quoted(line) for line in kept) + "\n")

    result = subprocess.run(["xcrun", "swiftc", f"@{params_file}"], cwd=execroot, capture_output=True, text=True)
    output = (result.stdout or "") + (result.stderr or "")
    missing = re.search(r"missing required modules?:? ((?:'\w+'(?:, )?)+)", output)
    if auto and missing and depth < 60:
        progressed = False
        for wanted in re.findall(r"'(\w+)'", missing.group(1)):
            if wanted in overlays:
                continue
            found = next((line[2:] for line in lines if line.startswith("-I") and line.rstrip("/").endswith("/" + wanted)), None)
            if not found:
                continue
            code, _, _ = check(found.split(f"{config}/", 1)[-1], True, overlays, auto, depth + 1)
            if code == 0:
                overlays.append(wanted)
                progressed = True
        if progressed:
            return check(module, emit, overlays, auto, depth + 1)
    errors = [line.replace(f"{execroot}/", "") for line in output.split("\n") if ": error:" in line]
    return result.returncode, errors, output


def main() -> None:
    arguments = sys.argv[1:]
    if not arguments:
        sys.exit(__doc__)
    module = arguments.pop(0).strip("/")
    emit = "--emit" in arguments
    auto = "--auto" in arguments
    overlays = [arguments[i + 1] for i, value in enumerate(arguments) if value == "--overlay" and i + 1 < len(arguments)]
    code, errors, output = check(module, emit, overlays, auto)
    print(f"{module}: exit {code}, {len(errors)} errors")
    for line in errors[:60]:
        print(line)
    if code != 0 and not errors:
        print(output[-3000:])
    sys.exit(1 if code != 0 else 0)


main()

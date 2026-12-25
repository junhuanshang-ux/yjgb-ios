#!/usr/bin/env python3
"""Generate YingJiGuangBo.xcodeproj without requiring Xcode or third-party tools.

Layout (relative to ios/):
  YingJiGuangBo/App/*.swift, Info.plist
  YingJiGuangBo/Core/*.swift
  YingJiGuangBo/Assets.xcassets            (AppIcon / AccentColor)
  YingJiGuangBo/web/                       (folder reference -> copied into app bundle as web/)

Run after adding/removing Swift files:
  python3 scripts/generate_xcodeproj.py
"""
from __future__ import annotations

from pathlib import Path
import hashlib
import shutil

ROOT = Path(__file__).resolve().parent.parent
PROJECT_DIR = ROOT / "YingJiGuangBo.xcodeproj"
SOURCE_ROOT = ROOT / "YingJiGuangBo"
TARGET_NAME = "YingJiGuangBo"
BUNDLE_ID = "com.aba.yingjiguangbo"
INFO_PLIST = "App/Info.plist"
MARKETING_VERSION = "2.1"
BUILD_VERSION = "21"
DEPLOYMENT_TARGET = "15.0"


def uid(key: str) -> str:
    return hashlib.sha1(key.encode("utf-8")).hexdigest().upper()[:24]


def relative_files() -> list[Path]:
    files = []
    for path in sorted(SOURCE_ROOT.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(SOURCE_ROOT)
        if rel.parts[0] in {"Assets.xcassets", "web"}:
            continue
        if path.suffix in {".swift"} or rel == Path(INFO_PLIST):
            files.append(rel)
    return files


def directory_children(relative_dir: Path | None, all_files: list[Path]) -> tuple[list[str], list[str]]:
    directories: set[str] = set()
    filenames: list[str] = []
    for relative in all_files:
        parent = relative.parent
        if relative_dir is None:
            if parent == Path("."):
                filenames.append(relative.name)
            else:
                directories.add(relative.parts[0])
            continue
        if parent == relative_dir:
            filenames.append(relative.name)
            continue
        try:
            remainder = parent.relative_to(relative_dir)
        except ValueError:
            continue
        if remainder.parts:
            directories.add(remainder.parts[0])
    return sorted(directories), sorted(filenames)


def group_id(relative_dir: Path) -> str:
    return uid(f"group:{relative_dir.as_posix()}")


def file_id(relative: Path) -> str:
    return uid(f"file:{relative.as_posix()}")


def build_id(relative: Path) -> str:
    return uid(f"build:{relative.as_posix()}")


def file_type(path: Path) -> str:
    return {
        ".swift": "sourcecode.swift",
        ".plist": "text.plist.xml",
    }.get(path.suffix, "text")


PROJECT = uid("project")
MAIN_GROUP = uid("group:main")
PRODUCTS_GROUP = uid("group:products")
PRODUCT_REF = uid("product")
TARGET = uid("target")
SOURCES_PHASE = uid("phase:sources")
FRAMEWORKS_PHASE = uid("phase:frameworks")
RESOURCES_PHASE = uid("phase:resources")
PROJECT_CONFIG_LIST = uid("configlist:project")
TARGET_CONFIG_LIST = uid("configlist:target")
PROJECT_DEBUG = uid("config:project:debug")
PROJECT_RELEASE = uid("config:project:release")
TARGET_DEBUG = uid("config:target:debug")
TARGET_RELEASE = uid("config:target:release")

ASSETS = Path("Assets.xcassets")
WEB = Path("web")


def main() -> None:
    if PROJECT_DIR.exists():
        shutil.rmtree(PROJECT_DIR)

    files = relative_files()
    swift_files = [path for path in files if path.suffix == ".swift"]
    info_plist = Path(INFO_PLIST)

    if info_plist not in files:
        raise SystemExit(f"missing {SOURCE_ROOT / INFO_PLIST}")
    if not (SOURCE_ROOT / ASSETS).is_dir():
        raise SystemExit(f"missing {SOURCE_ROOT / ASSETS}")
    if not (SOURCE_ROOT / WEB / "index.html").is_file():
        raise SystemExit(f"missing {SOURCE_ROOT / WEB / 'index.html'} (copy web/dist here)")

    all_groups = [Path(".")]
    for path in files:
        for parent in path.parents:
            if parent != Path("."):
                all_groups.append(parent)
    all_groups = sorted(set(all_groups), key=lambda item: (len(item.parts), item.as_posix()))

    def children_for(relative_dir: Path) -> list[str]:
        dirs, filenames = directory_children(None if relative_dir == Path(".") else relative_dir, files)
        result = [
            group_id(Path(name) if relative_dir == Path(".") else relative_dir / name)
            for name in dirs
        ]
        result.extend(
            file_id(Path(name) if relative_dir == Path(".") else relative_dir / name)
            for name in filenames
        )
        if relative_dir == Path("."):
            result.append(file_id(ASSETS))
            result.append(file_id(WEB))
        return result

    lines: list[str] = []
    lines.append("// !$*UTF8*$!")
    lines.append("{")
    lines.append("\tarchiveVersion = 1;")
    lines.append("\tclasses = {")
    lines.append("\t};")
    lines.append("\tobjectVersion = 56;")
    lines.append("\tobjects = {")

    # PBXBuildFile
    lines.append("")
    lines.append("/* Begin PBXBuildFile section */")
    for relative in swift_files:
        lines.append(
            f"\t\t{build_id(relative)} /* {relative.name} in Sources */ = {{isa = PBXBuildFile; "
            f"fileRef = {file_id(relative)} /* {relative.name} */; }};"
        )
    lines.append(
        f"\t\t{build_id(ASSETS)} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; "
        f"fileRef = {file_id(ASSETS)} /* Assets.xcassets */; }};"
    )
    lines.append(
        f"\t\t{build_id(WEB)} /* web in Resources */ = {{isa = PBXBuildFile; "
        f"fileRef = {file_id(WEB)} /* web */; }};"
    )
    lines.append("/* End PBXBuildFile section */")

    # PBXFileReference
    lines.append("")
    lines.append("/* Begin PBXFileReference section */")
    for relative in files:
        lines.append(
            f"\t\t{file_id(relative)} /* {relative.name} */ = {{isa = PBXFileReference; "
            f"lastKnownFileType = {file_type(relative)}; path = {relative.name}; sourceTree = \"<group>\"; }};"
        )
    lines.append(
        f"\t\t{file_id(ASSETS)} /* Assets.xcassets */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};"
    )
    lines.append(
        f"\t\t{file_id(WEB)} /* web */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = folder; path = web; sourceTree = \"<group>\"; }};"
    )
    lines.append(
        f"\t\t{PRODUCT_REF} /* {TARGET_NAME}.app */ = {{isa = PBXFileReference; "
        f"explicitFileType = wrapper.application; includeInIndex = 0; path = {TARGET_NAME}.app; "
        f"sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append("/* End PBXFileReference section */")

    # PBXFrameworksBuildPhase
    lines.append("")
    lines.append("/* Begin PBXFrameworksBuildPhase section */")
    lines.append(
        f"\t\t{FRAMEWORKS_PHASE} /* Frameworks */ = {{\n"
        f"\t\t\tisa = PBXFrameworksBuildPhase;\n"
        f"\t\t\tbuildActionMask = 2147483647;\n"
        f"\t\t\tfiles = (\n"
        f"\t\t\t);\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXFrameworksBuildPhase section */")

    # PBXGroup
    lines.append("")
    lines.append("/* Begin PBXGroup section */")
    lines.append(
        f"\t\t{MAIN_GROUP} = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{group_id(Path('.'))} /* {TARGET_NAME} */,\n"
        f"\t\t\t\t{PRODUCTS_GROUP} /* Products */,\n"
        f"\t\t\t);\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};"
    )
    lines.append(
        f"\t\t{PRODUCTS_GROUP} /* Products */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{PRODUCT_REF} /* {TARGET_NAME}.app */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = Products;\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};"
    )

    for relative_dir in all_groups:
        children = children_for(relative_dir)
        if relative_dir == Path("."):
            name = TARGET_NAME
            path_line = f"\t\t\tpath = {TARGET_NAME};\n"
        else:
            name = relative_dir.name
            path_line = f"\t\t\tpath = {relative_dir.name};\n"

        child_lines = "".join(f"\t\t\t\t{child},\n" for child in children)
        lines.append(
            f"\t\t{group_id(relative_dir)} /* {name} */ = {{\n"
            f"\t\t\tisa = PBXGroup;\n"
            f"\t\t\tchildren = (\n"
            f"{child_lines}"
            f"\t\t\t);\n"
            f"{path_line}"
            f"\t\t\tsourceTree = \"<group>\";\n"
            f"\t\t}};"
        )
    lines.append("/* End PBXGroup section */")

    # PBXNativeTarget
    lines.append("")
    lines.append("/* Begin PBXNativeTarget section */")
    lines.append(
        f"\t\t{TARGET} /* {TARGET_NAME} */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {TARGET_CONFIG_LIST} /* Build configuration list for PBXNativeTarget \"{TARGET_NAME}\" */;\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{SOURCES_PHASE} /* Sources */,\n"
        f"\t\t\t\t{FRAMEWORKS_PHASE} /* Frameworks */,\n"
        f"\t\t\t\t{RESOURCES_PHASE} /* Resources */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = (\n"
        f"\t\t\t);\n"
        f"\t\t\tdependencies = (\n"
        f"\t\t\t);\n"
        f"\t\t\tname = {TARGET_NAME};\n"
        f"\t\t\tproductName = {TARGET_NAME};\n"
        f"\t\t\tproductReference = {PRODUCT_REF} /* {TARGET_NAME}.app */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.application\";\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXNativeTarget section */")

    # PBXProject
    lines.append("")
    lines.append("/* Begin PBXProject section */")
    lines.append(
        f"\t\t{PROJECT} /* Project object */ = {{\n"
        f"\t\t\tisa = PBXProject;\n"
        f"\t\t\tattributes = {{\n"
        f"\t\t\t\tBuildIndependentTargetsInParallel = 1;\n"
        f"\t\t\t\tLastSwiftUpdateCheck = 1600;\n"
        f"\t\t\t\tLastUpgradeCheck = 1600;\n"
        f"\t\t\t\tTargetAttributes = {{\n"
        f"\t\t\t\t\t{TARGET} = {{\n"
        f"\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;\n"
        f"\t\t\t\t\t}};\n"
        f"\t\t\t\t}};\n"
        f"\t\t\t}};\n"
        f"\t\t\tbuildConfigurationList = {PROJECT_CONFIG_LIST} /* Build configuration list for PBXProject \"{TARGET_NAME}\" */;\n"
        f"\t\t\tcompatibilityVersion = \"Xcode 14.0\";\n"
        f"\t\t\tdevelopmentRegion = en;\n"
        f"\t\t\thasScannedForEncodings = 0;\n"
        f"\t\t\tknownRegions = (\n"
        f"\t\t\t\ten,\n"
        f"\t\t\t\tBase,\n"
        f"\t\t\t\t\"zh-Hans\",\n"
        f"\t\t\t);\n"
        f"\t\t\tmainGroup = {MAIN_GROUP};\n"
        f"\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;\n"
        f"\t\t\tprojectDirPath = \"\";\n"
        f"\t\t\tprojectRoot = \"\";\n"
        f"\t\t\ttargets = (\n"
        f"\t\t\t\t{TARGET} /* {TARGET_NAME} */,\n"
        f"\t\t\t);\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXProject section */")

    # PBXResourcesBuildPhase
    lines.append("")
    lines.append("/* Begin PBXResourcesBuildPhase section */")
    lines.append(
        f"\t\t{RESOURCES_PHASE} /* Resources */ = {{\n"
        f"\t\t\tisa = PBXResourcesBuildPhase;\n"
        f"\t\t\tbuildActionMask = 2147483647;\n"
        f"\t\t\tfiles = (\n"
        f"\t\t\t\t{build_id(ASSETS)} /* Assets.xcassets in Resources */,\n"
        f"\t\t\t\t{build_id(WEB)} /* web in Resources */,\n"
        f"\t\t\t);\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXResourcesBuildPhase section */")

    # PBXSourcesBuildPhase
    lines.append("")
    lines.append("/* Begin PBXSourcesBuildPhase section */")
    source_lines = "".join(
        f"\t\t\t\t{build_id(relative)} /* {relative.name} in Sources */,\n"
        for relative in swift_files
    )
    lines.append(
        f"\t\t{SOURCES_PHASE} /* Sources */ = {{\n"
        f"\t\t\tisa = PBXSourcesBuildPhase;\n"
        f"\t\t\tbuildActionMask = 2147483647;\n"
        f"\t\t\tfiles = (\n"
        f"{source_lines}"
        f"\t\t\t);\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXSourcesBuildPhase section */")

    # XCBuildConfiguration
    lines.append("")
    lines.append("/* Begin XCBuildConfiguration section */")

    def project_config(config_id: str, name: str, debug: bool) -> str:
        settings = [
            ("ALWAYS_SEARCH_USER_PATHS", "NO"),
            ("CLANG_ANALYZER_NONNULL", "YES"),
            ("CLANG_ENABLE_MODULES", "YES"),
            ("CLANG_ENABLE_OBJC_ARC", "YES"),
            ("CLANG_WARN_BOOL_CONVERSION", "YES"),
            ("CLANG_WARN_CONSTANT_CONVERSION", "YES"),
            ("CLANG_WARN_EMPTY_BODY", "YES"),
            ("CLANG_WARN_ENUM_CONVERSION", "YES"),
            ("CLANG_WARN_INFINITE_RECURSION", "YES"),
            ("CLANG_WARN_INT_CONVERSION", "YES"),
            ("CLANG_WARN_UNREACHABLE_CODE", "YES"),
            ("COPY_PHASE_STRIP", "NO"),
            ("DEBUG_INFORMATION_FORMAT", "dwarf" if debug else "dwarf-with-dsym"),
            ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
            ("ENABLE_TESTABILITY", "YES" if debug else "NO"),
            ("ENABLE_USER_SCRIPT_SANDBOXING", "YES"),
            ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
            ("GCC_NO_COMMON_BLOCKS", "YES"),
            ("GCC_OPTIMIZATION_LEVEL", "0" if debug else "s"),
            ("GCC_PREPROCESSOR_DEFINITIONS", '("DEBUG=1", "$(inherited)")' if debug else '("$(inherited)")'),
            ("GCC_WARN_ABOUT_RETURN_TYPE", "YES_ERROR"),
            ("GCC_WARN_UNINITIALIZED_AUTOS", "YES_AGGRESSIVE"),
            ("GCC_WARN_UNUSED_FUNCTION", "YES"),
            ("GCC_WARN_UNUSED_VARIABLE", "YES"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("ONLY_ACTIVE_ARCH", "YES" if debug else "NO"),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "DEBUG" if debug else ""),
            ("SWIFT_COMPILATION_MODE", "singlefile" if debug else "wholemodule"),
            ("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"' if debug else '"-O"'),
            ("VALIDATE_PRODUCT", "NO" if debug else "YES"),
        ]
        rendered = [f"\t\t\t\t{key} = {value};" for key, value in settings if value != ""]
        return (
            f"\t\t{config_id} /* {name} */ = {{\n"
            f"\t\t\tisa = XCBuildConfiguration;\n"
            f"\t\t\tbuildSettings = {{\n"
            + "\n".join(rendered)
            + "\n\t\t\t};\n"
            f"\t\t\tname = {name};\n"
            f"\t\t}};"
        )

    def target_config(config_id: str, name: str) -> str:
        settings = [
            ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
            ("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME", "AccentColor"),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("CURRENT_PROJECT_VERSION", BUILD_VERSION),
            ("ENABLE_PREVIEWS", "YES"),
            ("GENERATE_INFOPLIST_FILE", "NO"),
            ("INFOPLIST_FILE", f"{TARGET_NAME}/{INFO_PLIST}"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("LD_RUNPATH_SEARCH_PATHS", '("$(inherited)", "@executable_path/Frameworks")'),
            ("MARKETING_VERSION", MARKETING_VERSION),
            ("PRODUCT_BUNDLE_IDENTIFIER", BUNDLE_ID),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SUPPORTED_PLATFORMS", '"iphoneos iphonesimulator"'),
            ("SUPPORTS_MACCATALYST", "NO"),
            ("SWIFT_EMIT_LOC_STRINGS", "YES"),
            ("SWIFT_STRICT_CONCURRENCY", "minimal"),
            ("SWIFT_VERSION", "5.0"),
            ("TARGETED_DEVICE_FAMILY", "1"),
        ]
        rendered = "".join(f"\t\t\t\t{key} = {value};\n" for key, value in settings)
        return (
            f"\t\t{config_id} /* {name} */ = {{\n"
            f"\t\t\tisa = XCBuildConfiguration;\n"
            f"\t\t\tbuildSettings = {{\n"
            f"{rendered}"
            f"\t\t\t}};\n"
            f"\t\t\tname = {name};\n"
            f"\t\t}};"
        )

    lines.append(project_config(PROJECT_DEBUG, "Debug", True))
    lines.append(project_config(PROJECT_RELEASE, "Release", False))
    lines.append(target_config(TARGET_DEBUG, "Debug"))
    lines.append(target_config(TARGET_RELEASE, "Release"))
    lines.append("/* End XCBuildConfiguration section */")

    # XCConfigurationList
    lines.append("")
    lines.append("/* Begin XCConfigurationList section */")
    lines.append(
        f"\t\t{PROJECT_CONFIG_LIST} /* Build configuration list for PBXProject \"{TARGET_NAME}\" */ = {{\n"
        f"\t\t\tisa = XCConfigurationList;\n"
        f"\t\t\tbuildConfigurations = (\n"
        f"\t\t\t\t{PROJECT_DEBUG} /* Debug */,\n"
        f"\t\t\t\t{PROJECT_RELEASE} /* Release */,\n"
        f"\t\t\t);\n"
        f"\t\t\tdefaultConfigurationIsVisible = 0;\n"
        f"\t\t\tdefaultConfigurationName = Release;\n"
        f"\t\t}};"
    )
    lines.append(
        f"\t\t{TARGET_CONFIG_LIST} /* Build configuration list for PBXNativeTarget \"{TARGET_NAME}\" */ = {{\n"
        f"\t\t\tisa = XCConfigurationList;\n"
        f"\t\t\tbuildConfigurations = (\n"
        f"\t\t\t\t{TARGET_DEBUG} /* Debug */,\n"
        f"\t\t\t\t{TARGET_RELEASE} /* Release */,\n"
        f"\t\t\t);\n"
        f"\t\t\tdefaultConfigurationIsVisible = 0;\n"
        f"\t\t\tdefaultConfigurationName = Release;\n"
        f"\t\t}};"
    )
    lines.append("/* End XCConfigurationList section */")

    lines.append("\t};")
    lines.append(f"\trootObject = {PROJECT} /* Project object */;")
    lines.append("}")
    lines.append("")

    PROJECT_DIR.mkdir(parents=True)
    (PROJECT_DIR / "project.pbxproj").write_text("\n".join(lines), encoding="utf-8", newline="\n")

    scheme_dir = PROJECT_DIR / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True)
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{TARGET}"
               BuildableName = "{TARGET_NAME}.app"
               BlueprintName = "{TARGET_NAME}"
               ReferencedContainer = "container:{TARGET_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{TARGET}"
            BuildableName = "{TARGET_NAME}.app"
            BlueprintName = "{TARGET_NAME}"
            ReferencedContainer = "container:{TARGET_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{TARGET}"
            BuildableName = "{TARGET_NAME}.app"
            BlueprintName = "{TARGET_NAME}"
            ReferencedContainer = "container:{TARGET_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''
    (scheme_dir / f"{TARGET_NAME}.xcscheme").write_text(scheme, encoding="utf-8", newline="\n")

    print(f"Generated {PROJECT_DIR}")
    print(f"  {len(swift_files)} Swift files")
    print(f"  {len(all_groups)} groups")


if __name__ == "__main__":
    main()

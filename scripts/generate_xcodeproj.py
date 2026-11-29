#!/usr/bin/env python3
"""生成 InputMethodProduct.xcodeproj（不依赖 XcodeGen）。"""

from pathlib import Path
import hashlib
import os

ROOT = Path(__file__).resolve().parent.parent
PROJECT_DIR = ROOT / "InputMethodProduct.xcodeproj"

# 签名与 App ID 配置：修改后重新运行本脚本即可同步到工程。
# App Group 标识在 entitlements 与 AppGroup.swift 中维护。
TEAM_ID = "W9MA4VFH3F"
BUNDLE_ID_PREFIX = "com.leo12025.inputmethod"
# 默认稳定值避免随 runner 的 Xcode 版本漂移；需要时可用 XCODE_TOOLS_VERSION 覆盖。
XCODE_TOOLS_VERSION = os.environ.get("XCODE_TOOLS_VERSION", "27.2")


def oid(label: str) -> str:
    return hashlib.md5(label.encode("utf-8")).hexdigest()[:24].upper()


objects = {}


def add_object(isa: str, label: str, **fields):
    identifier = oid(label)
    obj = {"isa": isa}
    obj.update(fields)
    objects[identifier] = obj
    return identifier


def quote(value: str) -> str:
    value = value.replace("\\", "\\\\").replace('"', '\\"')
    value = value.replace("\n", "\\n")
    return f'"{value}"'


def render(value, indent=0):
    pad = "\t" * indent
    if isinstance(value, dict):
        lines = [pad + "{"]
        for key, item in value.items():
            lines.append("\t" * (indent + 1) + quote(str(key)) + " = " + render(item, indent + 1) + ";")
        lines.append(pad + "}")
        return "\n".join(lines)
    if isinstance(value, list):
        lines = [pad + "("]
        for item in value:
            lines.append("\t" * (indent + 1) + render(item, indent + 1) + ",")
        lines.append(pad + ")")
        return "\n".join(lines)
    if isinstance(value, bool):
        return "YES" if value else "NO"
    if isinstance(value, int):
        return str(value)
    return quote(str(value))


core_sources = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "Sources/InputCore").rglob("*.swift"))


def glob_sources(pattern: str):
    return sorted(str(p.relative_to(ROOT)) for p in ROOT.glob(pattern))


target_specs = [
    {
        "name": "InputMethod",
        "label": "macos_ime",
        "product": "InputMethod.bundle",
        "type": "com.apple.product-type.bundle",
        "platform": "macos",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.ime",
        "infoplist": "macos/InputMethod/Info.plist",
        "sources": core_sources
        + glob_sources("macos/InputMethod/*.swift")
        + glob_sources("macos/CandidatePanel/*.swift"),
        "extra": {
            "WRAPPER_EXTENSION": "bundle",
            "INSTALL_PATH": "/Library/Input Methods",
            "PRODUCT_NAME": "InputMethod",
        },
    },
    {
        "name": "InputMethodSettings",
        "label": "macos_settings",
        "product": "InputMethodSettings.app",
        "type": "com.apple.product-type.application",
        "platform": "macos",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.settings",
        "infoplist": "macos/SettingsApp/Info.plist",
        "sources": core_sources + glob_sources("macos/SettingsApp/*.swift"),
        "extra": {"PRODUCT_NAME": "InputMethodSettings"},
    },
    {
        "name": "MenuBarApp",
        "label": "macos_menubar",
        "product": "MenuBarApp.app",
        "type": "com.apple.product-type.application",
        "platform": "macos",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.menubar",
        "infoplist": "macos/MenuBarApp/Info.plist",
        "sources": core_sources
        + glob_sources("macos/MenuBarApp/*.swift")
        + glob_sources("macos/HotkeyManager/*.swift"),
        "extra": {"PRODUCT_NAME": "MenuBarApp"},
    },
    {
        "name": "InputMethodContainer",
        "label": "ios_container",
        "product": "InputMethodContainer.app",
        "type": "com.apple.product-type.application",
        "platform": "ios",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.container",
        "infoplist": "ios/ContainerApp/Info.plist",
        "entitlements": "ios/ContainerApp/ContainerApp.entitlements",
        "sources": core_sources
        + glob_sources("ios/ContainerApp/*.swift")
        + glob_sources("ios/Widgets/WidgetShortcut.swift"),
        "extra": {"PRODUCT_NAME": "InputMethodContainer"},
    },
    {
        "name": "KeyboardExtension",
        "label": "ios_keyboard",
        "product": "KeyboardExtension.appex",
        "type": "com.apple.product-type.app-extension",
        "platform": "ios",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.container.keyboard",
        "infoplist": "ios/KeyboardExtension/Info.plist",
        "entitlements": "ios/KeyboardExtension/KeyboardExtension.entitlements",
        "sources": core_sources + glob_sources("ios/KeyboardExtension/*.swift"),
        "extra": {"PRODUCT_NAME": "KeyboardExtension", "SKIP_INSTALL": "YES"},
    },
    {
        "name": "ShareExtension",
        "label": "ios_share",
        "product": "ShareExtension.appex",
        "type": "com.apple.product-type.app-extension",
        "platform": "ios",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.container.share",
        "infoplist": "ios/ShareExtension/Info.plist",
        "entitlements": "ios/ShareExtension/ShareExtension.entitlements",
        "sources": core_sources + glob_sources("ios/ShareExtension/*.swift"),
        "extra": {"PRODUCT_NAME": "ShareExtension", "SKIP_INSTALL": "YES"},
    },
    {
        "name": "WidgetExtension",
        "label": "ios_widget",
        "product": "WidgetExtension.appex",
        "type": "com.apple.product-type.app-extension",
        "platform": "ios",
        "bundle_id": f"{BUNDLE_ID_PREFIX}.container.widget",
        "infoplist": "ios/Widgets/Info.plist",
        "sources": core_sources + glob_sources("ios/Widgets/*.swift"),
        "extra": {"PRODUCT_NAME": "WidgetExtension", "SKIP_INSTALL": "YES"},
    },
]

all_files = set()
for spec in target_specs:
    all_files.update(spec["sources"])
    all_files.add(spec["infoplist"])
    if "entitlements" in spec:
        all_files.add(spec["entitlements"])

file_refs = {}
for path in sorted(all_files):
    suffix = Path(path).suffix
    if suffix == ".swift":
        file_type = "sourcecode.swift"
    elif suffix == ".plist" or suffix == ".entitlements":
        file_type = "text.plist.xml"
    else:
        file_type = "file"
    file_refs[path] = add_object(
        "PBXFileReference",
        "file:" + path,
        lastKnownFileType=file_type,
        path=Path(path).name,
        sourceTree="<group>",
    )

# 按真实目录结构建立 Xcode 分组，保持导航器层级与仓库一致。
root_children = []
directory_groups = {}
for path in sorted(all_files):
    parts = path.split("/")[:-1]
    for depth in range(1, len(parts) + 1):
        prefix = "/".join(parts[:depth])
        if prefix in directory_groups:
            continue
        parent_prefix = "/".join(parts[: depth - 1])
        parent_id = directory_groups.get(parent_prefix)
        group_id = add_object(
            "PBXGroup",
            "group:dir:" + prefix,
            children=[],
            name=parts[depth - 1],
            path=parts[depth - 1],
            sourceTree="<group>",
        )
        directory_groups[prefix] = group_id
        if parent_id is None:
            root_children.append(group_id)
        else:
            objects[parent_id]["children"].append(group_id)

    parent_prefix = "/".join(parts)
    parent_id = directory_groups.get(parent_prefix)
    if parent_id is None:
        root_children.append(file_refs[path])
    else:
        objects[parent_id]["children"].append(file_refs[path])

products_group_children = []
target_ids = []
target_attributes = {}
target_by_label = {}
product_ref_by_label = {}
target_name_by_label = {}

for spec in target_specs:
    label = spec["label"]

    product_ref = add_object(
        "PBXFileReference",
        "product:" + label,
        explicitFileType=(
            "wrapper.bundle"
            if spec["type"] == "com.apple.product-type.bundle"
            else "wrapper.application"
            if spec["type"] == "com.apple.product-type.application"
            else "wrapper.app-extension"
        ),
        includeInIndex=0,
        path=spec["product"],
        sourceTree="BUILT_PRODUCTS_DIR",
    )
    products_group_children.append(product_ref)

    build_files = []
    for index, source in enumerate(spec["sources"]):
        build_files.append(
            add_object(
                "PBXBuildFile",
                f"build:{label}:{index}:{source}",
                fileRef=file_refs[source],
            )
        )

    sources_phase = add_object(
        "PBXSourcesBuildPhase",
        f"sources:{label}",
        buildActionMask=2147483647,
        files=build_files,
        runOnlyForDeploymentPostprocessing=0,
    )
    frameworks_phase = add_object(
        "PBXFrameworksBuildPhase",
        f"frameworks:{label}",
        buildActionMask=2147483647,
        files=[],
        runOnlyForDeploymentPostprocessing=0,
    )
    resources_phase = add_object(
        "PBXResourcesBuildPhase",
        f"resources:{label}",
        buildActionMask=2147483647,
        files=[],
        runOnlyForDeploymentPostprocessing=0,
    )

    common_settings = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "CODE_SIGNING_ALLOWED": "YES",
        "CODE_SIGNING_REQUIRED": "YES",
        "CODE_SIGN_STYLE": "Automatic",
        "DEVELOPMENT_TEAM": TEAM_ID,
        "CODE_SIGN_IDENTITY": "Apple Development",
        "ENABLE_TESTABILITY": "YES",
        "GENERATE_INFOPLIST_FILE": "NO",
        "INFOPLIST_FILE": spec["infoplist"],
        "IPHONEOS_DEPLOYMENT_TARGET": "16.0" if spec["platform"] == "ios" else None,
        "MACOSX_DEPLOYMENT_TARGET": "13.0" if spec["platform"] == "macos" else None,
        "PRODUCT_BUNDLE_IDENTIFIER": spec["bundle_id"],
        "SDKROOT": "iphoneos" if spec["platform"] == "ios" else "macosx",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator" if spec["platform"] == "ios" else "macosx",
        "SWIFT_EMIT_LOC_STRINGS": "YES",
        "SWIFT_STRICT_CONCURRENCY": "minimal",
        # Xcode 语言模式有意保持 Swift 5，与 Package.swift 的 swift-tools 版本无关。
        "SWIFT_VERSION": "5.0",
        "TARGETED_DEVICE_FAMILY": "1,2" if spec["platform"] == "ios" else None,
    }
    common_settings = {k: v for k, v in common_settings.items() if v is not None}
    if "entitlements" in spec:
        common_settings["CODE_SIGN_ENTITLEMENTS"] = spec["entitlements"]
        common_settings["REGISTER_APP_GROUPS"] = "YES"
    common_settings.update(spec["extra"])

    debug_settings = dict(common_settings)
    debug_settings.update(
        {
            "DEBUG_INFORMATION_FORMAT": "dwarf",
            "ENABLE_TESTABILITY": "YES",
            "GCC_OPTIMIZATION_LEVEL": "0",
            "ONLY_ACTIVE_ARCH": "YES",
            "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
        }
    )
    release_settings = dict(common_settings)
    release_settings.update(
        {
            "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
            "ENABLE_NS_ASSERTIONS": "NO",
            "SWIFT_COMPILATION_MODE": "wholemodule",
            "SWIFT_OPTIMIZATION_LEVEL": "-O",
            "VALIDATE_PRODUCT": "YES",
        }
    )

    debug_config = add_object("XCBuildConfiguration", f"config:{label}:debug", buildSettings=debug_settings, name="Debug")
    release_config = add_object("XCBuildConfiguration", f"config:{label}:release", buildSettings=release_settings, name="Release")
    config_list = add_object(
        "XCConfigurationList",
        f"configlist:{label}",
        buildConfigurations=[debug_config, release_config],
        defaultConfigurationIsVisible=0,
        defaultConfigurationName="Release",
    )

    target_id = add_object(
        "PBXNativeTarget",
        f"target:{label}",
        buildConfigurationList=config_list,
        buildPhases=[sources_phase, frameworks_phase, resources_phase],
        buildRules=[],
        dependencies=[],
        name=spec["name"],
        productName=spec["name"],
        productReference=product_ref,
        productType=spec["type"],
    )
    target_ids.append(target_id)
    target_by_label[label] = target_id
    product_ref_by_label[label] = product_ref
    target_name_by_label[label] = spec["name"]
    target_attributes[target_id] = {
        "CreatedOnToolsVersion": XCODE_TOOLS_VERSION,
        "ProvisioningStyle": "Automatic",
    }

products_group = add_object(
    "PBXGroup",
    "group:products",
    children=products_group_children,
    name="Products",
    sourceTree="<group>",
)

main_group = add_object(
    "PBXGroup",
    "group:main",
    children=root_children + [products_group],
    sourceTree="<group>",
)

project_debug = add_object(
    "XCBuildConfiguration",
    "config:project:debug",
    buildSettings={
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CODE_SIGNING_ALLOWED": "YES",
        "OBJROOT": "$(PROJECT_DIR)/build",
        "SYMROOT": "$(PROJECT_DIR)/build",
    },
    name="Debug",
)
project_release = add_object(
    "XCBuildConfiguration",
    "config:project:release",
    buildSettings={
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CODE_SIGNING_ALLOWED": "YES",
        "OBJROOT": "$(PROJECT_DIR)/build",
        "SYMROOT": "$(PROJECT_DIR)/build",
    },
    name="Release",
)
project_config_list = add_object(
    "XCConfigurationList",
    "configlist:project",
    buildConfigurations=[project_debug, project_release],
    defaultConfigurationIsVisible=0,
    defaultConfigurationName="Release",
)

project_id = add_object(
    "PBXProject",
    "project",
    attributes={
        "BuildIndependentTargetsInParallel": 1,
        "LastUpgradeCheck": 2700,
        "TargetAttributes": target_attributes,
    },
    buildConfigurationList=project_config_list,
    compatibilityVersion="Xcode 14.0",
    developmentRegion="zh_CN",
    hasScannedForEncodings=0,
    knownRegions=["zh_CN", "en", "Base"],
    mainGroup=main_group,
    productRefGroup=products_group,
    projectDirPath="",
    projectRoot="",
    targets=target_ids,
)

# iOS 容器 App 依赖并嵌入三个扩展。PBXContainerItemProxy 需要 project_id，
# 因此这些对象在 PBXProject 创建之后再补。
CONTAINER_LABEL = "ios_container"
EXTENSION_LABELS = ("ios_keyboard", "ios_share", "ios_widget")
container_target_id = target_by_label[CONTAINER_LABEL]

embed_build_files = []
container_dependencies = []
for ext_label in EXTENSION_LABELS:
    embed_build_files.append(
        add_object(
            "PBXBuildFile",
            f"embed:{CONTAINER_LABEL}:{ext_label}",
            fileRef=product_ref_by_label[ext_label],
            settings={"ATTRIBUTES": ["CodeSignOnCopy", "RemoveHeadersOnCopy"]},
        )
    )
    proxy_id = add_object(
        "PBXContainerItemProxy",
        f"proxy:{CONTAINER_LABEL}:{ext_label}",
        containerPortal=project_id,
        proxyType=1,
        remoteGlobalIDString=target_by_label[ext_label],
        remoteInfo=target_name_by_label[ext_label],
    )
    container_dependencies.append(
        add_object(
            "PBXTargetDependency",
            f"dependency:{CONTAINER_LABEL}:{ext_label}",
            target=target_by_label[ext_label],
            targetProxy=proxy_id,
        )
    )

embed_phase_id = add_object(
    "PBXCopyFilesBuildPhase",
    f"embed:{CONTAINER_LABEL}",
    buildActionMask=2147483647,
    dstPath="",
    dstSubfolderSpec=13,
    files=embed_build_files,
    name="Embed App Extensions",
    runOnlyForDeploymentPostprocessing=0,
)
objects[container_target_id]["buildPhases"].append(embed_phase_id)
objects[container_target_id]["dependencies"] = container_dependencies

content = "// !$*UTF8*$!\n" + render(
    {
        "archiveVersion": 1,
        "classes": {},
        "objectVersion": 56,
        "objects": objects,
        "rootObject": project_id,
    }
) + "\n"

PROJECT_DIR.mkdir(parents=True, exist_ok=True)
(PROJECT_DIR / "project.pbxproj").write_text(content, encoding="utf-8")
print(f"Generated {PROJECT_DIR / 'project.pbxproj'}")

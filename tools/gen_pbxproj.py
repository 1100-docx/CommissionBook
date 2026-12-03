#!/usr/bin/env python3
"""生成 CommissionBook.xcodeproj/project.pbxproj（Sources/ 下每个 .swift 自动登记）

为什么要有这个脚本：显式文件引用的 pbxproj 一旦漏登记某个 .swift，
编译期只会报「cannot find X in scope」，很难一眼看出是工程文件没登记。
新增/删除文件后跑一次这个脚本即可，不要手改 pbxproj。

用法：  python3 tools/gen_pbxproj.py
"""
import hashlib
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT   # 拆完文件都在工程根目录
OUT = ROOT / "CommissionBook.xcodeproj" / "project.pbxproj"


def oid(seed: str, name: str) -> str:
    return (seed + hashlib.md5(f"{seed}{name}".encode()).hexdigest()).upper()[:24]


def current_build() -> str:
    """保留已有的 build 号。

    ⚠️ 2026-12-03 加：这个脚本以前把 CURRENT_PROJECT_VERSION 写死成 1，
    跑一次就把手机上的 build 6 悄悄变回 1 —— 装上去根本分不清新旧。
    """
    if OUT.exists():
        m = re.search(r"CURRENT_PROJECT_VERSION = (\d+);", OUT.read_text(encoding="utf-8"))
        if m:
            return m.group(1)
    return "1"


def main() -> None:
    # ⚠️ 2026-12-03 加这道闸：这个脚本**只登记 .swift**，不登记资源
    #    （Assets.car / Localizable.strings / InfoPlist.strings 那几项是手写进去的）。
    #    直接跑会把 6 条 Resources 全删掉 —— 打出来的包没图标、没多语言，而且
    #    编译照样 SUCCEEDED，肉眼极难发现。所以现在只要检测到现有 pbxproj 里有
    #    资源条目，就直接拒绝运行，逼人手工加文件引用。
    if OUT.exists() and "in Resources" in OUT.read_text(encoding="utf-8"):
        raise SystemExit(
            "拒跑：现有 project.pbxproj 里有 Resources 条目，这个脚本不会保留它们。\n"
            "新增 .swift 请手工加四处引用（PBXBuildFile / PBXFileReference / 分组 / Sources）。"
        )

    files = sorted(p.name for p in SRC.glob("*.swift"))   # 只扫根目录，tools/ 里没有
    if not files:
        raise SystemExit("工程根目录里没有 .swift 文件")

    bf = {f: oid("AA", f) for f in files}
    fr = {f: oid("BB", f) for f in files}
    app_ref = oid("BB", "app.product")

    build_files = "\n".join(
        f'\t\t{bf[f]} /* {f} in Sources */ = {{isa = PBXBuildFile; fileRef = {fr[f]} /* {f} */; }};'
        for f in files
    )
    file_refs = "\n".join(
        f'\t\t{fr[f]} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {f}; sourceTree = "<group>"; }};'
        for f in files
    )
    file_refs += (
        f'\n\t\t{app_ref} /* CommissionBook.app */ = {{isa = PBXFileReference; '
        f'explicitFileType = wrapper.application; includeInIndex = 0; '
        f'path = CommissionBook.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    group_children = "\n".join(f"\t\t\t\t{fr[f]} /* {f} */," for f in files)
    phase_files = "\n".join(f"\t\t\t\t{bf[f]} /* {f} in Sources */," for f in files)

    target_settings = f"""\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = {current_build()};
\t\t\t\tDEVELOPMENT_TEAM = 4Q7HU76P87;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tINFOPLIST_KEY_CFBundleDisplayName = "约稿账本";
\t\t\t\tINFOPLIST_KEY_NSCameraUsageDescription = "扫描旧手机上的二维码，把备份直接传过来。";
\t\t\t\tINFOPLIST_KEY_NSPhotoLibraryAddUsageDescription = "保存分享图和备份文件。";
\t\t\t\tINFOPLIST_KEY_NSFaceIDUsageDescription = "用来解锁账本，数据不出这台手机。";
\t\t\t\tINFOPLIST_KEY_UILaunchScreen_Generation = YES;
\t\t\t\tINFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleDefault;
\t\t\t\tINFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 4.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.xiaoxi.commissionbook;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";"""

    pbx = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{build_files}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{file_refs}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\tDD0000000000000000000004 /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\tCC0000000000000000000001 = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\tCC0000000000000000000002 /* Sources */,
\t\t\t\tCC0000000000000000000003 /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\tCC0000000000000000000002 /* Sources */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{group_children}
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\tCC0000000000000000000003 /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{app_ref} /* CommissionBook.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\tDD0000000000000000000001 /* CommissionBook */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = EE0000000000000000000002 /* Build configuration list for PBXNativeTarget "CommissionBook" */;
\t\t\tbuildPhases = (
\t\t\t\tDD0000000000000000000003 /* Sources */,
\t\t\t\tDD0000000000000000000004 /* Frameworks */,
\t\t\t\tDD0000000000000000000005 /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = CommissionBook;
\t\t\tproductName = CommissionBook;
\t\t\tproductReference = {app_ref} /* CommissionBook.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\tDD0000000000000000000002 /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastUpgradeCheck = 2730;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\tDD0000000000000000000001 = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 27.3;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = EE0000000000000000000001 /* Build configuration list for PBXProject "CommissionBook" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = "zh-Hans";
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t\t"zh-Hans",
\t\t\t);
\t\t\tmainGroup = CC0000000000000000000001;
\t\t\tproductRefGroup = CC0000000000000000000003 /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\tDD0000000000000000000001 /* CommissionBook */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\tDD0000000000000000000005 /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\tDD0000000000000000000003 /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{phase_files}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
\t\tEE0000000000000000000011 /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\tEE0000000000000000000012 /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = NO;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\tEE0000000000000000000021 /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{target_settings}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\tEE0000000000000000000022 /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{target_settings}
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\tEE0000000000000000000001 /* Build configuration list for PBXProject "CommissionBook" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\tEE0000000000000000000011 /* Debug */,
\t\t\t\tEE0000000000000000000012 /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\tEE0000000000000000000002 /* Build configuration list for PBXNativeTarget "CommissionBook" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\tEE0000000000000000000021 /* Debug */,
\t\t\t\tEE0000000000000000000022 /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = DD0000000000000000000002 /* Project object */;
}}
"""
    OUT.write_text(pbx)
    print(f"已写入 {OUT}（{len(files)} 个 Swift 文件）")


if __name__ == "__main__":
    main()

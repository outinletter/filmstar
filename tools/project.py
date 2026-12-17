# Writes FilmStar.xcodeproj (Xcode 16+ folder-synchronized groups).
import itertools
objs = {}
counter = itertools.count(1)
def add(body):
    i = "A1%022X" % next(counter); objs[i] = body; return i
def q(v):
    if isinstance(v, dict): return "{" + "".join(f"{q(k)} = {q(x)}; " for k, x in v.items()) + "}"
    if isinstance(v, list): return "(" + "".join(q(x) + ", " for x in v) + ")"
    return '"' + str(v).replace('\\', '\\\\').replace('"', '\\"') + '"'

groups = {n: add(dict(isa="PBXFileSystemSynchronizedRootGroup", path=n, sourceTree="<group>"))
          for n in ["App", "Shared", "ShareExtension", "Tests", "UITests"]}
common = dict(SWIFT_VERSION="6.0", IPHONEOS_DEPLOYMENT_TARGET="18.0", SDKROOT="iphoneos",
    TARGETED_DEVICE_FAMILY="1", CODE_SIGN_STYLE="Automatic", DEVELOPMENT_TEAM="A7QB8PT33N", MARKETING_VERSION="1.1",
    CURRENT_PROJECT_VERSION="5", LOCALIZATION_PREFERS_STRING_CATALOGS="YES", SWIFT_EMIT_LOC_STRINGS="YES")
def configs(settings):
    ids = []
    for name in ["Debug", "Release"]:
        s = dict(settings)
        if name == "Debug":
            s.update(SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG", SWIFT_OPTIMIZATION_LEVEL="-Onone",
                     ENABLE_TESTABILITY="YES", ONLY_ACTIVE_ARCH="YES", GCC_PREPROCESSOR_DEFINITIONS="DEBUG=1")
        else:
            s.update(SWIFT_COMPILATION_MODE="wholemodule")
        ids.append(add(dict(isa="XCBuildConfiguration", name=name, buildSettings=s)))
    return add(dict(isa="XCConfigurationList", buildConfigurations=ids, defaultConfigurationName="Release"))

products = []
def target(name, kind, product, folders, settings, deps=(), embed=()):
    filetype = {"application": "wrapper.application", "app-extension": "wrapper.app-extension"}.get(kind, "wrapper.cfbundle")
    ref = add(dict(isa="PBXFileReference", explicitFileType=filetype, path=product, sourceTree="BUILT_PRODUCTS_DIR"))
    products.append(ref)
    phases = [add(dict(isa=i, buildActionMask="2147483647", files=[], runOnlyForDeploymentPostprocessing="0"))
              for i in ["PBXSourcesBuildPhase", "PBXFrameworksBuildPhase", "PBXResourcesBuildPhase"]]
    for e in embed:
        f = add(dict(isa="PBXBuildFile", fileRef=e["ref"], settings=dict(ATTRIBUTES=["RemoveHeadersOnCopy"])))
        phases.append(add(dict(isa="PBXCopyFilesBuildPhase", buildActionMask="2147483647", dstPath="",
            dstSubfolderSpec="13", files=[f], name="Embed Extensions", runOnlyForDeploymentPostprocessing="0")))
    dependencies = [add(dict(isa="PBXTargetDependency", target=d["id"])) for d in deps]
    base = dict(common, PRODUCT_NAME="$(TARGET_NAME)", **settings)
    tid = add(dict(isa="PBXNativeTarget", name=name, productName=name, productReference=ref,
        productType="com.apple.product-type." + {"application": "application", "app-extension": "app-extension",
        "unit": "bundle.unit-test", "ui": "bundle.ui-testing"}[kind],
        buildPhases=phases, buildRules=[], dependencies=dependencies,
        fileSystemSynchronizedGroups=[groups[f] for f in folders], buildConfigurationList=configs(base)))
    return dict(id=tid, ref=ref, name=name, product=product)

usage = "FilmStar saves the film-styled photo you choose to your library."
shared = dict(GENERATE_INFOPLIST_FILE="YES", INFOPLIST_KEY_CFBundleDisplayName="FilmStar",
              INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription=usage)
ext = target("FilmStarShare", "app-extension", "FilmStarShare.appex", ["ShareExtension", "Shared"],
    dict(shared, PRODUCT_BUNDLE_IDENTIFIER="com.addvalue.filmboard.share", INFOPLIST_FILE="Config/Share-Info.plist",
         SKIP_INSTALL="YES", APPLICATION_EXTENSION_API_ONLY="YES",
         LD_RUNPATH_SEARCH_PATHS="$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks"))
app = target("FilmStar", "application", "FilmStar.app", ["App", "Shared"],
    dict(shared, PRODUCT_BUNDLE_IDENTIFIER="com.addvalue.filmboard", INFOPLIST_FILE="Config/App-Info.plist",
         ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon", ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME="AccentColor",
         INFOPLIST_KEY_UILaunchScreen_Generation="YES", INFOPLIST_KEY_NSCameraUsageDescription="FilmStar uses the camera only when you tap Take Photo, to shoot a photo to apply film looks to.", INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES",
         INFOPLIST_KEY_LSApplicationCategoryType="public.app-category.photography",
         INFOPLIST_KEY_UISupportedInterfaceOrientations="UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
         LD_RUNPATH_SEARCH_PATHS="$(inherited) @executable_path/Frameworks"), deps=[ext], embed=[ext])
unit = target("FilmStarTests", "unit", "FilmStarTests.xctest", ["Tests"],
    dict(GENERATE_INFOPLIST_FILE="YES", PRODUCT_BUNDLE_IDENTIFIER="com.addvalue.filmboard.tests",
         BUNDLE_LOADER="$(TEST_HOST)", TEST_HOST="$(BUILT_PRODUCTS_DIR)/FilmStar.app/FilmStar"), deps=[app])
ui = target("FilmStarUITests", "ui", "FilmStarUITests.xctest", ["UITests"],
    dict(GENERATE_INFOPLIST_FILE="YES", PRODUCT_BUNDLE_IDENTIFIER="com.addvalue.filmboard.uitests",
         TEST_TARGET_NAME="FilmStar"), deps=[app])

productGroup = add(dict(isa="PBXGroup", children=products, name="Products", sourceTree="<group>"))
main = add(dict(isa="PBXGroup", children=list(groups.values()) + [productGroup], sourceTree="<group>"))
targets = [app, ext, unit, ui]
project = add(dict(isa="PBXProject", mainGroup=main, productRefGroup=productGroup, targets=[t["id"] for t in targets],
    buildConfigurationList=configs({}), developmentRegion="en", knownRegions=["en", "ko", "Base"],
    projectDirPath="", projectRoot="", attributes=dict(LastUpgradeCheck="2630")))
# dependencies need a container proxy
for o in list(objs.values()):
    if o["isa"] == "PBXTargetDependency":
        o["targetProxy"] = add(dict(isa="PBXContainerItemProxy", containerPortal=project, proxyType="1",
                                    remoteGlobalIDString=o["target"], remoteInfo=objs[o["target"]]["name"]))
text = "// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 77; objects = {\n"
text += "".join(f"{q(i)} = {q(b)};\n" for i, b in objs.items())
text += f"}}; rootObject = {q(project)}; }}\n"
open("FilmStar.xcodeproj/project.pbxproj", "w").write(text)

def bref(t):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{t["id"]}" BuildableName="{t["product"]}" BlueprintName="{t["name"]}" ReferencedContainer="container:FilmStar.xcodeproj"/>'
tests = "".join(f"<TestableReference skipped='NO'>{bref(t)}</TestableReference>" for t in [unit, ui])
open("FilmStar.xcodeproj/xcshareddata/xcschemes/FilmStar.xcscheme", "w").write(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{bref(app)}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES"><Testables>{tests}</Testables></TestAction>
<LaunchAction buildConfiguration="Debug"><BuildableProductRunnable>{bref(app)}</BuildableProductRunnable></LaunchAction>
<ArchiveAction buildConfiguration="Release"/>
</Scheme>
''')

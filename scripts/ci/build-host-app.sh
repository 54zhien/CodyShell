#!/usr/bin/env bash
# Build a lean host app around ChatGPT's own Valdi runtime.
#
# The shell (CodexFeatureRoot + the 120 Valdi modules) was compiled against
# OpenAI's Valdi fork, whose module loader and valdi_core APIs do not exist in
# open-source Valdi. Reuse the runtime that matches it: OpenAIXPlat.framework,
# which contains the fork's native Valdi, every native bridge the shell expects
# and its own module bundles.
#
# The bundle is built from scratch on purpose. Cloning ChatGPT.app wholesale
# drags in 280 MB of unrelated frameworks plus PlugIns/ and an Info.plist that
# points at classes we do not ship, and re-signing tools fail on that.
# OpenAIXPlat itself only needs Lottie.framework and system libraries.

set -euo pipefail

ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
IPA="${ROOT}/ChatGPT_1.2026.321.ipa"
OUT="${ROOT}/out"
WORK="/tmp/hostapp"
BUNDLE_ID="${BUNDLE_ID:-com.imzhien.cody}"
ROOT_COMPONENT="${ROOT_COMPONENT:-CodexFeatureRoot@codex_feature/src/CodexFeatureRoot}"

if [ ! -f "$IPA" ]; then
  echo "---- fetch base ipa from the release"
  rm -rf /tmp/baseipa && mkdir -p /tmp/baseipa
  gh release download base-ipa -R 54zhien/CodyShell -p '*.ipa' -D /tmp/baseipa --clobber
  IPA=$(ls /tmp/baseipa/*.ipa | head -1)
fi

rm -rf "$WORK"
mkdir -p "$WORK/base" "$WORK/ipa/Payload" "$OUT"
unzip -q "$IPA" -d "$WORK/base"

SRC="$WORK/base/Payload/ChatGPT.app"
APP="$WORK/ipa/Payload/CodyShell.app"
mkdir -p "$APP/Frameworks"

if [ "${HOST_MODE:-thin}" = "diag" ]; then
  echo "---- diag mode: subclass the framework bootstrap delegate"
  mkdir -p "$APP/Frameworks"
  [ -d "$APP/Frameworks/OpenAIXPlat.framework" ] || cp -R "$SRC/Frameworks/OpenAIXPlat.framework" "$APP/Frameworks/"
  [ -d "$APP/Frameworks/Lottie.framework" ] || cp -R "$SRC/Frameworks/Lottie.framework" "$APP/Frameworks/" 2>/dev/null || true
  cat > "$WORK/main_diag.m" <<'MM'
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSMutableString *gLog;
static void L(NSString *fmt, ...) {
  va_list a; va_start(a, fmt);
  NSString *s = [[NSString alloc] initWithFormat:fmt arguments:a];
  va_end(a);
  [gLog appendFormat:@"%@\n", s];
}

@interface SCValdiBootstrappingAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, copy) NSString *rootValdiComponentPath;
@property (nonatomic, strong) UIWindow *window;
- (UIViewController *)createRootViewController;
- (UIViewController *)createRootViewControllerForWindow:(id)window connectionOptions:(id)options;
@end

static UIViewController *gRootVC;

@interface DiagDelegate : SCValdiBootstrappingAppDelegate
@end

@implementation DiagDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
  gLog = [NSMutableString string];
  L(@"CodyShell diag v2");
  NSString *path = @"CodexFeatureRoot@codex_feature/src/CodexFeatureRoot";
  @try {
    self.rootValdiComponentPath = path;
    L(@"set rootValdiComponentPath = %@", self.rootValdiComponentPath);
  } @catch (NSException *e) { L(@"set path threw: %@", e.reason); }

  BOOL ok = NO;
  @try { ok = [super application:app didFinishLaunchingWithOptions:opts]; }
  @catch (NSException *e) { L(@"super didFinish threw: %@", e.reason); }
  L(@"super didFinish -> %d, window=%@", ok, self.window);

  if (!self.window) {
    UIWindow *w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window = w;
    L(@"created fallback window");
  }

  @try {
    gRootVC = [self createRootViewController];
    L(@"createRootViewController -> %@", gRootVC);
  } @catch (NSException *e) { L(@"createRootViewController threw: %@", e.reason); }

  if (!gRootVC) {
    @try {
      gRootVC = [self createRootViewControllerForWindow:self.window connectionOptions:nil];
      L(@"createRootViewControllerForWindow -> %@", gRootVC);
    } @catch (NSException *e) { L(@"createRootViewControllerForWindow threw: %@", e.reason); }
  }

  if (gRootVC) {
    self.window.rootViewController = gRootVC;
    [self.window makeKeyAndVisible];
    L(@"attached root VC %@", NSStringFromClass([gRootVC class]));
  } else {
    UITextView *tv = [[UITextView alloc] initWithFrame:self.window.bounds];
    tv.text = gLog;
    tv.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    tv.editable = NO;
    UIViewController *vc = [UIViewController new];
    vc.view = tv;
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];
  }
  return YES;
}
@end

int main(int argc, char *argv[]) {
  @autoreleasepool { return UIApplicationMain(argc, argv, nil, @"DiagDelegate"); }
}
MM
  SDK=$(xcrun --sdk iphoneos --show-sdk-path)
  xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=18.0 -fobjc-arc -isysroot "$SDK" \
    -F "$APP/Frameworks" -framework OpenAIXPlat -framework Foundation -framework UIKit \
    -Wl,-rpath,@executable_path/Frameworks "$WORK/main_diag.m" -o "$APP/CodyShell"
  cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>CodyShell</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleName</key><string>Cody</string>
  <key>CFBundleDisplayName</key><string>Cody</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>MinimumOSVersion</key><string>18.0</string>
  <key>UIDeviceFamily</key><array><integer>1</integer></array>
  <key>UILaunchScreen</key><dict/>
  <key>LSRequiresIPhoneOS</key><true/>
</dict></plist>
PLIST
  codesign -f -s - --timestamp=none "$APP/Frameworks/OpenAIXPlat.framework" 2>/dev/null || true
  codesign -f -s - --timestamp=none "$APP"
  rm -f "$OUT/CodyShell.ipa"
  (cd "$WORK/ipa" && zip -qry "$OUT/CodyShell.ipa" Payload)
  ls -lh "$OUT/CodyShell.ipa"
  exit 0
fi

if [ "${HOST_MODE:-thin}" = "full" ]; then
  echo "---- full mode: keep ChatGPT's own executable and frameworks"
  rm -rf "$APP"
  cp -R "$SRC" "$APP"
  rm -rf "$APP/PlugIns" "$APP/Extensions" "$APP/_CodeSignature" "$APP/Metadata.appintents"
  rm -f "$APP/ChatGPT.debug.dylib"
  PB=/usr/libexec/PlistBuddy
  $PB -c "Set :CFBundleIdentifier ${BUNDLE_ID}" "$APP/Info.plist"
  $PB -c "Set :CFBundleDisplayName Cody" "$APP/Info.plist" 2>/dev/null || true
  $PB -c "Set :CFBundleName Cody" "$APP/Info.plist" 2>/dev/null || true
  for fw in "$APP/Frameworks"/*.framework; do
    [ -d "$fw" ] || continue
    codesign -f -s - --timestamp=none "$fw" >/dev/null 2>&1 || true
  done
  codesign -f -s - --timestamp=none "$APP"
  (cd "$WORK/ipa" && zip -qry "$OUT/CodyShell.ipa" Payload)
  ls -lh "$OUT/CodyShell.ipa"
  du -sh "$APP"
  exit 0
fi
echo "---- copy runtime"
cp -R "$SRC/Frameworks/OpenAIXPlat.framework" "$APP/Frameworks/"
if [ -d "$SRC/Frameworks/Lottie.framework" ]; then
  cp -R "$SRC/Frameworks/Lottie.framework" "$APP/Frameworks/"
fi
if [ "${OVERLAY_SHELL:-1}" = "1" ]; then
  n=0
  for f in "$ROOT"/shell/prebuilt/*.valdimodule; do
    [ -e "$f" ] || continue
    cp "$f" "$APP/Frameworks/OpenAIXPlat.framework/$(basename "$f")" && n=$((n+1))
  done
  echo "---- overlaid $n shell modules (plan-a stubs included)"
fi
cp "$SRC/Assets.car" "$APP/Assets.car"
[ -f "$SRC/PrivacyInfo.xcprivacy" ] && cp "$SRC/PrivacyInfo.xcprivacy" "$APP/"
printf 'APPL????' > "$APP/PkgInfo"

echo "---- main.m"
cat > "$WORK/main.m" <<'MM'
#import <Foundation/Foundation.h>

extern void SCValdiAppMain(int argc, const char *argv[], NSString *rootComponentPath);

int main(int argc, char *argv[]) {
  @autoreleasepool {
    SCValdiAppMain(argc, (const char **)argv, @"ROOT_COMPONENT_PLACEHOLDER");
  }
  return 0;
}
MM
python3 - "$WORK/main.m" "$ROOT_COMPONENT" <<'PY'
import sys, pathlib
p = pathlib.Path(sys.argv[1])
p.write_text(p.read_text().replace("ROOT_COMPONENT_PLACEHOLDER", sys.argv[2]))
PY

SDK=$(xcrun --sdk iphoneos --show-sdk-path)
echo "---- compile ($SDK)"
xcrun --sdk iphoneos clang \
  -arch arm64 \
  -miphoneos-version-min=18.0 \
  -fobjc-arc \
  -isysroot "$SDK" \
  -F "$APP/Frameworks" \
  -framework OpenAIXPlat \
  -framework Foundation \
  -framework UIKit \
  -Wl,-rpath,@executable_path/Frameworks \
  -Wl,-headerpad_max_install_names \
  "$WORK/main.m" \
  -o "$APP/CodyShell"

echo "---- Info.plist"
cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>Cody</string>
  <key>CFBundleExecutable</key><string>CodyShell</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Cody</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
  <key>LSRequiresIPhoneOS</key><true/>
  <key>MinimumOSVersion</key><string>18.0</string>
  <key>UIDeviceFamily</key><array><integer>1</integer></array>
  <key>UIRequiredDeviceCapabilities</key><array><string>arm64</string></array>
  <key>UILaunchScreen</key><dict/>
  <key>UISupportedInterfaceOrientations</key>
  <array><string>UIInterfaceOrientationPortrait</string></array>
  <key>UIApplicationSupportsIndirectInputEvents</key><true/>
  <key>UIApplicationSceneManifest</key>
  <dict>
    <key>UIApplicationSupportsMultipleScenes</key><false/>
    <key>UISceneConfigurations</key>
    <dict>
      <key>UIWindowSceneSessionRoleApplication</key>
      <array>
        <dict>
          <key>UISceneConfigurationName</key><string>Default Configuration</string>
          <key>UISceneDelegateClassName</key><string>SCValdiBootstrappingSceneDelegate</string>
        </dict>
      </array>
    </dict>
  </dict>
  <key>NSHumanReadableCopyright</key><string>Cody</string>
</dict>
</plist>
PLIST
plutil -lint "$APP/Info.plist"

echo "---- ad-hoc sign (re-signing on device replaces this)"
codesign -f -s - --timestamp=none "$APP/Frameworks/Lottie.framework" 2>/dev/null || true
codesign -f -s - --timestamp=none "$APP/Frameworks/OpenAIXPlat.framework"
codesign -f -s - --timestamp=none "$APP"
codesign -dv "$APP" 2>&1 | head -5 || true
echo "---- package"
rm -f "$OUT/CodyShell.ipa"
(cd "$WORK/ipa" && zip -qry "$OUT/CodyShell.ipa" Payload)
ls -lh "$OUT/CodyShell.ipa"
du -sh "$APP"
ls "$APP"
ls "$APP/Frameworks"
ls "$APP/Frameworks/OpenAIXPlat.framework" | grep -c valdimodule || true

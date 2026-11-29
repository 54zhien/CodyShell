# Native surface expected by the recovered Valdi shell

- native modules: **61**
- distinct members referenced: **954**

| specifier | used by | members (calls/reads) |
|---|---:|---|
| `tslib` | 13 | `Style`/51c, `__decorate`/36c, `OAIColor`/28r, `Text`/27r, `Secondary`/24r, `error`/18r, `contact`/17r, `System`/17r, `Typography`/17r, `TextTone`/16r, `title`/13r, `CodexOnboardingStep`/12r, `snapshot`/11r, `state`/11r, +416 — call×1 |
| `coreutils/src/unicode/UnicodeNative` | 3 | `substring`/29c, `length`/25r, `_state`/20r, `_pendingPullIntos`/18r, `_queueTotalSize`/18r, `_controlledReadableByteStream`/16r, `_reader`/14r, `buffer`/14r, `codePointAt`/14c, `startsWith`/13c, `_storedError`/12r, `_pendingAbortRequest`/11r, `host`/11r, `indexOf`/11c, +194 — new×1 call×7 |
| `coreutils/src/Base64Native` | 2 | `protocol`/6r, `length`/3r, `port`/2r, `stream`/2r, `atob`/1r, `btoa`/1r, `decodeFromBase64`/1r, `hash`/1r, `href`/1r, `origin`/1r — call×4 |
| `valdi_core/src/DeviceBridge` | 2 | `getDeviceLocales`/3r, `observeDisplayInsetChange`/3r, `copyImageToClipboard`/2r, `getTimeZoneDstSecondsFromGMT`/2r, `getTimeZoneRawSecondsFromGMT`/2r, `observeDisplaySizeChange`/2r, `performHapticFeedback`/2r, `prefersReducedMotion`/2r, `setBackButtonObserver`/2r, `writeClipboardText`/2r, `defineProperty`/1c, `get`/1c, `getDisplayBottomInset`/1r, `getDisplayHeight`/1r, +19 |
| `../FilePreviewFactory` | 1 | `viewFactory`/3r, `viewModel`/3r, `FilePreview`/2r, `createFilePreviewViewFactory`/1r, `createInlineVideoViewFactory`/1r |
| `../GlassPillPickerFactory` | 1 | `createGlassPillPickerViewFactory`/1r |
| `../NativeListFactory` | 1 | `createNativeListViewFactory`/1r |
| `../Strings` | 1 | `getLocalizedString`/1r |
| `./AbortSignalNative` | 1 | `createAbortController`/1r |
| `./ApplicationBridge` | 1 | `observeKeyboardHeight`/5r, `isForegrounded`/3r, `observeEnteredBackground`/3r, `observeEnteredForeground`/3r, `getAppVersion`/2r, `isIntegrationTestEnvironment`/2r, `appVersion`/1r, `isTestEnvironment`/1r |
| `./ApplicationStateNative` | 1 | `getState`/1r, `observeState`/1r |
| `./Base64Native` | 1 | `length`/4r, `endsWith`/2c, `decodeFromBase64`/1r, `decodeFromBase64Async`/1r, `encodeToBase64`/1r, `encodeToBase64Async`/1r, `indexOf`/1c |
| `./BitmapNative` | 1 | `createNativeBitmap`/2c, `decodeNativeBitmap`/1c, `disposeNativeBitmap`/1c, `encodeNativeBitmap`/1c, `getNativeBitmapInfo`/1c, `lockNativeBitmap`/1c, `unlockNativeBitmap`/1c — call×1 |
| `./BlobNative` | 1 | `BlobData`/3c/4r, `buffer`/3r, `byteLength`/3r, `byteOffset`/2r, `copyBytes`/1r, `hasOwnProperty`/1r, `name`/1r, `replace`/1c, `slice`/1r, `stream`/1r, `text`/1r — call×5 |
| `./ClientSQLNative` | 1 | `openDatabase`/1r |
| `./CompressedWidgetStateInflater` | 1 | `parseWidgetInitialStateJson`/2r, `parseWidgetInitialStateValue`/2r, `gunzipUtf8`/1r, `gunzipUtf8WithLimit`/1r |
| `./FontManagerNative` | 1 | `defineProperty`/1c, `getDefaultFontManager`/1r, `makeScopedFontManager`/1r, `registerFontFromData`/1r, `registerFontFromFilePath`/1r |
| `./ManagedContextNative` | 1 | `rasterFrame`/2r, `createValdiContextWithSnapDrawing`/1r, `destroyValdiContextWithSnapDrawing`/1r, `disposeFrame`/1r, `drawFrame`/1r, `drawFrameSync`/1r, `layoutAsync`/1r, `measureAsync`/1r |
| `./NativeAudioPlayer` | 1 | `createNativeAudioPlayerController`/1r, `durationSeconds`/1r, `message`/1r |
| `./NativeChatGPTApplication` | 1 | `ConsumerProduction`/3r, `Development`/2r, `getChatGPTApplicationInfo`/2c, `ConsumerPreproduction`/1r, `Enterprise`/1r, `Internal`/1r, `Intune`/1r, `Other`/1r |
| `./NativeHTTPClient` | 1 | `performRequest`/1r |
| `./NativeLogging` | 1 | `configureLogging`/1r, `getLoggingInstallation`/1r |
| `./NativeLottie` | 1 | `createLottieViewFactory`/1r, `isLottieAnimatedImageSupported`/1r |
| `./NativeMathRenderer` | 1 | `assign`/1c, `defineProperty`/1c, `registerMathFontData`/1r, `renderLatex`/1r |
| `./NativeMobileFileSaver` | 1 | `saveImageToPhotoLibrary`/1r, `saveMobileFile`/1r |
| `./NativeMultiplayerConnectionService` | 1 | `createNativeMultiplayerConnectionService`/2r, `finish`/2c, `isActive`/2r, `openNativeMultiplayerSocket`/1r |
| `./NativePlatformAlert` | 1 | `id`/4r, `presentPlatformAlert`/1r, `presentPlatformAlertCancelable`/1r, `presentPlatformAlertWithTextInput`/1r, `role`/1r |
| `./NativePlatformBrowser` | 1 | `defineProperty`/1c, `openPlatformBrowser`/1r, `openPlatformBrowserFullScreen`/1r |
| `./NativeStreamingHTTPClient` | 1 | `body`/1r, `headers`/1r, `length`/1r, `method`/1r, `pathOrUrl`/1r, `push`/1c, `startStreamingRequest`/1r |
| `./NativeValdiMetrics` | 1 | `keys`/2c, `metric`/2r, `defineProperty`/1c, `installValdiMetricsService`/1r, `kind`/1r |
| `./NativeWebSocket` | 1 | `createWebSocketFactory`/2r, `defineProperty`/1c |
| `./UnicodeNative` | 1 | `codepointsToStr`/2r, `defineProperty`/2c, `decodeIntoString`/1r, `decodeIntoStringStrict`/1r, `encodeInto`/1r, `encodeString`/1r, `fatal`/1r, `isWhitespaceAt`/1c, `push`/1c, `strToCodepoints`/1r — call×4 |
| `./WebViewNative` | 1 | `createNativeController`/1r |
| `address_autocomplete/src/NativeAddressAutocomplete` | 1 | `cancel`/1c, `city`/1r, `countryCode`/1r, `createAddressAutocompleteSession`/1r, `dispose`/1c, `line1`/1r, `postalCode`/1r, `region`/1r, `resolve`/1c, `search`/1c, `searchAddress`/1c |
| `chatgpt_health_connect_permissions/src/HealthConnectAccountConnectionsClient` | 1 | `Available`/1r, `HealthConnectAccountConnectionsClient`/1c |
| `chatgpt_health_connect_permissions/src/HealthConnectPermissionLabels` | 1 | `permissionName`/1r, `permissionStatus`/1r |
| `chatgpt_health_connect_permissions/src/HealthConnectPermissions` | 1 | `HealthConnectPermissionStatus`/5r, `HealthConnectPermission`/2r, `HealthConnectAvailability`/1r |
| `chatgpt_health_connect_permissions/src/HealthConnectSetupContract` | 1 | `HealthConnectSetupOutcome`/4r, `permissionsHost`/2r, `request`/1c/1r, `defineProperty`/1c, `healthConnectSetup`/1r, `recordTypes`/1r, `supportsHealthConnectSetup`/1r |
| `chatgpt_health_connect_permissions/src/HealthConnectSetupEntry` | 1 | `createHealthConnectSetupEntry`/1r, `length`/1r, `request`/1c |
| `chatgpt_health_connect_permissions/src/HealthConnectStatus` | 1 | `HealthConnectStatusInspectionOutcome`/3r — call×2 |
| `chatgpt_health_connect_permissions/src/internal/flow/HealthConnectFlowHostAdapter` | 1 | `createHealthConnectMatchmakingClient`/1r, `createHealthConnectPermissionsClient`/1r, `createHealthConnectStatusClient`/1r — call×2 |
| `chatgpt_health_connect_permissions/src/internal/setup/HealthConnectSetupDependencies` | 1 | `getHealthConnectSetupStore`/2r |
| `chatgpt_health_connect_permissions/src/internal/setup/HealthConnectSetupPolicy` | 1 | `HealthConnectSetupSource`/5r, `supportsHealthConnectSetup`/3r, `Completed`/2r, `HealthConnectExplicitAction`/2r, `navigator`/2r, `available`/1r, `decideHealthConnectSetup`/1r, `Failed`/1r, `healthConnectAddConnectionsAction`/1r, `healthConnectSetup`/1r, `openHealthConnectSettings`/1c, `outcome`/1r, `platformServices`/1r, `Unavailable`/1r |
| `chatgpt_health_connect_permissions/src/internal/setup/HealthConnectSetupStore` | 1 | `workspaceAfterConnection`/1r |
| `chatgpt_health_connect_permissions/src/Strings` | 1 | `default`/1r |
| `collaborative_editor/src/NativeEditorRuntime` | 1 | `data`/3c, `has`/2c, `indexOf`/2c, `nodes`/2r, `copy`/1c, `includes`/1c, `length`/1r, `marks`/1r, `parse`/1c, `randomBytes`/1r, `runSync`/1c, `test`/1c, `text`/1c — call×5 |
| `DateFormatting` | 1 | `DateAndTime`/1r, `DateWithYearAndTime`/1r, `formatDate`/1c, `FullDateAndTime`/1r, `getDate`/1c, `getDay`/1c, `getFullYear`/1c, `getHours`/1c, `getMinutes`/1c, `getMonth`/1c, `isAndroid`/1c, `Time`/1r, `WeekdayAndTime`/1r |
| `Drawing` | 1 | `Drawing`/1r |
| `fs` | 1 | `readFile`/6c, `readFileSync`/6c |
| `NumberFormatting` | 1 | `formatNumber`/1r, `formatNumberWithCurrency`/1r, `split`/1c, `toLocaleString`/1c |
| `oai_background_execution/src/NativeBackgroundExecution` | 1 | `createBackgroundExecutionService`/1r, `isIOS`/1c |
| `oai_crypto/src/NativeCrypto` | 1 | `apiOrigin`/1r, `sha256`/1r |
| `oai_crypto/src/NativeProtectedKeys` | 1 | `createProtectedKeyStore`/1r, `ForegroundOnly`/1r |
| `oai_device_integrity/src/NativeDeviceIntegrity` | 1 | `createDeviceIntegrityService`/1r, `deviceIntegrityService`/1r |
| `oai_file_picker/src/NativeFilePicker` | 1 | `createFilePickerService`/1r |
| `path` | 1 | `normalize`/12c, `dirname`/6c, `style`/6r, `buffer`/5r, `addEventListener`/4c, `Valdi`/3r, `AudioContext`/2r, `BlobBuilder`/2r, `length`/2r, `postMessage`/1c/1r, `push`/2c, `replace`/2c, `setImmediate`/2r, `startsWith`/2c, +23 — call×21 |
| `PersistentStoreNative` | 1 | `AnyAppState`/1r, `exists`/1c, `fetch`/1c, `fetchAll`/1c, `ForegroundOnly`/1r, `includes`/1c, `newPersistentStore`/1c, `remove`/1c, `removeAll`/1c, `store`/1c, `supportsForegroundAccess`/1r — call×2 |
| `TCPSocket` | 1 | `send`/6c, `length`/3r, `subarray`/3c, `substring`/2c, `buffer`/1r, `createServer`/1c, `indexOf`/1c, `message`/1r |
| `valdi_webview/src/WebViewNative` | 1 | `createNativeController`/1r |
| `web_platform/src/BlobNative` | 1 | `BlobData`/1r |
| `web_platform/src/StorageNative` | 1 | `defineProperty`/1c, `localStorage`/1r, `sessionStorage`/1r |

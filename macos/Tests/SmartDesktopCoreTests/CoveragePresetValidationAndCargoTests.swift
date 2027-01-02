// 覆盖 PresetBundleValidator 全量结构校验、条目完整性核对与 Cargo.toml 静态安全审计负向边界。
import Foundation
import SmartDesktopCore
import Testing

/// 定义方案包校验与 Cargo 审计覆盖测试使用的集中常量。
private enum CoveragePresetValidatorConstants {
    static let validPresetId: String = "valid-preset" // 合法方案标识样本
    static let validWidgetKey: String = "card_01" // 合法方案组件键样本
    static let validPluginId: String = "safe-plugin" // 合法插件标识样本
    static let validPluginTopic: String = "plugin.safe-plugin.data" // 合法插件信号主题样本
    static let sampleTsMs: Int64 = 1_700_000_000_000 // 测试基准毫秒时间戳
    static let validAssetRef: String = "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4.png" // 合法 32 位十六进制加后缀背景图资产标识
    static let jpegMagicBytes: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10] // 合法 JPEG 图像头魔数
    static let webpMagicBytes: [UInt8] = [0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50] // 合法 WebP 图像头魔数
    static let pngMagicBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] // 合法 PNG 图像头魔数
}

/// 覆盖 PresetBundleValidator 顶层校验、资产/插件/壁纸条目校验与 Cargo.toml 全分支审计的测试套件。
struct CoveragePresetValidationAndCargoTests {
    /// 验证缺失清单、畸形 JSON、不支持版本、未声明文件、元数据与布局越界全部抛出 presetInvalidArchive。
    @Test
    func validatorRejectsManifestMetadataLayoutAndUndeclaredEntryViolations() throws {
        #expect { try PresetBundleValidator.validate(entries: [:]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        #expect { try PresetBundleValidator.validate(entries: [CoreConstants.presetManifestEntryPath: Data("bad json".utf8)]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let oversizedManifest = Data(count: CoreConstants.presetMaxManifestBytes + 1)
        #expect { try PresetBundleValidator.validate(entries: [CoreConstants.presetManifestEntryPath: oversizedManifest]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let base = makeBaseBundle()
        let badVersion = PresetBundle(schemaVersion: 99, scope: base.scope, metadata: base.metadata, layout: base.layout, widgets: base.widgets, plugins: [], assets: [], wallpaper: nil)
        let badVersionData = try JSONEncoder().encode(badVersion)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(PresetBundle.self, from: badVersionData) }
        #expect { try PresetBundleValidator.validate(entries: [CoreConstants.presetManifestEntryPath: badVersionData]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let undeclaredEntries: [String: Data] = [CoreConstants.presetManifestEntryPath: Data(), "rogue.txt": Data("x".utf8)]
        #expect { try PresetBundleValidator.validate(bundle: base, entries: undeclaredEntries) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let badMetaCases: [PresetMetadata] = [
            PresetMetadata(presetId: "BAD ID!", name: "Ok", createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "   ", createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "Ok", description: String(repeating: "a", count: 401), createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "Ok", author: String(repeating: "a", count: 65), createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "Ok", tags: ["a", "a"], createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "Ok", tags: (0 ..< 9).map { "t\($0)" }, createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "Ok", createdAt: -1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: false),
            PresetMetadata(presetId: "ok-id", name: "Ok", createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: true),
        ]
        for badMeta in badMetaCases {
            let candidate = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: badMeta, layout: base.layout, widgets: base.widgets, plugins: [], assets: [], wallpaper: nil)
            #expect { try PresetBundleValidator.validate(bundle: candidate, entries: [CoreConstants.presetManifestEntryPath: Data()]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        }

        let badGrid = PresetLayout(grid: GridConfig(columns: 1, rows: 1, cellGapPx: 0, safePaddingPx: 0, maxCoverageRatio: 2.0))
        let badDefaultStyle = PresetLayout(grid: .defaultConfig, defaultWidgetAppearance: WidgetAppearance(accentOverride: "bad"))
        for layout in [badGrid, badDefaultStyle] {
            let candidate = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: layout, widgets: base.widgets, plugins: [], assets: [], wallpaper: nil)
            #expect { try PresetBundleValidator.validate(bundle: candidate, entries: [CoreConstants.presetManifestEntryPath: Data()]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        }
    }

    /// 验证小组件载荷、嵌套积木安全动作、图像魔数与插件哈希错误分支。
    @Test
    func validatorRejectsUnsafeWidgetActionsPayloadsAndInvalidSourceHashes() throws {
        let base = makeBaseBundle()
        let emptyWidgets = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: base.layout, widgets: [], plugins: [], assets: [], wallpaper: nil)
        #expect { try PresetBundleValidator.validate(bundle: emptyWidgets, entries: [CoreConstants.presetManifestEntryPath: Data()]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let badWidgets: [PresetWidgetEntry] = [
            makeWidget(key: "BAD KEY!", title: "T", priority: 0.5, payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "   ", priority: 0.5, payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "T", priority: 1.5, payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "T", priority: 0.5, userPrompt: String(repeating: "p", count: 1001), payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "T", priority: 0.5, pluginId: "BAD PLUGIN", payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "T", priority: 0.5, pluginSubs: ["bad.topic"], payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "T", priority: 0.5, appearance: WidgetAppearance(surfaceOpacity: 9.0), payload: .sandbox("<div>x</div>")),
            makeWidget(key: "k1", title: "T", priority: 0.5, payload: .sandbox("   ")),
            makeWidget(key: "k1", title: "T", priority: 0.5, payload: .schema(.blocks(.stack(StackBlock(direction: .vertical, children: [.list(ListBlock(items: [BlockListItem(id: "i1", title: "x", action: .openInChrome(url: "javascript:alert(1)"))]))]))))),
            makeWidget(key: "k1", title: "T", priority: 0.5, payload: .schema(.blocks(.buttonRow(ButtonRowBlock(buttons: [BlockButton(label: "Open", action: .revealInFinder(filePath: "/tmp/../etc/passwd"))]))))),
        ]
        for badWidget in badWidgets {
            let candidate = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: base.layout, widgets: [badWidget], plugins: [], assets: [], wallpaper: nil)
            #expect { try PresetBundleValidator.validate(bundle: candidate, entries: [CoreConstants.presetManifestEntryPath: Data()]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        }

        let safeActionWidget = makeWidget(
            key: "k_safe",
            title: "Safe",
            priority: 0.5,
            payload: .schema(.blocks(.stack(StackBlock(direction: .horizontal, children: [
                .header(HeaderBlock(title: "H")),
                .buttonRow(ButtonRowBlock(buttons: [BlockButton(label: "Copy", action: .copyText(text: "ok"))])),
            ]))))
        )
        let validSafe = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: base.layout, widgets: [safeActionWidget], plugins: [], assets: [], wallpaper: nil)
        try PresetBundleValidator.validate(bundle: validSafe, entries: [CoreConstants.presetManifestEntryPath: Data()])

        #expect(PresetBundleValidator.matchesImageMagic(Data(CoveragePresetValidatorConstants.pngMagicBytes), mimeType: CoreConstants.wallpaperPNGMimeType) == true)
        #expect(PresetBundleValidator.matchesImageMagic(Data(CoveragePresetValidatorConstants.jpegMagicBytes), mimeType: CoreConstants.wallpaperJPEGMimeType) == true)
        #expect(PresetBundleValidator.matchesImageMagic(Data(CoveragePresetValidatorConstants.webpMagicBytes), mimeType: CoreConstants.wallpaperWebPMimeType) == true)
        #expect(PresetBundleValidator.matchesImageMagic(Data([0x00]), mimeType: "image/gif") == false)
        #expect(PresetBundleValidator.matchesImageMagic(Data([0x89, 0x50]), mimeType: CoreConstants.wallpaperPNGMimeType) == false)

        #expect { try PresetBundleValidator.computePluginSourceHash(buildKind: .rustcSingle, sourceFilesByRelativePath: [:]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        #expect { try PresetBundleValidator.computePluginSourceHash(buildKind: .cargo, sourceFilesByRelativePath: [:]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        #expect { try PresetBundleValidator.computePluginSourceHash(buildKind: .cargo, sourceFilesByRelativePath: ["Cargo.toml": Data()]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
    }

    /// 验证背景图资产原始缓存、壁纸光学元数据与插件清单不一致时的条目完整性拒绝分支。
    @Test
    func validatorRejectsInvalidAssetRawCacheWallpaperAndPluginEntries() throws {
        let base = makeBaseBundle()
        let pngBytes = Data(CoveragePresetValidatorConstants.pngMagicBytes) + Data(repeating: 0x01, count: 1024)
        let pngHash = PresetBundleValidator.sha256Hex(of: pngBytes)

        let badRawAsset = PresetAssetEntry(
            assetRef: CoveragePresetValidatorConstants.validAssetRef,
            archivePath: "assets/\(CoveragePresetValidatorConstants.validAssetRef)",
            sha256: pngHash,
            mimeType: CoreConstants.wallpaperPNGMimeType,
            sizeBytes: pngBytes.count,
            rawArchivePath: "assets/raw/missing.png",
            rawSha256: nil,
            rawSizeBytes: nil
        )
        let bundleBadAsset = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: base.layout, widgets: base.widgets, plugins: [], assets: [badRawAsset], wallpaper: nil)
        #expect {
            try PresetBundleValidator.validate(bundle: bundleBadAsset, entries: [CoreConstants.presetManifestEntryPath: Data(), badRawAsset.archivePath: pngBytes])
        } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        var wallMeta = base.metadata
        wallMeta = PresetMetadata(presetId: wallMeta.presetId, name: wallMeta.name, createdAt: 1, updatedAt: 1, sourceAppVersion: "1.0", includesWidgetState: false, includesWallpaper: true)
        let badLumWall = PresetWallpaperEntry(archivePath: "wallpaper/bg.png", sha256: pngHash, mimeType: CoreConstants.wallpaperPNGMimeType, sizeBytes: pngBytes.count, wallpaperTone: .dark, wallpaperLuminance: 2.0, dominantColor: "#112233")
        let badColorWall = PresetWallpaperEntry(archivePath: "wallpaper/bg.png", sha256: pngHash, mimeType: CoreConstants.wallpaperPNGMimeType, sizeBytes: pngBytes.count, wallpaperTone: .dark, wallpaperLuminance: 0.5, dominantColor: "bad")
        for wall in [badLumWall, badColorWall] {
            let b = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: wallMeta, layout: base.layout, widgets: base.widgets, plugins: [], assets: [], wallpaper: wall)
            #expect {
                try PresetBundleValidator.validate(bundle: b, entries: [CoreConstants.presetManifestEntryPath: Data(), wall.archivePath: pngBytes])
            } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        }

        let plugin = PresetPluginEntry(
            id: CoveragePresetValidatorConstants.validPluginId,
            name: "Safe",
            description: "Desc",
            version: "1.0.0",
            buildKind: .rustcSingle,
            topics: [CoveragePresetValidatorConstants.validPluginTopic],
            permissions: PluginPermissions(),
            intervalMs: 1000,
            sourceSha256: pngHash,
            archiveDir: "plugins/\(CoveragePresetValidatorConstants.validPluginId)",
            sourceFiles: ["src/main.rs"]
        )
        let dupPlugins = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: base.layout, widgets: base.widgets, plugins: [plugin, plugin], assets: [], wallpaper: nil)
        #expect { try PresetBundleValidator.validate(bundle: dupPlugins, entries: [CoreConstants.presetManifestEntryPath: Data()]) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let badSingleFiles = PresetPluginEntry(
            id: CoveragePresetValidatorConstants.validPluginId,
            name: "Safe",
            description: "Desc",
            version: "1.0.0",
            buildKind: .rustcSingle,
            topics: [CoveragePresetValidatorConstants.validPluginTopic],
            permissions: PluginPermissions(),
            intervalMs: 1000,
            sourceSha256: pngHash,
            archiveDir: "plugins/\(CoveragePresetValidatorConstants.validPluginId)",
            sourceFiles: ["src/other.rs"]
        )
        let manifest = RustPluginManifest(id: plugin.id, name: plugin.name, description: plugin.description, version: plugin.version, buildKind: .rustcSingle, source: .local, topics: plugin.topics, permissions: plugin.permissions, intervalMs: plugin.intervalMs)
        let manifestBytes = try JSONEncoder().encode(manifest)
        let bSingle = PresetBundle(schemaVersion: 1, scope: .desktopPreset, metadata: base.metadata, layout: base.layout, widgets: base.widgets, plugins: [badSingleFiles], assets: [], wallpaper: nil)
        #expect {
            try PresetBundleValidator.validate(bundle: bSingle, entries: [CoreConstants.presetManifestEntryPath: Data(), "\(plugin.archiveDir)/manifest.json": manifestBytes])
        } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
    }

    /// 系统性验证 Cargo.toml 静态安全审计的全部合法与违规语法路径。
    @Test
    func cargoManifestAuditCoversAllAllowedAndDisallowedSyntaxBranches() {
        let validCargo = """
        # leading comment
        [package]
        name = "demo_#notcomment" # trailing comment
        version = '0.1.0'
        edition = "2021"

        [dependencies]
        sd_plugin_sdk = { path = "\(CoreConstants.presetCargoAllowedSDKPath)" }

        [dependencies.sd_plugin_sdk]
        path = "\(CoreConstants.presetCargoAllowedSDKPath)/"

        [[bin]]
        name = "demo"
        path = "src/main.rs"
        required-features = []

        [profile.release]
        opt-level = 3
        """
        #expect(PresetBundleValidator.auditCargoManifest(validCargo).isEmpty)

        let validDotted = """
        [package]
        name = "dotted"
        [dependencies]
        sd_plugin_sdk.path = "\(CoreConstants.presetCargoAllowedSDKPath)"
        """
        #expect(PresetBundleValidator.auditCargoManifest(validDotted).isEmpty)

        let invalidManifests: [String] = [
            "   ",
            "top = \"outside\"\n[package]\nname = \"a\"",
            "[package]\nname = \"a\0b\"",
            "[package]\nname = \"\"\"multi\"\"\"",
            "[package]\nname = '''multi'''",
            "[dependencies]\nsd_plugin_sdk = \"1.0\"",
            "[package]\n[broken\nname = \"a\"",
            "[package]\nno_equals_line",
            "[package]\nname = \"unclosed",
            "[package]\nval = { a = 1 ]",
            "[package]\n= \"empty_key\"",
            "[package]\nbuild = \"build.rs\"",
            "[package]\na.b = \"nested\"",
            "[package]\nmeta = { k = \"v\" }",
            "[package]\nname = \"a\"\n[build-dependencies]\ncc = \"1.0\"",
            "[package]\nname = \"a\"\n[dependencies]\nserde = \"1.0\"",
            "[package]\nname = \"a\"\n[dependencies]\nsd_plugin_sdk.path = \"../evil\"",
            "[package]\nname = \"a\"\n[dependencies]\nsd_plugin_sdk.a.b = \"x\"",
            "[package]\nname = \"a\"\n[dependencies]\nsd_plugin_sdk = { path = \"\(CoreConstants.presetCargoAllowedSDKPath)\", version = \"1\" }",
            "[package]\nname = \"a\"\n[dependencies.sd_plugin_sdk]\npath = \"../evil\"",
            "[package]\nname = \"a\"\n[[bin]]\npath = \"../outside.rs\"",
            "[package]\nname = \"a\"\n[[bin]]\nproc-macro = true",
            "[package]\nname = \"a\"\n[[bin]]\nunknown = \"x\"",
            "[package]\nname = \"a\"\n[profile.release]\npath = \"x\"",
        ]
        for manifest in invalidManifests {
            #expect(!PresetBundleValidator.auditCargoManifest(manifest).isEmpty)
        }
    }

    /// 构造用于校验测试的基础合法 PresetBundle。
    private func makeBaseBundle() -> PresetBundle {
        PresetBundle(
            schemaVersion: CoreConstants.presetSchemaVersionCurrent,
            scope: .desktopPreset,
            metadata: PresetMetadata(
                presetId: CoveragePresetValidatorConstants.validPresetId,
                name: "Base",
                createdAt: CoveragePresetValidatorConstants.sampleTsMs,
                updatedAt: CoveragePresetValidatorConstants.sampleTsMs,
                sourceAppVersion: "1.0.0",
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: [makeWidget(key: CoveragePresetValidatorConstants.validWidgetKey, title: "Card", priority: 0.5, payload: .sandbox("<div>ok</div>"))],
            plugins: [],
            assets: [],
            wallpaper: nil
        )
    }

    /// 构造可自定义边界参数的方案组件条目。
    private func makeWidget(
        key: String,
        title: String,
        priority: Double,
        userPrompt: String? = nil,
        pluginId: String? = nil,
        pluginSubs: [String]? = nil,
        appearance: WidgetAppearance? = nil,
        payload: PresetWidgetPayload
    ) -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: key,
            title: title,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 3),
            priorityScore: priority,
            userPrompt: userPrompt,
            pluginId: pluginId,
            capabilities: WidgetCapabilities(subscriptions: [], pluginSubscriptions: pluginSubs, actions: [], storage: false),
            appearance: appearance,
            payload: payload
        )
    }
}

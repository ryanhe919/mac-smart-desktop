// 验证 AppUpdateService 状态机、Fail-Closed 校验、MacOSBundleUpdateInstaller 及菜单栏与设置联动。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 覆盖应用更新检查状态机、SHA-256 完整性与 Fail-Closed 安全校验、真实安装器及界面联动的测试套件。
@Suite(.serialized)
@MainActor
struct AppUpdateServiceTests {
    /// 验证手动检查更新的新版本可用、已是最新及 404/403/429/网络错误状态流转。
    @Test
    func manualCheckHandlesAvailableUpToDateAndErrorResponses() async throws {
        let newReleaseData = try UpdateTestFixtures.makeReleaseJSON(tag: AppUITestConstants.updateNewTag)
        let sameReleaseData = try UpdateTestFixtures.makeReleaseJSON(tag: AppUITestConstants.updateSameTag)
        let transport = MockUpdateHTTPTransport { _ in (newReleaseData, AppUITestConstants.updateHTTPStatusOK) }
        let service = makeService(transport: transport)

        await service.checkForUpdates(manual: true)
        guard case let .available(release) = service.status else {
            Issue.record("Expected available status after manual check")
            return
        }
        #expect(release.version == SemanticVersion(major: 0, minor: 2, patch: 0))

        transport.setFetchHandler { _ in (sameReleaseData, AppUITestConstants.updateHTTPStatusOK) }
        await service.checkForUpdates(manual: true)
        #expect(service.status == .upToDate(checkedAtMs: AppUITestConstants.updateClockFixedMs))

        try await assertManualCheckError(service: service, transport: transport, status: AppUITestConstants.updateHTTPStatusNotFound, expectedMessage: UpdateSettingsText.errorNotFound)
        try await assertManualCheckError(service: service, transport: transport, status: AppUITestConstants.updateHTTPStatusForbidden, expectedMessage: UpdateSettingsText.errorRateLimited)
        try await assertManualCheckError(service: service, transport: transport, status: AppUITestConstants.updateHTTPStatusTooManyRequests, expectedMessage: UpdateSettingsText.errorRateLimited)

        transport.setFetchHandler { _ in throw makeNetworkError() }
        await service.checkForUpdates(manual: true)
        #expect(service.status == .failed(message: UpdateSettingsText.errorNetwork))
    }

    /// 验证自动检查静默跳过已忽略版本与网络错误，且手动检查忽略跳过版本标记并正常提示更新。
    @Test
    func automaticCheckRespectsSkippedVersionAndStaysSilentOnNetworkFailure() async throws {
        let newReleaseData = try UpdateTestFixtures.makeReleaseJSON(tag: AppUITestConstants.updateNewTag)
        let transport = MockUpdateHTTPTransport { _ in throw makeNetworkError() }
        let service = makeService(transport: transport)

        await service.checkForUpdates(manual: false, skippedVersion: nil)
        #expect(service.status == .idle)

        transport.setFetchHandler { _ in (newReleaseData, AppUITestConstants.updateHTTPStatusOK) }
        await service.checkForUpdates(manual: false, skippedVersion: AppUITestConstants.updateNewVersion)
        #expect(service.status == .upToDate(checkedAtMs: AppUITestConstants.updateClockFixedMs))

        await service.checkForUpdates(manual: true, skippedVersion: AppUITestConstants.updateNewVersion)
        guard case let .available(release) = service.status else {
            Issue.record("Expected manual check to surface skipped version")
            return
        }
        #expect(release.version.description == AppUITestConstants.updateNewVersion)
    }

    /// 验证内联 SHA-256 校验通过、解压就绪、重启调度回调触发及下载临时文件清理全链路。
    @Test
    func downloadWithInlineDigestVerifiesStagesSchedulesAndCleansTempFile() async throws {
        let payload = Data(AppUITestConstants.updatePayloadBytesText.utf8)
        let expectedHash = UpdateTestFixtures.sha256Hex(of: payload)
        let releaseData = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: expectedHash)
        let transport = MockUpdateHTTPTransport(downloadPayload: payload) { _ in
            (releaseData, AppUITestConstants.updateHTTPStatusOK)
        }
        let installer = MockAppUpdateInstaller(selfReplaceAllowed: true)
        let service = makeService(transport: transport, installer: installer)
        var terminatedCount = 0
        service.onTerminateForRelaunch = { terminatedCount += 1 }

        await service.checkForUpdates(manual: true)
        await service.downloadAndPrepareUpdate()

        guard case let .readyToInstall(release, stagedPath) = service.status else {
            Issue.record("Expected readyToInstall status after valid inline SHA-256 verification")
            return
        }
        #expect(stagedPath == AppUITestConstants.updateStagedAppPath)
        #expect(installer.recordedExtractCalls().count == 1)
        #expect(installer.recordedExtractCalls().first?.expectedVersion == release.version)

        let downloadedURL = try #require(transport.recordedLastDownloadedTempURL())
        #expect(!FileManager.default.fileExists(atPath: downloadedURL.path))

        let scheduled = service.installPreparedUpdateAndRelaunch()
        #expect(scheduled == true)
        #expect(service.status == .installing(release: release))
        #expect(terminatedCount == 1)
        #expect(installer.recordedScheduleCalls().count == 1)
    }

    /// 验证无内联摘要时拉取 SHA256SUMS.txt 校验通过并推进至就绪状态。
    @Test
    func downloadFallsBackToChecksumURLAndSucceedsWhenMatched() async throws {
        let payload = Data(AppUITestConstants.updatePayloadBytesText.utf8)
        let expectedHash = UpdateTestFixtures.sha256Hex(of: payload)
        let releaseData = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: nil, includeChecksumAsset: true)
        let sumsData = Data("\(expectedHash)  \(AppUITestConstants.updateAssetName)\n".utf8)
        let transport = MockUpdateHTTPTransport(downloadPayload: payload) { request in
            if request.url?.lastPathComponent == CoreConstants.updateChecksumFileName {
                return (sumsData, AppUITestConstants.updateHTTPStatusOK)
            }
            return (releaseData, AppUITestConstants.updateHTTPStatusOK)
        }
        let installer = MockAppUpdateInstaller(selfReplaceAllowed: true)
        let service = makeService(transport: transport, installer: installer)

        await service.checkForUpdates(manual: true)
        await service.downloadAndPrepareUpdate()

        guard case .readyToInstall = service.status else {
            Issue.record("Expected readyToInstall when SHA256SUMS.txt verification succeeds")
            return
        }
        #expect(installer.recordedExtractCalls().count == 1)
    }

    /// 验证哈希不匹配、缺少全部校验和及校验文件 404 或缺条目均执行 Fail-Closed 拦截并删除临时文件。
    @Test
    func downloadEnforcesFailClosedChecksumVerificationAndRemovesTempFiles() async throws {
        let payload = Data(AppUITestConstants.updatePayloadBytesText.utf8)
        let mismatchRelease = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: AppUITestConstants.updateWrongSHA256Hex)
        try await assertDownloadFailClosed(
            payload: payload,
            releaseData: mismatchRelease,
            checksumResponse: nil,
            expectedMessage: UpdateSettingsText.errorChecksumMismatch
        )

        let noChecksumRelease = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: nil, includeChecksumAsset: false)
        try await assertDownloadFailClosed(
            payload: payload,
            releaseData: noChecksumRelease,
            checksumResponse: nil,
            expectedMessage: UpdateSettingsText.errorChecksumMissing
        )

        let sumsRelease = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: nil, includeChecksumAsset: true)
        try await assertDownloadFailClosed(
            payload: payload,
            releaseData: sumsRelease,
            checksumResponse: (Data(), AppUITestConstants.updateHTTPStatusNotFound),
            expectedMessage: UpdateSettingsText.errorChecksumMissing
        )

        let missingEntrySums = Data("\(UpdateTestFixtures.sha256Hex(of: payload))  \(AppUITestConstants.updateOtherAssetName)\n".utf8)
        try await assertDownloadFailClosed(
            payload: payload,
            releaseData: sumsRelease,
            checksumResponse: (missingEntrySums, AppUITestConstants.updateHTTPStatusOK),
            expectedMessage: UpdateSettingsText.errorChecksumMissing
        )
    }

    /// 验证非可写应用包环境清理临时文件并切失败提示，且 openReleasePage 按状态转发正确发布地址。
    @Test
    func downloadGuardsNonReplaceableBundleAndOpenReleasePageForwardsTargetURL() async throws {
        let payload = Data(AppUITestConstants.updatePayloadBytesText.utf8)
        let expectedHash = UpdateTestFixtures.sha256Hex(of: payload)
        let releaseData = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: expectedHash)
        let transport = MockUpdateHTTPTransport(downloadPayload: payload) { _ in
            (releaseData, AppUITestConstants.updateHTTPStatusOK)
        }
        let installer = MockAppUpdateInstaller(selfReplaceAllowed: false)
        let service = makeService(transport: transport, installer: installer)
        var openedURLs: [URL] = []
        service.onOpenExternalURL = { openedURLs.append($0) }

        service.openReleasePage()
        #expect(openedURLs.last?.absoluteString == CoreConstants.updateReleasesPageURL)

        await service.checkForUpdates(manual: true)
        service.openReleasePage()
        #expect(openedURLs.last?.absoluteString == AppUITestConstants.updateReleaseHTMLURL)

        await service.downloadAndPrepareUpdate()
        #expect(service.status == .failed(message: UpdateSettingsText.cannotSelfReplaceHint))
        #expect(installer.recordedExtractCalls().isEmpty)
        let downloadedURL = try #require(transport.recordedLastDownloadedTempURL())
        #expect(!FileManager.default.fileExists(atPath: downloadedURL.path))
    }

    /// 验证 MacOSBundleUpdateInstaller 在真实临时目录中的权限探测、合法包解压校验及非法元数据拦截。
    @Test
    func macOSBundleUpdateInstallerValidatesRealTempBundlesAndRejectsTamperedArchives() async throws {
        let installer = MacOSBundleUpdateInstaller()
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(AppUITestConstants.updateTempDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let nonAppDir = tempRoot.appendingPathComponent(AppUITestConstants.updateNonAppDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: nonAppDir, withIntermediateDirectories: true)
        let missingAppURL = tempRoot.appendingPathComponent(AppUITestConstants.updateNonExistentAppName, isDirectory: true)
        #expect(installer.canSelfReplaceBundle(at: nonAppDir) == false)
        #expect(installer.canSelfReplaceBundle(at: missingAppURL) == false)

        let expectedVersion = try #require(SemanticVersion(string: AppUITestConstants.updateNewVersion))
        let validWorkDir = tempRoot.appendingPathComponent(AppUITestConstants.updateInstallerValidDirName, isDirectory: true)
        let validZip = try UpdateTestFixtures.createZippedAppBundle(
            in: validWorkDir,
            bundleIdentifier: CoreConstants.updateBundleIdentifier,
            shortVersion: AppUITestConstants.updateNewVersion
        )
        let validSourceApp = validWorkDir.appendingPathComponent(AppUITestConstants.updateValidAppName, isDirectory: true)
        #expect(installer.canSelfReplaceBundle(at: validSourceApp) == true)

        let extractedApp = try await installer.extractAndValidateBundle(zipURL: validZip, expectedVersion: expectedVersion)
        defer { try? FileManager.default.removeItem(at: extractedApp.deletingLastPathComponent().deletingLastPathComponent()) }
        #expect(extractedApp.lastPathComponent == AppUITestConstants.updateValidAppName)

        let wrongIdZip = try UpdateTestFixtures.createZippedAppBundle(
            in: tempRoot.appendingPathComponent(AppUITestConstants.updateInstallerWrongIdDirName, isDirectory: true),
            bundleIdentifier: AppUITestConstants.updateWrongBundleId,
            shortVersion: AppUITestConstants.updateNewVersion
        )
        await assertExtractThrows(installer: installer, zipURL: wrongIdZip, expectedVersion: expectedVersion)

        let wrongVersionZip = try UpdateTestFixtures.createZippedAppBundle(
            in: tempRoot.appendingPathComponent(AppUITestConstants.updateInstallerWrongVerDirName, isDirectory: true),
            bundleIdentifier: CoreConstants.updateBundleIdentifier,
            shortVersion: AppUITestConstants.updateWrongBundleVersion
        )
        await assertExtractThrows(installer: installer, zipURL: wrongVersionZip, expectedVersion: expectedVersion)
    }

    /// 验证 StatusBarController 可用版本菜单文案切换及 SettingsViewModel 自动更新偏好与跳过回调联动。
    @Test
    func statusBarAndSettingsViewModelSynchronizeUpdatePreferencesAndActions() throws {
        _ = NSApplication.shared
        let controller = StatusBarController()
        let statusItem = try extractStatusItem(from: controller)
        defer { NSStatusBar.system.removeStatusItem(statusItem) }

        var checkTriggered = 0
        controller.onCheckForUpdates = { checkTriggered += 1 }
        controller.updateAvailableVersion(AppUITestConstants.updateNewVersion)
        let menu = try #require(statusItem.menu)
        let availableIndex = try #require(
            menu.items.firstIndex { $0.title == AppUITestConstants.updateExpectedMenuAvailableTitle }
        )
        menu.performActionForItem(at: availableIndex)
        #expect(checkTriggered == 1)

        controller.updateAvailableVersion(nil)
        #expect(menu.items.contains { $0.title == AppConstants.menuTitleCheckForUpdates })

        let permissionMock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: permissionMock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )
        var committed: [UserPreferences] = []
        var skippedVersions: [String] = []
        viewModel.onCommitPreferences = { committed.append($0) }
        viewModel.onVersionSkipped = { skippedVersions.append($0) }

        viewModel.setAutoCheckUpdates(false)
        #expect(viewModel.preferences.autoCheckUpdates == false)
        #expect(committed.last?.autoCheckUpdates == false)

        let release = try makeSampleReleaseInfo()
        viewModel.updateStatus = .available(release)
        viewModel.skipAvailableUpdateVersion()
        #expect(viewModel.preferences.skippedUpdateVersion == AppUITestConstants.updateNewVersion)
        #expect(committed.last?.skippedUpdateVersion == AppUITestConstants.updateNewVersion)
        #expect(skippedVersions == [AppUITestConstants.updateNewVersion])
    }

    /// 构造注入指定传输桩、安装器桩与固定时钟的 AppUpdateService 测试实例。
    private func makeService(
        transport: MockUpdateHTTPTransport,
        installer: MockAppUpdateInstaller = MockAppUpdateInstaller()
    ) -> AppUpdateService {
        AppUpdateService(
            currentVersion: SemanticVersion(major: 0, minor: 1, patch: 0),
            architecture: .arm64,
            bundleURL: URL(fileURLWithPath: AppUITestConstants.updateFakeBundlePath),
            transport: transport,
            installer: installer,
            clock: FixedUpdateClock(timestampMs: AppUITestConstants.updateClockFixedMs)
        )
    }

    /// 构造模拟底层离线网络错误的 NSError 实例。
    private nonisolated func makeNetworkError() -> NSError {
        NSError(
            domain: AppUITestConstants.updateNetworkErrorDomain,
            code: AppUITestConstants.updateNetworkErrorCode,
            userInfo: [NSLocalizedDescriptionKey: AppUITestConstants.updateNetworkErrorMessage]
        )
    }

    /// 断言手动检查在给定 HTTP 状态码下进入失败态并展示预期中文错误提示。
    private func assertManualCheckError(
        service: AppUpdateService,
        transport: MockUpdateHTTPTransport,
        status: Int,
        expectedMessage: String
    ) async throws {
        transport.setFetchHandler { _ in (Data(), status) }
        await service.checkForUpdates(manual: true)
        #expect(service.status == .failed(message: expectedMessage))
    }

    /// 断言下载校验失败或缺失校验和时阻断解压、切入预期失败态并删除已下载临时文件。
    private func assertDownloadFailClosed(
        payload: Data,
        releaseData: Data,
        checksumResponse: (Data, Int)?,
        expectedMessage: String
    ) async throws {
        let transport = MockUpdateHTTPTransport(downloadPayload: payload) { request in
            if request.url?.lastPathComponent == CoreConstants.updateChecksumFileName,
               let checksumResponse {
                return checksumResponse
            }
            return (releaseData, AppUITestConstants.updateHTTPStatusOK)
        }
        let installer = MockAppUpdateInstaller(selfReplaceAllowed: true)
        let service = makeService(transport: transport, installer: installer)

        await service.checkForUpdates(manual: true)
        await service.downloadAndPrepareUpdate()

        #expect(service.status == .failed(message: expectedMessage))
        #expect(installer.recordedExtractCalls().isEmpty)
        let downloadedURL = try #require(transport.recordedLastDownloadedTempURL())
        #expect(!FileManager.default.fileExists(atPath: downloadedURL.path))
    }

    /// 断言 MacOSBundleUpdateInstaller 对异常元数据压缩包抛出安装校验错误。
    private func assertExtractThrows(
        installer: MacOSBundleUpdateInstaller,
        zipURL: URL,
        expectedVersion: SemanticVersion
    ) async {
        do {
            let unexpected = try await installer.extractAndValidateBundle(
                zipURL: zipURL,
                expectedVersion: expectedVersion
            )
            try? FileManager.default.removeItem(at: unexpected.deletingLastPathComponent().deletingLastPathComponent())
            Issue.record("Expected extractAndValidateBundle to throw for tampered archive")
        } catch {
            #expect(error is SmartDesktopError)
        }
    }

    /// 构造用于设置视图模型跳过版本联动的强类型发布信息夹具。
    private func makeSampleReleaseInfo() throws -> AppReleaseInfo {
        let htmlURL = try #require(URL(string: AppUITestConstants.updateReleaseHTMLURL))
        let downloadURL = try #require(URL(string: AppUITestConstants.updateAssetDownloadURL))
        return AppReleaseInfo(
            tagName: AppUITestConstants.updateNewTag,
            version: SemanticVersion(major: 0, minor: 2, patch: 0),
            title: AppUITestConstants.updateReleaseTitle,
            releaseNotes: AppUITestConstants.updateReleaseNotes,
            htmlURL: htmlURL,
            assetName: AppUITestConstants.updateAssetName,
            downloadURL: downloadURL,
            assetSizeBytes: AppUITestConstants.updateAssetSizeBytes
        )
    }

    /// 通过反射提取 StatusBarController 底层 NSStatusItem 以便校验菜单项并清理系统栏图标。
    private func extractStatusItem(from controller: StatusBarController) throws -> NSStatusItem {
        let mirror = Mirror(reflecting: controller)
        let match = mirror.children.first { $0.label == AppUITestConstants.statusItemMirrorPropertyName }
        return try #require(match?.value as? NSStatusItem)
    }
}

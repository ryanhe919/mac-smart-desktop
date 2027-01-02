// 覆盖 URLSessionUpdateTransport、MacOSBundleUpdateInstaller、AppUpdateService 与 LaunchAtLoginService。
import Foundation
import ServiceManagement
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 验证离线更新网络传输、安装包校验、更新服务状态机与登录项映射逻辑。
extension CoverageCoreRoot {
    /// 验证更新传输、安装校验与开机自启服务的测试套件。
    @Suite(.serialized)
    struct UpdateAndLaunchAtLoginTests {
        /// 验证 URLSessionUpdateTransport 覆盖 200/非 HTTP/网络失败/非信任重定向/404/超限与流式分块下载。
        @Test("URLSessionUpdateTransport covers HTTP responses, untrusted redirects, size limits, and streaming")
        func urlSessionUpdateTransportOfflinePaths() async throws {
            defer { CoverageCoreURLProtocol.uninstall() }
            let sessionConfig = URLSessionConfiguration.ephemeral
            sessionConfig.protocolClasses = [CoverageCoreURLProtocol.self]
            let transport = URLSessionUpdateTransport(session: URLSession(configuration: sessionConfig))
            let trustedURL = try #require(URL(string: AppUITestConstants.covCoreUpdateTrustedReleaseURL))
            let downloadURL = try #require(URL(string: AppUITestConstants.covCoreUpdateTrustedDownloadURL))
            let untrustedURL = try #require(URL(string: AppUITestConstants.covCoreUpdateUntrustedRedirectURL))
            let okResp = try #require(
                HTTPURLResponse(
                    url: trustedURL,
                    statusCode: AppUITestConstants.covCoreUpdateHTTPStatusOK,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )
            )
            CoverageCoreURLProtocol.install { _ in
                (okResp, Data("ok-body".utf8))
            }
            let (fetchedData, statusCode) = try await transport.fetchData(from: URLRequest(url: trustedURL))
            #expect(statusCode == AppUITestConstants.covCoreUpdateHTTPStatusOK)
            #expect(String(data: fetchedData, encoding: .utf8) == "ok-body")
            CoverageCoreURLProtocol.install { request in
                let url = request.url ?? trustedURL
                let nonHTTP = URLResponse(url: url, mimeType: "text/plain", expectedContentLength: 0, textEncodingName: nil)
                return (nonHTTP, Data())
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await transport.fetchData(from: URLRequest(url: trustedURL))
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await transport.downloadFile(
                    from: URLRequest(url: downloadURL),
                    maxBytes: AppUITestConstants.covCoreUpdateMaxTestBytes
                ) { _ in }
            }
            let untrustedResp = try #require(
                HTTPURLResponse(
                    url: untrustedURL,
                    statusCode: AppUITestConstants.covCoreUpdateHTTPStatusOK,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )
            )
            CoverageCoreURLProtocol.install { _ in
                (untrustedResp, Data("bad".utf8))
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await transport.downloadFile(
                    from: URLRequest(url: downloadURL),
                    maxBytes: AppUITestConstants.covCoreUpdateMaxTestBytes
                ) { _ in }
            }
            let serverErrResp = try #require(
                HTTPURLResponse(
                    url: downloadURL,
                    statusCode: AppUITestConstants.covCoreUpdateHTTPStatusServerError,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil
                )
            )
            CoverageCoreURLProtocol.install { _ in
                (serverErrResp, Data())
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await transport.downloadFile(
                    from: URLRequest(url: downloadURL),
                    maxBytes: AppUITestConstants.covCoreUpdateMaxTestBytes
                ) { _ in }
            }
            let oversized = Data(repeating: 0x41, count: AppUITestConstants.covCoreUpdateOversizedBodyBytes)
            let oversizedResp = try #require(
                HTTPURLResponse(
                    url: downloadURL,
                    statusCode: AppUITestConstants.covCoreUpdateHTTPStatusOK,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Length": "\(oversized.count)"]
                )
            )
            CoverageCoreURLProtocol.install { _ in
                (oversizedResp, oversized)
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await transport.downloadFile(
                    from: URLRequest(url: downloadURL),
                    maxBytes: AppUITestConstants.covCoreUpdateMaxTestBytes
                ) { _ in }
            }
            let chunkPayload = Data(repeating: 0x42, count: AppUITestConstants.covCoreUpdateStreamChunkBytes)
            let chunkResp = try #require(
                HTTPURLResponse(
                    url: downloadURL,
                    statusCode: AppUITestConstants.covCoreUpdateHTTPStatusOK,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Length": "\(chunkPayload.count)"]
                )
            )
            CoverageCoreURLProtocol.install { _ in
                (chunkResp, chunkPayload)
            }
            let tempFile = try await transport.downloadFile(
                from: URLRequest(url: downloadURL),
                maxBytes: Int64(chunkPayload.count + 1024)
            ) { _ in }
            defer { try? FileManager.default.removeItem(at: tempFile) }
            let written = try Data(contentsOf: tempFile)
            #expect(written.count == chunkPayload.count)
        }

        /// 验证 MacOSBundleUpdateInstaller 对可替换权限、损坏压缩包、错误包信息与缺失暂存包的校验。
        @Test("MacOSBundleUpdateInstaller covers self-replace checks, corrupt zips, and invalid bundles")
        func macOSBundleUpdateInstallerValidationPaths() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let installer = MacOSBundleUpdateInstaller(currentBundleURL: nil, enforceCodeSignature: false)
            let nonAppURL = tempRoot.appendingPathComponent("NotAnApp.txt")
            try Data("x".utf8).write(to: nonAppURL)
            #expect(!installer.canSelfReplaceBundle(at: nonAppURL))
            let missingApp = tempRoot.appendingPathComponent("Missing.app", isDirectory: true)
            #expect(!installer.canSelfReplaceBundle(at: missingApp))
            let validApp = tempRoot.appendingPathComponent("Writable.app", isDirectory: true)
            try FileManager.default.createDirectory(at: validApp, withIntermediateDirectories: true)
            #expect(installer.canSelfReplaceBundle(at: validApp))
            #expect(throws: SmartDesktopError.self) {
                try installer.scheduleReplaceAndRelaunch(
                    stagedAppURL: missingApp,
                    targetBundleURL: validApp,
                    currentPID: ProcessInfo.processInfo.processIdentifier
                )
            }
            let badZip = tempRoot.appendingPathComponent("corrupt.zip")
            try Data("not-a-zip".utf8).write(to: badZip)
            await #expect(throws: SmartDesktopError.self) {
                _ = try await installer.extractAndValidateBundle(
                    zipURL: badZip,
                    expectedVersion: SemanticVersion(major: 2, minor: 0, patch: 0)
                )
            }
            let wrongBundleZip = try UpdateTestFixtures.createZippedAppBundle(
                in: tempRoot.appendingPathComponent("wrong-id", isDirectory: true),
                bundleIdentifier: AppUITestConstants.covCoreFakeBundleId,
                shortVersion: AppUITestConstants.covCoreUpdateVersionNew
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await installer.extractAndValidateBundle(
                    zipURL: wrongBundleZip,
                    expectedVersion: SemanticVersion(major: 2, minor: 5, patch: 0)
                )
            }
            let goodDir = tempRoot.appendingPathComponent("good-bundle", isDirectory: true)
            try FileManager.default.createDirectory(at: goodDir, withIntermediateDirectories: true)
            let goodZip = try UpdateTestFixtures.createZippedAppBundle(
                in: goodDir,
                bundleIdentifier: CoreConstants.updateBundleIdentifier,
                shortVersion: AppUITestConstants.covCoreUpdateVersionNew
            )
            let extracted = try await installer.extractAndValidateBundle(
                zipURL: goodZip,
                expectedVersion: SemanticVersion(major: 2, minor: 5, patch: 0)
            )
            defer { try? FileManager.default.removeItem(at: extracted.deletingLastPathComponent().deletingLastPathComponent()) }
            #expect(extracted.lastPathComponent == AppUITestConstants.updateValidAppName)
        }

        /// 验证 AppUpdateService 覆盖自更新能力、版本号解析、自动检查调度与安装异常状态映射。
        @MainActor
        @Test("AppUpdateService covers bundle version resolution, error mappings, and schedule failure")
        func appUpdateServiceEdgeCases() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let resolvedVersion = AppUpdateService.resolveCurrentBundleVersion()
            #expect(resolvedVersion.major >= 0)
            let transport = MockUpdateHTTPTransport { _ in
                (Data(), AppUITestConstants.covCoreUpdateHTTPStatusRateLimited)
            }
            let scheduleError = NSError(
                domain: AppUITestConstants.covCoreUnknownErrorDomain,
                code: AppUITestConstants.covCoreUnknownErrorCode
            )
            let installer = MockAppUpdateInstaller(selfReplaceAllowed: true, scheduleError: scheduleError)
            let service = AppUpdateService(
                currentVersion: SemanticVersion(major: 1, minor: 0, patch: 0),
                bundleURL: tempRoot.appendingPathComponent("App.app", isDirectory: true),
                transport: transport,
                installer: installer,
                clock: FixedUpdateClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            #expect(service.canSelfInstallUpdate)
            #expect(!service.installPreparedUpdateAndRelaunch())
            var openedURL: URL?
            service.onOpenExternalURL = { openedURL = $0 }
            service.openReleasePage()
            #expect(openedURL == AppUpdateService.defaultReleasesPageURL)
            await service.checkForUpdates(manual: true)
            let isRateLimited: Bool = {
                if case let .failed(msg) = service.status {
                    return msg == UpdateSettingsText.errorRateLimited
                }
                return false
            }()
            #expect(isRateLimited)
            transport.setFetchHandler { _ in
                (Data("not-json".utf8), AppUITestConstants.covCoreUpdateHTTPStatusOK)
            }
            await service.checkForUpdates(manual: true)
            let isInvalidRelease: Bool = {
                if case let .failed(msg) = service.status {
                    return msg == UpdateSettingsText.errorInvalidRelease
                }
                return false
            }()
            #expect(isInvalidRelease)
            transport.setFetchHandler { _ in
                throw NSError(
                    domain: AppUITestConstants.covCoreUnknownErrorDomain,
                    code: AppUITestConstants.covCoreUnknownErrorCode
                )
            }
            await service.checkForUpdates(manual: false)
            let payload = Data("zip-content".utf8)
            let sha = UpdateTestFixtures.sha256Hex(of: payload)
            let releaseJSON = try UpdateTestFixtures.makeReleaseJSON(
                tag: "v\(AppUITestConstants.covCoreUpdateVersionNew)",
                inlineSHA256: sha
            )
            transport.setFetchHandler { _ in (releaseJSON, AppUITestConstants.covCoreUpdateHTTPStatusOK) }
            transport.setDownloadResult(payload: payload)
            await service.checkForUpdates(manual: true)
            service.openReleasePage()
            #expect(openedURL?.absoluteString == AppUITestConstants.updateReleaseHTMLURL)
            await service.downloadAndPrepareUpdate()
            #expect(!service.installPreparedUpdateAndRelaunch())
            let isScheduleFailed: Bool = {
                if case let .failed(msg) = service.status {
                    return msg == UpdateSettingsText.errorScheduleReplaceFailed
                }
                return false
            }()
            #expect(isScheduleFailed)
            service.startAutomaticChecks(isEnabled: { false }, skippedVersion: { nil })
            service.stopAutomaticChecks()
        }

        /// 验证 SystemLaunchAtLoginService 状态映射与非应用包调试环境的安全降级错误。
        @Test("SystemLaunchAtLoginService maps all SMAppService statuses and guards non-bundle runtime")
        func launchAtLoginServiceMappingAndGuards() {
            #expect(SystemLaunchAtLoginService.mapSystemStatus(.enabled) == .enabled)
            #expect(SystemLaunchAtLoginService.mapSystemStatus(.requiresApproval) == .requiresApproval)
            #expect(SystemLaunchAtLoginService.mapSystemStatus(.notRegistered) == .notRegistered)
            #expect(SystemLaunchAtLoginService.mapSystemStatus(.notFound) == .unavailable)
            let service = SystemLaunchAtLoginService()
            #expect(service.status == .unavailable)
            #expect(!service.isEnabled)
            #expect(throws: SmartDesktopError.self) {
                _ = try service.setEnabled(true)
            }
            #expect(throws: SmartDesktopError.self) {
                _ = try service.setEnabled(false)
            }
            let stub = CoverageStubLaunchAtLoginService(status: .enabled)
            #expect(stub.isEnabled)
        }
    }
}

// 提供应用更新服务与真实安装器测试共用的 Mock 传输、Mock 安装器、固定时钟与夹具构造工具。
import CryptoKit
import Foundation
import SmartDesktopCore
@testable import SmartDesktopApp

/// 返回固定时间戳以消除更新测试时间不确定性的确定性时钟桩。
struct FixedUpdateClock: ClockProtocol {
    let timestampMs: Int64

    /// 返回固定时间戳对应的 Date 对象。
    func now() -> Date {
        Date(timeIntervalSince1970: Double(timestampMs) / CoreConstants.millisecondsPerSecond)
    }

    /// 返回预设的固定 Unix 毫秒整数时间戳。
    func nowTimestampMs() -> Int64 {
        timestampMs
    }
}

/// 替代真实 URLSession 的线程安全更新网络传输测试桩，支持自定义接口响应与临时文件下载。
final class MockUpdateHTTPTransport: UpdateHTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var fetchHandler: @Sendable (URLRequest) throws -> (Data, Int)
    private var downloadPayload: Data
    private var downloadError: Error?
    private var fetchedURLs: [URL] = []
    private var lastDownloadedTempURL: URL?

    /// 使用默认数据响应处理器与下载负载字节初始化网络传输桩。
    init(
        downloadPayload: Data = Data(AppUITestConstants.updatePayloadBytesText.utf8),
        fetchHandler: @escaping @Sendable (URLRequest) throws -> (Data, Int)
    ) {
        self.downloadPayload = downloadPayload
        self.fetchHandler = fetchHandler
    }

    /// 更新后续 fetchData 调用执行的自定义响应处理器。
    func setFetchHandler(_ handler: @escaping @Sendable (URLRequest) throws -> (Data, Int)) {
        lock.withLock { fetchHandler = handler }
    }

    /// 配置流式下载写入临时文件的字节内容或指定抛出错误。
    func setDownloadResult(payload: Data, error: Error? = nil) {
        lock.withLock {
            downloadPayload = payload
            downloadError = error
        }
    }

    /// 返回已记录的所有元数据与校验和请求 URL 历史列表。
    func recordedFetchedURLs() -> [URL] {
        lock.withLock { fetchedURLs }
    }

    /// 返回最近一次模拟下载创建的临时文件路径以供校验是否自动清理。
    func recordedLastDownloadedTempURL() -> URL? {
        lock.withLock { lastDownloadedTempURL }
    }

    /// 记录请求地址并执行预设处理器返回响应字节与 HTTP 状态码。
    func fetchData(from request: URLRequest) async throws -> (Data, Int) {
        let handler = lock.withLock {
            if let url = request.url {
                fetchedURLs.append(url)
            }
            return fetchHandler
        }
        return try handler(request)
    }

    /// 将预设负载写入受控临时文件并上报下载进度，或按配置抛出下载异常。
    func downloadFile(
        from request: URLRequest,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        _ = request
        _ = maxBytes
        let (payload, error) = lock.withLock { (downloadPayload, downloadError) }
        if let error {
            throw error
        }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.updateTempZipPrefix)\(UUID().uuidString)\(AppConstants.updateDownloadFileSuffix)"
        )
        try payload.write(to: tempURL)
        lock.withLock { lastDownloadedTempURL = tempURL }
        onProgress(AppUITestConstants.updateHalfProgress)
        onProgress(AppUITestConstants.updateFullProgress)
        return tempURL
    }
}

/// 替代真实 ditto 解压与 Shell 替换脚本的线程安全更新安装器测试桩。
final class MockAppUpdateInstaller: AppUpdateInstaller, @unchecked Sendable {
    private let lock = NSLock()
    private var selfReplaceAllowed: Bool
    private var stagedAppURL: URL
    private var extractError: Error?
    private var scheduleError: Error?
    private var extractCalls: [(zipURL: URL, expectedVersion: SemanticVersion)] = []
    private var scheduleCalls: [(stagedAppURL: URL, targetBundleURL: URL, pid: Int32)] = []

    /// 使用可替换标志、解压返回路径及可选预设异常初始化安装器桩。
    init(
        selfReplaceAllowed: Bool = true,
        stagedAppURL: URL = URL(fileURLWithPath: AppUITestConstants.updateStagedAppPath),
        extractError: Error? = nil,
        scheduleError: Error? = nil
    ) {
        self.selfReplaceAllowed = selfReplaceAllowed
        self.stagedAppURL = stagedAppURL
        self.extractError = extractError
        self.scheduleError = scheduleError
    }

    /// 返回预设的当前应用包是否支持原地自动替换标志。
    func canSelfReplaceBundle(at bundleURL: URL) -> Bool {
        _ = bundleURL
        return lock.withLock { selfReplaceAllowed }
    }

    /// 记录解压调用参数并返回预设暂存路径或抛出预设解压异常。
    func extractAndValidateBundle(zipURL: URL, expectedVersion: SemanticVersion) async throws -> URL {
        try lock.withLock {
            extractCalls.append((zipURL, expectedVersion))
            if let extractError {
                throw extractError
            }
            return stagedAppURL
        }
    }

    /// 记录原地替换调度参数并在存在预设异常时抛出错误。
    func scheduleReplaceAndRelaunch(stagedAppURL: URL, targetBundleURL: URL, currentPID: Int32) throws {
        try lock.withLock {
            scheduleCalls.append((stagedAppURL, targetBundleURL, currentPID))
            if let scheduleError {
                throw scheduleError
            }
        }
    }

    /// 返回迄今全部 extractAndValidateBundle 调用记录。
    func recordedExtractCalls() -> [(zipURL: URL, expectedVersion: SemanticVersion)] {
        lock.withLock { extractCalls }
    }

    /// 返回迄今全部 scheduleReplaceAndRelaunch 调用记录。
    func recordedScheduleCalls() -> [(stagedAppURL: URL, targetBundleURL: URL, pid: Int32)] {
        lock.withLock { scheduleCalls }
    }
}

/// 封装更新单测使用的 Release JSON、SHA-256 摘要及临时 macOS 应用包夹具构造方法。
enum UpdateTestFixtures {
    /// 计算给定字节数据的标准小写 64 位 SHA-256 十六进制摘要。
    static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: AppConstants.updateSHA256ByteHexFormat, $0) }.joined()
    }

    /// 构造符合 GitHub Releases API 结构的最新正式版本 JSON 载荷。
    static func makeReleaseJSON(
        tag: String = AppUITestConstants.updateNewTag,
        inlineSHA256: String? = nil,
        includeChecksumAsset: Bool = false
    ) throws -> Data {
        var zipAsset: [String: Any] = [
            "name": AppUITestConstants.updateAssetName,
            "browser_download_url": AppUITestConstants.updateAssetDownloadURL,
            "size": AppUITestConstants.updateAssetSizeBytes,
        ]
        if let inlineSHA256 {
            zipAsset["digest"] = "\(CoreConstants.updateDigestSHA256Prefix)\(inlineSHA256)"
        }
        var assets: [[String: Any]] = [zipAsset]
        if includeChecksumAsset {
            assets.append([
                "name": CoreConstants.updateChecksumFileName,
                "browser_download_url": AppUITestConstants.updateChecksumDownloadURL,
                "size": AppUITestConstants.updateHTTPStatusOK,
            ])
        }
        let payload: [String: Any] = [
            "tag_name": tag,
            "name": AppUITestConstants.updateReleaseTitle,
            "body": AppUITestConstants.updateReleaseNotes,
            "html_url": AppUITestConstants.updateReleaseHTMLURL,
            "draft": false,
            "prerelease": false,
            "assets": assets,
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [])
    }

    /// 在指定临时根目录下构造带 Info.plist 与可执行文件的 macOS .app 包并用 ditto 打包为 .zip。
    static func createZippedAppBundle(
        in rootDir: URL,
        bundleIdentifier: String,
        shortVersion: String
    ) throws -> URL {
        let appURL = rootDir.appendingPathComponent(AppUITestConstants.updateValidAppName, isDirectory: true)
        let contentsDir = appURL.appendingPathComponent(AppUITestConstants.updateBundleContentsDir, isDirectory: true)
        let macOSDir = contentsDir.appendingPathComponent(AppUITestConstants.updateBundleMacOSDir, isDirectory: true)
        try FileManager.default.createDirectory(at: macOSDir, withIntermediateDirectories: true)

        let infoPlist: [String: Any] = [
            AppConstants.infoPlistBundleIdentifierKey: bundleIdentifier,
            AppConstants.infoPlistShortVersionKey: shortVersion,
            AppUITestConstants.sigVerifierInfoPlistExecutableKey: CoreConstants.updateExecutableName,
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent(AppUITestConstants.updateBundleInfoPlistFile))

        let executableURL = macOSDir.appendingPathComponent(CoreConstants.updateExecutableName)
        try Data(AppUITestConstants.updateExecutableStubScript.utf8).write(to: executableURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: AppUITestConstants.updateExecutablePermissions],
            ofItemAtPath: executableURL.path
        )

        try signAdHocBundle(at: appURL)
        let zipURL = rootDir.appendingPathComponent(AppUITestConstants.updateZipArchiveFileName)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: AppConstants.updateDittoExecutablePath)
        process.arguments = [
            AppUITestConstants.updateDittoCreateFlag,
            AppUITestConstants.updateDittoPKZipFlag,
            AppUITestConstants.updateDittoKeepParentFlag,
            appURL.path,
            zipURL.path,
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return zipURL
    }

    /// 对临时构造的测试应用包执行 ad-hoc 深度签名以满足安装器严格签名核验。
    private static func signAdHocBundle(at appURL: URL) throws {
        let signProcess = Process()
        signProcess.executableURL = URL(fileURLWithPath: AppConstants.updateCodesignExecutablePath)
        signProcess.arguments = [
            AppUITestConstants.sigVerifierCodesignForceFlag,
            AppConstants.updateCodesignDeepFlag,
            AppUITestConstants.sigVerifierCodesignSignFlag,
            AppUITestConstants.sigVerifierAdHocSignTarget,
            appURL.path,
        ]
        signProcess.standardInput = FileHandle.nullDevice
        signProcess.standardOutput = FileHandle.nullDevice
        signProcess.standardError = FileHandle.nullDevice
        try signProcess.run()
        signProcess.waitUntilExit()
    }
}

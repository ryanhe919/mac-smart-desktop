// 覆盖绑定签名身份的目录权限持久化、四态签名摘要与权限页告警横幅渲染的确定性测试。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖受保护目录跨重启身份持久化、签名切换失效清理、四态签名文案与权限页告警渲染的测试套件。
@Suite(.serialized)
@MainActor
struct PermissionsPersistenceAndSigningBannerTests {
    /// 验证同固定证书身份下目录授权零弹窗跨重启恢复，以及目录被拒绝后从持久化记录中移除。
    @Test
    func folderPermissionsPersistAcrossRestartAndRemoveDeniedEntries() async throws {
        let suiteName = "\(AppUITestConstants.permPersistSuitePrefix)\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let fixedSig = makePrimaryLeafSignature()

        let mock1 = MockSystemPermissionService(
            baseStates: makeUndeterminedFolderStates(),
            requestResults: [.folderDownloads: .granted, .folderDesktop: .granted]
        )
        let vm1 = makeSettingsViewModel(mock: mock1, health: .fixedCertificate, signature: fixedSig, defaults: defaults)
        vm1.requestPermission(.folderDownloads)
        await waitUntilPermissionIdle(vm1)
        vm1.requestPermission(.folderDesktop)
        await waitUntilPermissionIdle(vm1)
        #expect(vm1.permissions.state(for: .folderDownloads) == .granted)
        #expect(vm1.permissions.state(for: .folderDesktop) == .granted)

        let mock2 = MockSystemPermissionService(
            baseStates: makeUndeterminedFolderStates(),
            requestResults: [.folderDownloads: .denied]
        )
        let vm2 = makeSettingsViewModel(mock: mock2, health: .fixedCertificate, signature: fixedSig, defaults: defaults)
        #expect(mock2.recordedRequests().isEmpty)
        #expect(vm2.permissions.state(for: .folderDownloads) == .granted)
        #expect(vm2.permissions.state(for: .folderDesktop) == .granted)
        #expect(vm2.permissions.state(for: .folderDocuments) == .notDetermined)

        vm2.requestPermission(.folderDownloads)
        await waitUntilPermissionIdle(vm2)
        #expect(vm2.permissions.state(for: .folderDownloads) == .denied)

        let mock3 = MockSystemPermissionService(baseStates: makeUndeterminedFolderStates())
        let vm3 = makeSettingsViewModel(mock: mock3, health: .fixedCertificate, signature: fixedSig, defaults: defaults)
        #expect(mock3.recordedRequests().isEmpty)
        #expect(vm3.permissions.state(for: .folderDownloads) == .notDetermined)
        #expect(vm3.permissions.state(for: .folderDesktop) == .granted)
    }

    /// 验证切换异源证书或退化为临时签名时自动清空持久化与内存目录缓存并恢复待确认状态。
    @Test
    func identitySwitchOrAdHocDegradationClearsPersistedAndInMemoryFolderCache() async throws {
        let suiteName = "\(AppUITestConstants.permPersistSuitePrefix)\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let inspectorBox = MutableSigningInspectorBox(health: .fixedCertificate, signature: makePrimaryLeafSignature())
        let mock = MockSystemPermissionService(
            baseStates: makeUndeterminedFolderStates(),
            requestResults: [.folderDownloads: .granted]
        )
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { inspectorBox.current() },
            persistedFolderDefaults: defaults
        )
        viewModel.requestPermission(.folderDownloads)
        await waitUntilPermissionIdle(viewModel)
        #expect(defaults.dictionary(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey) != nil)

        mock.setBaseStates(makeUndeterminedFolderStates())
        inspectorBox.update(health: .fixedCertificate, signature: makeSecondaryLeafSignature())
        viewModel.refreshPermissions()
        #expect(defaults.object(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey) == nil)
        #expect(viewModel.probedFolderStates.isEmpty)
        #expect(viewModel.permissions.state(for: .folderDownloads) == .notDetermined)

        try await verifyAdHocDegradationClearsCache(defaults: defaults)
    }

    /// 验证默认 nil 持久化存储参数不读写污染 UserDefaults.standard 且跨实例不隐式回放授权。
    @Test
    func defaultNilPersistedFolderDefaultsDoesNotPolluteStandardUserDefaults() async {
        let standardBefore = UserDefaults.standard.object(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey)
        let fixedSig = makePrimaryLeafSignature()
        let mock1 = MockSystemPermissionService(
            baseStates: makeUndeterminedFolderStates(),
            requestResults: [.folderDownloads: .granted]
        )
        let vm1 = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock1,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { (.fixedCertificate, fixedSig) }
        )
        vm1.requestPermission(.folderDownloads)
        await waitUntilPermissionIdle(vm1)
        #expect(vm1.permissions.state(for: .folderDownloads) == .granted)

        let standardAfter = UserDefaults.standard.object(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey)
        #expect((standardBefore == nil) == (standardAfter == nil))

        let mock2 = MockSystemPermissionService(baseStates: makeUndeterminedFolderStates())
        let vm2 = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock2,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { (.fixedCertificate, fixedSig) }
        )
        #expect(vm2.permissions.state(for: .folderDownloads) == .notDetermined)
    }

    /// 验证 signingStatusSummary 与 fixedSigningIdentityCaption 准确覆盖四种运行态签名场景。
    @Test
    func signingStatusSummaryAndCaptionCoverAllFourRuntimeSigningStates() {
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let devIDSig = BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: AppUITestConstants.permPersistTeamIdPrimary,
            leafCertificateSHA1: AppUITestConstants.permPersistLeafSHA1Primary,
            designatedRequirement: AppUITestConstants.permPersistFixedDR
        )
        let devIDVM = makeSettingsViewModel(mock: mock, health: .fixedCertificate, signature: devIDSig, defaults: nil)
        #expect(devIDVM.signingStatusSummary == AppUITestConstants.permPersistExpectedDevIDSummary)
        #expect(devIDVM.fixedSigningIdentityCaption == AppUITestConstants.permPersistExpectedDevIDCaption)

        let leafVM = makeSettingsViewModel(
            mock: mock,
            health: .fixedCertificate,
            signature: makePrimaryLeafSignature(),
            defaults: nil
        )
        #expect(leafVM.signingStatusSummary == AppUITestConstants.permPersistExpectedLeafSummary)
        #expect(leafVM.fixedSigningIdentityCaption == AppUITestConstants.permPersistExpectedLeafCaption)

        let adHocVM = makeSettingsViewModel(
            mock: mock,
            health: .adHocOrUnstable,
            signature: BundleCodeSignature(isAdHoc: true),
            defaults: nil
        )
        #expect(adHocVM.signingStatusSummary == PermissionConstants.signing.adHocSummary)
        #expect(adHocVM.fixedSigningIdentityCaption == nil)

        let devRuntimeVM = makeSettingsViewModel(mock: mock, health: .notAppBundle, signature: nil, defaults: nil)
        #expect(devRuntimeVM.signingStatusSummary == PermissionConstants.signing.devRuntimeSummary)
        #expect(devRuntimeVM.fixedSigningIdentityCaption == nil)
    }

    /// 验证权限页在临时签名告警、降透模式、固定证书标识及自动化未运行提示下均稳定布局无崩溃。
    @Test
    func permissionsSettingsViewRendersSigningBannerFixedBadgeAndStoppedAutomationHint() {
        _ = NSApplication.shared
        var states = MockSystemPermissionService.allGrantedStates()
        states[.automationChrome] = .targetNotRunning
        states[.fullDiskAccess] = .notDetermined
        states[.folderDownloads] = .notDetermined
        let mock = MockSystemPermissionService(baseStates: states)

        let adHocVM = makeSettingsViewModel(
            mock: mock,
            health: .adHocOrUnstable,
            signature: BundleCodeSignature(isAdHoc: true),
            defaults: nil
        )
        assertPermissionsViewLayoutsCleanly(viewModel: adHocVM, reducedTransparency: false)
        assertPermissionsViewLayoutsCleanly(viewModel: adHocVM, reducedTransparency: true)

        let fixedVM = makeSettingsViewModel(
            mock: mock,
            health: .fixedCertificate,
            signature: makePrimaryLeafSignature(),
            defaults: nil
        )
        assertPermissionsViewLayoutsCleanly(viewModel: fixedVM, reducedTransparency: false)
        assertPermissionsViewLayoutsCleanly(viewModel: fixedVM, reducedTransparency: true)
    }

    /// 验证从固定证书退化至临时 ad-hoc 签名态时同步清空持久化记录与内存探测缓存。
    private func verifyAdHocDegradationClearsCache(defaults: UserDefaults) async throws {
        let inspectorBox = MutableSigningInspectorBox(health: .fixedCertificate, signature: makePrimaryLeafSignature())
        let mock = MockSystemPermissionService(
            baseStates: makeUndeterminedFolderStates(),
            requestResults: [.folderDesktop: .granted]
        )
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { inspectorBox.current() },
            persistedFolderDefaults: defaults
        )
        viewModel.requestPermission(.folderDesktop)
        await waitUntilPermissionIdle(viewModel)
        #expect(defaults.dictionary(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey) != nil)

        mock.setBaseStates(makeUndeterminedFolderStates())
        inspectorBox.update(health: .adHocOrUnstable, signature: BundleCodeSignature(isAdHoc: true))
        viewModel.refreshPermissions()
        #expect(defaults.object(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey) == nil)
        #expect(viewModel.probedFolderStates.isEmpty)
        #expect(viewModel.permissions.state(for: .folderDesktop) == .notDetermined)
    }

    /// 构造注入指定签名评估结果与可选持久化域的设置视图模型测试实例。
    private func makeSettingsViewModel(
        mock: MockSystemPermissionService,
        health: AppSigningHealth,
        signature: BundleCodeSignature?,
        defaults: UserDefaults?
    ) -> SettingsViewModel {
        SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            signingInspector: { (health, signature) },
            persistedFolderDefaults: defaults
        )
    }

    /// 构造完全磁盘访问与三大受保护目录均处于待确认状态的基础权限状态映射。
    private func makeUndeterminedFolderStates() -> [SystemPermissionID: SystemPermissionState] {
        var states = MockSystemPermissionService.allGrantedStates()
        states[.fullDiskAccess] = .notDetermined
        states[.folderDownloads] = .notDetermined
        states[.folderDesktop] = .notDetermined
        states[.folderDocuments] = .notDetermined
        return states
    }

    /// 构造主固定自签名叶证书且无 cdhash 指定代码需求的签名样本。
    private func makePrimaryLeafSignature() -> BundleCodeSignature {
        BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: AppUITestConstants.permPersistLeafSHA1Primary,
            designatedRequirement: AppUITestConstants.permPersistFixedDR
        )
    }

    /// 构造用于验证证书切换失效清理的异源固定自签名叶证书样本。
    private func makeSecondaryLeafSignature() -> BundleCodeSignature {
        BundleCodeSignature(
            isAdHoc: false,
            teamIdentifier: nil,
            leafCertificateSHA1: AppUITestConstants.permPersistLeafSHA1Secondary,
            designatedRequirement: AppUITestConstants.permPersistSecondaryDR
        )
    }

    /// 在 NSHostingView 中按指定降透模式承载权限页并断言完整布局无崩溃。
    private func assertPermissionsViewLayoutsCleanly(
        viewModel: SettingsViewModel,
        reducedTransparency: Bool
    ) {
        let hostSize = NSSize(
            width: AppUITestConstants.permPersistBannerHostWidth,
            height: AppUITestConstants.permPersistBannerHostHeight
        )
        let rootView = PermissionsSettingsView(viewModel: viewModel)
            .environment(\.sdReducedTransparency, reducedTransparency)
        let host = NSHostingView(rootView: rootView)
        host.frame = NSRect(origin: .zero, size: hostSize)
        host.layoutSubtreeIfNeeded()
        CoverageViewsRenderSupport.stopProgressIndicators(in: host)
        #expect(host.frame.width == AppUITestConstants.permPersistBannerHostWidth)
        #expect(host.frame.height == AppUITestConstants.permPersistBannerHostHeight)
    }

    /// 轮询等待单步异步权限请求完成并复位请求中占位标识。
    private func waitUntilPermissionIdle(_ viewModel: SettingsViewModel) async {
        for _ in 0 ..< AppUITestConstants.settingsAsyncPollLimit where viewModel.requestingPermissionId != nil {
            try? await Task.sleep(nanoseconds: AppUITestConstants.settingsWindowZeroWaitNanos)
        }
    }
}

/// 在并发测试中线程安全动态切换模拟运行态签名健康度与证书身份的可变容器。
private final class MutableSigningInspectorBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: (AppSigningHealth, BundleCodeSignature?)

    /// 使用初始运行态签名健康度与签名模型初始化可变检查器容器。
    init(health: AppSigningHealth, signature: BundleCodeSignature?) {
        value = (health, signature)
    }

    /// 读取当前生效的模拟签名健康度与签名身份元组。
    func current() -> (AppSigningHealth, BundleCodeSignature?) {
        lock.withLock { value }
    }

    /// 动态更新后续权限刷新时返回的模拟签名健康度与签名身份。
    func update(health: AppSigningHealth, signature: BundleCodeSignature?) {
        lock.withLock { value = (health, signature) }
    }
}

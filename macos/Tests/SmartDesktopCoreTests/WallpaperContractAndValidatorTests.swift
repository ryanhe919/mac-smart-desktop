// 验证 WallpaperImageValidator 体积边界与魔数校验以及壁纸相关领域模型的向后兼容编解码。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖壁纸单信任边界字节校验器、第十三工具契约与缺字段历史 JSON 兼容解码的核心测试套件。
struct WallpaperContractAndValidatorTests {
    /// 验证 WallpaperImageValidator 严格执行 1024B 至 33554432B 闭区间字节边界拦截与放行。
    @Test
    func validatorEnforcesExactByteSizeBoundaries() throws {
        let header = CoreTestConstants.wallpaperValidPNGHeader
        assertThrowsInvalidOutput {
            _ = try WallpaperImageValidator.validate(
                makePaddedImage(header: header, totalBytes: CoreTestConstants.wallpaperUnderMinBytes)
            )
        }
        let minImage = try WallpaperImageValidator.validate(
            makePaddedImage(header: header, totalBytes: CoreTestConstants.wallpaperExactMinBytes)
        )
        #expect(minImage.format == .png)
        #expect(minImage.data.count == CoreTestConstants.wallpaperExactMinBytes)

        let maxImage = try WallpaperImageValidator.validate(
            makePaddedImage(header: header, totalBytes: CoreTestConstants.wallpaperExactMaxBytes)
        )
        #expect(maxImage.format == .png)
        #expect(maxImage.data.count == CoreTestConstants.wallpaperExactMaxBytes)

        assertThrowsInvalidOutput {
            _ = try WallpaperImageValidator.validate(
                makePaddedImage(header: header, totalBytes: CoreTestConstants.wallpaperOverMaxBytes)
            )
        }
    }

    /// 验证 PNG、JPEG 与 WebP 合法魔数被准确识别并映射到标准扩展名与 MIME 类型。
    @Test
    func validatorAcceptsPNGJPEGAndWebPMagicHeaders() throws {
        let size = CoreTestConstants.wallpaperExactMinBytes
        let png = try WallpaperImageValidator.validate(
            makePaddedImage(header: CoreTestConstants.wallpaperValidPNGHeader, totalBytes: size)
        )
        #expect(png.format == .png)
        #expect(png.fileExtension == CoreConstants.wallpaperPNGExtension)
        #expect(png.mimeType == CoreConstants.wallpaperPNGMimeType)

        let jpeg = try WallpaperImageValidator.validate(
            makePaddedImage(header: CoreTestConstants.wallpaperValidJPEGHeader, totalBytes: size)
        )
        #expect(jpeg.format == .jpeg)
        #expect(jpeg.fileExtension == CoreConstants.wallpaperJPEGExtension)
        #expect(jpeg.mimeType == CoreConstants.wallpaperJPEGMimeType)

        let webp = try WallpaperImageValidator.validate(
            makePaddedImage(header: CoreTestConstants.wallpaperValidWebPHeader, totalBytes: size)
        )
        #expect(webp.format == .webp)
        #expect(webp.fileExtension == CoreConstants.wallpaperWebPExtension)
        #expect(webp.mimeType == CoreConstants.wallpaperWebPMimeType)
    }

    /// 验证截断 WebP、破坏头标识 WebP 与 JSON 伪装字节流统一抛出 llmInvalidOutput。
    @Test
    func validatorRejectsTruncatedWebPAndSpoofedJSON() {
        assertThrowsInvalidOutput {
            _ = try WallpaperImageValidator.validate(Data(CoreTestConstants.wallpaperTruncatedWebPShortBytes))
        }
        let corruptedWebP = makePaddedImage(
            header: CoreTestConstants.wallpaperCorruptedWebPHeader,
            totalBytes: CoreTestConstants.wallpaperExactMinBytes
        )
        assertThrowsInvalidOutput {
            _ = try WallpaperImageValidator.validate(corruptedWebP)
        }
        assertThrowsInvalidOutput {
            _ = try WallpaperImageValidator.validate(makeSpoofedJSONData())
        }
    }

    /// 验证 DesktopCheckpoint 原壁纸路径与 VisualCritiqueReport 壁纸搭配向后兼容解码。
    @Test
    func checkpointAndCritiqueReportSupportWallpaperBackwardCompatibility() throws {
        #expect(AssistantToolName.generateAndApplyWallpaper.rawValue == CoreTestConstants.wallpaperExpectedToolRawValue)
        let base = DesktopCheckpoint(
            activeWidgets: [],
            archivedWidgets: [],
            capturedAtMs: CoreTestConstants.initialClockMs
        )
        let withPath = DesktopCheckpoint(
            activeWidgets: [],
            archivedWidgets: [],
            capturedAtMs: CoreTestConstants.initialClockMs,
            previousWallpaperPath: CoreTestConstants.wallpaperPreviousPath
        )
        #expect(base.previousWallpaperPath == nil)
        #expect(withPath.previousWallpaperPath == CoreTestConstants.wallpaperPreviousPath)

        let legacy = try JSONDecoder().decode(
            VisualCritiqueReport.self,
            from: Data(CoreTestConstants.wallpaperLegacyCritiqueJSON.utf8)
        )
        #expect(legacy.wallpaperHarmony == nil)
        #expect(legacy.passed)

        let rich = makeSampleWallpaperCritiqueReport()
        let roundTripped = try JSONDecoder().decode(VisualCritiqueReport.self, from: JSONEncoder().encode(rich))
        #expect(roundTripped == rich)
    }

    /// 验证缺失新字段的历史 UserPreferences 与 AIProviderPreferences JSON 回填默认值并支持覆写往返。
    @Test
    func wallpaperPreferencesDecodeLegacyJSONWithSafeDefaultsAndRoundTrip() throws {
        let decodedLegacy = try JSONDecoder().decode(
            UserPreferences.self,
            from: Data(CoreTestConstants.wallpaperLegacyUserPrefsJSON.utf8)
        )
        #expect(decodedLegacy.autoReplaceWallpaperOnBeautify)
        #expect(decodedLegacy.ai.geminiImageModel == CoreConstants.aiDefaultGeminiImageModel)

        let emptyAI = try JSONDecoder().decode(
            AIProviderPreferences.self,
            from: Data(CoreTestConstants.wallpaperEmptyAIProviderJSON.utf8)
        )
        #expect(emptyAI.geminiImageModel == CoreConstants.aiDefaultGeminiImageModel)

        var customized = decodedLegacy
        customized.autoReplaceWallpaperOnBeautify = false
        customized.ai.geminiImageModel = CoreTestConstants.wallpaperCustomGeminiImageModel
        let reloaded = try JSONDecoder().decode(UserPreferences.self, from: JSONEncoder().encode(customized))
        #expect(!reloaded.autoReplaceWallpaperOnBeautify)
        #expect(reloaded.ai.geminiImageModel == CoreTestConstants.wallpaperCustomGeminiImageModel)
    }

    /// 构造携带壁纸搭配评估的 VisualCritiqueReport 测试样本。
    private func makeSampleWallpaperCritiqueReport() -> VisualCritiqueReport {
        let harmony = WallpaperHarmonyAssessment(
            score: CoreTestConstants.wallpaperHarmonySampleScore,
            mismatch: true,
            reason: CoreTestConstants.wallpaperHarmonySampleReason,
            recommendedPrompt: CoreTestConstants.wallpaperHarmonySamplePrompt
        )
        return VisualCritiqueReport(
            overallScore: CoreTestConstants.visualReviewSampleOverallScore,
            geometryScore: CoreTestConstants.visualReviewSampleGeoScore,
            visionScore: CoreTestConstants.visualReviewSampleVisionScore,
            passed: true,
            summary: CoreTestConstants.visualReviewSummaryPrefix,
            defects: [],
            rounds: 1,
            providerUsed: CoreTestConstants.visualReviewProviderTag,
            wallpaperHarmony: harmony
        )
    }

    /// 构造以指定文件头魔数开头并零填充至目标总长度的确定性字节数据。
    private func makePaddedImage(header: [UInt8], totalBytes: Int) -> Data {
        var data = Data(count: totalBytes)
        data.replaceSubrange(0 ..< min(header.count, totalBytes), with: header)
        return data
    }

    /// 构造达到合法体积阈值但内容为纯文本 JSON 的伪装图像载荷。
    private func makeSpoofedJSONData() -> Data {
        let prefix = CoreTestConstants.wallpaperSpoofedJSONPrefix
        let paddingCount = max(1, CoreTestConstants.wallpaperExactMinBytes - prefix.utf8.count)
        let text = prefix + String(repeating: "x", count: paddingCount) + "\"}"
        return Data(text.utf8)
    }

    /// 断言给定校验闭包抛出错误码为 llmInvalidOutput 的领域错误。
    private func assertThrowsInvalidOutput(_ action: () throws -> Void) {
        do {
            try action()
            Issue.record("Expected SmartDesktopError.llmInvalidOutput")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmInvalidOutput)
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }
}

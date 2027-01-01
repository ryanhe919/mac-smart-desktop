// 扩展 SettingsViewModel 封装本地方案库列表刷新、一键应用、重命名、分享导出与一键撤销逻辑。
import Foundation
import SmartDesktopCore

/// 为 SettingsViewModel 扩展「方案管理」分页的全部响应式状态操作与格式化工具方法。
public extension SettingsViewModel {
    /// 同步最新本地方案库摘要列表与内存可撤销导入状态到设置视图模型。
    func updatePresetsState(
        presets: [LocalPresetSummary],
        canUndo: Bool,
        lastImportedName: String?
    ) {
        localPresets = presets
        canUndoLastPresetImport = canUndo
        lastImportedPresetName = lastImportedName
    }

    /// 从外部协调器同步刷新本地方案库列表与撤销状态。
    func refreshLocalPresets() {
        if let state = onFetchPresetsState?() {
            updatePresetsState(
                presets: state.presets,
                canUndo: state.canUndo,
                lastImportedName: state.lastImportedName
            )
        }
    }

    /// 打开桌面方案导出弹窗以保存当前桌面或另存为 .sdpreset 文件。
    func openExportPresetSheet(defaultName: String?) {
        presetNotice = nil
        onOpenExportPresetSheet?(defaultName)
    }

    /// 拉起原生文件面板选取外部 .sdpreset 文件并进入零信任导入预览。
    func openImportPresetPanel() {
        presetNotice = nil
        onOpenImportPresetPanel?()
    }

    /// 触发应用指定的本地方案文件（走统一零信任导入预览与撤销快照保护管线）。
    func applyLocalPreset(_ summary: LocalPresetSummary) {
        presetNotice = nil
        onApplyLocalPreset?(summary)
    }

    /// 重命名指定本地方案并同步刷新方案列表与界面提示。
    func renameLocalPreset(id: String, newName: String) {
        presetNotice = nil
        do {
            try onRenameLocalPreset?(id, newName)
            refreshLocalPresets()
            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
            presetNotice = String(format: PresetSettingsText.libraryRenameSuccessFormat, trimmed)
        } catch let domainError as SmartDesktopError {
            presetNotice = domainError.userMessage
        } catch {
            presetNotice = error.localizedDescription
        }
    }

    /// 通过原生保存面板零重编复制导出指定本地方案文件。
    func exportLocalPreset(_ summary: LocalPresetSummary) {
        presetNotice = nil
        do {
            if let exportedURL = try onExportLocalPreset?(summary) {
                presetNotice = String(
                    format: PresetSettingsText.libraryExportSuccessFormat,
                    exportedURL.lastPathComponent
                )
            }
        } catch let domainError as SmartDesktopError {
            presetNotice = domainError.userMessage
        } catch {
            presetNotice = error.localizedDescription
        }
    }

    /// 调起系统原生隔空投送与分享面板分享指定本地方案文件。
    func shareLocalPreset(_ summary: LocalPresetSummary) {
        onShareLocalPreset?(summary)
    }

    /// 删除指定本地方案文件并刷新列表（绝不影响当前桌面组件）。
    func deleteLocalPreset(id: String) {
        presetNotice = nil
        do {
            try onDeleteLocalPreset?(id)
            refreshLocalPresets()
        } catch let domainError as SmartDesktopError {
            presetNotice = domainError.userMessage
        } catch {
            presetNotice = error.localizedDescription
        }
    }

    /// 异步执行一键撤销最近导入方案，还原桌面组件、默认外观与壁纸。
    func undoLastPresetImport() {
        guard !isUndoingPresetImport else {
            return
        }
        isUndoingPresetImport = true
        presetNotice = nil
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                try await onUndoLastPresetImport?()
                refreshLocalPresets()
                presetNotice = PresetSettingsText.undoBannerSuccessNotice
            } catch let domainError as SmartDesktopError {
                presetNotice = domainError.userMessage
            } catch {
                presetNotice = error.localizedDescription
            }
            isUndoingPresetImport = false
        }
    }

    /// 将本地方案的字节体积与更新时间戳格式化为紧凑的等宽展示文案。
    func formattedPresetSizeAndDate(_ summary: LocalPresetSummary) -> String {
        let sizeText = Self.formattedPresetByteSize(summary.fileSizeBytes)
        let date = Date(timeIntervalSince1970: Double(summary.updatedAt) / CoreConstants.millisecondsPerSecond)
        let formatter = DateFormatter()
        formatter.dateFormat = PresetSettingsText.libraryDateFormat
        return "\(sizeText) · \(formatter.string(from: date))"
    }

    /// 将字节数格式化为 KB 或 MB 字符串。
    private static func formattedPresetByteSize(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        if value >= PresetSettingsText.fileSizeBytesPerMB {
            return String(format: PresetSettingsText.fileSizeMBFormat, value / PresetSettingsText.fileSizeBytesPerMB)
        }
        let kilobytes = max(1.0, value / PresetSettingsText.fileSizeBytesPerKB)
        return String(format: PresetSettingsText.fileSizeKBFormat, kilobytes)
    }
}

// 定义可供领域内核与采集器注入的本地文件系统读取协议及默认实现。
import Foundation

/// 封装单个本地文件或目录条目的基础元数据属性。
public struct FileAttributes: Sendable, Equatable {
    public let isDirectory: Bool
    public let isPackage: Bool
    public let sizeBytes: Int64
    public let modifiedAt: Date?
    public let addedAt: Date?

    /// 使用目录标志、包标志、字节大小与时间戳初始化文件属性模型。
    public init(
        isDirectory: Bool,
        isPackage: Bool,
        sizeBytes: Int64,
        modifiedAt: Date?,
        addedAt: Date?
    ) {
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
        self.addedAt = addedAt
    }
}

/// 抽象本地目录列举、存在性判断、元数据读取与文本读取的文件系统接口。
public protocol FileSystemProtocol: Sendable {
    /// 判断指定路径的常规文件或目录是否存在。
    func fileExists(atPath path: String) -> Bool

    /// 判断指定路径是否为真实存在的本地目录。
    func directoryExists(atPath path: String) -> Bool

    /// 枚举指定目录下的一级子条目地址列表。
    func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL]

    /// 读取指定路径文件或目录的类型、大小及修改与加入时间属性。
    func attributes(at url: URL) throws -> FileAttributes

    /// 以 UTF-8 编码读取目标文件的完整文本内容。
    func readUTF8String(at url: URL) throws -> String

    /// 按需递归创建目标本地目录。
    func createDirectory(at url: URL) throws
}

/// 基于 Foundation FileManager 的本机文件系统默认实现。
public struct LocalFileSystem: FileSystemProtocol {
    /// 初始化本机文件系统实现。
    public init() {}

    /// 判断指定路径条目是否存在于本机磁盘。
    public func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    /// 判断指定路径是否为本机真实存在的目录。
    public func directoryExists(atPath path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// 枚举指定目录下的一级子条目地址列表。
    public func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL] {
        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isPackageKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .addedToDirectoryDateKey,
            .creationDateKey,
        ]
        let options: FileManager.DirectoryEnumerationOptions = includingHidden ? [] : [.skipsHiddenFiles]
        return try FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: keys,
            options: options
        )
    }

    /// 读取指定路径文件或目录的基础元数据属性。
    public func attributes(at url: URL) throws -> FileAttributes {
        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isPackageKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .addedToDirectoryDateKey,
            .creationDateKey,
        ]
        let values = try url.resourceValues(forKeys: keys)
        let added = values.addedToDirectoryDate ?? values.contentModificationDate ?? values.creationDate
        return FileAttributes(
            isDirectory: values.isDirectory ?? false,
            isPackage: values.isPackage ?? false,
            sizeBytes: Int64(values.fileSize ?? 0),
            modifiedAt: values.contentModificationDate,
            addedAt: added
        )
    }

    /// 以 UTF-8 编码读取目标文件文本内容。
    public func readUTF8String(at url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    /// 递归创建目标本地目录。
    public func createDirectory(at url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}

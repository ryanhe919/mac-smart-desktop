// 扩展 WasmWASICapabilityPolicy 在链接 WASI 导入后覆写全部写与越权系统调用以强制执行只读沙箱。
import Foundation
import SmartDesktopCore
@_spi(Fuzzing) import WasmKit
import WasmKitWASI

/// 为 WasmWASICapabilityPolicy 扩展只读 WASI 链接包装器，阻止全部文件系统写入、删除、改名与元数据修改。
public extension WasmWASICapabilityPolicy {
    /// 按最小权限白名单链接 WASI 宿主函数并强制覆写全部写类、fd_write、path_open 与权限查询调用。
    static func linkReadOnly(
        wasi: WASIBridgeToHost,
        to imports: inout Imports,
        store: Store,
        capabilities: [WASICapability],
        stubUnlinked: Bool = true
    ) {
        wasi.link(to: &imports, store: store, capabilities: capabilities, stubUnlinked: stubUnlinked)
        let functions = wasi.hostFunctions(capabilities: capabilities, stubUnlinked: stubUnlinked)
        for name in CollectorsConstants.wasmWASIMutatingSyscalls {
            if let original = functions[name] {
                defineReadOnlyDeniedFunction(name: name, type: original.type, on: &imports, store: store)
            }
        }
        if let fdWrite = functions[CollectorsConstants.wasmWASIFdWriteName] {
            let impl = fdWrite.implementation
            imports.define(
                module: CollectorsConstants.wasmWASIModuleName,
                name: CollectorsConstants.wasmWASIFdWriteName,
                Function(store: store, type: fdWrite.type, body: makeReadOnlyFdWriteBody(forwarding: impl))
            )
        }
        if let pathOpen = functions[CollectorsConstants.wasmWASIPathOpenName] {
            let impl = pathOpen.implementation
            imports.define(
                module: CollectorsConstants.wasmWASIModuleName,
                name: CollectorsConstants.wasmWASIPathOpenName,
                Function(store: store, type: pathOpen.type, body: makeReadOnlyPathOpenBody(forwarding: impl))
            )
        }
        if let fdStatGet = functions[CollectorsConstants.wasmWASIFdStatGetName] {
            let impl = fdStatGet.implementation
            imports.define(
                module: CollectorsConstants.wasmWASIModuleName,
                name: CollectorsConstants.wasmWASIFdStatGetName,
                Function(store: store, type: fdStatGet.type, body: makeReadOnlyFdStatGetBody(forwarding: impl))
            )
        }
        if let fdSetFlags = functions[CollectorsConstants.wasmWASIFdStatSetFlagsName] {
            let impl = fdSetFlags.implementation
            imports.define(
                module: CollectorsConstants.wasmWASIModuleName,
                name: CollectorsConstants.wasmWASIFdStatSetFlagsName,
                Function(store: store, type: fdSetFlags.type, body: makeReadOnlyFdSetFlagsBody(forwarding: impl))
            )
        }
        if let fdRenumber = functions[CollectorsConstants.wasmWASIFdRenumberName] {
            let impl = fdRenumber.implementation
            imports.define(
                module: CollectorsConstants.wasmWASIModuleName,
                name: CollectorsConstants.wasmWASIFdRenumberName,
                Function(store: store, type: fdRenumber.type, body: makeReadOnlyFdRenumberBody(forwarding: impl))
            )
        }
    }

    /// 构造无条件返回只读文件系统错误码 EROFS 的 WASI 宿主拦截函数。
    private static func defineReadOnlyDeniedFunction(
        name: String,
        type: FunctionType,
        on imports: inout Imports,
        store: Store
    ) {
        imports.define(
            module: CollectorsConstants.wasmWASIModuleName,
            name: name,
            Function(store: store, type: type) { _, _ in
                [.i32(CollectorsConstants.wasmWASIErrnoROFS)]
            }
        )
    }

    /// 构造仅放行 stdout 与 stderr 并拦截其余全部文件描述符写入的 fd_write 包装体。
    private static func makeReadOnlyFdWriteBody(
        forwarding original: @escaping @Sendable (Memory, [Value]) throws -> [Value]
    ) -> Function.Implementation {
        { caller, arguments in
            guard let first = arguments.first,
                  case let .i32(fd) = first,
                  fd == CollectorsConstants.wasmWASIStdoutFD || fd == CollectorsConstants.wasmWASIStderrFD else {
                return [.i32(CollectorsConstants.wasmWASIErrnoROFS)]
            }
            return try invokeWithGuestMemory(caller: caller, arguments: arguments, forwarding: original)
        }
    }

    /// 构造拒绝一切创建、截断、追加或写权限位请求的 path_open 只读守卫包装体。
    private static func makeReadOnlyPathOpenBody(
        forwarding original: @escaping @Sendable (Memory, [Value]) throws -> [Value]
    ) -> Function.Implementation {
        { caller, arguments in
            guard isReadOnlyPathOpenAllowed(arguments: arguments) else {
                return [.i32(CollectorsConstants.wasmWASIErrnoROFS)]
            }
            return try invokeWithGuestMemory(caller: caller, arguments: arguments, forwarding: original)
        }
    }

    /// 构造对非 stdio 文件描述符屏蔽写权限位回报的 fd_fdstat_get 包装体。
    private static func makeReadOnlyFdStatGetBody(
        forwarding original: @escaping @Sendable (Memory, [Value]) throws -> [Value]
    ) -> Function.Implementation {
        { caller, arguments in
            let memory = try requireGuestMemory(from: caller)
            let results = try original(memory, arguments)
            if case let .i32(errno)? = results.first,
               errno == CollectorsConstants.wasmWASIErrnoSuccess,
               arguments.count >= 2,
               case let .i32(fd) = arguments[0],
               fd >= CollectorsConstants.wasmWASIFirstPreopenFD,
               case let .i32(statPtr) = arguments[1] {
                try maskFdStatMutatingRights(in: memory, statPtr: statPtr)
            }
            return results
        }
    }

    /// 构造拒绝在非 stdio 文件描述符上设置追加写标志的 fd_fdstat_set_flags 包装体。
    private static func makeReadOnlyFdSetFlagsBody(
        forwarding original: @escaping @Sendable (Memory, [Value]) throws -> [Value]
    ) -> Function.Implementation {
        { caller, arguments in
            guard arguments.count >= 2,
                  case let .i32(fd) = arguments[0],
                  case let .i32(flags) = arguments[1] else {
                return [.i32(CollectorsConstants.wasmWASIErrnoROFS)]
            }
            if fd >= CollectorsConstants.wasmWASIFirstPreopenFD,
               (flags & CollectorsConstants.wasmWASIMutatingFDFlagsMask) != 0 {
                return [.i32(CollectorsConstants.wasmWASIErrnoROFS)]
            }
            return try invokeWithGuestMemory(caller: caller, arguments: arguments, forwarding: original)
        }
    }

    /// 构造禁止将外部文件描述符重编号覆盖标准输入输出通道的 fd_renumber 包装体。
    private static func makeReadOnlyFdRenumberBody(
        forwarding original: @escaping @Sendable (Memory, [Value]) throws -> [Value]
    ) -> Function.Implementation {
        { caller, arguments in
            guard arguments.count >= 2,
                  case let .i32(toFd) = arguments[1],
                  toFd >= CollectorsConstants.wasmWASIFirstPreopenFD else {
                return [.i32(CollectorsConstants.wasmWASIErrnoROFS)]
            }
            return try invokeWithGuestMemory(caller: caller, arguments: arguments, forwarding: original)
        }
    }

    /// 校验 path_open 的 oflags、fdflags、fs_rights_base 与 fs_rights_inheriting 均不含任何写或变更位。
    private static func isReadOnlyPathOpenAllowed(arguments: [Value]) -> Bool {
        guard arguments.count >= CollectorsConstants.wasmWASIPathOpenArgCount,
              case let .i32(oflags) = arguments[CollectorsConstants.wasmWASIPathOpenOFlagsIndex],
              case let .i64(rightsBase) = arguments[CollectorsConstants.wasmWASIPathOpenRightsBaseIndex],
              case let .i64(rightsInheriting) = arguments[CollectorsConstants.wasmWASIPathOpenRightsInheritingIndex],
              case let .i32(fdflags) = arguments[CollectorsConstants.wasmWASIPathOpenFDFlagsIndex] else {
            return false
        }
        let hasMutatingOFlags = (oflags & CollectorsConstants.wasmWASIMutatingOFlagsMask) != 0
        let hasMutatingFDFlags = (fdflags & CollectorsConstants.wasmWASIMutatingFDFlagsMask) != 0
        let hasMutatingBase = (rightsBase & CollectorsConstants.wasmWASIMutatingRightsMask) != 0
        let hasMutatingInheriting = (rightsInheriting & CollectorsConstants.wasmWASIMutatingRightsMask) != 0
        return !hasMutatingOFlags && !hasMutatingFDFlags && !hasMutatingBase && !hasMutatingInheriting
    }

    /// 提取调用实例的线性内存并转发给原始 WASI 宿主实现函数。
    private static func invokeWithGuestMemory(
        caller: borrowing Caller,
        arguments: [Value],
        forwarding original: @Sendable (Memory, [Value]) throws -> [Value]
    ) throws -> [Value] {
        let memory = try requireGuestMemory(from: caller)
        return try original(memory, arguments)
    }

    /// 从当前调用上下文获取导出的默认线性内存句柄，缺失时抛出错误。
    private static func requireGuestMemory(from caller: borrowing Caller) throws -> Memory {
        guard let memory = caller.instance?.exports[memory: CollectorsConstants.wasmExportMemoryName] else {
            throw SmartDesktopError.actionFailed("Missing required WASM memory export")
        }
        return memory
    }

    /// 清除客体线性内存中 fdstat 结构体内的 fs_rights_base 与 fs_rights_inheriting 写权限位。
    private static func maskFdStatMutatingRights(in memory: Memory, statPtr: UInt32) throws {
        let readOnlyMask = ~CollectorsConstants.wasmWASIMutatingRightsMask
        try memory.withUnsafeMutableBufferPointer(
            offset: UInt(statPtr),
            count: CollectorsConstants.wasmWASIFdStatStructBytes
        ) { buffer in
            let baseOffset = CollectorsConstants.wasmWASIFdStatRightsBaseOffset
            let inheritOffset = CollectorsConstants.wasmWASIFdStatRightsInheritingOffset
            let rawBase = buffer.loadUnaligned(fromByteOffset: baseOffset, as: UInt64.self)
            let rawInherit = buffer.loadUnaligned(fromByteOffset: inheritOffset, as: UInt64.self)
            let safeBase = (UInt64(littleEndian: rawBase) & readOnlyMask).littleEndian
            let safeInherit = (UInt64(littleEndian: rawInherit) & readOnlyMask).littleEndian
            buffer.storeBytes(of: safeBase, toByteOffset: baseOffset, as: UInt64.self)
            buffer.storeBytes(of: safeInherit, toByteOffset: inheritOffset, as: UInt64.self)
        }
    }
}

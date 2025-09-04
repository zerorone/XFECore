//
//  LogEntry.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
#if os(iOS) || os(tvOS) || os(watchOS)
import UIKit
#endif

/// 日志条目数据模型，表示SwiftyBeaver框架中的一条完整日志记录
///
/// `LogEntry`是框架的核心数据模型，以不可变值对象的形式存储单条日志的所有信息，
/// 包括基本的日志数据、调用位置信息、执行环境和设备上下文。该结构体遵循SOLID原则，
/// 专门负责日志数据的表示、序列化和格式化。
///
/// ## 设计原则
/// - **单一职责**: 专门负责日志数据的表示和管理，不涉及日志处理逻辑
/// - **不可变性**: 值类型设计，一旦创建不可修改，确保线程安全
/// - **可序列化**: 完全支持`Codable`协议，便于存储和网络传输
/// - **类型安全**: 强类型属性，编译期检查，避免运行时错误
///
/// ## 核心功能
/// - **数据存储**: 完整保存日志的所有相关信息
/// - **格式化支持**: 提供多种格式化选项和便利属性
/// - **序列化**: 支持JSON、字典等多种序列化格式
/// - **上下文追踪**: 自动收集线程、进程、设备信息
///
/// ## 基本使用
/// ```swift
/// // 使用工厂方法创建日志条目
/// let entry = LogEntry.create(
///     level: .info,
///     message: "用户登录成功",
///     context: LogContext(userId: "12345", sessionId: "abc-def")
/// )
///
/// // 访问基本属性
/// print("时间: \(entry.formattedTimestamp)")
/// print("级别: \(entry.level.name)")
/// print("消息: \(entry.message)")
/// print("位置: \(entry.fileName):\(entry.line)")
/// ```
///
/// ## 高级使用示例
/// ```swift
/// // 带有完整上下文的日志条目
/// let context = LogContext(
///     userId: "user123",
///     sessionId: "session456",
///     requestId: "req789",
///     customAttributes: ["feature": "login", "version": "2.1"]
/// )
///
/// let entry = LogEntry.create(
///     level: .warning,
///     message: "登录尝试超过限制",
///     context: context
/// )
///
/// // 序列化为JSON
/// if let jsonString = entry.toJSONString(prettyPrinted: true) {
///     print("JSON输出:\n\(jsonString)")
/// }
///
/// // 格式化输出
/// let formatted = entry.formatted(with: .detailed)
/// print("格式化: \(formatted)")
/// ```
///
/// ## 复制和修改
/// ```swift
/// // 由于不可变特性，需要通过复制来"修改"条目
/// let originalEntry = LogEntry.create(level: .info, message: "原始消息")
///
/// let modifiedEntry = LogEntry.copy(from: originalEntry) { builder in
///     builder.message = "修改后的消息"
///     builder.level = .warning
/// }
/// ```
///
/// ## 过滤和查询
/// ```swift
/// let entries: [LogEntry] = getLogEntries()
///
/// // 过滤错误级别的日志
/// let errorEntries = entries.filter { $0.level.isError }
///
/// // 查找特定时间范围的日志
/// let recent = entries.filter { 
///     $0.timestamp.timeIntervalSinceNow > -3600  // 最近1小时
/// }
///
/// // 按用户ID分组
/// let groupedByUser = Dictionary(grouping: entries) { entry in
///     entry.context?.userId ?? "unknown"
/// }
/// ```
///
/// ## 存储和传输
/// ```swift
/// // 转换为字典（用于数据库存储）
/// let dictionary = entry.toDictionary()
///
/// // 从JSON字符串恢复
/// if let restoredEntry = LogEntry.fromJSONString(jsonString) {
///     print("成功恢复日志条目: \(restoredEntry.id)")
/// }
/// ```
///
/// ## 性能考虑
/// - 所有时间格式化器都是静态缓存的，避免重复创建
/// - 设备信息在创建时收集，不会重复获取
/// - 字符串属性使用Copy-on-Write优化
/// - JSON序列化使用高效的`JSONEncoder`
///
/// - Note: 所有属性都是线程安全的，可以在并发环境中安全使用
/// - Important: 一旦创建，LogEntry实例是不可变的，需要通过复制来创建修改版本
/// - SeeAlso: ``LogLevel``, ``LogContext``, ``LogFormat``
public struct LogEntry: Sendable, Codable, Identifiable, Hashable {
    
    // MARK: - Core Properties
    
    /// 唯一标识符
    public let id: String
    
    /// 日志时间戳
    public let timestamp: Date
    
    /// 日志级别
    public let level: LogLevel
    
    /// 日志消息内容
    public let message: String
    
    /// 调用文件路径
    public let file: String
    
    /// 调用函数名
    public let function: String
    
    /// 调用行号
    public let line: Int
    
    /// 附加上下文信息
    public let context: LogContext?
    
    /// 线程标识符
    public let threadId: String
    
    /// 进程标识符
    public let processId: Int
    
    /// 应用版本信息
    public let appVersion: String?
    
    /// 设备标识信息
    public let deviceInfo: DeviceInfo?
    
    // MARK: - Computed Properties
    
    /// 文件名（不包含路径）
    public var fileName: String {
        return (file as NSString).lastPathComponent
    }
    
    /// 函数名（去除参数）
    public var functionName: String {
        let components = function.components(separatedBy: "(")
        return components.first ?? function
    }
    
    /// 格式化的时间戳
    public var formattedTimestamp: String {
        return LogEntry.dateFormatter.string(from: timestamp)
    }
    
    /// 短格式时间戳
    public var shortTimestamp: String {
        return LogEntry.shortDateFormatter.string(from: timestamp)
    }
    
    /// 是否为调试级别
    public var isDebugLevel: Bool {
        return level.isDebug
    }
    
    /// 是否为错误级别
    public var isErrorLevel: Bool {
        return level.isError
    }
    
    // MARK: - Static Date Formatters
    
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        return formatter
    }()
    
    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        return formatter
    }()
    
    private static let isoDateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    
    // MARK: - Factory Methods
    
    /// 创建日志条目的工厂方法
    /// - Parameters:
    ///   - level: 日志级别
    ///   - message: 日志消息
    ///   - file: 调用文件路径
    ///   - function: 调用函数名
    ///   - line: 调用行号
    ///   - context: 附加上下文信息
    /// - Returns: 新的日志条目
    public static func create(
        level: LogLevel,
        message: String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
        context: LogContext? = nil
    ) -> LogEntry {
        return LogEntry(
            id: generateId(),
            timestamp: Date(),
            level: level,
            message: message,
            file: file,
            function: function,
            line: line,
            context: context,
            threadId: getCurrentThreadId(),
            processId: Int(ProcessInfo.processInfo.processIdentifier),
            appVersion: getAppVersion(),
            deviceInfo: DeviceInfo.current()
        )
    }
    
    /// 从现有条目创建副本（用于修改不可变属性）
    /// - Parameters:
    ///   - entry: 原始日志条目
    ///   - modifications: 修改闭包
    /// - Returns: 修改后的日志条目副本
    public static func copy(
        from entry: LogEntry,
        modifications: (inout LogEntryBuilder) -> Void = { _ in }
    ) -> LogEntry {
        var builder = LogEntryBuilder(from: entry)
        modifications(&builder)
        return builder.build()
    }
    
    // MARK: - Utility Methods
    
    /// 生成唯一ID
    private static func generateId() -> String {
        return UUID().uuidString
    }
    
    /// 获取当前线程ID
    private static func getCurrentThreadId() -> String {
        if Thread.isMainThread {
            return "main"
        } else {
            let threadName = Thread.current.name
            if let name = threadName, !name.isEmpty {
                return name
            } else {
                return String(format: "%p", Thread.current)
            }
        }
    }
    
    /// 获取应用版本信息
    private static func getAppVersion() -> String? {
        guard let infoDictionary = Bundle.main.infoDictionary else { return nil }
        let version = infoDictionary["CFBundleShortVersionString"] as? String
        let build = infoDictionary["CFBundleVersion"] as? String
        
        if let version = version, let build = build {
            return "\(version) (\(build))"
        } else if let version = version {
            return version
        } else if let build = build {
            return build
        }
        return nil
    }
    
    // MARK: - Serialization Support
    
    /// 转换为JSON字符串
    /// - Parameter prettyPrinted: 是否格式化输出
    /// - Returns: JSON字符串，失败返回nil
    public func toJSONString(prettyPrinted: Bool = false) -> String? {
        do {
            let encoder = JSONEncoder()
            if prettyPrinted {
                encoder.outputFormatting = .prettyPrinted
            }
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(self)
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
    
    /// 从JSON字符串创建日志条目
    /// - Parameter jsonString: JSON字符串
    /// - Returns: 日志条目，失败返回nil
    public static func fromJSONString(_ jsonString: String) -> LogEntry? {
        guard let data = jsonString.data(using: .utf8) else { return nil }
        
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(LogEntry.self, from: data)
        } catch {
            return nil
        }
    }
    
    // MARK: - Formatting Support
    
    /// 格式化为易读的字符串
    /// - Parameter format: 格式模板
    /// - Returns: 格式化后的字符串
    public func formatted(with format: LogFormat = .default) -> String {
        return format.format(entry: self)
    }
    
    /// 转换为字典格式（用于调试和导出）
    /// - Returns: 字典表示
    public func toDictionary() -> [String: Any] {
        var dict: [String: Any] = [
            "id": id,
            "timestamp": LogEntry.isoDateFormatter.string(from: timestamp),
            "level": level.name,
            "message": message,
            "file": file,
            "function": function,
            "line": line,
            "threadId": threadId,
            "processId": processId
        ]
        
        if let appVersion = appVersion {
            dict["appVersion"] = appVersion
        }
        
        if let context = context {
            dict["context"] = context.toDictionary()
        }
        
        if let deviceInfo = deviceInfo {
            dict["deviceInfo"] = deviceInfo.toDictionary()
        }
        
        return dict
    }
}

// MARK: - LogContext

/// 日志上下文信息，用于携带额外的调试信息
public struct LogContext: Sendable, Codable, Hashable {
    
    /// 用户ID
    public let userId: String?
    
    /// 会话ID
    public let sessionId: String?
    
    /// 请求ID
    public let requestId: String?
    
    /// 自定义属性
    public let customAttributes: [String: String]
    
    /// 错误信息
    public let error: LogError?
    
    public init(
        userId: String? = nil,
        sessionId: String? = nil,
        requestId: String? = nil,
        customAttributes: [String: String] = [:],
        error: Error? = nil
    ) {
        self.userId = userId
        self.sessionId = sessionId
        self.requestId = requestId
        self.customAttributes = customAttributes
        self.error = error.map { LogError(from: $0) }
    }
    
    /// 转换为字典格式
    public func toDictionary() -> [String: Any] {
        var dict: [String: Any] = [:]
        
        if let userId = userId { dict["userId"] = userId }
        if let sessionId = sessionId { dict["sessionId"] = sessionId }
        if let requestId = requestId { dict["requestId"] = requestId }
        if !customAttributes.isEmpty { dict["customAttributes"] = customAttributes }
        if let error = error { dict["error"] = error.toDictionary() }
        
        return dict
    }
}

// MARK: - LogError

/// 可序列化的错误信息
public struct LogError: Sendable, Codable, Hashable {
    
    /// 错误描述
    public let description: String
    
    /// 错误域
    public let domain: String?
    
    /// 错误代码
    public let code: Int?
    
    /// 用户信息
    public let userInfo: [String: String]
    
    /// 调用堆栈
    public let stackTrace: [String]?
    
    public init(from error: Error) {
        self.description = error.localizedDescription
        
        if let nsError = error as NSError? {
            self.domain = nsError.domain
            self.code = nsError.code
            self.userInfo = nsError.userInfo.compactMapValues { "\($0)" }
        } else {
            self.domain = nil
            self.code = nil
            self.userInfo = [:]
        }
        
        // 获取调用堆栈（仅在DEBUG模式下）
        #if DEBUG
        self.stackTrace = Thread.callStackSymbols
        #else
        self.stackTrace = nil
        #endif
    }
    
    /// 转换为字典格式
    public func toDictionary() -> [String: Any] {
        var dict: [String: Any] = ["description": description]
        
        if let domain = domain { dict["domain"] = domain }
        if let code = code { dict["code"] = code }
        if !userInfo.isEmpty { dict["userInfo"] = userInfo }
        if let stackTrace = stackTrace { dict["stackTrace"] = stackTrace }
        
        return dict
    }
}

// MARK: - DeviceInfo

/// 设备信息
public struct DeviceInfo: Sendable, Codable, Hashable {
    
    /// 设备模型
    public let model: String
    
    /// 系统名称
    public let systemName: String
    
    /// 系统版本
    public let systemVersion: String
    
    /// 设备名称
    public let deviceName: String
    
    /// 内存信息
    public let memoryInfo: MemoryInfo?
    
    private init(
        model: String,
        systemName: String,
        systemVersion: String,
        deviceName: String,
        memoryInfo: MemoryInfo?
    ) {
        self.model = model
        self.systemName = systemName
        self.systemVersion = systemVersion
        self.deviceName = deviceName
        self.memoryInfo = memoryInfo
    }
    
    /// 获取当前设备信息
    public static func current() -> DeviceInfo {
        #if os(iOS) || os(tvOS) || os(watchOS)
        let device = UIDevice.current
        return DeviceInfo(
            model: device.model,
            systemName: device.systemName,
            systemVersion: device.systemVersion,
            deviceName: device.name,
            memoryInfo: MemoryInfo.current()
        )
        #elseif os(macOS)
        let processInfo = ProcessInfo.processInfo
        return DeviceInfo(
            model: processInfo.hostName,
            systemName: processInfo.operatingSystemVersionString,
            systemVersion: "\(processInfo.operatingSystemVersion.majorVersion).\(processInfo.operatingSystemVersion.minorVersion).\(processInfo.operatingSystemVersion.patchVersion)",
            deviceName: processInfo.hostName,
            memoryInfo: MemoryInfo.current()
        )
        #else
        return DeviceInfo(
            model: "Unknown",
            systemName: "Unknown",
            systemVersion: "Unknown",
            deviceName: "Unknown",
            memoryInfo: nil
        )
        #endif
    }
    
    /// 转换为字典格式
    public func toDictionary() -> [String: Any] {
        var dict: [String: Any] = [
            "model": model,
            "systemName": systemName,
            "systemVersion": systemVersion,
            "deviceName": deviceName
        ]
        
        if let memoryInfo = memoryInfo {
            dict["memoryInfo"] = memoryInfo.toDictionary()
        }
        
        return dict
    }
}

// MARK: - MemoryInfo

/// 内存信息
public struct MemoryInfo: Sendable, Codable, Hashable {
    
    /// 总物理内存（字节）
    public let totalPhysicalMemory: UInt64
    
    /// 当前应用内存使用量（字节）
    public let currentMemoryUsage: UInt64
    
    /// 内存使用峰值（字节）
    public let peakMemoryUsage: UInt64
    
    private init(totalPhysicalMemory: UInt64, currentMemoryUsage: UInt64, peakMemoryUsage: UInt64) {
        self.totalPhysicalMemory = totalPhysicalMemory
        self.currentMemoryUsage = currentMemoryUsage
        self.peakMemoryUsage = peakMemoryUsage
    }
    
    /// 获取当前内存信息
    public static func current() -> MemoryInfo {
        let processInfo = ProcessInfo.processInfo
        
        // 获取总物理内存
        let totalMemory = processInfo.physicalMemory
        
        // 获取当前内存使用量
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        
        let currentUsage: UInt64
        let peakUsage: UInt64
        
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        
        if result == KERN_SUCCESS {
            currentUsage = UInt64(info.resident_size)
            peakUsage = UInt64(info.resident_size_max)
        } else {
            currentUsage = 0
            peakUsage = 0
        }
        
        return MemoryInfo(
            totalPhysicalMemory: totalMemory,
            currentMemoryUsage: currentUsage,
            peakMemoryUsage: peakUsage
        )
    }
    
    /// 转换为字典格式
    public func toDictionary() -> [String: Any] {
        return [
            "totalPhysicalMemory": totalPhysicalMemory,
            "currentMemoryUsage": currentMemoryUsage,
            "peakMemoryUsage": peakMemoryUsage
        ]
    }
}

// MARK: - LogEntryBuilder

/// 日志条目构建器（用于创建和修改日志条目）
public struct LogEntryBuilder {
    public var id: String
    public var timestamp: Date
    public var level: LogLevel
    public var message: String
    public var file: String
    public var function: String
    public var line: Int
    public var context: LogContext?
    public var threadId: String
    public var processId: Int
    public var appVersion: String?
    public var deviceInfo: DeviceInfo?
    
    public init(from entry: LogEntry) {
        self.id = entry.id
        self.timestamp = entry.timestamp
        self.level = entry.level
        self.message = entry.message
        self.file = entry.file
        self.function = entry.function
        self.line = entry.line
        self.context = entry.context
        self.threadId = entry.threadId
        self.processId = entry.processId
        self.appVersion = entry.appVersion
        self.deviceInfo = entry.deviceInfo
    }
    
    public func build() -> LogEntry {
        return LogEntry(
            id: id,
            timestamp: timestamp,
            level: level,
            message: message,
            file: file,
            function: function,
            line: line,
            context: context,
            threadId: threadId,
            processId: processId,
            appVersion: appVersion,
            deviceInfo: deviceInfo
        )
    }
}
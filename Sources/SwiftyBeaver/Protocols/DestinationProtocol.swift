//
//  DestinationProtocol.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 日志目标协议
///
/// 定义日志输出到不同目标的标准接口，为SwiftyBeaver框架提供可扩展的目标系统。
/// 支持格式化、过滤、异步发送、批量处理等核心功能，每个目标负责单一输出职责。
///
/// ## 设计原则
/// - **开闭原则**: 可扩展新的目标类型，不修改现有实现
/// - **单一职责**: 每个目标专注于特定的输出方式（控制台、文件、网络等）
/// - **异步优先**: 支持高性能异步处理，避免阻塞主线程
/// - **可配置性**: 支持动态配置、过滤器、格式化器等
///
/// ## 内置目标实现
/// SwiftyBeaver提供以下内置目标：
/// - ``ConsoleDestination`` - 控制台输出，支持颜色和多种打印方式
/// - ``FileDestination`` - 文件输出，支持轮转和自动管理
/// - ``OSLogDestination`` - 系统日志集成，支持现代日志基础设施
///
/// ## 基本使用
/// ```swift
/// // 使用内置目标
/// let console = ConsoleDestination()
/// console.minLevel = .info
/// console.asynchronously = true
/// 
/// // 添加过滤器
/// console.addFilter(.message(contains: "API", isExclusive: true))
/// console.addFilter(.level(.error, .critical, isRequired: true))
/// 
/// // 使用目标
/// let entry = LogEntry(level: .info, message: "API调用成功")
/// let result = try await console.send(entry)
/// ```
///
/// ## 自定义目标实现
/// ```swift
/// @MainActor
/// class DatabaseDestination: DestinationProtocol {
///     let identifier = "database"
///     var minLevel: LogLevel = .info
///     var formatter: LogFormat = .detailed
///     var asynchronously: Bool = true
///     var isEnabled: Bool = true
///     
///     private var filters: [LogFilter] = []
///     
///     func send(_ entry: LogEntry) async throws -> String? {
///         guard shouldLog(level: entry.level, message: entry.message, 
///                        file: entry.file, function: entry.function) else {
///             return nil
///         }
///         
///         // 格式化消息
///         let formatted = formatter.format(entry)
///         
///         // 存储到数据库
///         try await saveToDatabase(entry, formatted: formatted)
///         
///         return formatted
///     }
///     
///     // ... 实现其他必需方法
/// }
/// ```
///
/// ## 高级特性
///
/// ### 批量处理
/// ```swift
/// let entries = [
///     LogEntry(level: .info, message: "批量处理开始"),
///     LogEntry(level: .debug, message: "处理项目1"),
///     LogEntry(level: .info, message: "批量处理完成")
/// ]
/// 
/// try await destination.sendBatch(entries)
/// ```
///
/// ### 智能过滤
/// ```swift
/// // 复杂过滤逻辑
/// destination.addFilter(.regex("API.*SUCCESS", isRequired: true))
/// destination.addFilter(.file(contains: "NetworkLayer", isExclusive: false))
/// destination.addFilter(.custom { message in
///     return message.contains("用户") && !message.contains("测试")
/// })
/// ```
///
/// ### 性能监控
/// ```swift
/// let stats = destination.getStatistics()
/// print("发送成功率: \(stats.successRate * 100)%")
/// print("平均耗时: \(stats.averageSendTime)ms")
/// print("运行时长: \(stats.uptime)秒")
/// ```
///
/// ## 生命周期管理
/// ```swift
/// // 初始化目标
/// try await destination.initialize()
/// 
/// // 使用目标进行日志记录
/// // ...
/// 
/// // 确保所有日志都已处理
/// try await destination.flush()
/// 
/// // 清理资源
/// try await destination.close()
/// ```
///
/// - Note: 协议标记为`@MainActor`以确保线程安全，所有操作都在主actor上下文中执行
/// - Important: 实现类应该妥善处理错误，避免影响日志记录的稳定性
/// - SeeAlso: ``LogEntry``, ``LogFilter``, ``LogFormat``, ``DestinationStatistics``
@MainActor
public protocol DestinationProtocol: Sendable {
    
    // MARK: - Core Properties
    
    /// 目标唯一标识符
    var identifier: String { get }
    
    /// 最小日志级别
    var minLevel: LogLevel { get set }
    
    /// 日志格式化器
    var formatter: LogFormat { get set }
    
    /// 是否异步处理
    var asynchronously: Bool { get set }
    
    /// 是否启用该目标
    var isEnabled: Bool { get set }
    
    // MARK: - Core Methods
    
    /// 发送日志条目到目标
    /// - Parameter entry: 要发送的日志条目
    /// - Returns: 格式化后的日志字符串，失败返回nil
    /// - Throws: 发送过程中的错误
    func send(_ entry: LogEntry) async throws -> String?
    
    /// 检查是否应该记录该日志条目
    /// - Parameters:
    ///   - level: 日志级别
    ///   - message: 日志消息
    ///   - file: 文件路径
    ///   - function: 函数名
    /// - Returns: 如果应该记录返回true
    func shouldLog(level: LogLevel, message: String?, file: String, function: String) -> Bool
    
    /// 批量发送日志条目
    /// - Parameter entries: 要发送的日志条目数组
    /// - Throws: 批量发送过程中的错误
    func sendBatch(_ entries: [LogEntry]) async throws
    
    // MARK: - Lifecycle Methods
    
    /// 初始化目标
    /// - Throws: 初始化错误
    func initialize() async throws
    
    /// 刷新缓冲区（确保所有日志都已写入）
    /// - Throws: 刷新错误
    func flush() async throws
    
    /// 关闭目标（清理资源）
    /// - Throws: 关闭错误
    func close() async throws
    
    // MARK: - Filter Management
    
    /// 添加过滤器
    /// - Parameter filter: 要添加的过滤器
    func addFilter(_ filter: LogFilter)
    
    /// 移除过滤器
    /// - Parameter filter: 要移除的过滤器
    func removeFilter(_ filter: LogFilter)
    
    /// 清除所有过滤器
    func clearFilters()
    
    /// 获取所有过滤器
    /// - Returns: 当前所有过滤器
    func getFilters() -> [LogFilter]
    
    // MARK: - Statistics
    
    /// 获取目标统计信息
    /// - Returns: 统计信息
    func getStatistics() -> DestinationStatistics
    
    /// 重置统计信息
    func resetStatistics()
}

// MARK: - Default Implementations

public extension DestinationProtocol {
    
    /// 默认实现：检查日志级别
    func shouldLog(level: LogLevel, message: String?, file: String, function: String) -> Bool {
        // 检查是否启用
        guard isEnabled else { return false }
        
        // 检查日志级别
        guard level >= minLevel else { return false }
        
        // 检查过滤器
        let filters = getFilters()
        
        // 如果有必需的过滤器，必须至少通过一个
        let requiredFilters = filters.filter { $0.isRequired }
        if !requiredFilters.isEmpty {
            let passedRequired = requiredFilters.contains { filter in
                switch filter.target {
                case .level:
                    return filter.matches(level.name)
                case .message:
                    return filter.matches(message ?? "")
                case .file:
                    return filter.matches(file)
                case .function:
                    return filter.matches(function)
                }
            }
            guard passedRequired else { return false }
        }
        
        // 检查排除过滤器
        let excludeFilters = filters.filter { !$0.isRequired }
        for filter in excludeFilters {
            let shouldExclude: Bool
            switch filter.target {
            case .level:
                shouldExclude = filter.matches(level.name)
            case .message:
                shouldExclude = filter.matches(message ?? "")
            case .file:
                shouldExclude = filter.matches(file)
            case .function:
                shouldExclude = filter.matches(function)
            }
            
            if shouldExclude && filter.isExclusive {
                return false
            }
        }
        
        return true
    }
    
    /// 默认实现：批量发送（逐个发送）
    func sendBatch(_ entries: [LogEntry]) async throws {
        for entry in entries {
            _ = try await send(entry)
        }
    }
    
    /// 默认实现：初始化（空实现）
    func initialize() async throws {
        // 默认无需初始化
    }
    
    /// 默认实现：刷新（空实现）
    func flush() async throws {
        // 默认无需刷新
    }
    
    /// 默认实现：关闭（空实现）
    func close() async throws {
        // 默认无需关闭
    }
}

// MARK: - LogFilter

/// 日志过滤器，用于控制哪些日志应该被记录
public struct LogFilter: Sendable, Hashable, Identifiable {
    
    /// 过滤器ID
    public let id: String
    
    /// 过滤目标
    public let target: FilterTarget
    
    /// 过滤模式
    public let pattern: FilterPattern
    
    /// 是否为必需过滤器（必需过滤器必须通过才能记录）
    public let isRequired: Bool
    
    /// 是否为排除过滤器（匹配时排除日志）
    public let isExclusive: Bool
    
    /// 最小日志级别
    public let minLevel: LogLevel
    
    public init(
        id: String = UUID().uuidString,
        target: FilterTarget,
        pattern: FilterPattern,
        isRequired: Bool = false,
        isExclusive: Bool = false,
        minLevel: LogLevel = .verbose
    ) {
        self.id = id
        self.target = target
        self.pattern = pattern
        self.isRequired = isRequired
        self.isExclusive = isExclusive
        self.minLevel = minLevel
    }
    
    /// 检查值是否匹配过滤器
    /// - Parameter value: 要检查的值
    /// - Returns: 如果匹配返回true
    public func matches(_ value: String) -> Bool {
        return pattern.matches(value)
    }
}

// MARK: - FilterTarget

/// 过滤目标枚举
public enum FilterTarget: String, CaseIterable, Sendable {
    case level = "level"
    case message = "message"
    case file = "file"
    case function = "function"
}

// MARK: - FilterPattern

/// 过滤模式
public enum FilterPattern: Sendable, Hashable {
    
    /// 包含指定字符串
    case contains(String, caseSensitive: Bool = true)
    
    /// 以指定字符串开始
    case startsWith(String, caseSensitive: Bool = true)
    
    /// 以指定字符串结束
    case endsWith(String, caseSensitive: Bool = true)
    
    /// 完全匹配指定字符串
    case equals(String, caseSensitive: Bool = true)
    
    /// 正则表达式匹配
    case regex(String, options: NSRegularExpression.Options = [])
    
    /// 自定义匹配函数
    case custom(@Sendable (String) -> Bool)
    
    /// 检查值是否匹配模式
    /// - Parameter value: 要检查的值
    /// - Returns: 如果匹配返回true
    public func matches(_ value: String) -> Bool {
        switch self {
        case .contains(let substring, let caseSensitive):
            if caseSensitive {
                return value.contains(substring)
            } else {
                return value.lowercased().contains(substring.lowercased())
            }
            
        case .startsWith(let prefix, let caseSensitive):
            if caseSensitive {
                return value.hasPrefix(prefix)
            } else {
                return value.lowercased().hasPrefix(prefix.lowercased())
            }
            
        case .endsWith(let suffix, let caseSensitive):
            if caseSensitive {
                return value.hasSuffix(suffix)
            } else {
                return value.lowercased().hasSuffix(suffix.lowercased())
            }
            
        case .equals(let string, let caseSensitive):
            if caseSensitive {
                return value == string
            } else {
                return value.lowercased() == string.lowercased()
            }
            
        case .regex(let pattern, let options):
            do {
                let regex = try NSRegularExpression(pattern: pattern, options: options)
                let range = NSRange(location: 0, length: value.utf16.count)
                return regex.firstMatch(in: value, options: [], range: range) != nil
            } catch {
                return false
            }
            
        case .custom(let predicate):
            return predicate(value)
        }
    }
    
    // MARK: - Hashable Implementation
    
    public static func == (lhs: FilterPattern, rhs: FilterPattern) -> Bool {
        switch (lhs, rhs) {
        case (.contains(let lhsString, let lhsCaseSensitive), .contains(let rhsString, let rhsCaseSensitive)):
            return lhsString == rhsString && lhsCaseSensitive == rhsCaseSensitive
        case (.startsWith(let lhsString, let lhsCaseSensitive), .startsWith(let rhsString, let rhsCaseSensitive)):
            return lhsString == rhsString && lhsCaseSensitive == rhsCaseSensitive
        case (.endsWith(let lhsString, let lhsCaseSensitive), .endsWith(let rhsString, let rhsCaseSensitive)):
            return lhsString == rhsString && lhsCaseSensitive == rhsCaseSensitive
        case (.equals(let lhsString, let lhsCaseSensitive), .equals(let rhsString, let rhsCaseSensitive)):
            return lhsString == rhsString && lhsCaseSensitive == rhsCaseSensitive
        case (.regex(let lhsPattern, let lhsOptions), .regex(let rhsPattern, let rhsOptions)):
            return lhsPattern == rhsPattern && lhsOptions == rhsOptions
        case (.custom(_), .custom(_)):
            return false // 函数类型无法比较
        default:
            return false
        }
    }
    
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .contains(let string, let caseSensitive):
            hasher.combine("contains")
            hasher.combine(string)
            hasher.combine(caseSensitive)
        case .startsWith(let string, let caseSensitive):
            hasher.combine("startsWith")
            hasher.combine(string)
            hasher.combine(caseSensitive)
        case .endsWith(let string, let caseSensitive):
            hasher.combine("endsWith")
            hasher.combine(string)
            hasher.combine(caseSensitive)
        case .equals(let string, let caseSensitive):
            hasher.combine("equals")
            hasher.combine(string)
            hasher.combine(caseSensitive)
        case .regex(let pattern, let options):
            hasher.combine("regex")
            hasher.combine(pattern)
            hasher.combine(options.rawValue)
        case .custom(_):
            hasher.combine("custom")
        }
    }
}

// MARK: - DestinationStatistics

/// 目标统计信息
public struct DestinationStatistics: Sendable, Codable {
    
    /// 总发送日志数
    public let totalSent: Int
    
    /// 发送失败数
    public let totalFailed: Int
    
    /// 各级别发送统计
    public let levelCounts: [LogLevel: Int]
    
    /// 平均发送耗时（毫秒）
    public let averageSendTime: Double
    
    /// 最后发送时间
    public let lastSentTime: Date?
    
    /// 缓冲区大小
    public let bufferSize: Int
    
    /// 过滤器数量
    public let filterCount: Int
    
    /// 启动时间
    public let startTime: Date
    
    public init(
        totalSent: Int = 0,
        totalFailed: Int = 0,
        levelCounts: [LogLevel: Int] = [:],
        averageSendTime: Double = 0.0,
        lastSentTime: Date? = nil,
        bufferSize: Int = 0,
        filterCount: Int = 0,
        startTime: Date = Date()
    ) {
        self.totalSent = totalSent
        self.totalFailed = totalFailed
        self.levelCounts = levelCounts
        self.averageSendTime = averageSendTime
        self.lastSentTime = lastSentTime
        self.bufferSize = bufferSize
        self.filterCount = filterCount
        self.startTime = startTime
    }
    
    /// 成功率
    public var successRate: Double {
        let total = totalSent + totalFailed
        return total > 0 ? Double(totalSent) / Double(total) : 0.0
    }
    
    /// 运行时长（秒）
    public var uptime: TimeInterval {
        return Date().timeIntervalSince(startTime)
    }
}

// MARK: - Convenience Filter Factories

public extension LogFilter {
    
    /// 创建级别过滤器
    /// - Parameters:
    ///   - levels: 允许的级别
    ///   - isRequired: 是否必需
    /// - Returns: 级别过滤器
    static func level(_ levels: LogLevel..., isRequired: Bool = false) -> LogFilter {
        let levelNames = levels.map { $0.name }
        let pattern = levelNames.count == 1
            ? FilterPattern.equals(levelNames[0])
            : FilterPattern.custom { levelNames.contains($0) }
        
        return LogFilter(
            target: .level,
            pattern: pattern,
            isRequired: isRequired
        )
    }
    
    /// 创建消息内容过滤器
    /// - Parameters:
    ///   - keyword: 关键词
    ///   - caseSensitive: 是否区分大小写
    ///   - isExclusive: 是否排除
    /// - Returns: 消息过滤器
    static func message(contains keyword: String, caseSensitive: Bool = true, isExclusive: Bool = false) -> LogFilter {
        return LogFilter(
            target: .message,
            pattern: .contains(keyword, caseSensitive: caseSensitive),
            isExclusive: isExclusive
        )
    }
    
    /// 创建文件路径过滤器
    /// - Parameters:
    ///   - path: 文件路径或名称
    ///   - isExclusive: 是否排除
    /// - Returns: 文件过滤器
    static func file(contains path: String, isExclusive: Bool = false) -> LogFilter {
        return LogFilter(
            target: .file,
            pattern: .contains(path, caseSensitive: false),
            isExclusive: isExclusive
        )
    }
    
    /// 创建函数名过滤器
    /// - Parameters:
    ///   - functionName: 函数名
    ///   - isExclusive: 是否排除
    /// - Returns: 函数过滤器
    static func function(startsWith functionName: String, isExclusive: Bool = false) -> LogFilter {
        return LogFilter(
            target: .function,
            pattern: .startsWith(functionName),
            isExclusive: isExclusive
        )
    }
}
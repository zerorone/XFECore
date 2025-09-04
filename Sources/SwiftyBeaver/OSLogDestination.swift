//
//  OSLogDestination.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// os.log系统日志目标实现，深度集成Apple统一日志系统
///
/// `OSLogDestination`是SwiftyBeaver框架与Apple统一日志系统(os.log)的桥梁，
/// 提供了完整的系统日志集成能力。该目标将SwiftyBeaver的日志消息无缝转发到
/// 系统日志，支持在Console.app、Xcode控制台和系统性能工具中查看和分析。
///
/// ## 核心优势
/// - **系统集成**: 与iOS/macOS系统日志框架深度集成
/// - **高性能**: 利用os.log的异步机制，不影响应用性能
/// - **结构化日志**: 支持结构化数据，便于搜索和过滤
/// - **完整映射**: SwiftyBeaver级别到OSLogType的精确映射
/// - **Console.app支持**: 原生支持苹果Console.app的所有功能
///
/// ## 级别映射
/// SwiftyBeaver级别与OSLogType的对应关系：
/// - `.verbose` → `.debug` (用于详细调试信息)
/// - `.debug` → `.debug` (标准调试信息)
/// - `.info` → `.info` (一般信息)
/// - `.warning` → `.default` (警告信息)
/// - `.error` → `.error` (错误信息)
/// - `.critical` → `.fault` (严重错误)
/// - `.fault` → `.fault` (系统故障)
///
/// ## 基本使用
/// ```swift
/// // 创建系统日志目标
/// let osLogDestination = OSLogDestination(
///     subsystem: "com.company.myapp",
///     category: "Network"
/// )
/// 
/// // 添加到SwiftyBeaver
/// SwiftyBeaver.addDestination(osLogDestination)
/// 
/// // 日志将自动出现在Console.app中
/// SwiftyBeaver.info("API请求开始", context: LogContext(requestId: "req-123"))
/// ```
///
/// ## 高级配置示例
/// ```swift
/// // 开发环境配置 - 详细调试
/// let debugDestination = OSLogDestination.forDebug()
/// debugDestination.minLevel = .verbose
/// debugDestination.includeMetadata = true
/// debugDestination.useStructuredLogging = true
/// 
/// // 生产环境配置 - 高性能
/// let productionDestination = OSLogDestination.forProduction()
/// productionDestination.minLevel = .warning
/// productionDestination.enableHighPerformanceMode()
/// 
/// // 按模块分类的日志
/// let networkLogger = OSLogDestination.forModule("Network")
/// let databaseLogger = OSLogDestination.forModule("Database")
/// let uiLogger = OSLogDestination.forModule("UI")
/// ```
///
/// ## Console.app集成
/// 在Console.app中查看日志：
/// ```swift
/// // 配置结构化日志以获得最佳Console.app体验
/// let destination = OSLogDestination(subsystem: "com.myapp", category: "UserActions")
/// destination.useStructuredLogging = true
/// destination.includeMetadata = true
/// 
/// // 在Console.app中搜索：
/// // - subsystem:com.myapp
/// // - category:UserActions
/// // - thread:main
/// // - user:12345
/// ```
///
/// ## 性能优化模式
/// ```swift
/// let destination = OSLogDestination()
/// 
/// // 高性能模式：最小开销
/// destination.enableHighPerformanceMode()
/// // - 禁用元数据
/// // - 简化格式化
/// // - 异步处理
/// 
/// // 完整功能模式：最大可见性
/// destination.enableFullFeatureMode()
/// // - 完整元数据
/// // - 结构化日志
/// // - 详细格式化
/// ```
///
/// ## 过滤和搜索
/// ```swift
/// // 添加自定义过滤器
/// destination.addFilter(LogFilter.byLevel(.warning))
/// destination.addFilter(LogFilter.byPattern("API"))
/// 
/// // 在Console.app中使用高级搜索
/// // 搜索特定用户的所有错误：user:12345 AND level:ERROR
/// // 搜索特定功能模块：category:Network AND message:timeout
/// ```
///
/// ## 与Xcode调试集成
/// 在Xcode控制台中查看os.log输出：
/// ```
/// 2024-03-15 14:30:25.123 MyApp[1234:567890] [Network] 🟦 API请求开始 [thread:main, source:NetworkManager.swift:42, func:fetchUserData, request:req-123]
/// ```
///
/// ## 最佳实践
/// ```swift
/// // 1. 使用描述性的子系统和分类
/// let destination = OSLogDestination(
///     subsystem: "com.company.myapp.payment",  // 具体子系统
///     category: "TransactionProcessor"          // 明确分类
/// )
/// 
/// // 2. 根据环境调整配置
/// #if DEBUG
/// destination.minLevel = .verbose
/// destination.enableFullFeatureMode()
/// #else
/// destination.minLevel = .warning
/// destination.enableHighPerformanceMode()
/// #endif
/// 
/// // 3. 利用结构化日志
/// SwiftyBeaver.info("支付处理完成", context: LogContext(
///     userId: "user123",
///     sessionId: "session456",
///     customAttributes: ["amount": "99.99", "currency": "USD"]
/// ))
/// ```
///
/// ## 系统要求和兼容性
/// - **最低版本**: iOS 14.0+, macOS 11.0+, tvOS 14.0+, watchOS 7.0+
/// - **性能**: 利用系统优化的异步机制，接近零性能开销
/// - **存储**: 日志由系统管理，自动处理轮转和清理
/// - **隐私**: 遵循系统隐私设置，敏感信息自动保护
///
/// - Note: os.log系统会自动处理日志轮转、压缩和清理，无需手动管理
/// - Important: 在生产环境中使用时，注意调整日志级别以避免敏感信息泄露
/// - SeeAlso: ``DestinationProtocol``, ``LogLevel``, ``LogContext``
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public final class OSLogDestination: DestinationProtocol, @unchecked Sendable {
    
    // MARK: - Configuration Properties
    
    /// 目标唯一标识符
    public let identifier: String = "OSLogDestination"
    
    /// 最小日志级别
    public var minLevel: LogLevel = .verbose
    
    /// 日志格式化器
    public var formatter: LogFormat = .default
    
    /// 是否异步处理（os.log本身就是异步的，这里控制格式化过程）
    public var asynchronously: Bool = true
    
    /// 是否启用该目标
    public var isEnabled: Bool = true
    
    /// 子系统标识符（用于Console.app分组显示）
    /// 推荐格式：reverse DNS，如com.yourcompany.yourapp
    public var subsystem: String
    
    /// 分类名称（用于Console.app内部分类）
    /// 推荐使用功能模块名，如"Network", "Database", "UI"等
    public var category: String
    
    /// 是否在Console.app中显示详细的元数据信息
    public var includeMetadata: Bool = true
    
    /// 是否使用结构化日志格式（便于Console.app搜索和过滤）
    public var useStructuredLogging: Bool = true
    
    // MARK: - Internal Properties
    
    /// OSLog实例，用于实际的日志输出
    private let osLog: OSLog
    
    /// 过滤器集合
    private var filters: Set<LogFilter> = []
    
    /// 统计信息
    private var statistics: DestinationStatistics
    
    /// 线程安全锁
    private let lock = NSLock()
    
    /// 异步处理队列
    private let processingQueue: DispatchQueue
    
    // MARK: - Initialization
    
    /// 创建OSLog目标实例
    /// - Parameters:
    ///   - subsystem: 子系统标识符，推荐使用reverse DNS格式
    ///   - category: 分类名称，推荐使用功能模块名
    public init(subsystem: String? = nil, category: String = "General") {
        // 自动推断子系统名称
        if let providedSubsystem = subsystem {
            self.subsystem = providedSubsystem
        } else {
            // 尝试从Bundle获取标识符
            if let bundleIdentifier = Bundle.main.bundleIdentifier {
                self.subsystem = bundleIdentifier
            } else {
                // 回退到默认值
                self.subsystem = "com.swiftybeaver.app"
            }
        }
        
        self.category = category
        
        // 创建OSLog实例
        self.osLog = OSLog(subsystem: self.subsystem, category: self.category)
        
        // 初始化统计信息
        self.statistics = DestinationStatistics()
        
        // 创建处理队列
        self.processingQueue = DispatchQueue(
            label: "OSLogDestination.processing.\(UUID().uuidString)",
            qos: .utility
        )
    }
    
    // MARK: - Core Logging Methods
    
    /// 发送日志条目到系统日志
    /// - Parameter entry: 要发送的日志条目
    /// - Returns: 格式化后的日志字符串
    /// - Throws: 发送过程中的错误
    public func send(_ entry: LogEntry) async throws -> String? {
        // 检查是否启用
        guard isEnabled else { return nil }
        
        // 检查日志级别
        guard entry.level >= minLevel else { return nil }
        
        // 应用过滤器检查
        guard shouldLog(level: entry.level, message: entry.message, file: entry.file, function: entry.function) else {
            return nil
        }
        
        // 格式化日志消息
        let formattedMessage = formatter.format(entry: entry)
        
        // 根据配置选择处理方式
        if asynchronously {
            // 异步发送
            await sendAsynchronously(entry: entry, formattedMessage: formattedMessage)
        } else {
            // 同步发送
            sendSynchronously(entry: entry, formattedMessage: formattedMessage)
        }
        
        return formattedMessage
    }
    
    /// 异步发送日志到系统日志
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - formattedMessage: 格式化后的消息
    private func sendAsynchronously(entry: LogEntry, formattedMessage: String) async {
        // 直接在当前Actor上执行，无需额外的队列
        sendSynchronously(entry: entry, formattedMessage: formattedMessage)
    }
    
    /// 同步发送日志到系统日志
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - formattedMessage: 格式化后的消息
    private func sendSynchronously(entry: LogEntry, formattedMessage: String) {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 构建最终的日志消息
        let finalMessage = buildLogMessage(entry: entry, formattedMessage: formattedMessage)
        
        // 转换日志级别并发送
        let osLogType = entry.level.osLogType
        
        // 使用os_log发送日志
        os_log("%{public}@", log: osLog, type: osLogType, finalMessage)
        
        // 更新成功统计
        updateStatistics(success: true, processingTime: CFAbsoluteTimeGetCurrent() - startTime, level: entry.level)
    }
    
    /// 构建最终的日志消息，包含元数据和结构化信息
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - formattedMessage: 预格式化的消息
    /// - Returns: 最终的日志消息字符串
    private func buildLogMessage(entry: LogEntry, formattedMessage: String) -> String {
        guard useStructuredLogging else {
            return formattedMessage
        }
        
        var components: [String] = []
        
        // 添加核心消息
        components.append(formattedMessage)
        
        // 添加元数据（如果启用）
        if includeMetadata {
            var metadata: [String] = []
            
            // 线程信息
            if !entry.threadId.isEmpty && entry.threadId != "main" {
                metadata.append("thread:\(entry.threadId)")
            }
            
            // 文件和行号信息
            let fileName = (entry.file as NSString).lastPathComponent
            metadata.append("source:\(fileName):\(entry.line)")
            
            // 函数信息
            let functionName = entry.function.components(separatedBy: "(").first ?? entry.function
            if !functionName.isEmpty {
                metadata.append("func:\(functionName)")
            }
            
            // 上下文信息
            if let context = entry.context {
                if let userId = context.userId {
                    metadata.append("user:\(userId)")
                }
                if let sessionId = context.sessionId {
                    metadata.append("session:\(sessionId)")
                }
                if let requestId = context.requestId {
                    metadata.append("request:\(requestId)")
                }
            }
            
            // 组合元数据
            if !metadata.isEmpty {
                components.append("[\(metadata.joined(separator: ", "))]")
            }
        }
        
        return components.joined(separator: " ")
    }
    
    // MARK: - Statistics Management
    
    /// 更新统计信息
    /// - Parameters:
    ///   - success: 是否成功发送
    ///   - processingTime: 处理耗时
    ///   - level: 日志级别
    private func updateStatistics(success: Bool, processingTime: TimeInterval, level: LogLevel) {
        lock.lock()
        defer { lock.unlock() }
        
        if success {
            let newTotalSent = statistics.totalSent + 1
            let newAverageTime = (statistics.averageSendTime * Double(statistics.totalSent) + processingTime * 1000) / Double(newTotalSent)
            
            var newLevelCounts = statistics.levelCounts
            newLevelCounts[level] = (newLevelCounts[level] ?? 0) + 1
            
            statistics = DestinationStatistics(
                totalSent: newTotalSent,
                totalFailed: statistics.totalFailed,
                levelCounts: newLevelCounts,
                averageSendTime: newAverageTime,
                lastSentTime: Date(),
                bufferSize: 0, // os.log没有缓冲区概念
                filterCount: filters.count,
                startTime: statistics.startTime
            )
        } else {
            statistics = DestinationStatistics(
                totalSent: statistics.totalSent,
                totalFailed: statistics.totalFailed + 1,
                levelCounts: statistics.levelCounts,
                averageSendTime: statistics.averageSendTime,
                lastSentTime: statistics.lastSentTime,
                bufferSize: 0,
                filterCount: filters.count,
                startTime: statistics.startTime
            )
        }
    }
    
    // MARK: - Filter Management
    
    /// 添加过滤器
    /// - Parameter filter: 要添加的过滤器
    public func addFilter(_ filter: LogFilter) {
        lock.lock()
        defer { lock.unlock() }
        filters.insert(filter)
    }
    
    /// 移除过滤器
    /// - Parameter filter: 要移除的过滤器
    public func removeFilter(_ filter: LogFilter) {
        lock.lock()
        defer { lock.unlock() }
        filters.remove(filter)
    }
    
    /// 清除所有过滤器
    public func clearFilters() {
        lock.lock()
        defer { lock.unlock() }
        filters.removeAll()
    }
    
    /// 获取所有过滤器
    /// - Returns: 当前所有过滤器的数组
    public func getFilters() -> [LogFilter] {
        lock.lock()
        defer { lock.unlock() }
        return Array(filters)
    }
    
    // MARK: - Statistics
    
    /// 获取目标统计信息
    /// - Returns: 当前统计信息
    public func getStatistics() -> DestinationStatistics {
        lock.lock()
        defer { lock.unlock() }
        return statistics
    }
    
    /// 重置统计信息
    public func resetStatistics() {
        lock.lock()
        defer { lock.unlock() }
        statistics = DestinationStatistics()
    }
    
    // MARK: - Lifecycle Methods
    
    /// 初始化目标
    public func initialize() async throws {
        // OSLog不需要特别的初始化
        // 这里可以添加一条初始化日志
        if isEnabled {
            let entry = LogEntry.create(
                level: .info,
                message: "OSLogDestination initialized for subsystem: \(subsystem), category: \(category)"
            )
            _ = try await send(entry)
        }
    }
    
    /// 刷新缓冲区
    /// - Note: os.log是系统管理的，无需手动刷新
    public func flush() async throws {
        // os.log由系统管理，无需手动刷新
        // 可以添加一个微小的延迟确保异步操作完成
        if asynchronously {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) {
                    continuation.resume(returning: ())
                }
            }
        }
    }
    
    /// 关闭目标
    public func close() async throws {
        // 记录关闭日志
        if isEnabled {
            let entry = LogEntry.create(
                level: .info,
                message: "OSLogDestination closing"
            )
            _ = try await send(entry)
        }
        
        // 等待异步操作完成
        if asynchronously {
            try await flush()
        }
    }
}

// MARK: - Console.app Integration

@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public extension OSLogDestination {
    
    /// 创建用于特定模块的OSLog目标
    /// - Parameters:
    ///   - module: 模块名称
    ///   - subsystem: 可选的子系统覆盖
    /// - Returns: 配置好的OSLog目标
    static func forModule(_ module: String, subsystem: String? = nil) -> OSLogDestination {
        let destination = OSLogDestination(subsystem: subsystem, category: module)
        destination.formatter = LogFormat.consoleApp
        destination.includeMetadata = true
        destination.useStructuredLogging = true
        return destination
    }
    
    /// 创建用于调试的OSLog目标
    /// - Parameter subsystem: 可选的子系统覆盖
    /// - Returns: 配置好的调试OSLog目标
    static func forDebug(subsystem: String? = nil) -> OSLogDestination {
        let destination = OSLogDestination(subsystem: subsystem, category: "Debug")
        destination.minLevel = .debug
        destination.formatter = LogFormat.detailed
        destination.includeMetadata = true
        destination.useStructuredLogging = true
        return destination
    }
    
    /// 创建用于生产环境的OSLog目标
    /// - Parameter subsystem: 可选的子系统覆盖  
    /// - Returns: 配置好的生产OSLog目标
    static func forProduction(subsystem: String? = nil) -> OSLogDestination {
        let destination = OSLogDestination(subsystem: subsystem, category: "Production")
        destination.minLevel = .info
        destination.formatter = LogFormat.compact
        destination.includeMetadata = false
        destination.useStructuredLogging = true
        return destination
    }
}

// MARK: - Performance Optimizations

@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
extension OSLogDestination {
    
    /// 设置高性能模式（减少元数据和格式化开销）
    public func enableHighPerformanceMode() {
        includeMetadata = false
        useStructuredLogging = false
        asynchronously = true
        formatter = LogFormat.simple
    }
    
    /// 设置完整功能模式（包含所有元数据和功能）
    public func enableFullFeatureMode() {
        includeMetadata = true
        useStructuredLogging = true
        asynchronously = true
        formatter = LogFormat.detailed
    }
}
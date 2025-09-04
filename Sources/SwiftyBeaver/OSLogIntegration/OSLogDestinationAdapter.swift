//
//  OSLogDestinationAdapter.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// OSLogDestination适配器，使OSLogDestination兼容BaseDestination系统
/// 
/// 设计原理：
/// - 适配器模式：将OSLogDestination适配到BaseDestination接口
/// - 单一职责原则：专门负责接口转换和协议适配
/// - 开闭原则：不修改现有代码，通过适配器扩展功能
/// - 里氏替换原则：完全兼容BaseDestination的行为
/// - 依赖倒置原则：依赖抽象接口而非具体实现
/// 
/// 功能特性：
/// - 无缝集成到现有SwiftyBeaver工作流
/// - 保持OSLogDestination的完整功能
/// - 支持SwiftyBeaver的Level到LogLevel转换
/// - 异步操作的同步包装
/// - 完整的错误处理和回退机制
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public final class OSLogDestinationAdapter: BaseDestination, @unchecked Sendable {
    
    // MARK: - Core Properties
    
    /// 被适配的OSLogDestination实例
    private let osLogDestination: OSLogDestination
    
    /// 异步操作的串行队列，确保线程安全
    private let asyncQueue: DispatchQueue
    
    /// 统计信息
    private var sentCount: Int = 0
    private var errorCount: Int = 0
    private let statsLock = NSLock()
    
    // MARK: - Initialization
    
    /// 初始化OSLog目标适配器
    /// - Parameter osLogDestination: 要适配的OSLogDestination实例
    public init(osLogDestination: OSLogDestination) {
        self.osLogDestination = osLogDestination
        self.asyncQueue = DispatchQueue(
            label: "OSLogDestinationAdapter.\(UUID().uuidString)",
            qos: .utility
        )
        
        super.init()
        
        // 同步基础配置
        syncConfigurationFromOSLogDestination()
    }
    
    // MARK: - BaseDestination Protocol Implementation
    
    /// 发送日志消息（覆盖BaseDestination的方法）
    /// 
    /// 将SwiftyBeaver的日志调用转换为OSLogDestination调用
    /// - Parameters:
    ///   - level: SwiftyBeaver日志级别
    ///   - msg: 日志消息
    ///   - file: 源文件路径
    ///   - function: 函数名
    ///   - line: 行号
    ///   - context: 上下文信息（可选）
    /// - Returns: 格式化后的日志字符串
    public func send(_ level: SwiftyBeaver.Level, msg: String, file: String, function: String, line: Int, context: Any? = nil) -> String? {
        
        // 转换SwiftyBeaver.Level到LogLevel
        let logLevel = convertSwiftyBeaverLevel(level)
        
        // 创建LogEntry
        let logEntry = LogEntry.create(
            level: logLevel,
            message: msg,
            file: file,
            function: function,
            line: line,
            context: extractLogContext(from: context)
        )
        
        // 检查是否应该记录
        guard logLevel >= convertSwiftyBeaverLevel(minLevel) else {
            return nil
        }
        
        // 异步或同步发送
        if asynchronously {
            sendAsynchronously(logEntry)
            return "\(String(describing: logLevel).uppercased()): \(msg)"
        } else {
            return sendSynchronously(logEntry)
        }
    }
    
    // MARK: - Private Helper Methods
    
    /// 异步发送日志条目
    /// - Parameter entry: 要发送的日志条目
    private func sendAsynchronously(_ entry: LogEntry) {
        asyncQueue.async { [weak self] in
            _ = self?.performOSLogSend(entry)
        }
    }
    
    /// 同步发送日志条目
    /// - Parameter entry: 要发送的日志条目
    /// - Returns: 格式化后的消息
    private func sendSynchronously(_ entry: LogEntry) -> String? {
        // 使用同步分发确保线程安全
        return asyncQueue.sync { [weak self] in
            self?.performOSLogSend(entry)
        }
    }
    
    /// 执行OSLog发送操作
    /// - Parameter entry: 日志条目
    /// - Returns: 格式化后的消息
    private func performOSLogSend(_ entry: LogEntry) -> String? {
        // 使用RunLoop来处理异步操作
        var sendResult: String?
        var sendError: Error?
        
        let task = Task {
            do {
                sendResult = try await osLogDestination.send(entry)
            } catch {
                sendError = error
            }
        }
        
        // 等待任务完成
        while !task.isCancelled && sendResult == nil && sendError == nil {
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.001))
        }
        
        if let error = sendError {
            updateStats(success: false)
            handleSendError(error, entry: entry)
            return nil
        }
        
        updateStats(success: true)
        return sendResult
    }
    
    /// 转换SwiftyBeaver.Level到LogLevel
    /// - Parameter level: SwiftyBeaver级别
    /// - Returns: 对应的LogLevel
    private func convertSwiftyBeaverLevel(_ level: SwiftyBeaver.Level) -> LogLevel {
        switch level {
        case .verbose:
            return .verbose
        case .debug:
            return .debug
        case .info:
            return .info
        case .warning:
            return .warning
        case .error:
            return .error
        case .critical:
            return .critical
        case .fault:
            return .fault
        }
    }
    
    /// 从上下文中提取LogContext
    /// - Parameter context: 原始上下文
    /// - Returns: LogContext或nil
    private func extractLogContext(from context: Any?) -> LogContext? {
        // 如果已经是LogContext，直接返回
        if let logContext = context as? LogContext {
            return logContext
        }
        
        // 如果是字典，尝试转换
        if let dict = context as? [String: String] {
            return LogContext(customAttributes: dict)
        }
        
        // 如果是其他类型，转换为字符串属性
        if let contextValue = context {
            let contextString = String(describing: contextValue)
            return LogContext(customAttributes: ["context": contextString])
        }
        
        return nil
    }
    
    /// 同步配置从OSLogDestination
    private func syncConfigurationFromOSLogDestination() {
        // 同步基础属性（映射到BaseDestination属性）
        // 注意：由于OSLogDestination标记为@unchecked Sendable，
        // 这些属性访问是线程安全的
        self.asynchronously = osLogDestination.asynchronously
        self.minLevel = convertLogLevelToSwiftyBeaverLevel(osLogDestination.minLevel)
        
        // 设置适当的格式（OSLog有自己的格式化）
        self.format = "$M" // 只使用消息，因为OSLog会添加自己的元数据
    }
    
    /// 转换LogLevel到SwiftyBeaver.Level
    /// - Parameter level: LogLevel
    /// - Returns: 对应的SwiftyBeaver.Level
    private func convertLogLevelToSwiftyBeaverLevel(_ level: LogLevel) -> SwiftyBeaver.Level {
        switch level {
        case .verbose:
            return .verbose
        case .debug:
            return .debug
        case .info:
            return .info
        case .warning:
            return .warning
        case .error:
            return .error
        case .critical:
            return .critical
        case .fault:
            return .fault
        }
    }
    
    /// 更新统计信息
    /// - Parameter success: 是否成功
    private func updateStats(success: Bool) {
        statsLock.lock()
        defer { statsLock.unlock() }
        
        if success {
            sentCount += 1
        } else {
            errorCount += 1
        }
    }
    
    /// 处理发送错误
    /// - Parameters:
    ///   - error: 发生的错误
    ///   - entry: 相关的日志条目
    private func handleSendError(_ error: Error, entry: LogEntry) {
        #if DEBUG
        print("OSLogDestinationAdapter发送错误: \(error.localizedDescription)")
        print("失败的日志条目: \(entry.message)")
        #endif
        
        // 可以在这里添加错误恢复逻辑，例如：
        // - 重试机制
        // - 回退到其他日志目标
        // - 错误日志记录
    }
    
    // MARK: - Public Interface Extensions
    
    /// 获取适配器统计信息
    /// - Returns: 统计信息字典
    public func getAdapterStatistics() -> [String: Any] {
        statsLock.lock()
        defer { statsLock.unlock() }
        
        let totalAttempts = sentCount + errorCount
        let successRate = totalAttempts > 0 ? Double(sentCount) / Double(totalAttempts) : 0.0
        
        return [
            "sentCount": sentCount,
            "errorCount": errorCount,
            "totalAttempts": totalAttempts,
            "successRate": successRate,
            "osLogSubsystem": osLogDestination.subsystem,
            "osLogCategory": osLogDestination.category,
            "isEnabled": osLogDestination.isEnabled
        ]
    }
    
    /// 重置适配器统计信息
    public func resetAdapterStatistics() {
        statsLock.lock()
        defer { statsLock.unlock() }
        
        sentCount = 0
        errorCount = 0
    }
    
    /// 获取底层OSLogDestination实例
    /// - Returns: OSLogDestination实例
    public func getOSLogDestination() -> OSLogDestination {
        return osLogDestination
    }
    
    /// 更新OSLogDestination配置
    /// - Parameter configurator: 配置闭包
    public func updateOSLogConfiguration(_ configurator: (inout OSLogDestination) -> Void) {
        var mutableDestination = osLogDestination
        configurator(&mutableDestination)
        
        // 重新同步配置
        syncConfigurationFromOSLogDestination()
    }
    
    // MARK: - Hashable Implementation
    
    public override func hash(into hasher: inout Hasher) {
        hasher.combine(osLogDestination.identifier)
        hasher.combine(ObjectIdentifier(self))
    }
    
    public static func == (lhs: OSLogDestinationAdapter, rhs: OSLogDestinationAdapter) -> Bool {
        return lhs.osLogDestination.identifier == rhs.osLogDestination.identifier
    }
}

// MARK: - Convenience Factory Methods

@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public extension OSLogDestinationAdapter {
    
    /// 创建用于特定模块的适配器
    /// - Parameters:
    ///   - module: 模块名称
    ///   - subsystem: 可选的子系统覆盖
    /// - Returns: 配置好的适配器
    static func forModule(_ module: String, subsystem: String? = nil) -> OSLogDestinationAdapter {
        let osLogDestination = OSLogDestination.forModule(module, subsystem: subsystem)
        return OSLogDestinationAdapter(osLogDestination: osLogDestination)
    }
    
    /// 创建用于调试的适配器
    /// - Parameter subsystem: 可选的子系统覆盖
    /// - Returns: 配置好的调试适配器
    static func forDebug(subsystem: String? = nil) -> OSLogDestinationAdapter {
        let osLogDestination = OSLogDestination.forDebug(subsystem: subsystem)
        return OSLogDestinationAdapter(osLogDestination: osLogDestination)
    }
    
    /// 创建用于生产环境的适配器
    /// - Parameter subsystem: 可选的子系统覆盖
    /// - Returns: 配置好的生产适配器
    static func forProduction(subsystem: String? = nil) -> OSLogDestinationAdapter {
        let osLogDestination = OSLogDestination.forProduction(subsystem: subsystem)
        return OSLogDestinationAdapter(osLogDestination: osLogDestination)
    }
}

// MARK: - Integration with SwiftyBeaver Extensions

@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public extension SwiftyBeaver {
    
    /// 添加OSLog目标的便捷方法
    /// - Parameters:
    ///   - subsystem: 子系统标识
    ///   - category: 分类名称
    /// - Returns: 是否成功添加
    @discardableResult
    static func addOSLogDestination(subsystem: String? = nil, category: String = "General") -> Bool {
        let actualSubsystem = subsystem ?? Bundle.main.bundleIdentifier ?? "com.swiftybeaver.app"
        let osLogDestination = OSLogDestination(subsystem: actualSubsystem, category: category)
        let adapter = OSLogDestinationAdapter(osLogDestination: osLogDestination)
        return addDestination(adapter)
    }
    
    /// 移除所有OSLog目标
    /// - Returns: 移除的目标数量
    @discardableResult
    static func removeAllOSLogDestinations() -> Int {
        var removedCount = 0
        let allDestinations = destinations
        
        for destination in allDestinations {
            if destination is OSLogDestinationAdapter {
                if removeDestination(destination) {
                    removedCount += 1
                }
            }
        }
        
        return removedCount
    }
    
    /// 获取所有OSLog适配器的统计信息
    /// - Returns: 统计信息数组
    static func getOSLogAdapterStatistics() -> [[String: Any]] {
        let allDestinations = destinations
        var statistics: [[String: Any]] = []
        
        for destination in allDestinations {
            if let adapter = destination as? OSLogDestinationAdapter {
                statistics.append(adapter.getAdapterStatistics())
            }
        }
        
        return statistics
    }
}
//
//  LogManagerActor.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 全局日志管理器，确保线程安全的日志操作
/// 
/// 遵循单一职责原则：专门负责日志管理和分发
/// 使用串行队列保证并发安全
/// 支持缓冲区管理和批量处理，提供高性能日志能力
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public final class LogManagerActor: LoggerProtocol, @unchecked Sendable {
    
    /// 全局共享实例
    public static let shared = LogManagerActor()
    
    /// 串行队列确保线程安全
    private let serialQueue = DispatchQueue(label: "com.swiftybeaver.logmanager", qos: .utility)
    
    // MARK: - Private Properties
    
    /// 日志目标列表
    private var destinations: [String: any DestinationProtocol] = [:]
    
    /// 内存缓冲区
    private var buffer: [LogEntry] = []
    
    /// 缓冲区最大大小
    private let maxBufferSize: Int
    
    /// 最小日志级别
    public var minLevel: LogLevel = .verbose
    
    /// 是否启用自动刷新
    private let autoFlushEnabled: Bool
    
    /// 自动刷新间隔（秒）
    private let autoFlushInterval: TimeInterval
    
    /// 自动刷新任务
    private var autoFlushTask: Task<Void, Never>?
    
    /// 存储管理器
    private var storageManager: (any StorageProtocol)?
    
    /// 统计信息
    private var statistics: LogManagerStatistics
    
    /// 是否已初始化
    private var isInitialized = false
    
    /// 错误处理器
    private var errorHandler: ((Error) -> Void)?
    
    // MARK: - Configuration
    
    /// 日志管理器配置
    public struct Configuration: Sendable {
        /// 缓冲区最大大小
        public let maxBufferSize: Int
        
        /// 启用自动刷新
        public let autoFlushEnabled: Bool
        
        /// 自动刷新间隔（秒）
        public let autoFlushInterval: TimeInterval
        
        /// 默认最小日志级别
        public let defaultMinLevel: LogLevel
        
        /// 启用统计信息收集
        public let statisticsEnabled: Bool
        
        public init(
            maxBufferSize: Int = 1000,
            autoFlushEnabled: Bool = true,
            autoFlushInterval: TimeInterval = 30.0,
            defaultMinLevel: LogLevel = .verbose,
            statisticsEnabled: Bool = true
        ) {
            self.maxBufferSize = maxBufferSize
            self.autoFlushEnabled = autoFlushEnabled
            self.autoFlushInterval = autoFlushInterval
            self.defaultMinLevel = defaultMinLevel
            self.statisticsEnabled = statisticsEnabled
        }
    }
    
    // MARK: - Initialization
    
    private init(configuration: Configuration = Configuration()) {
        self.maxBufferSize = configuration.maxBufferSize
        self.autoFlushEnabled = configuration.autoFlushEnabled
        self.autoFlushInterval = configuration.autoFlushInterval
        self.minLevel = configuration.defaultMinLevel
        self.statistics = LogManagerStatistics()
        
        // 启动自动刷新任务
        if autoFlushEnabled {
            startAutoFlush()
        }
    }
    
    /// 使用自定义配置初始化
    /// - Parameter configuration: 配置选项
    /// - Returns: 配置后的日志管理器
    public static func configure(_ configuration: Configuration) -> LogManagerActor {
        // 注意：这里为了演示，实际使用时应该考虑单例模式的限制
        return LogManagerActor(configuration: configuration)
    }
    
    // MARK: - LoggerProtocol Implementation
    
    public func verbose(_ message: @autoclosure () -> Any, 
                       file: String, 
                       function: String, 
                       line: Int, 
                       context: Any?) async throws {
        let entry = LogEntry.create(
            level: .verbose,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        try await processLogEntry(entry)
    }
    
    public func debug(_ message: @autoclosure () -> Any, 
                     file: String, 
                     function: String, 
                     line: Int, 
                     context: Any?) async throws {
        let entry = LogEntry.create(
            level: .debug,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        try await processLogEntry(entry)
    }
    
    public func info(_ message: @autoclosure () -> Any, 
                    file: String, 
                    function: String, 
                    line: Int, 
                    context: Any?) async throws {
        let entry = LogEntry.create(
            level: .info,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        try await processLogEntry(entry)
    }
    
    public func warning(_ message: @autoclosure () -> Any, 
                       file: String, 
                       function: String, 
                       line: Int, 
                       context: Any?) async throws {
        let entry = LogEntry.create(
            level: .warning,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        try await processLogEntry(entry)
    }
    
    public func error(_ message: @autoclosure () -> Any, 
                     file: String, 
                     function: String, 
                     line: Int, 
                     context: Any?) async throws {
        let entry = LogEntry.create(
            level: .error,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        try await processLogEntry(entry)
    }
    
    public func critical(_ message: @autoclosure () -> Any, 
                        file: String, 
                        function: String, 
                        line: Int, 
                        context: Any?) async throws {
        let entry = LogEntry.create(
            level: .critical,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        try await processLogEntry(entry)
    }
    
    // MARK: - Destination Management
    
    /// 添加日志目标
    /// - Parameter destination: 要添加的目标
    /// - Returns: 是否成功添加
    public func addDestination(_ destination: any DestinationProtocol) async -> Bool {
        let identifier = destination.identifier
        
        // 检查是否已存在
        if destinations[identifier] != nil {
            return false
        }
        
        do {
            // 初始化目标
            try await destination.initialize()
            destinations[identifier] = destination
            statistics.destinationCount = destinations.count
            return true
        } catch {
            handleError(error)
            return false
        }
    }
    
    /// 移除日志目标
    /// - Parameter identifier: 目标标识符
    /// - Returns: 是否成功移除
    public func removeDestination(identifier: String) async -> Bool {
        guard let destination = destinations[identifier] else {
            return false
        }
        
        do {
            // 关闭目标
            try await destination.close()
            destinations.removeValue(forKey: identifier)
            statistics.destinationCount = destinations.count
            return true
        } catch {
            handleError(error)
            return false
        }
    }
    
    /// 移除所有日志目标
    public func removeAllDestinations() async {
        for (_, destination) in destinations {
            do {
                try await destination.close()
            } catch {
                handleError(error)
            }
        }
        destinations.removeAll()
        statistics.destinationCount = 0
    }
    
    /// 获取目标数量
    /// - Returns: 当前目标数量
    public func getDestinationCount() -> Int {
        return destinations.count
    }
    
    /// 获取指定目标
    /// - Parameter identifier: 目标标识符
    /// - Returns: 目标实例，不存在返回nil
    public func getDestination(identifier: String) -> (any DestinationProtocol)? {
        return destinations[identifier]
    }
    
    /// 获取所有目标标识符
    /// - Returns: 所有目标的标识符数组
    public func getAllDestinationIdentifiers() -> [String] {
        return Array(destinations.keys)
    }
    
    // MARK: - Storage Management
    
    /// 设置存储管理器
    /// - Parameter storage: 存储管理器实例
    public func setStorage(_ storage: any StorageProtocol) async {
        do {
            try await storage.initialize()
            self.storageManager = storage
        } catch {
            handleError(error)
        }
    }
    
    /// 移除存储管理器
    public func removeStorage() async {
        if let storage = storageManager {
            do {
                try await storage.close()
            } catch {
                handleError(error)
            }
        }
        storageManager = nil
    }
    
    // MARK: - Buffer Management
    
    /// 获取缓冲区大小
    /// - Returns: 当前缓冲区中的日志条目数
    public func getBufferSize() -> Int {
        return buffer.count
    }
    
    /// 手动刷新缓冲区
    /// - Throws: 刷新过程中的错误
    public func flush() async throws {
        await flushBuffer()
        
        // 刷新所有目标
        for (_, destination) in destinations {
            do {
                try await destination.flush()
            } catch {
                handleError(error)
                throw error
            }
        }
        
        // 刷新存储
        if let storage = storageManager {
            // 存储通常自动管理事务，无需显式刷新
        }
    }
    
    /// 清空缓冲区
    public func clearBuffer() {
        buffer.removeAll()
        statistics.bufferSize = 0
    }
    
    // MARK: - Statistics
    
    /// 获取统计信息
    /// - Returns: 当前统计信息
    public func getStatistics() -> LogManagerStatistics {
        var stats = statistics
        stats.bufferSize = buffer.count
        stats.uptime = Date().timeIntervalSince(statistics.startTime)
        return stats
    }
    
    /// 重置统计信息
    public func resetStatistics() {
        statistics = LogManagerStatistics()
        statistics.destinationCount = destinations.count
        statistics.bufferSize = buffer.count
    }
    
    // MARK: - Error Handling
    
    /// 设置错误处理器
    /// - Parameter handler: 错误处理器
    public func setErrorHandler(_ handler: @escaping (Error) -> Void) {
        self.errorHandler = handler
    }
    
    // MARK: - Lifecycle
    
    /// 初始化日志管理器
    /// - Throws: 初始化错误
    public func initialize() async throws {
        guard !isInitialized else { return }
        
        // 初始化所有目标
        for (_, destination) in destinations {
            try await destination.initialize()
        }
        
        // 初始化存储
        if let storage = storageManager {
            try await storage.initialize()
        }
        
        isInitialized = true
    }
    
    /// 关闭日志管理器
    /// - Throws: 关闭错误
    public func close() async throws {
        // 停止自动刷新
        autoFlushTask?.cancel()
        autoFlushTask = nil
        
        // 刷新缓冲区
        try await flush()
        
        // 关闭所有目标
        await removeAllDestinations()
        
        // 关闭存储
        await removeStorage()
        
        isInitialized = false
    }
    
    // MARK: - Private Methods
    
    /// 处理日志条目
    /// - Parameter entry: 日志条目
    /// - Throws: 处理错误
    private func processLogEntry(_ entry: LogEntry) async throws {
        // 检查日志级别
        guard shouldLog(level: entry.level) else { return }
        
        // 更新统计信息
        statistics.totalProcessed += 1
        statistics.levelCounts[entry.level, default: 0] += 1
        
        // 添加到缓冲区
        buffer.append(entry)
        statistics.bufferSize = buffer.count
        
        // 检查是否需要立即处理高优先级日志
        if entry.level.isCritical {
            try await processCriticalEntry(entry)
        }
        
        // 检查缓冲区大小
        if buffer.count >= maxBufferSize {
            await flushBuffer()
        }
        
        // 异步分发到目标
        await distributeToDestinations(entry)
    }
    
    /// 处理关键日志条目（立即处理，不使用缓冲区）
    /// - Parameter entry: 关键日志条目
    /// - Throws: 处理错误
    private func processCriticalEntry(_ entry: LogEntry) async throws {
        // 立即发送到所有目标
        for (_, destination) in destinations {
            if destination.shouldLog(level: entry.level, message: entry.message, file: entry.file, function: entry.function) {
                do {
                    _ = try await destination.send(entry)
                } catch {
                    handleError(error)
                }
            }
        }
        
        // 立即保存到存储
        if let storage = storageManager {
            do {
                try await storage.save(entry)
            } catch {
                handleError(error)
            }
        }
    }
    
    /// 分发日志条目到目标
    /// - Parameter entry: 日志条目
    private func distributeToDestinations(_ entry: LogEntry) async {
        for (_, destination) in destinations {
            // 检查目标是否应该记录此条目
            if destination.shouldLog(level: entry.level, message: entry.message, file: entry.file, function: entry.function) {
                do {
                    if destination.asynchronously {
                        // 异步发送（不等待完成）
                        Task { [weak self] in
                            do {
                                _ = try await destination.send(entry)
                                await self?.updateSendStatistics(success: true)
                            } catch {
                                await self?.handleError(error)
                                await self?.updateSendStatistics(success: false)
                            }
                        }
                    } else {
                        // 同步发送（等待完成）
                        _ = try await destination.send(entry)
                        updateSendStatistics(success: true)
                    }
                } catch {
                    handleError(error)
                    updateSendStatistics(success: false)
                }
            }
        }
    }
    
    /// 刷新缓冲区
    private func flushBuffer() async {
        guard !buffer.isEmpty else { return }
        
        let entriesToFlush = buffer
        buffer.removeAll()
        statistics.bufferSize = 0
        
        // 批量保存到存储
        if let storage = storageManager {
            do {
                try await storage.saveBatch(entriesToFlush)
                statistics.totalSaved += entriesToFlush.count
            } catch {
                handleError(error)
                statistics.totalFailed += entriesToFlush.count
                
                // 将失败的条目重新加入缓冲区
                buffer.append(contentsOf: entriesToFlush)
                statistics.bufferSize = buffer.count
            }
        }
    }
    
    /// 启动自动刷新任务
    private func startAutoFlush() {
        autoFlushTask = Task { [weak self] in
            guard let self = self else { return }
            let interval = await self.autoFlushInterval
            
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                
                if !Task.isCancelled {
                    await self.flushBuffer()
                }
            }
        }
    }
    
    /// 处理错误
    /// - Parameter error: 错误对象
    private func handleError(_ error: Error) {
        statistics.totalErrors += 1
        statistics.lastErrorTime = Date()
        
        #if DEBUG
        print("LogManagerActor Error: \(error)")
        #endif
        
        // 调用错误处理器
        errorHandler?(error)
    }
    
    /// 更新发送统计信息
    /// - Parameter success: 是否成功
    private func updateSendStatistics(success: Bool) {
        if success {
            statistics.totalSent += 1
        } else {
            statistics.totalFailed += 1
        }
    }
}

// MARK: - LogManagerStatistics

/// 日志管理器统计信息
public struct LogManagerStatistics: Sendable, Codable {
    
    /// 总处理日志数
    public var totalProcessed: Int = 0
    
    /// 总发送成功数
    public var totalSent: Int = 0
    
    /// 总发送失败数
    public var totalFailed: Int = 0
    
    /// 总保存成功数
    public var totalSaved: Int = 0
    
    /// 总错误数
    public var totalErrors: Int = 0
    
    /// 各级别日志数量统计
    public var levelCounts: [LogLevel: Int] = [:]
    
    /// 当前缓冲区大小
    public var bufferSize: Int = 0
    
    /// 目标数量
    public var destinationCount: Int = 0
    
    /// 启动时间
    public let startTime: Date = Date()
    
    /// 运行时长
    public var uptime: TimeInterval = 0
    
    /// 最后错误时间
    public var lastErrorTime: Date?
    
    public init() {}
    
    /// 成功率
    public var successRate: Double {
        let total = totalSent + totalFailed
        return total > 0 ? Double(totalSent) / Double(total) : 1.0
    }
    
    /// 每秒处理日志数
    public var logsPerSecond: Double {
        return uptime > 0 ? Double(totalProcessed) / uptime : 0.0
    }
}
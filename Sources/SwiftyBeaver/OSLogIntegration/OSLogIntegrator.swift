//
//  OSLogIntegrator.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// OSLog集成核心Actor，负责统一管理系统日志集成
/// 
/// 架构设计：
/// - 单一职责原则：专门负责OSLog系统集成和协调
/// - 开闭原则：通过协议扩展新功能，不修改核心逻辑  
/// - 依赖倒置原则：依赖抽象协议，不依赖具体实现
/// - 接口隔离原则：分离不同职责到专门的管理器
/// - Swift 6并发安全：Actor确保状态修改的线程安全
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public actor OSLogIntegrator: OSLogIntegrationProtocol {
    
    // MARK: - Core Properties
    
    /// 子系统标识符，用于Console.app分组显示
    public let subsystem: String
    
    /// 分类管理器，负责智能分类生成和缓存
    public let categoryManager: OSLogCategoryManagerProtocol
    
    /// 性能优化器，负责处理性能优化和统计
    public let performanceOptimizer: OSLogPerformanceOptimizerProtocol
    
    /// 是否启用系统日志集成
    public let isOSLogEnabled: Bool = true
    
    // MARK: - Internal State
    
    /// 当前配置
    private var configuration: OSLogConfiguration
    
    /// OSLog实例缓存 [分类名: OSLog实例]
    private var osLogCache: [String: OSLog] = [:]
    
    /// 批处理队列
    private var batchQueue: [LogEntry] = []
    
    /// 批处理计时器
    private var batchTimer: Task<Void, Never>?
    
    /// 处理统计
    private var processingStats: ProcessingStats
    
    /// 最大缓存大小（防止内存泄漏）
    private let maxCacheSize: Int = 100
    
    // MARK: - Initialization
    
    /// 初始化OSLog集成器
    /// - Parameters:
    ///   - subsystem: 子系统标识符
    ///   - categoryManager: 分类管理器
    ///   - performanceOptimizer: 性能优化器
    ///   - configuration: 初始配置
    public init(
        subsystem: String,
        categoryManager: OSLogCategoryManagerProtocol,
        performanceOptimizer: OSLogPerformanceOptimizerProtocol,
        configuration: OSLogConfiguration
    ) {
        self.subsystem = subsystem
        self.categoryManager = categoryManager
        self.performanceOptimizer = performanceOptimizer
        self.configuration = configuration
        self.processingStats = ProcessingStats()
        
        // 启动批处理定时器（如果启用）
        if configuration.batchConfig.enableBatching {
            startBatchTimer()
        }
    }
    
    /// 便捷初始化方法，使用默认组件
    /// - Parameter subsystem: 子系统标识符，默认从Bundle推断
    public init(subsystem: String? = nil) {
        let actualSubsystem = subsystem ?? Bundle.main.bundleIdentifier ?? "com.swiftybeaver.app"
        let config = OSLogConfiguration(subsystem: actualSubsystem)
        
        self.init(
            subsystem: actualSubsystem,
            categoryManager: OSLogCategoryManager(maxCategories: config.maxCategories),
            performanceOptimizer: OSLogPerformanceOptimizer(level: config.performanceLevel),
            configuration: config
        )
    }
    
    // MARK: - Core Logging Methods
    
    /// 发送日志到系统日志框架
    /// - Parameters:
    ///   - entry: 要发送的日志条目
    ///   - category: 可选的分类覆盖，为nil时使用智能分类
    /// - Throws: 集成过程中的错误
    public func logToOSLog(_ entry: LogEntry, category: String? = nil) async throws {
        guard isOSLogEnabled else { return }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            // 确定分类名称
            let categoryName = try await determineCategoryName(for: entry, override: category)
            
            // 获取或创建OSLog实例
            let osLog = try await getOrCreateOSLog(for: categoryName)
            
            // 性能优化处理
            let optimizedEntry = await performanceOptimizer.optimizeEntry(entry)
            
            // 检查是否使用批处理
            if configuration.batchConfig.enableBatching {
                await addToBatch(optimizedEntry)
            } else {
                // 直接发送
                try await sendToOSLog(optimizedEntry, osLog: osLog)
            }
            
            // 更新统计
            updateProcessingStats(success: true, processingTime: CFAbsoluteTimeGetCurrent() - startTime)
            
        } catch {
            // 错误处理和统计更新
            updateProcessingStats(success: false, processingTime: CFAbsoluteTimeGetCurrent() - startTime)
            throw OSLogIntegrationError.loggingFailed(error)
        }
    }
    
    /// 批量发送日志到系统日志框架
    /// - Parameter entries: 要发送的日志条目数组
    /// - Throws: 批量处理过程中的错误
    public func batchLogToOSLog(_ entries: [LogEntry]) async throws {
        guard isOSLogEnabled else { return }
        guard !entries.isEmpty else { return }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            // 性能优化批处理
            let optimizedEntries = await performanceOptimizer.optimizeBatch(entries)
            
            // 按分类分组处理
            let groupedEntries = try await groupEntriesByCategory(optimizedEntries)
            
            // 批量发送每个分类的日志
            for (categoryName, categoryEntries) in groupedEntries {
                let osLog = try await getOrCreateOSLog(for: categoryName)
                
                for entry in categoryEntries {
                    try await sendToOSLog(entry, osLog: osLog)
                }
            }
            
            // 更新批处理统计
            updateBatchProcessingStats(
                batchSize: entries.count,
                success: true,
                processingTime: CFAbsoluteTimeGetCurrent() - startTime
            )
            
        } catch {
            updateBatchProcessingStats(
                batchSize: entries.count,
                success: false,
                processingTime: CFAbsoluteTimeGetCurrent() - startTime
            )
            throw OSLogIntegrationError.batchProcessingFailed(error)
        }
    }
    
    // MARK: - Category Management
    
    /// 为指定上下文创建或获取分类
    /// - Parameters:
    ///   - context: 日志上下文（文件路径、函数名等）
    ///   - entry: 日志条目
    /// - Returns: 动态生成的分类名称
    nonisolated public func getCategoryForContext(_ context: LoggingContext, entry: LogEntry) -> String {
        return categoryManager.getCategorySync(for: context, entry: entry)
    }
    
    /// 注册自定义分类
    /// - Parameters:
    ///   - category: 分类名称
    ///   - pattern: 匹配模式
    nonisolated public func registerCategory(_ category: String, for pattern: CategoryPattern) {
        Task { @MainActor in
            categoryManager.registerCategory(category, for: pattern)
        }
    }
    
    // MARK: - Performance Management
    
    /// 启用高性能模式（减少开销）
    public func enableHighPerformanceMode() {
        configuration = OSLogConfiguration(
            subsystem: configuration.subsystem,
            defaultCategory: configuration.defaultCategory,
            enableSmartCategorization: false,
            includeMetadata: false,
            useStructuredLogging: false,
            maxCategories: 20,
            performanceLevel: .highPerformance,
            batchConfig: BatchConfiguration(
                batchSize: 100,
                batchTimeout: 0.5,
                enableBatching: true,
                maxQueueSize: 500
            )
        )
        restartBatchTimerIfNeeded()
    }
    
    /// 启用完整功能模式（包含所有元数据）
    public func enableFullFeatureMode() {
        configuration = OSLogConfiguration(
            subsystem: configuration.subsystem,
            defaultCategory: configuration.defaultCategory,
            enableSmartCategorization: true,
            includeMetadata: true,
            useStructuredLogging: true,
            maxCategories: 100,
            performanceLevel: .fullFeature,
            batchConfig: BatchConfiguration(
                batchSize: 20,
                batchTimeout: 2.0,
                enableBatching: true,
                maxQueueSize: 2000
            )
        )
        restartBatchTimerIfNeeded()
    }
    
    /// 获取性能统计信息
    /// - Returns: OSLog集成性能统计
    public func getPerformanceMetrics() -> OSLogPerformanceMetrics {
        let optimizerMetrics = performanceOptimizer.getMetrics()
        let categoryStats = categoryManager.getActiveCategories()
        
        return OSLogPerformanceMetrics(
            totalProcessed: processingStats.totalProcessed,
            averageProcessingTime: processingStats.averageProcessingTime,
            batchStats: BatchStats(
                batchCount: processingStats.batchCount,
                averageBatchSize: processingStats.averageBatchSize,
                successRate: processingStats.batchSuccessRate
            ),
            categoryCacheHitRate: Double(categoryStats.count) / max(Double(processingStats.totalProcessed), 1.0),
            memoryUsage: OSLogMemoryUsage(
                categoryCache: osLogCache.count * MemoryLayout<OSLog>.size,
                batchQueue: batchQueue.count * MemoryLayout<LogEntry>.stride,
                total: (osLogCache.count * MemoryLayout<OSLog>.size) + (batchQueue.count * MemoryLayout<LogEntry>.stride)
            ),
            errorCount: processingStats.errorCount,
            lastUpdated: Date()
        )
    }
    
    // MARK: - Configuration Management
    
    /// 配置OSLog集成参数
    /// - Parameter config: 配置参数
    public func configure(with config: OSLogConfiguration) {
        configuration = config
        
        // 清理超出限制的缓存
        if osLogCache.count > config.maxCategories {
            let excess = osLogCache.count - config.maxCategories
            let keysToRemove = Array(osLogCache.keys.prefix(excess))
            for key in keysToRemove {
                osLogCache.removeValue(forKey: key)
            }
        }
        
        // 重启批处理定时器
        restartBatchTimerIfNeeded()
    }
    
    /// 重置OSLog集成状态
    public func reset() async {
        osLogCache.removeAll()
        batchQueue.removeAll()
        processingStats = ProcessingStats()
        await performanceOptimizer.resetMetrics()
        await categoryManager.cleanupUnusedCategories()
        
        // 重启批处理定时器
        batchTimer?.cancel()
        if configuration.batchConfig.enableBatching {
            startBatchTimer()
        }
    }
    
    // MARK: - Private Helper Methods
    
    /// 确定日志条目的分类名称
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - override: 可选的分类覆盖
    /// - Returns: 最终使用的分类名称
    private func determineCategoryName(for entry: LogEntry, override: String?) async throws -> String {
        if let override = override {
            return override
        }
        
        if configuration.enableSmartCategorization {
            let context = LoggingContext(filePath: entry.file, functionName: entry.function)
            return await categoryManager.getCategory(for: context, entry: entry)
        }
        
        return configuration.defaultCategory
    }
    
    /// 获取或创建OSLog实例
    /// - Parameter categoryName: 分类名称
    /// - Returns: OSLog实例
    private func getOrCreateOSLog(for categoryName: String) async throws -> OSLog {
        if let cachedOSLog = osLogCache[categoryName] {
            return cachedOSLog
        }
        
        // 检查缓存大小限制
        if osLogCache.count >= maxCacheSize {
            // 移除最久未使用的条目（简单的FIFO策略）
            if let firstKey = osLogCache.keys.first {
                osLogCache.removeValue(forKey: firstKey)
            }
        }
        
        let osLog = OSLog(subsystem: subsystem, category: categoryName)
        osLogCache[categoryName] = osLog
        return osLog
    }
    
    /// 发送单个日志条目到OSLog
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - osLog: OSLog实例
    private func sendToOSLog(_ entry: LogEntry, osLog: OSLog) async throws {
        let message = buildLogMessage(for: entry)
        let osLogType = entry.level.osLogType
        
        // 使用os_log发送日志
        os_log("%{public}@", log: osLog, type: osLogType, message)
    }
    
    /// 构建日志消息
    /// - Parameter entry: 日志条目
    /// - Returns: 格式化的日志消息
    private func buildLogMessage(for entry: LogEntry) -> String {
        var components: [String] = []
        
        // 核心消息
        components.append(entry.message)
        
        // 添加元数据（如果启用）
        if configuration.includeMetadata {
            var metadata: [String] = []
            
            // 线程信息
            if !entry.threadId.isEmpty && entry.threadId != "main" {
                metadata.append("thread:\(entry.threadId)")
            }
            
            // 源码位置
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
            
            if !metadata.isEmpty {
                components.append("[\(metadata.joined(separator: ", "))]")
            }
        }
        
        return components.joined(separator: " ")
    }
    
    /// 按分类分组日志条目
    /// - Parameter entries: 日志条目数组
    /// - Returns: 按分类分组的日志条目字典
    private func groupEntriesByCategory(_ entries: [LogEntry]) async throws -> [String: [LogEntry]] {
        var grouped: [String: [LogEntry]] = [:]
        
        for entry in entries {
            let categoryName = try await determineCategoryName(for: entry, override: nil)
            if grouped[categoryName] == nil {
                grouped[categoryName] = []
            }
            grouped[categoryName]?.append(entry)
        }
        
        return grouped
    }
    
    /// 添加日志到批处理队列
    /// - Parameter entry: 日志条目
    private func addToBatch(_ entry: LogEntry) async {
        batchQueue.append(entry)
        
        // 检查是否达到批处理大小限制
        if batchQueue.count >= configuration.batchConfig.batchSize {
            await processBatch()
        }
        
        // 检查队列大小限制
        if batchQueue.count > configuration.batchConfig.maxQueueSize {
            // 移除最旧的条目，防止内存过度使用
            let excess = batchQueue.count - configuration.batchConfig.maxQueueSize
            batchQueue.removeFirst(excess)
        }
    }
    
    /// 处理批处理队列
    private func processBatch() async {
        guard !batchQueue.isEmpty else { return }
        
        let entriesToProcess = Array(batchQueue)
        batchQueue.removeAll()
        
        do {
            try await batchLogToOSLog(entriesToProcess)
        } catch {
            // 批处理失败时的错误处理
            processingStats.errorCount += 1
        }
    }
    
    /// 启动批处理定时器
    private func startBatchTimer() {
        batchTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(configuration.batchConfig.batchTimeout * 1_000_000_000))
                
                if Task.isCancelled { break }
                
                await self?.processBatch()
            }
        }
    }
    
    /// 重启批处理定时器（配置变更时）
    private func restartBatchTimerIfNeeded() {
        batchTimer?.cancel()
        if configuration.batchConfig.enableBatching {
            startBatchTimer()
        }
    }
    
    /// 更新处理统计
    /// - Parameters:
    ///   - success: 是否成功
    ///   - processingTime: 处理时间
    private func updateProcessingStats(success: Bool, processingTime: TimeInterval) {
        processingStats.totalProcessed += 1
        
        if success {
            // 更新平均处理时间
            let totalTime = processingStats.averageProcessingTime * Double(processingStats.totalProcessed - 1)
            processingStats.averageProcessingTime = (totalTime + processingTime * 1000) / Double(processingStats.totalProcessed)
        } else {
            processingStats.errorCount += 1
        }
    }
    
    /// 更新批处理统计
    /// - Parameters:
    ///   - batchSize: 批大小
    ///   - success: 是否成功
    ///   - processingTime: 处理时间
    private func updateBatchProcessingStats(batchSize: Int, success: Bool, processingTime: TimeInterval) {
        processingStats.batchCount += 1
        
        let totalBatchSize = processingStats.averageBatchSize * Double(processingStats.batchCount - 1)
        processingStats.averageBatchSize = (totalBatchSize + Double(batchSize)) / Double(processingStats.batchCount)
        
        if success {
            processingStats.batchSuccessCount += 1
        }
        
        processingStats.batchSuccessRate = Double(processingStats.batchSuccessCount) / Double(processingStats.batchCount)
    }
}

// MARK: - Supporting Types

/// 处理统计内部数据结构
private struct ProcessingStats {
    var totalProcessed: Int = 0
    var averageProcessingTime: Double = 0.0
    var errorCount: Int = 0
    var batchCount: Int = 0
    var batchSuccessCount: Int = 0
    var averageBatchSize: Double = 0.0
    var batchSuccessRate: Double = 0.0
}

/// OSLog集成错误类型
public enum OSLogIntegrationError: Error, LocalizedError {
    case loggingFailed(Error)
    case batchProcessingFailed(Error)
    case configurationError(String)
    case categoryCreationFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .loggingFailed(let error):
            return "OSLog发送失败: \(error.localizedDescription)"
        case .batchProcessingFailed(let error):
            return "OSLog批处理失败: \(error.localizedDescription)"
        case .configurationError(let message):
            return "OSLog配置错误: \(message)"
        case .categoryCreationFailed(let categoryName):
            return "OSLog分类创建失败: \(categoryName)"
        }
    }
}
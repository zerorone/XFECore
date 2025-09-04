//
//  OSLogPerformanceOptimizer.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// OSLog性能优化器，负责优化日志处理性能和内存使用
/// 
/// 设计目标：
/// - 单一职责原则：专门负责性能优化相关功能
/// - 开闭原则：通过策略模式支持不同优化策略
/// - 里氏替换原则：完全实现OSLogPerformanceOptimizerProtocol
/// - 接口隔离原则：只包含性能优化相关方法
/// - 依赖倒置原则：依赖抽象的优化策略而非具体实现
/// 
/// 优化策略：
/// - 消息截断和压缩
/// - 重复消息去重和合并
/// - 批量处理优化
/// - 内存池管理
/// - 自适应性能调节
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public actor OSLogPerformanceOptimizer: @preconcurrency OSLogPerformanceOptimizerProtocol {
    
    // MARK: - Configuration Properties
    
    /// 性能优化级别
    public let performanceLevel: PerformanceLevel
    
    /// 最大消息长度（防止过长消息影响性能）
    private let maxMessageLength: Int
    
    /// 重复消息检测窗口大小
    private let duplicateDetectionWindowSize: Int
    
    /// 内存压力阈值（字节）
    private let memoryPressureThreshold: Int
    
    // MARK: - Internal State
    
    /// 性能统计数据
    private var metrics: OSLogPerformanceMetrics
    
    /// 最近处理的消息哈希（用于重复检测）
    private var recentMessageHashes: CircularBuffer<Int>
    
    /// 重复消息计数器 [消息哈希: (计数, 首次时间, 最后时间)]
    private var duplicateCounter: [Int: (count: Int, firstTime: Date, lastTime: Date)] = [:]
    
    /// 性能监控计时器
    private var performanceTimer: Task<Void, Never>?
    
    /// 自适应性能调节标志
    private var isAdaptiveMode: Bool = true
    
    /// 当前内存压力级别
    private var memoryPressureLevel: OSLogMemoryPressureLevel = .normal
    
    // MARK: - Optimization Strategies
    
    /// 消息优化策略
    private let messageOptimizationStrategy: MessageOptimizationStrategy
    
    /// 批处理优化策略
    private let batchOptimizationStrategy: BatchOptimizationStrategy
    
    /// 内存优化策略
    private let memoryOptimizationStrategy: MemoryOptimizationStrategy
    
    // MARK: - Initialization
    
    /// 初始化性能优化器
    /// - Parameters:
    ///   - level: 性能优化级别
    ///   - customStrategies: 自定义优化策略
    public init(
        level: PerformanceLevel = .balanced,
        customStrategies: OptimizationStrategies? = nil
    ) {
        self.performanceLevel = level
        
        // 根据性能级别设置参数
        switch level {
        case .highPerformance:
            self.maxMessageLength = 200
            self.duplicateDetectionWindowSize = 100
            self.memoryPressureThreshold = 1024 * 1024 // 1MB
            
        case .balanced:
            self.maxMessageLength = 500
            self.duplicateDetectionWindowSize = 500
            self.memoryPressureThreshold = 5 * 1024 * 1024 // 5MB
            
        case .fullFeature:
            self.maxMessageLength = 2000
            self.duplicateDetectionWindowSize = 1000
            self.memoryPressureThreshold = 10 * 1024 * 1024 // 10MB
            
        case .debug:
            self.maxMessageLength = -1 // 不限制
            self.duplicateDetectionWindowSize = 2000
            self.memoryPressureThreshold = 50 * 1024 * 1024 // 50MB
        }
        
        // 初始化缓冲区
        self.recentMessageHashes = CircularBuffer<Int>(capacity: duplicateDetectionWindowSize)
        
        // 初始化统计数据
        self.metrics = OSLogPerformanceMetrics()
        
        // 初始化优化策略
        if let strategies = customStrategies {
            self.messageOptimizationStrategy = strategies.messageStrategy
            self.batchOptimizationStrategy = strategies.batchStrategy
            self.memoryOptimizationStrategy = strategies.memoryStrategy
        } else {
            // 使用默认策略
            self.messageOptimizationStrategy = DefaultMessageOptimizationStrategy(level: level)
            self.batchOptimizationStrategy = DefaultBatchOptimizationStrategy(level: level)
            self.memoryOptimizationStrategy = DefaultMemoryOptimizationStrategy(level: level)
        }
        
        // 启动性能监控
        startPerformanceMonitoring()
    }
    
    // MARK: - Core Optimization Methods
    
    /// 优化单个日志条目
    /// - Parameter entry: 原始日志条目
    /// - Returns: 优化后的日志条目
    public func optimizeEntry(_ entry: LogEntry) -> LogEntry {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 应用消息优化策略
        var optimizedEntry = messageOptimizationStrategy.optimize(entry)
        
        // 重复消息检测和处理
        optimizedEntry = handleDuplicateMessage(optimizedEntry)
        
        // 根据内存压力级别进行额外优化
        if memoryPressureLevel != .normal {
            optimizedEntry = applyMemoryPressureOptimizations(optimizedEntry)
        }
        
        // 更新性能统计
        let processingTime = CFAbsoluteTimeGetCurrent() - startTime
        updateOptimizationMetrics(processingTime: processingTime, entryCount: 1)
        
        return optimizedEntry
    }
    
    /// 批量优化日志条目
    /// - Parameter entries: 原始日志条目数组
    /// - Returns: 优化后的日志条目数组
    public func optimizeBatch(_ entries: [LogEntry]) -> [LogEntry] {
        guard !entries.isEmpty else { return entries }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 应用批处理优化策略
        var optimizedEntries = batchOptimizationStrategy.optimize(entries)
        
        // 逐个应用消息优化
        optimizedEntries = optimizedEntries.map { messageOptimizationStrategy.optimize($0) }
        
        // 批量重复检测（比逐个检测更高效）
        optimizedEntries = batchHandleDuplicateMessages(optimizedEntries)
        
        // 根据内存压力进行批量优化
        if memoryPressureLevel != .normal {
            optimizedEntries = optimizedEntries.map { applyMemoryPressureOptimizations($0) }
        }
        
        // 更新性能统计
        let processingTime = CFAbsoluteTimeGetCurrent() - startTime
        updateOptimizationMetrics(processingTime: processingTime, entryCount: entries.count)
        
        return optimizedEntries
    }
    
    /// 获取性能统计信息
    /// - Returns: 当前性能统计
    public func getMetrics() -> OSLogPerformanceMetrics {
        return metrics
    }
    
    /// 重置性能统计
    public func resetMetrics() {
        metrics = OSLogPerformanceMetrics()
        duplicateCounter.removeAll()
        recentMessageHashes.clear()
    }
    
    // MARK: - Private Optimization Methods
    
    /// 处理重复消息
    /// - Parameter entry: 日志条目
    /// - Returns: 处理后的日志条目（可能被标记或合并）
    private func handleDuplicateMessage(_ entry: LogEntry) -> LogEntry {
        let messageHash = entry.message.hashValue
        
        // 检查是否为重复消息
        if let duplicateInfo = duplicateCounter[messageHash] {
            // 更新重复计数
            duplicateCounter[messageHash] = (
                count: duplicateInfo.count + 1,
                firstTime: duplicateInfo.firstTime,
                lastTime: Date()
            )
            
            // 根据性能级别决定如何处理重复消息
            switch performanceLevel {
            case .highPerformance:
                // 高性能模式：直接丢弃重复消息（但每隔100次记录一次）
                if duplicateInfo.count % 100 == 0 {
                    return createDuplicateSummaryEntry(entry: entry, count: duplicateInfo.count + 1)
                } else {
                    return entry // 实际实现中可能返回空或特殊标记
                }
                
            case .balanced:
                // 平衡模式：每隔10次记录一次重复消息摘要
                if duplicateInfo.count % 10 == 0 {
                    return createDuplicateSummaryEntry(entry: entry, count: duplicateInfo.count + 1)
                } else {
                    return entry
                }
                
            case .fullFeature, .debug:
                // 完整功能模式：保留所有消息，但添加重复标记
                return addDuplicateMarker(entry: entry, count: duplicateInfo.count + 1)
            }
        } else {
            // 首次出现的消息
            duplicateCounter[messageHash] = (count: 1, firstTime: Date(), lastTime: Date())
            recentMessageHashes.append(messageHash)
            return entry
        }
    }
    
    /// 批量处理重复消息（更高效）
    /// - Parameter entries: 日志条目数组
    /// - Returns: 处理后的日志条目数组
    private func batchHandleDuplicateMessages(_ entries: [LogEntry]) -> [LogEntry] {
        var result: [LogEntry] = []
        var batchDuplicateCounts: [Int: Int] = [:]
        
        // 第一次遍历：统计当前批次中的重复
        for entry in entries {
            let messageHash = entry.message.hashValue
            batchDuplicateCounts[messageHash] = (batchDuplicateCounts[messageHash] ?? 0) + 1
        }
        
        // 第二次遍历：应用重复处理逻辑
        var processedHashes: Set<Int> = []
        
        for entry in entries {
            let messageHash = entry.message.hashValue
            
            // 避免在同一批次中重复处理相同的哈希
            if processedHashes.contains(messageHash) {
                continue
            }
            
            let batchCount = batchDuplicateCounts[messageHash] ?? 1
            let globalCount = (duplicateCounter[messageHash]?.count ?? 0) + batchCount
            
            if batchCount > 1 {
                // 批次内有重复，创建摘要条目
                let summaryEntry = createBatchDuplicateSummaryEntry(
                    entry: entry,
                    batchCount: batchCount,
                    globalCount: globalCount
                )
                result.append(summaryEntry)
                processedHashes.insert(messageHash)
            } else {
                // 无重复，正常处理
                result.append(entry)
            }
            
            // 更新全局重复计数
            duplicateCounter[messageHash] = (
                count: globalCount,
                firstTime: duplicateCounter[messageHash]?.firstTime ?? Date(),
                lastTime: Date()
            )
        }
        
        return result
    }
    
    /// 创建重复消息摘要条目
    /// - Parameters:
    ///   - entry: 原始日志条目
    ///   - count: 重复次数
    /// - Returns: 摘要日志条目
    private func createDuplicateSummaryEntry(entry: LogEntry, count: Int) -> LogEntry {
        let summaryMessage = "[\(count)x重复] \(entry.message)"
        
        return LogEntry.copy(from: entry) { builder in
            builder.message = summaryMessage
            builder.timestamp = Date()
        }
    }
    
    /// 创建批次重复消息摘要条目
    /// - Parameters:
    ///   - entry: 原始日志条目
    ///   - batchCount: 批次内重复次数
    ///   - globalCount: 全局重复次数
    /// - Returns: 摘要日志条目
    private func createBatchDuplicateSummaryEntry(entry: LogEntry, batchCount: Int, globalCount: Int) -> LogEntry {
        let summaryMessage = "[\(batchCount)x批次重复, 总计\(globalCount)x] \(entry.message)"
        
        return LogEntry.copy(from: entry) { builder in
            builder.message = summaryMessage
            builder.timestamp = Date()
        }
    }
    
    /// 为日志条目添加重复标记
    /// - Parameters:
    ///   - entry: 原始日志条目
    ///   - count: 重复次数
    /// - Returns: 标记后的日志条目
    private func addDuplicateMarker(entry: LogEntry, count: Int) -> LogEntry {
        let markedMessage = "[\(count)] \(entry.message)"
        
        return LogEntry.copy(from: entry) { builder in
            builder.message = markedMessage
        }
    }
    
    /// 根据内存压力应用优化
    /// - Parameter entry: 日志条目
    /// - Returns: 优化后的日志条目
    private func applyMemoryPressureOptimizations(_ entry: LogEntry) -> LogEntry {
        switch memoryPressureLevel {
        case .normal:
            return entry
            
        case .moderate:
            // 中等内存压力：截断过长消息，移除部分元数据
            return memoryOptimizationStrategy.applyModerateOptimization(entry)
            
        case .high:
            // 高内存压力：激进优化，大幅减少内存使用
            return memoryOptimizationStrategy.applyHighOptimization(entry)
            
        case .critical:
            // 临界内存压力：最小化内存使用
            return memoryOptimizationStrategy.applyCriticalOptimization(entry)
        }
    }
    
    /// 更新优化性能统计
    /// - Parameters:
    ///   - processingTime: 处理时间
    ///   - entryCount: 处理的条目数量
    private func updateOptimizationMetrics(processingTime: TimeInterval, entryCount: Int) {
        let newTotalProcessed = metrics.totalProcessed + entryCount
        let totalTime = metrics.averageProcessingTime * Double(metrics.totalProcessed)
        let newAverageTime = (totalTime + processingTime * 1000) / Double(newTotalProcessed)
        
        metrics = OSLogPerformanceMetrics(
            totalProcessed: newTotalProcessed,
            averageProcessingTime: newAverageTime,
            batchStats: metrics.batchStats,
            categoryCacheHitRate: metrics.categoryCacheHitRate,
            memoryUsage: metrics.memoryUsage,
            errorCount: metrics.errorCount,
            lastUpdated: Date()
        )
    }
    
    /// 启动性能监控
    private func startPerformanceMonitoring() {
        performanceTimer = Task { [weak self] in
            while !Task.isCancelled {
                // 每30秒检查一次性能状态
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                
                if Task.isCancelled { break }
                
                await self?.checkPerformanceAndAdapt()
            }
        }
    }
    
    /// 检查性能并自适应调节
    private func checkPerformanceAndAdapt() async {
        guard isAdaptiveMode else { return }
        
        // 检查内存使用情况
        let currentMemoryUsage = getCurrentMemoryUsage()
        let newMemoryPressureLevel = determineMemoryPressureLevel(currentMemoryUsage)
        
        if newMemoryPressureLevel != memoryPressureLevel {
            memoryPressureLevel = newMemoryPressureLevel
            
            // 根据内存压力调整优化策略
            await adaptToMemoryPressure(newMemoryPressureLevel)
        }
        
        // 清理过期的重复消息记录
        cleanupExpiredDuplicateRecords()
    }
    
    /// 获取当前内存使用量
    /// - Returns: 内存使用量（字节）
    private func getCurrentMemoryUsage() -> Int {
        // 估算当前优化器使用的内存
        let duplicateCounterMemory = duplicateCounter.count * (MemoryLayout<Int>.size + MemoryLayout<(Int, Date, Date)>.size)
        let recentHashesMemory = recentMessageHashes.capacity * MemoryLayout<Int>.size
        
        return duplicateCounterMemory + recentHashesMemory
    }
    
    /// 确定内存压力级别
    /// - Parameter currentUsage: 当前内存使用量
    /// - Returns: 内存压力级别
    private func determineMemoryPressureLevel(_ currentUsage: Int) -> OSLogMemoryPressureLevel {
        let threshold = memoryPressureThreshold
        
        if currentUsage < threshold / 2 {
            return .normal
        } else if currentUsage < threshold {
            return .moderate
        } else if currentUsage < threshold * 2 {
            return .high
        } else {
            return .critical
        }
    }
    
    /// 适应内存压力变化
    /// - Parameter pressureLevel: 新的内存压力级别
    private func adaptToMemoryPressure(_ pressureLevel: OSLogMemoryPressureLevel) async {
        switch pressureLevel {
        case .normal:
            // 恢复正常模式
            break
            
        case .moderate:
            // 中等压力：减少缓存大小
            if recentMessageHashes.capacity > 100 {
                recentMessageHashes.resize(to: max(100, recentMessageHashes.capacity / 2))
            }
            
        case .high:
            // 高压力：大幅减少缓存并清理记录
            recentMessageHashes.resize(to: 50)
            cleanupDuplicateRecords(keepOnlyRecent: 100)
            
        case .critical:
            // 临界压力：最小化内存使用
            recentMessageHashes.resize(to: 20)
            cleanupDuplicateRecords(keepOnlyRecent: 20)
        }
    }
    
    /// 清理过期的重复消息记录
    private func cleanupExpiredDuplicateRecords() {
        let now = Date()
        let expiration: TimeInterval = 3600 // 1小时
        
        duplicateCounter = duplicateCounter.filter { (_, value) in
            now.timeIntervalSince(value.lastTime) < expiration
        }
    }
    
    /// 清理重复消息记录，保留指定数量的最近记录
    /// - Parameter keepCount: 保留的记录数量
    private func cleanupDuplicateRecords(keepOnlyRecent keepCount: Int) {
        guard duplicateCounter.count > keepCount else { return }
        
        // 按最后访问时间排序，保留最新的记录
        let sortedRecords = duplicateCounter.sorted { $0.value.lastTime > $1.value.lastTime }
        let recordsToKeep = sortedRecords.prefix(keepCount)
        
        duplicateCounter.removeAll()
        for (hash, info) in recordsToKeep {
            duplicateCounter[hash] = info
        }
    }
}

// MARK: - Supporting Types


/// 优化策略配置
public struct OptimizationStrategies {
    let messageStrategy: MessageOptimizationStrategy
    let batchStrategy: BatchOptimizationStrategy
    let memoryStrategy: MemoryOptimizationStrategy
}

// MARK: - Optimization Strategy Protocols

/// 消息优化策略协议
public protocol MessageOptimizationStrategy {
    func optimize(_ entry: LogEntry) -> LogEntry
}

/// 批处理优化策略协议
public protocol BatchOptimizationStrategy {
    func optimize(_ entries: [LogEntry]) -> [LogEntry]
}

/// 内存优化策略协议
public protocol MemoryOptimizationStrategy {
    func applyModerateOptimization(_ entry: LogEntry) -> LogEntry
    func applyHighOptimization(_ entry: LogEntry) -> LogEntry
    func applyCriticalOptimization(_ entry: LogEntry) -> LogEntry
}

// MARK: - Default Strategy Implementations

/// 默认消息优化策略
private struct DefaultMessageOptimizationStrategy: MessageOptimizationStrategy {
    let level: PerformanceLevel
    
    func optimize(_ entry: LogEntry) -> LogEntry {
        switch level {
        case .highPerformance:
            return truncateMessage(entry, maxLength: 200)
        case .balanced:
            return truncateMessage(entry, maxLength: 500)
        case .fullFeature, .debug:
            return entry // 不进行消息优化
        }
    }
    
    private func truncateMessage(_ entry: LogEntry, maxLength: Int) -> LogEntry {
        guard entry.message.count > maxLength else { return entry }
        
        let truncated = String(entry.message.prefix(maxLength - 3)) + "..."
        return LogEntry.copy(from: entry) { builder in
            builder.message = truncated
        }
    }
}

/// 默认批处理优化策略
private struct DefaultBatchOptimizationStrategy: BatchOptimizationStrategy {
    let level: PerformanceLevel
    
    func optimize(_ entries: [LogEntry]) -> [LogEntry] {
        switch level {
        case .highPerformance:
            // 高性能模式：移除相邻的相同级别的日志（保留第一个和最后一个）
            return removeAdjacentSimilarEntries(entries)
            
        case .balanced:
            // 平衡模式：合并短时间内的相似错误日志
            return mergeSimilarErrorEntries(entries)
            
        case .fullFeature, .debug:
            return entries // 不进行批处理优化
        }
    }
    
    private func removeAdjacentSimilarEntries(_ entries: [LogEntry]) -> [LogEntry] {
        guard entries.count > 2 else { return entries }
        
        var result: [LogEntry] = []
        var i = 0
        
        while i < entries.count {
            let current = entries[i]
            var j = i + 1
            var similarCount = 0
            
            // 查找连续的相似条目
            while j < entries.count && areSimilar(current, entries[j]) {
                similarCount += 1
                j += 1
            }
            
            if similarCount > 0 {
                // 添加第一个和最后一个，中间添加摘要
                result.append(current)
                if similarCount > 1 {
                    let summaryEntry = createSimilarEntriesSummary(current, count: similarCount)
                    result.append(summaryEntry)
                }
                result.append(entries[j - 1])
                i = j
            } else {
                result.append(current)
                i += 1
            }
        }
        
        return result
    }
    
    private func mergeSimilarErrorEntries(_ entries: [LogEntry]) -> [LogEntry] {
        // 实现相似错误日志合并逻辑
        return entries // 简化实现
    }
    
    private func areSimilar(_ entry1: LogEntry, _ entry2: LogEntry) -> Bool {
        return entry1.level == entry2.level &&
               entry1.file == entry2.file &&
               entry1.function == entry2.function
    }
    
    private func createSimilarEntriesSummary(_ template: LogEntry, count: Int) -> LogEntry {
        let summaryMessage = "... (\(count)条相似日志) ..."
        return LogEntry.copy(from: template) { builder in
            builder.message = summaryMessage
            builder.timestamp = Date()
        }
    }
}

/// 默认内存优化策略
private struct DefaultMemoryOptimizationStrategy: MemoryOptimizationStrategy {
    let level: PerformanceLevel
    
    func applyModerateOptimization(_ entry: LogEntry) -> LogEntry {
        // 中等优化：移除设备信息，截断长消息
        return LogEntry.copy(from: entry) { builder in
            builder.deviceInfo = nil
            if builder.message.count > 300 {
                builder.message = String(builder.message.prefix(297)) + "..."
            }
        }
    }
    
    func applyHighOptimization(_ entry: LogEntry) -> LogEntry {
        // 高度优化：移除所有可选信息，严格限制消息长度
        return LogEntry.copy(from: entry) { builder in
            builder.deviceInfo = nil
            builder.context = nil
            builder.appVersion = nil
            if builder.message.count > 150 {
                builder.message = String(builder.message.prefix(147)) + "..."
            }
        }
    }
    
    func applyCriticalOptimization(_ entry: LogEntry) -> LogEntry {
        // 临界优化：只保留最基本信息
        return LogEntry.copy(from: entry) { builder in
            builder.deviceInfo = nil
            builder.context = nil
            builder.appVersion = nil
            if builder.message.count > 50 {
                builder.message = String(builder.message.prefix(47)) + "..."
            }
            // 简化函数名
            if builder.function.contains("(") {
                builder.function = builder.function.components(separatedBy: "(").first ?? builder.function
            }
        }
    }
}

// MARK: - Circular Buffer Implementation

/// 循环缓冲区实现，用于存储最近的消息哈希
private class CircularBuffer<T> {
    private var buffer: [T?]
    private var head: Int = 0
    private var size: Int = 0
    private(set) var capacity: Int
    
    init(capacity: Int) {
        self.capacity = max(1, capacity)
        self.buffer = Array(repeating: nil, count: self.capacity)
    }
    
    func append(_ element: T) {
        buffer[head] = element
        head = (head + 1) % capacity
        if size < capacity {
            size += 1
        }
    }
    
    func clear() {
        buffer = Array(repeating: nil, count: capacity)
        head = 0
        size = 0
    }
    
    func resize(to newCapacity: Int) {
        let actualNewCapacity = max(1, newCapacity)
        guard actualNewCapacity != capacity else { return }
        
        // 创建新缓冲区
        var newBuffer: [T?] = Array(repeating: nil, count: actualNewCapacity)
        
        // 复制现有数据（保留最新的数据）
        let itemsToCopy = min(size, actualNewCapacity)
        for i in 0..<itemsToCopy {
            let sourceIndex = (head - itemsToCopy + i + capacity) % capacity
            newBuffer[i] = buffer[sourceIndex]
        }
        
        // 更新状态
        self.buffer = newBuffer
        self.capacity = actualNewCapacity
        self.head = itemsToCopy % actualNewCapacity
        self.size = min(size, actualNewCapacity)
    }
}
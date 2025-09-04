//
//  LogStreamManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import Combine

/// 实时日志数据流管理器，负责连接存储层和UI层的数据流
/// 
/// 遵循单一职责原则：专门负责日志数据的实时流式分发
/// 使用Combine Publisher模式提供响应式数据接口
/// 实现背压控制，确保UI性能不受大量日志冲击
/// 支持多订阅者模式，为不同UI组件提供数据流
@available(iOS 15.0, macOS 12.0, *)
@MainActor
public final class LogStreamManager: ObservableObject {
    
    // MARK: - Public Properties
    
    /// 实时日志条目流（新增日志推送）
    public var newEntriesPublisher: AnyPublisher<[LogEntry], Never> {
        newEntriesSubject
            .buffer(size: bufferSize, prefetch: .keepFull, whenFull: .dropOldest)
            .throttle(for: .milliseconds(16), scheduler: RunLoop.main, latest: true) // 确保60fps
            .eraseToAnyPublisher()
    }
    
    /// 查询结果数据流（搜索和过滤结果）
    public var queryResultsPublisher: AnyPublisher<[LogEntry], Never> {
        queryResultsSubject
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main) // 防抖动，减少频繁查询
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
    
    /// 统计信息数据流（计数、级别分布等）
    public var statisticsPublisher: AnyPublisher<LogStatistics, Never> {
        statisticsSubject
            .throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
            .eraseToAnyPublisher()
    }
    
    /// 当前查询结果（同步访问）
    public var currentQueryResults: [LogEntry] {
        queryResultsSubject.value
    }
    
    /// 当前统计信息（同步访问）
    public var currentStatistics: LogStatistics {
        statisticsSubject.value
    }
    
    // MARK: - Private Properties
    
    /// 存储协议依赖（依赖倒置原则）
    private let storage: StorageProtocol
    
    /// 新增日志条目发布器
    private let newEntriesSubject = PassthroughSubject<[LogEntry], Never>()
    
    /// 查询结果发布器
    private let queryResultsSubject = CurrentValueSubject<[LogEntry], Never>([])
    
    /// 统计信息发布器
    private let statisticsSubject = CurrentValueSubject<LogStatistics, Never>(LogStatistics())
    
    /// 订阅管理器
    private var cancellables = Set<AnyCancellable>()
    
    /// 缓冲区大小（背压控制）
    private let bufferSize: Int
    
    /// 查询缓存管理器
    private var queryCache = LogQueryCache()
    
    /// 当前活跃查询条件
    private var currentQuery = LogQuery()
    
    /// 数据更新标记（避免重复查询）
    private var isUpdating = false
    
    /// 性能监控器引用
    private weak var performanceMonitor: PerformanceMonitor?
    
    // MARK: - Initialization
    
    /// 初始化日志流管理器
    /// - Parameters:
    ///   - storage: 存储协议实现（依赖注入）
    ///   - bufferSize: 缓冲区大小，默认1000条
    public init(storage: StorageProtocol, bufferSize: Int = 1000) {
        self.storage = storage
        self.bufferSize = bufferSize
        
        setupPerformanceMonitoring()
        setupStatisticsUpdates()
    }
    
    // MARK: - Public Methods
    
    /// 开始实时数据流
    /// - Throws: 启动失败时抛出错误
    public func startStreaming() async throws {
        // 初始化统计信息
        await updateStatistics()
        
        // 执行初始查询
        await performQuery(currentQuery)
        
        // 启动性能监控
        await performanceMonitor?.start()
    }
    
    /// 停止实时数据流
    public func stopStreaming() async {
        cancellables.removeAll()
        await performanceMonitor?.stop()
    }
    
    /// 推送新增日志条目（由存储层调用）
    /// - Parameter entries: 新增的日志条目数组
    /// - Note: 此方法专为SQLiteStorageActor调用设计
    public func publishNewEntries(_ entries: [LogEntry]) {
        guard !entries.isEmpty else { return }
        
        // 发布到实时流
        newEntriesSubject.send(entries)
        
        // 如果新条目匹配当前查询条件，更新查询结果
        Task {
            await updateQueryResultsIfNeeded(newEntries: entries)
            await updateStatistics()
        }
    }
    
    /// 执行查询并更新结果流
    /// - Parameter query: 查询条件
    public func performQuery(_ query: LogQuery) async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            // 检查缓存
            if let cachedResults = queryCache.getResults(for: query) {
                queryResultsSubject.send(cachedResults)
                currentQuery = query
                return
            }
            
            // 执行存储查询
            let results = try await storage.query(query)
            
            // 缓存结果
            queryCache.setResults(results, for: query)
            
            // 更新当前查询和结果
            currentQuery = query
            queryResultsSubject.send(results)
            
            // 记录性能指标
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor?.recordQueryTime(duration, resultCount: results.count)
            
        } catch {
            // 错误处理：发送空结果，记录错误
            queryResultsSubject.send([])
            print("查询执行失败: \(error.localizedDescription)")
        }
    }
    
    /// 清除缓存
    public func clearCache() {
        queryCache.clearAll()
    }
    
    /// 获取内存使用情况
    /// - Returns: 内存使用统计
    public func getMemoryUsage() -> MemoryUsage {
        return MemoryUsage(
            currentResultsCount: currentQueryResults.count,
            cacheSize: queryCache.totalCachedEntries,
            estimatedMemoryMB: estimateMemoryUsage()
        )
    }
    
    // MARK: - Private Methods
    
    /// 设置性能监控
    private func setupPerformanceMonitoring() {
        // 这里可以从SQLiteStorageActor获取PerformanceMonitor实例
        // 暂时留空，实际项目中需要注入
    }
    
    /// 设置统计信息定期更新
    private func setupStatisticsUpdates() {
        // 每30秒更新一次统计信息
        Timer.publish(every: 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task {
                    await self?.updateStatistics()
                }
            }
            .store(in: &cancellables)
    }
    
    /// 更新统计信息
    private func updateStatistics() async {
        do {
            let storageStats = try await storage.getStatistics()
            let logStats = LogStatistics(from: storageStats)
            statisticsSubject.send(logStats)
        } catch {
            print("统计信息更新失败: \(error.localizedDescription)")
        }
    }
    
    /// 根据新条目更新查询结果（如果需要）
    private func updateQueryResultsIfNeeded(newEntries: [LogEntry]) async {
        // 检查新条目是否匹配当前查询条件
        let matchingEntries = newEntries.filter { entry in
            matchesQuery(entry, query: currentQuery)
        }
        
        if !matchingEntries.isEmpty {
            // 将匹配的新条目添加到当前结果中
            let updatedResults = mergeNewEntries(matchingEntries, into: currentQueryResults)
            queryResultsSubject.send(updatedResults)
            
            // 更新缓存
            queryCache.setResults(updatedResults, for: currentQuery)
        }
    }
    
    /// 检查日志条目是否匹配查询条件
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - query: 查询条件
    /// - Returns: 是否匹配
    private func matchesQuery(_ entry: LogEntry, query: LogQuery) -> Bool {
        // 级别过滤
        if let levels = query.levels, !levels.contains(entry.level) {
            return false
        }
        
        // 时间范围过滤
        if let timeRange = query.timeRange, !timeRange.contains(entry.timestamp) {
            return false
        }
        
        // 消息内容搜索
        if let keyword = query.messageContains, !entry.message.localizedCaseInsensitiveContains(keyword) {
            return false
        }
        
        // 文件路径过滤
        if let filePaths = query.filePaths, !filePaths.contains(entry.file) {
            return false
        }
        
        // 函数名过滤
        if let functions = query.functions, !functions.contains(entry.function) {
            return false
        }
        
        // 线程ID过滤
        if let threadIds = query.threadIds, !threadIds.contains(entry.threadId) {
            return false
        }
        
        return true
    }
    
    /// 将新条目合并到现有结果中
    /// - Parameters:
    ///   - newEntries: 新条目
    ///   - existingResults: 现有结果
    /// - Returns: 合并后的结果
    private func mergeNewEntries(_ newEntries: [LogEntry], into existingResults: [LogEntry]) -> [LogEntry] {
        var merged = existingResults
        
        for entry in newEntries {
            // 避免重复添加
            if !merged.contains(where: { $0.id == entry.id }) {
                merged.append(entry)
            }
        }
        
        // 根据当前查询的排序条件重新排序
        if let sortField = currentQuery.sortBy, let sortOrder = currentQuery.sortOrder {
            merged.sort { lhs, rhs in
                let ascending = sortOrder == .ascending
                
                switch sortField {
                case .timestamp:
                    return ascending ? lhs.timestamp < rhs.timestamp : lhs.timestamp > rhs.timestamp
                case .level:
                    return ascending ? lhs.level.rawValue < rhs.level.rawValue : lhs.level.rawValue > rhs.level.rawValue
                case .file:
                    return ascending ? lhs.file < rhs.file : lhs.file > rhs.file
                case .function:
                    return ascending ? lhs.function < rhs.function : lhs.function > rhs.function
                case .line:
                    return ascending ? lhs.line < rhs.line : lhs.line > rhs.line
                case .threadId:
                    return ascending ? lhs.threadId < rhs.threadId : lhs.threadId > rhs.threadId
                }
            }
        }
        
        // 应用限制
        if let limit = currentQuery.limit {
            return Array(merged.prefix(limit))
        }
        
        return merged
    }
    
    /// 估算内存使用量（MB）
    private func estimateMemoryUsage() -> Double {
        let currentResults = currentQueryResults.count
        let cachedEntries = queryCache.totalCachedEntries
        
        // 估算每个LogEntry占用约2KB（包括所有字符串和元数据）
        let estimatedBytes = (currentResults + cachedEntries) * 2 * 1024
        return Double(estimatedBytes) / (1024 * 1024) // 转换为MB
    }
}

// MARK: - Supporting Types

/// 日志统计信息（简化版，适用于UI展示）
public struct LogStatistics: Equatable {
    public let totalCount: Int
    public let todayCount: Int
    public let errorCount: Int
    public let warningCount: Int
    public let averageQueryTime: Double
    public let lastUpdate: Date
    
    public init(totalCount: Int = 0, todayCount: Int = 0, errorCount: Int = 0, warningCount: Int = 0, averageQueryTime: Double = 0, lastUpdate: Date = Date()) {
        self.totalCount = totalCount
        self.todayCount = todayCount
        self.errorCount = errorCount
        self.warningCount = warningCount
        self.averageQueryTime = averageQueryTime
        self.lastUpdate = lastUpdate
    }
    
    /// 从存储统计信息创建
    public init(from storageStats: StorageStatistics) {
        self.totalCount = storageStats.totalEntries
        self.todayCount = storageStats.todayCount
        self.errorCount = storageStats.levelCounts[.error] ?? 0
        self.warningCount = storageStats.levelCounts[.warning] ?? 0
        self.averageQueryTime = storageStats.averageQueryTime
        self.lastUpdate = Date()
    }
}

/// 内存使用统计
public struct MemoryUsage {
    public let currentResultsCount: Int
    public let cacheSize: Int
    public let estimatedMemoryMB: Double
    
    public var isHealthy: Bool {
        estimatedMemoryMB < 50.0 // 内存使用低于50MB为健康状态
    }
}

/// 查询缓存管理器
private class LogQueryCache {
    
    /// 缓存条目结构
    private struct CacheEntry {
        let results: [LogEntry]
        let timestamp: Date
        let hitCount: Int
        
        var isExpired: Bool {
            Date().timeIntervalSince(timestamp) > 300 // 5分钟过期
        }
    }
    
    /// 缓存字典（使用查询的哈希值作为键）
    private var cache: [String: CacheEntry] = [:]
    
    /// 最大缓存条目数
    private let maxCacheSize = 10
    
    /// 获取缓存结果
    /// - Parameter query: 查询条件
    /// - Returns: 缓存的结果，如果不存在或过期则返回nil
    func getResults(for query: LogQuery) -> [LogEntry]? {
        let key = cacheKey(for: query)
        
        guard let entry = cache[key], !entry.isExpired else {
            // 清除过期条目
            if let entry = cache[key], entry.isExpired {
                cache.removeValue(forKey: key)
            }
            return nil
        }
        
        // 更新访问计数
        cache[key] = CacheEntry(results: entry.results, timestamp: entry.timestamp, hitCount: entry.hitCount + 1)
        
        return entry.results
    }
    
    /// 设置缓存结果
    /// - Parameters:
    ///   - results: 查询结果
    ///   - query: 查询条件
    func setResults(_ results: [LogEntry], for query: LogQuery) {
        let key = cacheKey(for: query)
        let entry = CacheEntry(results: results, timestamp: Date(), hitCount: 0)
        
        cache[key] = entry
        
        // 如果缓存超过限制，清除最少使用的条目
        if cache.count > maxCacheSize {
            evictLeastUsed()
        }
    }
    
    /// 清除所有缓存
    func clearAll() {
        cache.removeAll()
    }
    
    /// 总缓存条目数
    var totalCachedEntries: Int {
        cache.values.reduce(0) { $0 + $1.results.count }
    }
    
    /// 生成查询缓存键
    /// - Parameter query: 查询条件
    /// - Returns: 缓存键
    private func cacheKey(for query: LogQuery) -> String {
        var components: [String] = []
        
        if let timeRange = query.timeRange {
            components.append("time:\(timeRange.start.timeIntervalSince1970)-\(timeRange.end.timeIntervalSince1970)")
        }
        
        if let levels = query.levels {
            let levelStrings = levels.sorted { $0.rawValue < $1.rawValue }.map { "\($0.rawValue)" }
            components.append("levels:\(levelStrings.joined(separator:","))")
        }
        
        if let messageContains = query.messageContains {
            components.append("message:\(messageContains)")
        }
        
        if let sortBy = query.sortBy {
            components.append("sort:\(sortBy.rawValue)-\(query.sortOrder?.rawValue ?? "desc")")
        }
        
        if let limit = query.limit {
            components.append("limit:\(limit)")
        }
        
        if let offset = query.offset {
            components.append("offset:\(offset)")
        }
        
        return components.joined(separator: "|")
    }
    
    /// 淘汰最少使用的缓存条目
    private func evictLeastUsed() {
        guard let keyToRemove = cache.min(by: { $0.value.hitCount < $1.value.hitCount })?.key else {
            return
        }
        cache.removeValue(forKey: keyToRemove)
    }
}
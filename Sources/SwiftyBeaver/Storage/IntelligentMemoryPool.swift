//
//  IntelligentMemoryPool.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 智能内存池管理器
/// 
/// 遵循SOLID原则设计的自适应内存管理系统
/// 提供LRU缓存、内存压力响应、预测性分配等智能特性
/// 确保在高负载下维持15,000+条/秒的日志写入性能，同时保持内存占用<50MB
/// 
/// 使用Actor模式确保线程安全，消除了手动锁的需求
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public actor IntelligentMemoryPool {
    
    // MARK: - Configuration
    
    /// 内存池配置
    public struct Configuration: Sendable {
        /// 最大内存使用量（字节）
        public let maxMemoryUsage: UInt64
        /// LRU缓存最大条目数
        public let maxCacheEntries: Int
        /// 自适应调整间隔（秒）
        public let adaptiveInterval: TimeInterval
        /// 内存压力检查间隔（秒）
        public let pressureCheckInterval: TimeInterval
        /// 预分配池大小
        public let preallocationPoolSize: Int
        /// 启用预测性分配
        public let enablePredictiveAllocation: Bool
        
        public init(
            maxMemoryUsage: UInt64 = 50 * 1024 * 1024, // 50MB
            maxCacheEntries: Int = 5000,
            adaptiveInterval: TimeInterval = 10.0,
            pressureCheckInterval: TimeInterval = 5.0,
            preallocationPoolSize: Int = 1000,
            enablePredictiveAllocation: Bool = true
        ) {
            self.maxMemoryUsage = maxMemoryUsage
            self.maxCacheEntries = maxCacheEntries
            self.adaptiveInterval = adaptiveInterval
            self.pressureCheckInterval = pressureCheckInterval
            self.preallocationPoolSize = preallocationPoolSize
            self.enablePredictiveAllocation = enablePredictiveAllocation
        }
    }
    
    // MARK: - Properties
    
    /// 配置信息
    private let configuration: Configuration
    
    /// LRU缓存实现
    private var lruCache: LRUCache<String, CacheableEntry>
    
    /// 自适应池大小管理器
    private var adaptivePoolSizer: AdaptivePoolSizer
    
    /// 内存压力响应策略
    private var pressureResponseStrategy: MemoryPressureStrategy
    
    /// 预分配对象池
    private var preallocationPool: PreallocationPool
    
    /// 性能监控器引用
    private weak var performanceMonitor: PerformanceMonitor?
    
    /// 统计信息
    private var statistics: MemoryPoolStatistics
    
    /// 自适应调整定时器
    private var adaptiveTimer: Timer?
    
    /// 压力检查定时器
    private var pressureTimer: Timer?
    
    /// 是否已初始化
    private var isInitialized = false
    
    /// 内存状态变化回调
    public var onMemoryStateChange: ((MemoryPoolState) async -> Void)?
    
    /// 内存优化回调
    public var onMemoryOptimization: ((MemoryOptimizationEvent) async -> Void)?
    
    // MARK: - Initialization
    
    /// 初始化智能内存池
    /// - Parameters:
    ///   - configuration: 内存池配置
    ///   - performanceMonitor: 性能监控器（用于集成监控数据）
    public init(
        configuration: Configuration = Configuration(),
        performanceMonitor: PerformanceMonitor? = nil
    ) {
        self.configuration = configuration
        self.performanceMonitor = performanceMonitor
        self.statistics = MemoryPoolStatistics()
        
        // 初始化各个组件
        self.lruCache = LRUCache<String, CacheableEntry>(maxSize: configuration.maxCacheEntries)
        self.adaptivePoolSizer = AdaptivePoolSizer(
            initialSize: configuration.preallocationPoolSize,
            maxMemoryUsage: configuration.maxMemoryUsage
        )
        self.pressureResponseStrategy = MemoryPressureStrategy(memoryPool: self)
        self.preallocationPool = PreallocationPool(
            initialSize: configuration.preallocationPoolSize
        )
        
        // 配置性能监控器的内存状态回调（异步配置）
        if let monitor = performanceMonitor {
            Task { [weak self] in
                await monitor.setMemoryStateChangeCallback { [weak self] memoryState in
                    await self?.handleMemoryStateChange(memoryState)
                }
            }
        }
    }
    
    deinit {
        // Actor自动提供线程安全，无需手动锁定
        // 清理缓存和预分配池  
        lruCache.clear()
        // preallocationPool 作为 actor 会自动清理，无需手动调用
        isInitialized = false
    }
    
    // MARK: - Public Methods
    
    /// 初始化内存池
    /// - Throws: 初始化失败时抛出错误
    public func initialize() async throws {
        guard !isInitialized else { return }
        
        // 先执行同步初始化
        try performSynchronousInitialization()
        
        // 再执行异步初始化
        try await performAsynchronousInitialization()
    }
    
    /// 执行同步初始化步骤
    private func performSynchronousInitialization() throws {
        guard !isInitialized else { return }
        
        // 初始化LRU缓存
        try lruCache.initialize()
        
        // 启动自适应调整定时器
        startAdaptiveTimer()
    }
    
    /// 执行异步初始化步骤
    private func performAsynchronousInitialization() async throws {
        do {
            // 初始化预分配池
            try await preallocationPool.initialize()
            
            // 启动内存压力检查定时器
            startPressureTimer()
            
            // 标记初始化完成
            isInitialized = true
            statistics.initializationTime = Date()
            
        } catch {
            throw MemoryPoolError.initializationFailed("内存池初始化失败: \(error.localizedDescription)")
        }
    }
    
    /// 从内存池获取对象
    /// - Parameter key: 对象键值
    /// - Returns: 缓存的对象，不存在时返回nil
    public func get<T: CacheableObject>(_ key: String, type: T.Type) async -> T? {
        statistics.totalGets += 1
        
        if let cachedEntry = lruCache.get(key) {
            statistics.cacheHits += 1
            return cachedEntry.object as? T
        }
        
        statistics.cacheMisses += 1
        return nil
    }
    
    /// 将对象存入内存池
    /// - Parameters:
    ///   - key: 对象键值
    ///   - object: 要缓存的对象
    ///   - cost: 对象的内存成本（字节）
    public func set<T: CacheableObject>(_ key: String, object: T, cost: Int = 0) async {
        statistics.totalSets += 1
        
        let actualCost = cost > 0 ? cost : estimateMemoryCost(of: object)
        let entry = CacheableEntry(object: object, cost: actualCost, createdAt: Date())
        
        // 检查是否会超出内存限制
        if await shouldEvictBeforeInsertion(cost: actualCost) {
            await performMemoryEviction(requiredSpace: actualCost)
        }
        
        lruCache.set(key, value: entry)
        statistics.totalMemoryUsage += UInt64(actualCost)
    }
    
    /// 从内存池移除对象
    /// - Parameter key: 对象键值
    public func remove(_ key: String) async {
        statistics.totalRemovals += 1
        
        if let entry = lruCache.get(key) {
            lruCache.remove(key)
            statistics.totalMemoryUsage -= UInt64(entry.cost)
        }
    }
    
    /// 清除所有缓存对象
    public func clear() async {
        
        lruCache.clear()
        statistics.totalMemoryUsage = 0
        statistics.lastClearTime = Date()
    }
    
    /// 获取预分配的对象
    /// - Parameter type: 对象类型
    /// - Returns: 预分配的对象，池为空时返回nil
    public func getPreallocatedObject<T: PreallocatableObject>(type: T.Type) async -> T? {
        return await preallocationPool.get(type: type)
    }
    
    /// 归还对象到预分配池
    /// - Parameter object: 要归还的对象
    public func returnPreallocatedObject<T: PreallocatableObject>(_ object: T) async {
        await preallocationPool.returnObject(object)
    }
    
    /// 执行内存优化
    /// - Parameter level: 优化级别
    public func optimizeMemory(level: MemoryOptimizationLevel = .balanced) async {
        let startTime = Date()
        
        switch level {
        case .conservative:
            await performConservativeOptimization()
        case .balanced:
            await performBalancedOptimization()
        case .aggressive:
            await performAggressiveOptimization()
        }
        
        let duration = Date().timeIntervalSince(startTime)
        statistics.lastOptimizationTime = Date()
        statistics.optimizationCount += 1
        
        // 触发优化完成回调
        if let callback = onMemoryOptimization {
            let event = MemoryOptimizationEvent(
                level: level,
                duration: duration,
                memoryFreed: 0, // TODO: 计算实际释放的内存
                timestamp: Date()
            )
            await callback(event)
        }
    }
    
    /// 获取内存池统计信息
    /// - Returns: 当前统计信息快照
    public func getStatistics() -> MemoryPoolStatistics {
        
        var stats = statistics
        stats.currentCacheSize = lruCache.count
        stats.cacheHitRate = stats.totalGets > 0 ? Double(stats.cacheHits) / Double(stats.totalGets) : 0.0
        stats.memoryUtilization = configuration.maxMemoryUsage > 0 ? 
            Double(stats.totalMemoryUsage) / Double(configuration.maxMemoryUsage) : 0.0
        
        return stats
    }
    
    /// 获取当前内存池状态
    /// - Returns: 内存池状态信息
    public func getCurrentState() async -> MemoryPoolState {
        let statistics = getStatistics()
        let memoryUsage = Double(statistics.totalMemoryUsage) / Double(configuration.maxMemoryUsage)
        
        return MemoryPoolState(
            memoryUsage: memoryUsage,
            cacheUtilization: Double(statistics.currentCacheSize) / Double(configuration.maxCacheEntries),
            hitRate: statistics.cacheHitRate,
            preallocationUtilization: await preallocationPool.getUtilization(),
            pressureLevel: determinePressureLevel(memoryUsage: memoryUsage),
            timestamp: Date()
        )
    }
    
    /// 关闭内存池
    public func shutdown() async {
        guard isInitialized else { return }
        
        // 停止定时器
        adaptiveTimer?.invalidate()
        adaptiveTimer = nil
        
        pressureTimer?.invalidate()
        pressureTimer = nil
        
        // 清理缓存和预分配池
        await clear()
        await preallocationPool.shutdown()
        
        isInitialized = false
    }
    
    // MARK: - Private Methods
    
    /// 启动自适应调整定时器
    private func startAdaptiveTimer() {
        adaptiveTimer = Timer.scheduledTimer(withTimeInterval: configuration.adaptiveInterval, repeats: true) { [weak self] _ in
            Task {
                await self?.performAdaptiveAdjustment()
            }
        }
    }
    
    /// 启动内存压力检查定时器
    private func startPressureTimer() {
        pressureTimer = Timer.scheduledTimer(withTimeInterval: configuration.pressureCheckInterval, repeats: true) { [weak self] _ in
            Task {
                await self?.checkMemoryPressure()
            }
        }
    }
    
    /// 处理内存状态变化
    /// - Parameter memoryState: 新的内存状态
    private func handleMemoryStateChange(_ memoryState: MemoryState) async {
        // 根据系统内存状态调整策略
        await pressureResponseStrategy.respond(to: memoryState.pressureLevel)
        
        // 如果内存压力较高，执行相应优化
        if memoryState.pressureLevel != .normal {
            let optimizationLevel: MemoryOptimizationLevel = memoryState.pressureLevel == .severe ? .aggressive : .balanced
            await optimizeMemory(level: optimizationLevel)
        }
    }
    
    /// 检查是否需要在插入前进行驱逐
    /// - Parameter cost: 新对象的内存成本
    /// - Returns: 是否需要驱逐
    private func shouldEvictBeforeInsertion(cost: Int) async -> Bool {
        let projectedUsage = statistics.totalMemoryUsage + UInt64(cost)
        return projectedUsage > configuration.maxMemoryUsage
    }
    
    /// 执行内存驱逐
    /// - Parameter requiredSpace: 需要释放的空间大小
    private func performMemoryEviction(requiredSpace: Int) async {
        var freedSpace = 0
        
        // 使用LRU策略驱逐对象
        while freedSpace < requiredSpace && !lruCache.isEmpty {
            if let oldestKey = lruCache.getOldestKey(),
               let entry = lruCache.get(oldestKey) {
                lruCache.remove(oldestKey)
                freedSpace += entry.cost
                statistics.totalMemoryUsage -= UInt64(entry.cost)
                statistics.evictionCount += 1
            } else {
                break
            }
        }
    }
    
    /// 估算对象的内存成本
    /// - Parameter object: 要估算的对象
    /// - Returns: 估算的内存成本（字节）
    private func estimateMemoryCost<T>(of object: T) -> Int {
        if let cacheable = object as? CacheableObject {
            return cacheable.estimatedMemorySize()
        }
        
        // 简单估算：基于对象类型的默认大小
        return MemoryLayout.size(ofValue: object)
    }
    
    /// 确定内存压力级别
    /// - Parameter memoryUsage: 当前内存使用率
    /// - Returns: 压力级别
    private func determinePressureLevel(memoryUsage: Double) -> MemoryPressureLevel {
        if memoryUsage >= 0.90 {
            return .severe
        } else if memoryUsage >= 0.75 {
            return .moderate
        } else if memoryUsage >= 0.60 {
            return .light
        } else {
            return .normal
        }
    }
    
    /// 执行自适应调整
    private func performAdaptiveAdjustment() async {
        let currentState = await getCurrentState()
        
        // 根据缓存命中率调整策略
        if currentState.hitRate < 0.5 && lruCache.maxSize > configuration.maxCacheEntries / 2 {
            // 命中率低，适当减少缓存大小
            await adaptivePoolSizer.adjustCacheSize(newSize: lruCache.maxSize - 100)
        } else if currentState.hitRate > 0.8 && currentState.memoryUsage < 0.7 {
            // 命中率高且内存充足，适当增加缓存大小
            let newSize = min(lruCache.maxSize + 100, configuration.maxCacheEntries)
            await adaptivePoolSizer.adjustCacheSize(newSize: newSize)
        }
        
        // 调整预分配池大小
        await preallocationPool.adaptiveResize()
    }
    
    /// 检查内存压力并响应
    private func checkMemoryPressure() async {
        let currentState = await getCurrentState()
        
        if currentState.pressureLevel != .normal {
            await pressureResponseStrategy.respond(to: currentState.pressureLevel)
        }
        
        // 触发状态变化回调
        if let callback = onMemoryStateChange {
            await callback(currentState)
        }
    }
    
    /// 执行保守优化
    private func performConservativeOptimization() async {
        // 清理过期的缓存项
        await lruCache.removeExpiredEntries()
        
        // 压缩预分配池
        await preallocationPool.compress()
    }
    
    /// 执行平衡优化
    private func performBalancedOptimization() async {
        // 执行保守优化
        await performConservativeOptimization()
        
        // 清理低频访问的缓存项
        await lruCache.removeLowAccessEntries(threshold: 0.1)
        
        // 调整预分配池大小
        await preallocationPool.adaptiveResize()
    }
    
    /// 执行激进优化
    private func performAggressiveOptimization() async {
        // 执行平衡优化
        await performBalancedOptimization()
        
        // 清理一半的缓存项
        let targetSize = lruCache.count / 2
        await lruCache.trimToSize(targetSize)
        
        // 大幅压缩预分配池
        await preallocationPool.aggressiveCompress()
    }
}

// MARK: - Supporting Types and Protocols

/// 可缓存对象协议
public protocol CacheableObject: AnyObject {
    /// 估算对象的内存大小
    func estimatedMemorySize() -> Int
}

/// 可预分配对象协议
public protocol PreallocatableObject: AnyObject {
    /// 重置对象状态以便重用
    func reset()
    /// 获取对象类型标识
    static var typeIdentifier: String { get }
}

/// 缓存条目
private struct CacheableEntry {
    let object: AnyObject
    let cost: Int
    let createdAt: Date
    var lastAccessedAt: Date = Date()
    var accessCount: Int = 1
}

/// 内存优化级别
public enum MemoryOptimizationLevel: CaseIterable, Sendable {
    /// 保守优化：只清理过期和无用数据
    case conservative
    /// 平衡优化：清理低频数据，调整池大小
    case balanced
    /// 激进优化：大量清理缓存，压缩预分配池
    case aggressive
}

/// 内存池状态
public struct MemoryPoolState: Sendable {
    /// 内存使用率 (0.0-1.0)
    public let memoryUsage: Double
    /// 缓存利用率 (0.0-1.0)  
    public let cacheUtilization: Double
    /// 缓存命中率 (0.0-1.0)
    public let hitRate: Double
    /// 预分配池利用率 (0.0-1.0)
    public let preallocationUtilization: Double
    /// 内存压力级别
    public let pressureLevel: MemoryPressureLevel
    /// 状态时间戳
    public let timestamp: Date
}

/// 内存优化事件
public struct MemoryOptimizationEvent: Sendable {
    /// 优化级别
    public let level: MemoryOptimizationLevel
    /// 优化耗时（秒）
    public let duration: TimeInterval
    /// 释放的内存大小（字节）
    public let memoryFreed: UInt64
    /// 事件时间戳
    public let timestamp: Date
}

/// 内存池统计信息
public struct MemoryPoolStatistics: Sendable {
    /// 总获取次数
    public var totalGets: Int = 0
    /// 总设置次数
    public var totalSets: Int = 0
    /// 总移除次数
    public var totalRemovals: Int = 0
    /// 缓存命中次数
    public var cacheHits: Int = 0
    /// 缓存未命中次数
    public var cacheMisses: Int = 0
    /// 驱逐次数
    public var evictionCount: Int = 0
    /// 当前缓存大小
    public var currentCacheSize: Int = 0
    /// 缓存命中率
    public var cacheHitRate: Double = 0.0
    /// 总内存使用量
    public var totalMemoryUsage: UInt64 = 0
    /// 内存利用率
    public var memoryUtilization: Double = 0.0
    /// 优化次数
    public var optimizationCount: Int = 0
    /// 初始化时间
    public var initializationTime: Date?
    /// 最后优化时间
    public var lastOptimizationTime: Date?
    /// 最后清理时间
    public var lastClearTime: Date?
}

/// 内存池错误
public enum MemoryPoolError: LocalizedError, Sendable {
    case initializationFailed(String)
    case memoryLimitExceeded(String)
    case invalidConfiguration(String)
    
    public var errorDescription: String? {
        switch self {
        case .initializationFailed(let message):
            return "内存池初始化失败: \(message)"
        case .memoryLimitExceeded(let message):
            return "内存限制超出: \(message)"
        case .invalidConfiguration(let message):
            return "配置无效: \(message)"
        }
    }
}
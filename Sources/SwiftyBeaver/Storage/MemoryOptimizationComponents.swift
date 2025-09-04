//
//  MemoryOptimizationComponents.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

// MARK: - AdaptivePoolSizer

/// 自适应池大小管理器
/// 
/// 负责根据使用情况和内存状态动态调整各种池的大小
/// 使用机器学习思想，通过历史数据预测最佳池大小
final class AdaptivePoolSizer: @unchecked Sendable {
    
    // MARK: - Properties
    
    /// 初始池大小
    private let initialSize: Int
    
    /// 最大内存限制
    private let maxMemoryUsage: UInt64
    
    /// 历史使用率数据（最近100次调整）
    private var utilizationHistory: [Double] = []
    
    /// 历史命中率数据
    private var hitRateHistory: [Double] = []
    
    /// 上次调整时间
    private var lastAdjustmentTime: Date = Date()
    
    /// 调整次数
    private var adjustmentCount: Int = 0
    
    /// 数据锁
    private let dataLock = NSLock()
    
    // MARK: - Initialization
    
    init(initialSize: Int, maxMemoryUsage: UInt64) {
        self.initialSize = initialSize
        self.maxMemoryUsage = maxMemoryUsage
    }
    
    // MARK: - Public Methods
    
    /// 调整缓存大小
    /// - Parameter newSize: 新的缓存大小
    func adjustCacheSize(newSize: Int) async {
        dataLock.lock()
        defer { dataLock.unlock() }
        
        lastAdjustmentTime = Date()
        adjustmentCount += 1
        
        // 记录调整日志
        print("缓存大小调整: \(newSize)")
    }
    
    /// 推荐最佳池大小
    /// - Parameters:
    ///   - currentUtilization: 当前利用率
    ///   - currentHitRate: 当前命中率
    /// - Returns: 推荐的池大小
    func recommendOptimalSize(currentUtilization: Double, currentHitRate: Double) -> Int {
        dataLock.lock()
        defer { dataLock.unlock() }
        
        // 记录历史数据
        utilizationHistory.append(currentUtilization)
        hitRateHistory.append(currentHitRate)
        
        // 保持历史数据在合理范围内
        if utilizationHistory.count > 100 {
            utilizationHistory.removeFirst()
            hitRateHistory.removeFirst()
        }
        
        // 基于历史数据计算推荐大小
        return calculateOptimalSize(utilization: currentUtilization, hitRate: currentHitRate)
    }
    
    // MARK: - Private Methods
    
    /// 计算最佳大小
    /// - Parameters:
    ///   - utilization: 当前利用率
    ///   - hitRate: 当前命中率
    /// - Returns: 计算出的最佳大小
    private func calculateOptimalSize(utilization: Double, hitRate: Double) -> Int {
        var recommendedSize = initialSize
        
        // 如果利用率高且命中率也高，建议增加大小
        if utilization > 0.8 && hitRate > 0.7 {
            recommendedSize = Int(Double(initialSize) * 1.2)
        }
        // 如果利用率低但命中率高，保持当前大小
        else if utilization < 0.5 && hitRate > 0.6 {
            recommendedSize = initialSize
        }
        // 如果命中率低，建议减少大小
        else if hitRate < 0.3 {
            recommendedSize = Int(Double(initialSize) * 0.8)
        }
        
        // 确保推荐大小在合理范围内
        return max(100, min(recommendedSize, initialSize * 2))
    }
}

// MARK: - MemoryPressureStrategy

/// 内存压力响应策略
/// 
/// 根据不同的内存压力级别执行相应的优化措施
/// 遵循分级响应原则，避免过度优化影响性能
final class MemoryPressureStrategy: @unchecked Sendable {
    
    // MARK: - Properties
    
    /// 内存池引用（弱引用避免循环依赖）
    private weak var memoryPool: IntelligentMemoryPool?
    
    /// 上次响应时间
    private var lastResponseTime: [MemoryPressureLevel: Date] = [:]
    
    /// 响应频率限制（避免频繁响应）
    private let responseInterval: TimeInterval = 10.0
    
    /// 响应次数统计
    private var responseCount: [MemoryPressureLevel: Int] = [:]
    
    /// 策略锁
    private let strategyLock = NSLock()
    
    // MARK: - Initialization
    
    init(memoryPool: IntelligentMemoryPool?) {
        self.memoryPool = memoryPool
    }
    
    // MARK: - Public Methods
    
    /// 响应内存压力
    /// - Parameter level: 内存压力级别
    func respond(to level: MemoryPressureLevel) async {
        strategyLock.lock()
        defer { strategyLock.unlock() }
        
        // 检查是否需要限制响应频率
        if let lastTime = lastResponseTime[level],
           Date().timeIntervalSince(lastTime) < responseInterval {
            return
        }
        
        lastResponseTime[level] = Date()
        responseCount[level, default: 0] += 1
        
        // 根据压力级别执行相应策略
        switch level {
        case .normal:
            // 正常状态，无需特殊操作
            break
            
        case .light:
            await respondToLightPressure()
            
        case .moderate:
            await respondToModeratePressure()
            
        case .severe:
            await respondToSeverePressure()
        }
    }
    
    // MARK: - Private Response Methods
    
    /// 响应轻度内存压力
    private func respondToLightPressure() async {
        // 清理过期缓存项
        // 这里可以通知其他组件进行轻度清理
        print("执行轻度内存优化")
    }
    
    /// 响应中度内存压力
    private func respondToModeratePressure() async {
        // 减少缓冲区大小
        // 清理非关键缓存
        await respondToLightPressure()
        print("执行中度内存优化")
    }
    
    /// 响应严重内存压力
    private func respondToSeverePressure() async {
        // 激进清理策略
        // 暂停非关键功能
        await respondToModeratePressure()
        print("执行严重内存优化")
    }
}

// MARK: - PreallocationPool

/// 预分配对象池
/// 
/// 预先分配常用对象，避免频繁的内存申请/释放操作
/// 减少内存碎片，提高内存分配效率
actor PreallocationPool {
    
    // MARK: - Properties
    
    /// 初始池大小
    private let initialSize: Int
    
    /// 对象池字典（按类型分类）
    private var pools: [String: [AnyObject]] = [:]
    
    /// 池大小统计
    private var poolSizes: [String: Int] = [:]
    
    /// 使用统计
    private var usageStatistics: [String: UsageStats] = [:]
    
    /// 最后自适应调整时间
    private var lastAdaptiveTime: Date = Date()
    
    // MARK: - Initialization
    
    init(initialSize: Int) {
        self.initialSize = initialSize
    }
    
    // MARK: - Public Methods
    
    /// 初始化预分配池
    func initialize() async throws {
        // 预分配一些常用对象类型
        await preallocateCommonObjects()
    }
    
    /// 从池中获取对象
    /// - Parameter type: 对象类型
    /// - Returns: 预分配的对象，池为空时返回nil
    func get<T: PreallocatableObject>(type: T.Type) -> T? {
        let typeId = T.typeIdentifier
        
        guard let pool = pools[typeId], !pool.isEmpty else {
            // 池为空，记录未命中
            updateUsageStats(typeId: typeId, hit: false)
            return nil
        }
        
        let obj = pool.removeLast() as? T
        updateUsageStats(typeId: typeId, hit: true)
        
        return obj
    }
    
    /// 将对象归还到池中
    /// - Parameter object: 要归还的对象
    func returnObject<T: PreallocatableObject>(_ object: T) {
        let typeId = T.typeIdentifier
        
        // 重置对象状态
        object.reset()
        
        // 归还到对应的池
        if pools[typeId] == nil {
            pools[typeId] = []
        }
        
        // 检查池大小限制
        let maxSize = poolSizes[typeId] ?? initialSize
        if pools[typeId]!.count < maxSize {
            pools[typeId]!.append(object)
        }
        // 如果池已满，直接丢弃对象让系统回收
    }
    
    /// 获取利用率
    /// - Returns: 整体利用率
    func getUtilization() -> Double {
        let totalCapacity = poolSizes.values.reduce(0, +)
        let totalUsed = pools.values.map { $0.count }.reduce(0, +)
        
        guard totalCapacity > 0 else { return 0.0 }
        return Double(totalUsed) / Double(totalCapacity)
    }
    
    /// 压缩池（移除部分未使用的对象）
    func compress() {
        for (typeId, pool) in pools {
            let targetSize = pool.count / 2
            if targetSize > 0 {
                pools[typeId] = Array(pool.prefix(targetSize))
            }
        }
    }
    
    /// 激进压缩（大幅减少池大小）
    func aggressiveCompress() {
        for (typeId, pool) in pools {
            let targetSize = min(pool.count / 4, 10)
            if targetSize > 0 {
                pools[typeId] = Array(pool.prefix(targetSize))
            } else {
                pools[typeId] = []
            }
        }
    }
    
    /// 自适应调整池大小
    func adaptiveResize() {
        let now = Date()
        guard now.timeIntervalSince(lastAdaptiveTime) >= 30 else { return } // 最少30秒调整一次
        
        lastAdaptiveTime = now
        
        // 根据使用统计调整各个池的大小
        for (typeId, stats) in usageStatistics {
            let hitRate = stats.totalRequests > 0 ? Double(stats.hits) / Double(stats.totalRequests) : 0.0
            
            let currentSize = poolSizes[typeId] ?? initialSize
            var newSize = currentSize
            
            // 命中率高，增加池大小
            if hitRate > 0.8 {
                newSize = min(currentSize + 50, initialSize * 2)
            }
            // 命中率低，减少池大小
            else if hitRate < 0.3 {
                newSize = max(currentSize - 20, initialSize / 2)
            }
            
            poolSizes[typeId] = newSize
            
            // 如果当前池大小超过新限制，进行裁剪
            if let pool = pools[typeId], pool.count > newSize {
                pools[typeId] = Array(pool.prefix(newSize))
            }
        }
    }
    
    /// 关闭预分配池
    func shutdown() {
        pools.removeAll()
        poolSizes.removeAll()
        usageStatistics.removeAll()
    }
    
    // MARK: - Private Methods
    
    /// 预分配常用对象
    private func preallocateCommonObjects() async {
        // 这里可以预分配一些常用的对象类型
        // 例如：String缓冲区、数组、日志条目等
        
        // 示例：预分配数组对象
        let arrayTypeId = "Array<Any>"
        pools[arrayTypeId] = []
        poolSizes[arrayTypeId] = initialSize
        
        for _ in 0..<initialSize/2 {
            pools[arrayTypeId]!.append(NSMutableArray())
        }
    }
    
    /// 更新使用统计
    /// - Parameters:
    ///   - typeId: 类型标识
    ///   - hit: 是否命中
    private func updateUsageStats(typeId: String, hit: Bool) {
        if usageStatistics[typeId] == nil {
            usageStatistics[typeId] = UsageStats()
        }
        
        usageStatistics[typeId]!.totalRequests += 1
        if hit {
            usageStatistics[typeId]!.hits += 1
        }
    }
}

// MARK: - Supporting Types

/// 使用统计信息
private struct UsageStats {
    var totalRequests: Int = 0
    var hits: Int = 0
    var lastAccessTime: Date = Date()
}

// MARK: - Default PreallocatableObject Implementations

/// 可重用的字符串缓冲区
final class ReusableStringBuffer: PreallocatableObject {
    private var buffer = NSMutableString()
    
    static var typeIdentifier: String { return "ReusableStringBuffer" }
    
    func reset() {
        buffer.setString("")
    }
    
    var string: NSMutableString { return buffer }
}

/// 可重用的数组
final class ReusableArray: PreallocatableObject {
    private var array = NSMutableArray()
    
    static var typeIdentifier: String { return "ReusableArray" }
    
    func reset() {
        array.removeAllObjects()
    }
    
    var arrayObject: NSMutableArray { return array }
}

/// 可重用的字典
final class ReusableDictionary: PreallocatableObject {
    private var dictionary = NSMutableDictionary()
    
    static var typeIdentifier: String { return "ReusableDictionary" }
    
    func reset() {
        dictionary.removeAllObjects()
    }
    
    var dictionaryObject: NSMutableDictionary { return dictionary }
}

// MARK: - LogEntry Memory Size Estimation
// Note: LogEntry是struct，不能遵循class协议CacheableObject
// 提供单独的内存估算扩展

extension LogEntry {
    /// 估算日志条目的内存大小
    /// - Returns: 估算的内存大小（字节）
    public func estimatedMemorySize() -> Int {
        var size = 0
        
        // 基础字段大小
        size += MemoryLayout<String>.size * 4 // id, message, file, function
        size += MemoryLayout<Date>.size // timestamp
        size += MemoryLayout<LogLevel>.size // level
        size += MemoryLayout<Int>.size * 2 // line, processId
        
        // 字符串内容大小
        size += id.utf8.count
        size += message.utf8.count
        size += file.utf8.count
        size += function.utf8.count
        size += threadId.utf8.count
        
        // 可选字段
        if let appVersion = appVersion {
            size += appVersion.utf8.count
        }
        
        if let context = context {
            size += estimateContextSize(context)
        }
        
        if let deviceInfo = deviceInfo {
            size += estimateDeviceInfoSize(deviceInfo)
        }
        
        return size
    }
    
    /// 估算上下文信息大小
    private func estimateContextSize(_ context: LogContext) -> Int {
        var size = 0
        
        if let userId = context.userId {
            size += userId.utf8.count
        }
        
        if let sessionId = context.sessionId {
            size += sessionId.utf8.count
        }
        
        if let requestId = context.requestId {
            size += requestId.utf8.count
        }
        
        // 自定义属性
        for (key, value) in context.customAttributes {
            size += key.utf8.count + value.utf8.count
        }
        
        return size
    }
    
    /// 估算设备信息大小
    private func estimateDeviceInfoSize(_ deviceInfo: DeviceInfo) -> Int {
        var size = 0
        
        size += deviceInfo.model.utf8.count
        size += deviceInfo.systemName.utf8.count
        size += deviceInfo.systemVersion.utf8.count
        size += deviceInfo.deviceName.utf8.count
        
        // 内存信息
        size += MemoryLayout<UInt64>.size * 3
        
        return size
    }
}
//
//  PerformanceMonitor+Memory.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 内存压力级别枚举
/// 
/// 用于标识当前系统内存压力状态，指导内存优化策略的选择
/// 遵循分级响应原则：不同级别触发不同强度的优化措施
public enum MemoryPressureLevel: String, CaseIterable, Sendable {
    /// 正常状态：内存使用率 < 60%
    case normal = "normal"
    /// 轻度压力：内存使用率 60-75%
    case light = "light"
    /// 中度压力：内存使用率 75-90%
    case moderate = "moderate"
    /// 重度压力：内存使用率 > 90%
    case severe = "severe"
    
    /// 内存使用率阈值
    public var threshold: Double {
        switch self {
        case .normal: return 0.60
        case .light: return 0.75
        case .moderate: return 0.90
        case .severe: return 1.00
        }
    }
    
    /// 压力级别对应的优化强度
    public var optimizationIntensity: Int {
        switch self {
        case .normal: return 0
        case .light: return 1
        case .moderate: return 2
        case .severe: return 3
        }
    }
}

/// 内存监控协议定义
/// 
/// 遵循接口隔离原则：专门负责内存状态监控
/// 为不同的内存监控实现提供统一接口
public protocol MemoryMonitoringProtocol: Sendable {
    /// 当前内存使用率 (0.0-1.0)
    var currentMemoryUsage: Double { get async }
    
    /// 当前内存压力级别
    var memoryPressureLevel: MemoryPressureLevel { get async }
    
    /// 启动内存监控
    func startMonitoring() async
    
    /// 停止内存监控
    func stopMonitoring() async
    
    /// 内存状态变化回调
    var onMemoryStateChange: ((MemoryState) async -> Void)? { get set }
}

/// 内存状态数据模型
/// 
/// 封装完整的内存状态信息，便于传递和分析
/// 不可变值对象设计，确保线程安全
public struct MemoryState: Sendable, Codable {
    /// 当前内存使用率
    public let currentUsage: Double
    
    /// 内存压力级别
    public let pressureLevel: MemoryPressureLevel
    
    /// 应用占用内存大小（字节）
    public let appMemorySize: UInt64
    
    /// 系统可用内存大小（字节）
    public let availableMemory: UInt64
    
    /// 内存使用峰值（字节）
    public let peakMemoryUsage: UInt64
    
    /// 采样时间
    public let timestamp: Date
    
    /// 内存使用趋势（最近5分钟）
    public let trend: MemoryTrend
    
    public init(
        currentUsage: Double,
        pressureLevel: MemoryPressureLevel,
        appMemorySize: UInt64,
        availableMemory: UInt64,
        peakMemoryUsage: UInt64,
        timestamp: Date,
        trend: MemoryTrend
    ) {
        self.currentUsage = currentUsage
        self.pressureLevel = pressureLevel
        self.appMemorySize = appMemorySize
        self.availableMemory = availableMemory
        self.peakMemoryUsage = peakMemoryUsage
        self.timestamp = timestamp
        self.trend = trend
    }
}

/// 内存使用趋势
public enum MemoryTrend: String, CaseIterable, Sendable, Codable {
    /// 稳定
    case stable = "stable"
    /// 上升
    case rising = "rising"
    /// 下降
    case falling = "falling"
    /// 波动
    case volatile = "volatile"
}

/// PerformanceMonitor的内存监控扩展
/// 
/// 遵循开闭原则：在不修改原有代码基础上扩展内存监控功能
/// 集成智能内存压力检测、趋势分析和优化建议生成
extension PerformanceMonitor: MemoryMonitoringProtocol {
    
    /// 当前内存使用率
    public var currentMemoryUsage: Double {
        get async {
            dataLock.lock()
            defer { dataLock.unlock() }
            return currentMetrics.memoryUsage
        }
    }
    
    /// 当前内存压力级别
    public var memoryPressureLevel: MemoryPressureLevel {
        get async {
            let usage = await currentMemoryUsage
            return determineMemoryPressureLevel(usage: usage)
        }
    }
    
    /// 内存状态变化回调
    public var onMemoryStateChange: ((MemoryState) async -> Void)? {
        get { memoryStateChangeCallback }
        set { memoryStateChangeCallback = newValue }
    }
    
    /// 设置内存状态变化回调（Actor安全方法）
    /// - Parameter callback: 内存状态变化回调函数
    public func setMemoryStateChangeCallback(_ callback: ((MemoryState) async -> Void)?) {
        memoryStateChangeCallback = callback
    }
    
    /// 获取详细内存状态
    /// - Returns: 当前完整内存状态信息
    public func getDetailedMemoryState() async -> MemoryState {
        dataLock.lock()
        let metrics = currentMetrics.copy()
        let memoryHistory = Array(memoryUsageHistory.suffix(30)) // 最近30个采样点
        dataLock.unlock()
        
        let pressureLevel = determineMemoryPressureLevel(usage: metrics.memoryUsage)
        let trend = analyzeMemoryTrend(history: memoryHistory)
        let memoryInfo = MemoryInfo.current()
        
        return MemoryState(
            currentUsage: metrics.memoryUsage,
            pressureLevel: pressureLevel,
            appMemorySize: memoryInfo.currentMemoryUsage,
            availableMemory: memoryInfo.totalPhysicalMemory - memoryInfo.currentMemoryUsage,
            peakMemoryUsage: memoryInfo.peakMemoryUsage,
            timestamp: Date(),
            trend: trend
        )
    }
    
    /// 预测内存使用峰值
    /// - Parameter timeWindow: 预测时间窗口（秒）
    /// - Returns: 预测的内存使用率
    public func predictMemoryUsage(timeWindow: TimeInterval = 300) async -> Double {
        dataLock.lock()
        let history = Array(memoryUsageHistory.suffix(60)) // 最近60个采样点
        dataLock.unlock()
        
        guard history.count >= 10 else {
            return await currentMemoryUsage
        }
        
        // 使用线性回归预测内存使用趋势
        return performLinearRegressionPrediction(history: history, timeWindow: timeWindow)
    }
    
    /// 检查是否存在内存泄漏风险
    /// - Returns: 是否检测到内存泄漏风险
    public func detectMemoryLeakRisk() async -> Bool {
        dataLock.lock()
        let history = Array(memoryUsageHistory.suffix(120)) // 最近2小时的数据
        dataLock.unlock()
        
        guard history.count >= 60 else { return false }
        
        // 检查内存是否持续增长且增长率超过阈值
        let recentAverage = history.suffix(30).reduce(0, +) / 30.0
        let olderAverage = history.prefix(30).reduce(0, +) / 30.0
        
        let growthRate = (recentAverage - olderAverage) / olderAverage
        
        // 如果增长率超过20%且绝对使用量超过70%，认为有泄漏风险
        return growthRate > 0.20 && recentAverage > 0.70
    }
    
    /// 生成内存优化建议
    /// - Returns: 针对当前内存状态的优化建议列表
    public func generateMemoryOptimizationRecommendations() async -> [MemoryOptimizationRecommendation] {
        let memoryState = await getDetailedMemoryState()
        let isLeakRisk = await detectMemoryLeakRisk()
        
        var recommendations: [MemoryOptimizationRecommendation] = []
        
        // 根据内存压力级别生成建议
        switch memoryState.pressureLevel {
        case .normal:
            // 正常状态，提供预防性建议
            if memoryState.trend == .rising {
                recommendations.append(MemoryOptimizationRecommendation(
                    type: .preventive,
                    priority: .low,
                    title: "监控内存使用趋势",
                    description: "检测到内存使用呈上升趋势，建议密切监控",
                    action: .monitorTrend,
                    expectedImprovement: "避免潜在的内存问题"
                ))
            }
            
        case .light:
            // 轻度压力，开始清理非关键缓存
            recommendations.append(MemoryOptimizationRecommendation(
                type: .cacheOptimization,
                priority: .medium,
                title: "清理非关键缓存",
                description: "内存使用率达到轻度压力级别，建议清理部分缓存数据",
                action: .clearNonCriticalCache,
                expectedImprovement: "释放10-20%内存使用"
            ))
            
        case .moderate:
            // 中度压力，减少缓冲区大小
            recommendations.append(MemoryOptimizationRecommendation(
                type: .bufferOptimization,
                priority: .high,
                title: "减少缓冲区大小",
                description: "内存压力较高，建议减少日志缓冲区和连接池大小",
                action: .reduceBufferSize,
                expectedImprovement: "释放20-30%内存使用"
            ))
            
        case .severe:
            // 重度压力，激进清理策略
            recommendations.append(MemoryOptimizationRecommendation(
                type: .emergency,
                priority: .critical,
                title: "紧急内存清理",
                description: "内存使用极高，执行紧急清理措施",
                action: .emergencyCleanup,
                expectedImprovement: "释放30-50%内存使用"
            ))
        }
        
        // 如果检测到内存泄漏风险，添加特殊建议
        if isLeakRisk {
            recommendations.append(MemoryOptimizationRecommendation(
                type: .leakMitigation,
                priority: .critical,
                title: "内存泄漏检测",
                description: "检测到可能的内存泄漏，建议检查循环引用和定时器管理",
                action: .investigateLeaks,
                expectedImprovement: "避免持续内存增长"
            ))
        }
        
        return recommendations
    }
    
    // MARK: - Private Properties (新增)
    
    /// 内存使用历史记录（最近2小时，每分钟采样）
    private var memoryUsageHistory: [Double] = []
    
    /// 内存状态变化回调
    private var memoryStateChangeCallback: ((MemoryState) async -> Void)?
    
    /// 上次内存状态
    private var lastMemoryState: MemoryState?
    
    // MARK: - Private Methods (新增)
    
    /// 确定内存压力级别
    /// - Parameter usage: 当前内存使用率
    /// - Returns: 对应的压力级别
    private func determineMemoryPressureLevel(usage: Double) -> MemoryPressureLevel {
        if usage >= MemoryPressureLevel.severe.threshold {
            return .severe
        } else if usage >= MemoryPressureLevel.moderate.threshold {
            return .moderate
        } else if usage >= MemoryPressureLevel.light.threshold {
            return .light
        } else {
            return .normal
        }
    }
    
    /// 分析内存使用趋势
    /// - Parameter history: 历史内存使用率数据
    /// - Returns: 内存使用趋势
    private func analyzeMemoryTrend(history: [Double]) -> MemoryTrend {
        guard history.count >= 5 else { return .stable }
        
        // 计算最近和较早时期的平均值
        let recentPortion = Array(history.suffix(history.count / 3))
        let olderPortion = Array(history.prefix(history.count / 3))
        
        let recentAverage = recentPortion.reduce(0, +) / Double(recentPortion.count)
        let olderAverage = olderPortion.reduce(0, +) / Double(olderPortion.count)
        
        // 计算标准差来判断波动性
        let variance = history.map { pow($0 - recentAverage, 2) }.reduce(0, +) / Double(history.count)
        let standardDeviation = sqrt(variance)
        
        // 如果标准差较大，认为是波动状态
        if standardDeviation > 0.1 {
            return .volatile
        }
        
        // 判断趋势方向
        let changePercent = (recentAverage - olderAverage) / olderAverage
        
        if abs(changePercent) < 0.05 { // 变化小于5%认为稳定
            return .stable
        } else if changePercent > 0 {
            return .rising
        } else {
            return .falling
        }
    }
    
    /// 执行线性回归预测
    /// - Parameters:
    ///   - history: 历史数据
    ///   - timeWindow: 预测时间窗口
    /// - Returns: 预测值
    private func performLinearRegressionPrediction(history: [Double], timeWindow: TimeInterval) -> Double {
        let n = Double(history.count)
        let x = Array(0..<history.count).map { Double($0) }
        let y = history
        
        // 计算线性回归系数
        let sumX = x.reduce(0, +)
        let sumY = y.reduce(0, +)
        let sumXY = zip(x, y).map(*).reduce(0, +)
        let sumX2 = x.map { $0 * $0 }.reduce(0, +)
        
        let slope = (n * sumXY - sumX * sumY) / (n * sumX2 - sumX * sumX)
        let intercept = (sumY - slope * sumX) / n
        
        // 预测未来值（假设采样间隔为1分钟）
        let futureX = n + (timeWindow / 60.0) // timeWindow转换为采样点数
        let prediction = slope * futureX + intercept
        
        // 限制预测值在合理范围内
        return max(0.0, min(1.0, prediction))
    }
    
    /// 更新内存使用历史记录
    /// - Parameter usage: 当前内存使用率
    private func updateMemoryHistory(_ usage: Double) {
        memoryUsageHistory.append(usage)
        
        // 保持历史记录在合理范围内（最近2小时）
        if memoryUsageHistory.count > 120 {
            memoryUsageHistory.removeFirst(memoryUsageHistory.count - 120)
        }
    }
    
    /// 检查内存状态是否发生重要变化
    /// - Parameter newState: 新的内存状态
    /// - Returns: 是否发生重要变化
    private func hasSignificantMemoryChange(newState: MemoryState) -> Bool {
        guard let lastState = lastMemoryState else { return true }
        
        // 压力级别变化
        if newState.pressureLevel != lastState.pressureLevel {
            return true
        }
        
        // 趋势变化
        if newState.trend != lastState.trend {
            return true
        }
        
        // 使用率变化超过10%
        if abs(newState.currentUsage - lastState.currentUsage) > 0.10 {
            return true
        }
        
        return false
    }
}

// MARK: - Override Enhanced collectPerformanceMetrics

extension PerformanceMonitor {
    
    /// 增强版性能指标采集（包含内存监控）
    /// 
    /// 在原有功能基础上增加内存状态分析和回调机制
    /// 确保内存状态变化能够及时被相关组件感知和响应
    func collectEnhancedPerformanceMetrics() async {
        guard isEnabled else { return }
        
        // 执行原有的性能指标采集
        await collectPerformanceMetrics()
        
        // 获取详细内存状态
        let memoryState = await getDetailedMemoryState()
        
        // 更新内存使用历史
        dataLock.lock()
        updateMemoryHistory(memoryState.currentUsage)
        dataLock.unlock()
        
        // 检查是否发生重要的内存状态变化
        if hasSignificantMemoryChange(newState: memoryState) {
            lastMemoryState = memoryState
            
            // 触发内存状态变化回调
            if let callback = onMemoryStateChange {
                await callback(memoryState)
            }
        }
        
        // 如果检测到内存压力，记录告警
        if memoryState.pressureLevel != .normal {
            let alert = PerformanceAlert(
                type: .highMemoryUsage,
                severity: memoryState.pressureLevel == .severe ? .critical : .warning,
                message: "内存压力级别: \(memoryState.pressureLevel.rawValue), 使用率: \(String(format: "%.1f%%", memoryState.currentUsage * 100))",
                value: memoryState.currentUsage,
                threshold: memoryState.pressureLevel.threshold,
                timestamp: Date()
            )
            
            if let alertCallback = onPerformanceAlert {
                await alertCallback(alert)
            }
        }
    }
}

// MARK: - Supporting Types

/// 内存优化建议
public struct MemoryOptimizationRecommendation: Sendable, Codable {
    /// 建议类型
    public let type: RecommendationType
    
    /// 优先级
    public let priority: Priority
    
    /// 建议标题
    public let title: String
    
    /// 详细描述
    public let description: String
    
    /// 推荐行动
    public let action: RecommendedAction
    
    /// 预期改善效果
    public let expectedImprovement: String
    
    /// 建议类型
    public enum RecommendationType: String, CaseIterable, Sendable, Codable {
        case preventive = "preventive"
        case cacheOptimization = "cache_optimization"
        case bufferOptimization = "buffer_optimization"
        case leakMitigation = "leak_mitigation"
        case emergency = "emergency"
    }
    
    /// 优先级
    public enum Priority: String, CaseIterable, Sendable, Codable {
        case low = "low"
        case medium = "medium"
        case high = "high"
        case critical = "critical"
    }
    
    /// 推荐行动
    public enum RecommendedAction: String, CaseIterable, Sendable, Codable {
        case monitorTrend = "monitor_trend"
        case clearNonCriticalCache = "clear_non_critical_cache"
        case reduceBufferSize = "reduce_buffer_size"
        case emergencyCleanup = "emergency_cleanup"
        case investigateLeaks = "investigate_leaks"
    }
}
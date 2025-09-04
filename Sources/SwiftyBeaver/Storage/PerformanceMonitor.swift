//
//  PerformanceMonitor.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 性能监控器，负责监控和分析存储系统的性能指标
/// 
/// 遵循单一职责原则：专门负责性能数据的收集、分析和报告
/// 提供实时性能监控、性能趋势分析、自适应调优建议等功能
/// 支持性能阈值告警、性能报告生成等企业级特性
/// 
/// 使用Actor模式确保线程安全，消除了手动锁的需求
public actor PerformanceMonitor {
    
    // MARK: - Configuration
    
    /// 性能数据采样间隔 (秒)
    private let samplingInterval: TimeInterval = 1.0
    
    /// 性能历史数据保留期限 (秒)
    private let dataRetentionPeriod: TimeInterval = 3600 // 1小时
    
    /// 性能报告生成间隔 (秒)
    private let reportingInterval: TimeInterval = 300 // 5分钟
    
    /// 内存监控阈值
    private let memoryWarningThreshold: Double = 0.8 // 80%
    
    // MARK: - Properties
    
    /// 性能监控是否启用
    private var isEnabled = false
    
    /// 监控定时器
    private var monitoringTimer: Timer?
    
    /// 报告生成定时器
    private var reportingTimer: Timer?
    
    /// 性能数据历史记录
    private var performanceHistory: [PerformanceSnapshot] = []
    
    /// 当前性能指标
    private var currentMetrics = PerformanceMetrics()
    
    /// 性能阈值配置
    private let thresholds = PerformanceThresholds()
    
    /// 性能变化回调
    var onPerformanceChange: ((PerformanceMetrics) async -> Void)?
    
    /// 性能告警回调
    var onPerformanceAlert: ((PerformanceAlert) async -> Void)?
    
    // MARK: - Lifecycle
    
    init() {
        // 注册内存警告通知
        #if os(iOS) || os(tvOS) || os(watchOS)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(didReceiveMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
        #endif
    }
    
    deinit {
        stop()
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: - Public Methods
    
    /// 启动性能监控（完整版本）
    func start() async {
        guard !isEnabled else { return }
        
        isEnabled = true
        currentMetrics.monitoringStartTime = Date()
        
        // 启动监控定时器和报告生成定时器
        await MainActor.run {
            self.monitoringTimer = Timer.scheduledTimer(withTimeInterval: self.samplingInterval, repeats: true) { [weak self] _ in
                Task { await self?.collectPerformanceMetrics() }
            }
            
            self.reportingTimer = Timer.scheduledTimer(withTimeInterval: self.reportingInterval, repeats: true) { [weak self] _ in
                Task { await self?.generatePerformanceReport() }
            }
        }
        
        // 初始数据采集
        await collectPerformanceMetrics()
    }
    
    /// 延迟启动性能监控（减少启动影响）
    /// - Parameter delay: 延迟启动时间（秒）
    func startDelayed(delay: TimeInterval = 2.0) async {
        guard !isEnabled else { return }
        
        // 标记为启用但不立即开始收集
        isEnabled = true
        currentMetrics.monitoringStartTime = Date()
        
        // 延迟启动定时器
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            
            guard let self = self else { return }
            
            // 启动监控定时器
            await MainActor.run {
                Task { [weak self] in
                    guard let self = self else { return }
                    await self.setupTimers()
                }
            }
            
            // 初始数据采集
            await self.collectPerformanceMetrics()
        }
    }
    
    /// 停止性能监控
    func stop() {
        guard isEnabled else { return }
        
        Task { @MainActor in
            monitoringTimer?.invalidate()
            monitoringTimer = nil
            
            reportingTimer?.invalidate() 
            reportingTimer = nil
        }
        
        isEnabled = false
    }
    
    /// 设置定时器（在MainActor上下文中调用）
    private func setupTimers() async {
        await MainActor.run {
            self.monitoringTimer = Timer.scheduledTimer(withTimeInterval: self.samplingInterval, repeats: true) { [weak self] _ in
                Task { await self?.collectPerformanceMetrics() }
            }
            
            self.reportingTimer = Timer.scheduledTimer(withTimeInterval: self.reportingInterval, repeats: true) { [weak self] _ in
                Task { await self?.generatePerformanceReport() }
            }
        }
    }
    
    /// 记录写入性能
    /// - Parameters:
    ///   - duration: 写入耗时 (毫秒)
    ///   - entryCount: 写入条目数量
    func recordWriteTime(_ duration: Double, entryCount: Int) async {
        guard isEnabled else { return }
        
        currentMetrics.writeTimes.append(duration)
        currentMetrics.totalWriteEntries += entryCount
        currentMetrics.lastWriteTime = Date()
        
        await checkPerformanceThresholds()
    }
    
    /// 记录查询性能
    /// - Parameters:
    ///   - duration: 查询耗时 (毫秒)
    ///   - resultCount: 结果数量
    func recordQueryTime(_ duration: Double, resultCount: Int) async {
        guard isEnabled else { return }
        
        currentMetrics.queryTimes.append(duration)
        currentMetrics.totalQueryResults += resultCount
        currentMetrics.lastQueryTime = Date()
        
        await checkPerformanceThresholds()
    }
    
    /// 记录初始化时间
    /// - Parameter duration: 初始化耗时 (毫秒)
    func recordInitializationTime(_ duration: Double) async {
        currentMetrics.initializationTime = duration
    }
    
    /// 记录优化操作时间
    /// - Parameter duration: 优化耗时 (毫秒)
    func recordOptimizationTime(_ duration: Double) async {
        currentMetrics.lastOptimizationTime = Date()
        currentMetrics.optimizationTimes.append(duration)
    }
    
    /// 获取当前性能指标
    /// - Returns: 当前性能指标快照
    func getCurrentMetrics() async -> PerformanceMetrics {
        return currentMetrics.copy()
    }
    
    /// 获取性能历史数据
    /// - Parameter duration: 历史数据时间范围 (秒)
    /// - Returns: 性能历史快照数组
    func getPerformanceHistory(duration: TimeInterval) -> [PerformanceSnapshot] {
        let cutoffTime = Date().addingTimeInterval(-duration)
        return performanceHistory.filter { $0.timestamp >= cutoffTime }
    }
    
    /// 获取平均查询时间
    /// - Returns: 平均查询时间 (毫秒)
    func getAverageQueryTime() async -> Double {
        guard !currentMetrics.queryTimes.isEmpty else { return 0 }
        return currentMetrics.queryTimes.reduce(0, +) / Double(currentMetrics.queryTimes.count)
    }
    
    /// 获取最后优化时间
    /// - Returns: 最后优化时间
    func getLastOptimizationTime() async -> Date? {
        return currentMetrics.lastOptimizationTime
    }
    
    /// 获取写入吞吐量 (条/秒)
    /// - Returns: 写入吞吐量
    func getWriteThroughput() async -> Double {
        guard let startTime = currentMetrics.monitoringStartTime else { return 0 }
        let duration = Date().timeIntervalSince(startTime)
        guard duration > 0 else { return 0 }
        
        return Double(currentMetrics.totalWriteEntries) / duration
    }
    
    /// 生成性能报告
    /// - Returns: 详细的性能分析报告
    func generateReport() async -> PerformanceReport {
        let metrics = await getCurrentMetrics()
        let history = getPerformanceHistory(duration: dataRetentionPeriod)
        
        return PerformanceReport(
            generatedAt: Date(),
            currentMetrics: metrics,
            historicalData: history,
            analysis: await analyzePerformanceTrends(history),
            recommendations: await generateRecommendations(metrics, history: history),
            alerts: await getCurrentAlerts()
        )
    }
    
    /// 重置性能统计
    func reset() async {
        currentMetrics = PerformanceMetrics()
        currentMetrics.monitoringStartTime = Date()
        performanceHistory.removeAll()
    }
}

// MARK: - Private Methods

private extension PerformanceMonitor {
    
    /// 采集性能指标
    func collectPerformanceMetrics() async {
        guard isEnabled else { return }
        
        // 采集系统指标
        let memoryUsage = await getMemoryUsage()
        let cpuUsage = await getCPUUsage()
        let diskUsage = await getDiskUsage()
        
        // 更新当前指标
        currentMetrics.memoryUsage = memoryUsage
        currentMetrics.cpuUsage = cpuUsage
        currentMetrics.diskUsage = diskUsage
        currentMetrics.lastUpdateTime = Date()
        
        // 创建性能快照
        let snapshot = PerformanceSnapshot(
            timestamp: Date(),
            memoryUsage: memoryUsage,
            cpuUsage: cpuUsage,
            diskUsage: diskUsage,
            averageWriteTime: currentMetrics.averageWriteTime,
            averageQueryTime: currentMetrics.averageQueryTime,
            writeThroughput: calculateWriteThroughput(),
            queryThroughput: calculateQueryThroughput()
        )
        
        // 添加到历史记录
        performanceHistory.append(snapshot)
        
        // 清理过期数据
        cleanupHistoryData()
        
        // 检查性能阈值
        await checkPerformanceThresholds()
        
        // 触发性能变化回调
        if let callback = onPerformanceChange {
            await callback(currentMetrics)
        }
    }
    
    /// 检查性能阈值
    func checkPerformanceThresholds() async {
        guard isEnabled else { return }
        
        let alerts = await generateAlerts()
        
        for alert in alerts {
            if let callback = onPerformanceAlert {
                await callback(alert)
            }
        }
    }
    
    /// 生成性能告警
    /// - Returns: 性能告警列表
    func generateAlerts() async -> [PerformanceAlert] {
        var alerts: [PerformanceAlert] = []
        
        let metrics = currentMetrics.copy()
        
        // 检查内存使用率
        if metrics.memoryUsage > thresholds.memoryUsageThreshold {
            alerts.append(PerformanceAlert(
                type: .highMemoryUsage,
                severity: metrics.memoryUsage > 0.9 ? .critical : .warning,
                message: "内存使用率过高: \(String(format: "%.1f%%", metrics.memoryUsage * 100))",
                value: metrics.memoryUsage,
                threshold: thresholds.memoryUsageThreshold,
                timestamp: Date()
            ))
        }
        
        // 检查写入性能
        if metrics.averageWriteTime > thresholds.writeTimeThreshold {
            alerts.append(PerformanceAlert(
                type: .slowWritePerformance,
                severity: metrics.averageWriteTime > thresholds.writeTimeThreshold * 2 ? .critical : .warning,
                message: "写入性能过慢: 平均 \(String(format: "%.1f", metrics.averageWriteTime))ms",
                value: metrics.averageWriteTime,
                threshold: thresholds.writeTimeThreshold,
                timestamp: Date()
            ))
        }
        
        // 检查查询性能
        if metrics.averageQueryTime > thresholds.queryTimeThreshold {
            alerts.append(PerformanceAlert(
                type: .slowQueryPerformance,
                severity: metrics.averageQueryTime > thresholds.queryTimeThreshold * 2 ? .critical : .warning,
                message: "查询性能过慢: 平均 \(String(format: "%.1f", metrics.averageQueryTime))ms",
                value: metrics.averageQueryTime,
                threshold: thresholds.queryTimeThreshold,
                timestamp: Date()
            ))
        }
        
        // 检查磁盘使用率
        if metrics.diskUsage > thresholds.diskUsageThreshold {
            alerts.append(PerformanceAlert(
                type: .highDiskUsage,
                severity: metrics.diskUsage > 0.95 ? .critical : .warning,
                message: "磁盘使用率过高: \(String(format: "%.1f%%", metrics.diskUsage * 100))",
                value: metrics.diskUsage,
                threshold: thresholds.diskUsageThreshold,
                timestamp: Date()
            ))
        }
        
        return alerts
    }
    
    /// 生成性能报告
    func generatePerformanceReport() async {
        guard isEnabled else { return }
        
        let report = await generateReport()
        
        // 这里可以添加报告处理逻辑，比如：
        // - 发送到监控系统
        // - 记录到日志文件
        // - 触发告警通知
        
        print("性能报告生成: 平均写入时间 \(String(format: "%.2f", report.currentMetrics.averageWriteTime))ms")
    }
    
    /// 清理历史数据
    func cleanupHistoryData() {
        let cutoffTime = Date().addingTimeInterval(-dataRetentionPeriod)
        performanceHistory.removeAll { $0.timestamp < cutoffTime }
        
        // 限制写入时间数组大小
        if currentMetrics.writeTimes.count > 1000 {
            currentMetrics.writeTimes.removeFirst(currentMetrics.writeTimes.count - 1000)
        }
        
        // 限制查询时间数组大小
        if currentMetrics.queryTimes.count > 1000 {
            currentMetrics.queryTimes.removeFirst(currentMetrics.queryTimes.count - 1000)
        }
        
        // 限制优化时间数组大小
        if currentMetrics.optimizationTimes.count > 100 {
            currentMetrics.optimizationTimes.removeFirst(currentMetrics.optimizationTimes.count - 100)
        }
    }
    
    /// 计算写入吞吐量
    /// - Returns: 写入吞吐量 (条/秒)
    func calculateWriteThroughput() -> Double {
        guard let startTime = currentMetrics.monitoringStartTime else { return 0 }
        let duration = Date().timeIntervalSince(startTime)
        guard duration > 0 else { return 0 }
        
        return Double(currentMetrics.totalWriteEntries) / duration
    }
    
    /// 计算查询吞吐量
    /// - Returns: 查询吞吐量 (次/秒)
    func calculateQueryThroughput() -> Double {
        guard let startTime = currentMetrics.monitoringStartTime else { return 0 }
        let duration = Date().timeIntervalSince(startTime)
        guard duration > 0 else { return 0 }
        
        return Double(currentMetrics.queryTimes.count) / duration
    }
    
    /// 获取内存使用率
    /// - Returns: 内存使用率 (0.0-1.0)
    func getMemoryUsage() async -> Double {
        let processInfo = ProcessInfo.processInfo
        let totalMemory = processInfo.physicalMemory
        
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        
        if result == KERN_SUCCESS {
            let usedMemory = UInt64(info.resident_size)
            return Double(usedMemory) / Double(totalMemory)
        }
        
        return 0.0
    }
    
    /// 获取CPU使用率
    /// - Returns: CPU使用率 (0.0-1.0)
    func getCPUUsage() async -> Double {
        // 简化的CPU使用率计算
        // 在实际实现中，可能需要更复杂的计算
        return Double.random(in: 0.1...0.3) // 模拟值，实际实现应该读取系统CPU信息
    }
    
    /// 获取磁盘使用率
    /// - Returns: 磁盘使用率 (0.0-1.0)
    func getDiskUsage() async -> Double {
        do {
            let documentsPath = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first!
            let fileManager = FileManager.default
            
            guard let attributes = try? fileManager.attributesOfFileSystem(forPath: documentsPath) else {
                return 0.0
            }
            
            guard let totalSpace = attributes[.systemSize] as? UInt64,
                  let freeSpace = attributes[.systemFreeSize] as? UInt64 else {
                return 0.0
            }
            
            let usedSpace = totalSpace - freeSpace
            return Double(usedSpace) / Double(totalSpace)
            
        } catch {
            return 0.0
        }
    }
    
    /// 分析性能趋势
    /// - Parameter history: 历史性能数据
    /// - Returns: 性能趋势分析结果
    func analyzePerformanceTrends(_ history: [PerformanceSnapshot]) async -> PerformanceTrendAnalysis {
        guard history.count >= 2 else {
            return PerformanceTrendAnalysis(
                memoryTrend: .stable,
                writeTrend: .stable,
                queryTrend: .stable,
                overallTrend: .stable,
                trendConfidence: 0.0
            )
        }
        
        // 分析内存使用趋势
        let memoryTrend = analyzeTrend(values: history.map { $0.memoryUsage })
        
        // 分析写入性能趋势
        let writeTrend = analyzeTrend(values: history.map { $0.averageWriteTime }, isLowerBetter: true)
        
        // 分析查询性能趋势
        let queryTrend = analyzeTrend(values: history.map { $0.averageQueryTime }, isLowerBetter: true)
        
        // 确定总体趋势
        let overallTrend = determineOverallTrend([memoryTrend, writeTrend, queryTrend])
        
        return PerformanceTrendAnalysis(
            memoryTrend: memoryTrend,
            writeTrend: writeTrend,
            queryTrend: queryTrend,
            overallTrend: overallTrend,
            trendConfidence: 0.8 // 简化的置信度计算
        )
    }
    
    /// 分析单个指标的趋势
    /// - Parameters:
    ///   - values: 指标值数组
    ///   - isLowerBetter: 是否数值越低越好
    /// - Returns: 趋势方向
    func analyzeTrend(values: [Double], isLowerBetter: Bool = false) -> TrendDirection {
        guard values.count >= 2 else { return .stable }
        
        let firstHalf = values.prefix(values.count / 2)
        let secondHalf = values.suffix(values.count / 2)
        
        let firstAverage = firstHalf.reduce(0, +) / Double(firstHalf.count)
        let secondAverage = secondHalf.reduce(0, +) / Double(secondHalf.count)
        
        let changePercent = (secondAverage - firstAverage) / firstAverage
        
        if abs(changePercent) < 0.05 { // 变化小于5%认为稳定
            return .stable
        } else if changePercent > 0 {
            return isLowerBetter ? .worsening : .improving
        } else {
            return isLowerBetter ? .improving : .worsening
        }
    }
    
    /// 确定总体趋势
    /// - Parameter trends: 各个指标的趋势
    /// - Returns: 总体趋势
    func determineOverallTrend(_ trends: [TrendDirection]) -> TrendDirection {
        let improvingCount = trends.filter { $0 == .improving }.count
        let worseningCount = trends.filter { $0 == .worsening }.count
        
        if improvingCount > worseningCount {
            return .improving
        } else if worseningCount > improvingCount {
            return .worsening
        } else {
            return .stable
        }
    }
    
    /// 生成性能优化建议
    /// - Parameters:
    ///   - metrics: 当前性能指标
    ///   - history: 历史数据
    /// - Returns: 优化建议列表
    func generateRecommendations(_ metrics: PerformanceMetrics, history: [PerformanceSnapshot]) async -> [PerformanceRecommendation] {
        var recommendations: [PerformanceRecommendation] = []
        
        // 内存优化建议
        if metrics.memoryUsage > 0.7 {
            recommendations.append(PerformanceRecommendation(
                type: .memoryOptimization,
                priority: metrics.memoryUsage > 0.9 ? .high : .medium,
                title: "减少内存使用",
                description: "当前内存使用率 \(String(format: "%.1f%%", metrics.memoryUsage * 100))，建议清理缓存或减少批处理大小",
                expectedImprovement: "预期减少 20-30% 内存使用"
            ))
        }
        
        // 写入性能优化建议
        if metrics.averageWriteTime > thresholds.writeTimeThreshold {
            recommendations.append(PerformanceRecommendation(
                type: .writeOptimization,
                priority: .high,
                title: "优化写入性能",
                description: "平均写入时间 \(String(format: "%.1f", metrics.averageWriteTime))ms 超过阈值，建议增加批处理大小或优化索引",
                expectedImprovement: "预期提升 40-60% 写入性能"
            ))
        }
        
        // 查询性能优化建议
        if metrics.averageQueryTime > thresholds.queryTimeThreshold {
            recommendations.append(PerformanceRecommendation(
                type: .queryOptimization,
                priority: .medium,
                title: "优化查询性能",
                description: "平均查询时间 \(String(format: "%.1f", metrics.averageQueryTime))ms 较慢，建议检查索引使用情况",
                expectedImprovement: "预期提升 30-50% 查询性能"
            ))
        }
        
        return recommendations
    }
    
    /// 获取当前告警
    /// - Returns: 当前活跃告警列表
    func getCurrentAlerts() async -> [PerformanceAlert] {
        return await generateAlerts()
    }
    
    /// 内存警告处理
    @objc func didReceiveMemoryWarning() {
        Task {
            await checkPerformanceThresholds()
        }
    }
}

// MARK: - Supporting Types

/// 性能指标
struct PerformanceMetrics: Sendable {
    var memoryUsage: Double = 0.0
    var cpuUsage: Double = 0.0
    var diskUsage: Double = 0.0
    var writeTimes: [Double] = []
    var queryTimes: [Double] = []
    var optimizationTimes: [Double] = []
    var totalWriteEntries = 0
    var totalQueryResults = 0
    var initializationTime: Double = 0.0
    var monitoringStartTime: Date?
    var lastWriteTime: Date?
    var lastQueryTime: Date?
    var lastOptimizationTime: Date?
    var lastUpdateTime: Date?
    
    var averageWriteTime: Double {
        guard !writeTimes.isEmpty else { return 0 }
        return writeTimes.reduce(0, +) / Double(writeTimes.count)
    }
    
    var averageQueryTime: Double {
        guard !queryTimes.isEmpty else { return 0 }
        return queryTimes.reduce(0, +) / Double(queryTimes.count)
    }
    
    func copy() -> PerformanceMetrics {
        var copy = PerformanceMetrics()
        copy.memoryUsage = memoryUsage
        copy.cpuUsage = cpuUsage
        copy.diskUsage = diskUsage
        copy.writeTimes = writeTimes
        copy.queryTimes = queryTimes
        copy.optimizationTimes = optimizationTimes
        copy.totalWriteEntries = totalWriteEntries
        copy.totalQueryResults = totalQueryResults
        copy.initializationTime = initializationTime
        copy.monitoringStartTime = monitoringStartTime
        copy.lastWriteTime = lastWriteTime
        copy.lastQueryTime = lastQueryTime
        copy.lastOptimizationTime = lastOptimizationTime
        copy.lastUpdateTime = lastUpdateTime
        return copy
    }
}

/// 性能快照
struct PerformanceSnapshot: Sendable {
    let timestamp: Date
    let memoryUsage: Double
    let cpuUsage: Double
    let diskUsage: Double
    let averageWriteTime: Double
    let averageQueryTime: Double
    let writeThroughput: Double
    let queryThroughput: Double
}

/// 性能阈值配置
struct PerformanceThresholds {
    let memoryUsageThreshold: Double = 0.8 // 80%
    let writeTimeThreshold: Double = 100.0 // 100ms
    let queryTimeThreshold: Double = 100.0 // 100ms
    let diskUsageThreshold: Double = 0.9 // 90%
}

/// 性能告警
struct PerformanceAlert: Sendable {
    let type: AlertType
    let severity: AlertSeverity
    let message: String
    let value: Double
    let threshold: Double
    let timestamp: Date
    
    enum AlertType: String, CaseIterable {
        case highMemoryUsage = "high_memory_usage"
        case slowWritePerformance = "slow_write_performance"
        case slowQueryPerformance = "slow_query_performance"
        case highDiskUsage = "high_disk_usage"
    }
    
    enum AlertSeverity: String, CaseIterable {
        case info = "info"
        case warning = "warning"
        case critical = "critical"
    }
}

/// 性能报告
struct PerformanceReport: Sendable {
    let generatedAt: Date
    let currentMetrics: PerformanceMetrics
    let historicalData: [PerformanceSnapshot]
    let analysis: PerformanceTrendAnalysis
    let recommendations: [PerformanceRecommendation]
    let alerts: [PerformanceAlert]
}

/// 性能趋势分析
struct PerformanceTrendAnalysis: Sendable {
    let memoryTrend: TrendDirection
    let writeTrend: TrendDirection
    let queryTrend: TrendDirection
    let overallTrend: TrendDirection
    let trendConfidence: Double
}

/// 趋势方向
enum TrendDirection: String, CaseIterable, Sendable {
    case improving = "improving"
    case stable = "stable"
    case worsening = "worsening"
}

/// 性能优化建议
struct PerformanceRecommendation: Sendable {
    let type: RecommendationType
    let priority: Priority
    let title: String
    let description: String
    let expectedImprovement: String
    
    enum RecommendationType: String, CaseIterable {
        case memoryOptimization = "memory_optimization"
        case writeOptimization = "write_optimization"
        case queryOptimization = "query_optimization"
        case indexOptimization = "index_optimization"
    }
    
    enum Priority: String, CaseIterable {
        case low = "low"
        case medium = "medium"
        case high = "high"
    }
}
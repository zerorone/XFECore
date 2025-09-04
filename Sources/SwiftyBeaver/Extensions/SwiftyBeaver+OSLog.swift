//
//  SwiftyBeaver+OSLog.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// SwiftyBeaver核心类的OSLog集成扩展
/// 
/// 架构设计：
/// - 单一职责原则：专门负责SwiftyBeaver与OSLog系统的集成
/// - 开闭原则：通过扩展方式添加OSLog功能，不修改核心代码
/// - 里氏替换原则：保持SwiftyBeaver原有API的同时增强OSLog功能
/// - 接口隔离原则：只包含OSLog集成相关的方法和属性
/// - 依赖倒置原则：依赖OSLog抽象接口而非具体实现
/// 
/// 集成特性：
/// - 无缝集成到现有SwiftyBeaver工作流
/// - 自动OSLog目标管理和配置
/// - Console.app优化显示支持
/// - 智能分类和子系统管理
/// - 性能优化和批量处理
public extension SwiftyBeaver {
    
    // MARK: - OSLog Integration Management
    
    /// OSLog集成器单例，负责统一管理OSLog功能
    /// 使用懒加载确保在需要时才初始化，避免不必要的资源消耗
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static var osLogIntegrator: OSLogIntegrator? {
        get {
            return objc_getAssociatedObject(self, &OSLogIntegratorKey) as? OSLogIntegrator
        }
        set {
            objc_setAssociatedObject(self, &OSLogIntegratorKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    /// 是否已启用OSLog集成
    /// 检查OSLog集成器是否已初始化且启用
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static var isOSLogIntegrationEnabled: Bool {
        get async {
            guard let integrator = osLogIntegrator else { return false }
            return await integrator.isOSLogEnabled
        }
    }
    
    /// 当前使用的子系统标识符
    /// 从OSLog集成器获取当前的子系统标识，用于Console.app分组显示
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static var currentSubsystem: String? {
        get async {
            return osLogIntegrator?.subsystem
        }
    }
    
    // MARK: - OSLog Integration Setup
    
    /// 启用OSLog集成功能
    /// 
    /// 此方法会：
    /// 1. 初始化OSLog集成器
    /// 2. 自动添加OSLogDestination到目标列表
    /// 3. 配置智能分类管理
    /// 4. 启用性能优化
    /// 
    /// - Parameters:
    ///   - subsystem: 子系统标识符，nil时自动从Bundle推断
    ///   - configuration: OSLog配置，nil时使用默认配置
    /// - Throws: 初始化过程中的错误
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func enableOSLogIntegration(
        subsystem: String? = nil,
        configuration: OSLogConfiguration? = nil
    ) async throws {
        // 避免重复初始化
        guard osLogIntegrator == nil else { return }
        
        let actualSubsystem = subsystem ?? Bundle.main.bundleIdentifier ?? "com.swiftybeaver.app"
        let actualConfiguration = configuration ?? OSLogConfiguration(subsystem: actualSubsystem)
        
        // 创建OSLog集成器
        let integrator = OSLogIntegrator(
            subsystem: actualSubsystem,
            categoryManager: OSLogCategoryManager(maxCategories: actualConfiguration.maxCategories),
            performanceOptimizer: OSLogPerformanceOptimizer(level: actualConfiguration.performanceLevel),
            configuration: actualConfiguration
        )
        
        osLogIntegrator = integrator
        
        // 自动添加OSLogDestination（通过适配器）
        let osLogDestination = await OSLogDestination(subsystem: actualSubsystem, category: actualConfiguration.defaultCategory)
        let osLogAdapter = OSLogDestinationAdapter(osLogDestination: osLogDestination)
        await Self.addDestination(osLogAdapter)
        
        // 配置集成器
        await integrator.configure(with: actualConfiguration)
    }
    
    /// 禁用OSLog集成功能
    /// 
    /// 此方法会：
    /// 1. 移除所有OSLogDestination
    /// 2. 重置OSLog集成器
    /// 3. 清理相关资源
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func disableOSLogIntegration() async {
        guard let integrator = osLogIntegrator else { return }
        
        // 移除OSLog相关的目标
        for destination in destinations {
            if destination is OSLogDestinationAdapter {
                Self.removeDestination(destination)
            }
        }
        
        // 重置集成器
        await integrator.reset()
        osLogIntegrator = nil
    }
    
    /// 配置OSLog集成参数
    /// 
    /// 动态更新OSLog集成的配置，支持运行时调整
    /// - Parameter configuration: 新的配置参数
    /// - Throws: 配置过程中的错误
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func configureOSLogIntegration(with configuration: OSLogConfiguration) async throws {
        guard let integrator = osLogIntegrator else {
            throw OSLogIntegrationError.configurationError("OSLog集成未启用")
        }
        
        await integrator.configure(with: configuration)
    }
    
    // MARK: - Enhanced Logging Methods with OSLog
    
    /// 发送日志到OSLog系统（仅限）
    /// 
    /// 此方法绕过常规的目标系统，直接发送到OSLog
    /// 适用于需要确保日志进入系统日志的关键场景
    /// - Parameters:
    ///   - level: 日志级别
    ///   - message: 日志消息
    ///   - file: 源文件路径
    ///   - function: 函数名
    ///   - line: 行号
    ///   - context: 可选的上下文信息
    ///   - category: 可选的分类覆盖
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func logToOSLogOnly(
        level: LogLevel,
        message: @autoclosure () -> Any,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
        context: LogContext? = nil,
        category: String? = nil
    ) async {
        guard let integrator = osLogIntegrator else { return }
        
        let entry = LogEntry.create(
            level: level,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context
        )
        
        do {
            try await integrator.logToOSLog(entry, category: category)
        } catch {
            // 错误处理：可以记录到其他目标或静默失败
            #if DEBUG
            print("OSLog发送失败: \(error.localizedDescription)")
            #endif
        }
    }
    
    /// 批量发送日志到OSLog系统
    /// 
    /// 高效的批量日志发送方法，适用于需要发送大量日志的场景
    /// - Parameter entries: 要发送的日志条目数组
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func batchLogToOSLog(_ entries: [LogEntry]) async {
        guard let integrator = osLogIntegrator else { return }
        
        do {
            try await integrator.batchLogToOSLog(entries)
        } catch {
            // 错误处理
            #if DEBUG
            print("OSLog批量发送失败: \(error.localizedDescription)")
            #endif
        }
    }
    
    // MARK: - Console.app Optimization Methods
    
    /// 为Console.app优化的日志方法
    /// 
    /// 特别优化的日志方法，确保在Console.app中有最佳的显示效果
    /// - Parameters:
    ///   - level: 日志级别
    ///   - message: 日志消息
    ///   - file: 源文件路径
    ///   - function: 函数名
    ///   - line: 行号
    ///   - metadata: 结构化元数据
    ///   - category: 可选的分类名
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func logForConsoleApp(
        level: LogLevel,
        message: @autoclosure () -> Any,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
        metadata: [String: String] = [:],
        category: String? = nil
    ) {
        // 构建Console.app友好的消息格式
        let originalMessage = String(describing: message())
        let consoleOptimizedMessage = buildConsoleOptimizedMessage(
            message: originalMessage,
            metadata: metadata,
            level: level
        )
        
        // 使用常规日志方法，但应用Console.app优化
        Task {
            await Self.logToOSLogOnly(
                level: level,
                message: consoleOptimizedMessage,
                file: file,
                function: function,
                line: line,
                context: nil,
                category: category ?? level.suggestedCategory
            )
        }
    }
    
    /// 使用结构化格式记录日志（适用于Console.app过滤和搜索）
    /// 
    /// 结构化日志便于在Console.app中进行高级搜索和过滤
    /// - Parameters:
    ///   - level: 日志级别
    ///   - event: 事件名称
    ///   - properties: 事件属性
    ///   - file: 源文件路径
    ///   - function: 函数名
    ///   - line: 行号
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func logStructuredEvent(
        level: LogLevel,
        event: String,
        properties: [String: Any] = [:],
        file: String = #file,
        function: String = #function,
        line: Int = #line
    ) {
        // 构建结构化消息
        let structuredMessage = buildStructuredEventMessage(event: event, properties: properties)
        
        Task {
            await Self.logToOSLogOnly(
                level: level,
                message: structuredMessage,
                file: file,
                function: function,
                line: line,
                context: nil,
                category: "Events"
            )
        }
    }
    
    // MARK: - Category Management
    
    /// 注册自定义分类规则
    /// 
    /// 允许应用定义特定的分类规则，实现智能分类
    /// - Parameters:
    ///   - category: 分类名称
    ///   - pattern: 匹配模式
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func registerOSLogCategory(_ category: String, for pattern: CategoryPattern) async {
        await osLogIntegrator?.registerCategory(category, for: pattern)
    }
    
    /// 获取当前活跃的OSLog分类列表
    /// 
    /// 返回当前正在使用的所有分类，便于调试和监控
    /// - Returns: 活跃分类集合
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func getActiveOSLogCategories() -> Set<String> {
        return osLogIntegrator?.categoryManager.getActiveCategories() ?? []
    }
    
    // MARK: - Performance Management
    
    /// 启用高性能模式
    /// 
    /// 在资源受限或高负载场景下优化OSLog性能
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func enableOSLogHighPerformanceMode() async {
        await osLogIntegrator?.enableHighPerformanceMode()
    }
    
    /// 启用完整功能模式
    /// 
    /// 启用所有OSLog功能特性，包括详细元数据和结构化日志
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func enableOSLogFullFeatureMode() async {
        await osLogIntegrator?.enableFullFeatureMode()
    }
    
    /// 获取OSLog性能统计信息
    /// 
    /// 提供OSLog集成的性能指标，用于监控和优化
    /// - Returns: 性能统计信息，如果未启用集成则返回nil
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func getOSLogPerformanceMetrics() async -> OSLogPerformanceMetrics? {
        return await osLogIntegrator?.getPerformanceMetrics()
    }
    
    // MARK: - Utility Methods
    
    /// 检查OSLog集成的健康状态
    /// 
    /// 全面检查OSLog集成的各个组件状态
    /// - Returns: 健康状态报告
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func checkOSLogIntegrationHealth() async -> OSLogHealthReport {
        guard let integrator = osLogIntegrator else {
            return OSLogHealthReport(
                isEnabled: false,
                componentStatus: [],
                lastError: nil,
                suggestions: ["启用OSLog集成以获取健康状态信息"]
            )
        }
        
        var componentStatus: [OSLogComponentStatus] = []
        var suggestions: [String] = []
        
        // 检查集成器状态
        let isEnabled = await integrator.isOSLogEnabled
        componentStatus.append(OSLogComponentStatus(
            component: "OSLogIntegrator",
            isHealthy: isEnabled,
            message: isEnabled ? "正常运行" : "已禁用"
        ))
        
        // 检查性能指标
        let metrics = await integrator.getPerformanceMetrics()
        let avgProcessingTime = metrics.averageProcessingTime
        let isPerformanceHealthy = avgProcessingTime < 10.0 // 10ms阈值
        
        componentStatus.append(OSLogComponentStatus(
            component: "Performance",
            isHealthy: isPerformanceHealthy,
            message: isPerformanceHealthy ? 
                "性能良好 (平均\(String(format: "%.2f", avgProcessingTime))ms)" :
                "性能较慢 (平均\(String(format: "%.2f", avgProcessingTime))ms)"
        ))
        
        if !isPerformanceHealthy {
            suggestions.append("考虑启用高性能模式以提升处理速度")
        }
        
        // 检查内存使用
        let memoryUsage = metrics.memoryUsage
        let totalMemoryMB = Double(memoryUsage.total) / 1024.0 / 1024.0
        let isMemoryHealthy = totalMemoryMB < 10.0 // 10MB阈值
        
        componentStatus.append(OSLogComponentStatus(
            component: "Memory",
            isHealthy: isMemoryHealthy,
            message: "内存使用: \(String(format: "%.2f", totalMemoryMB))MB"
        ))
        
        if !isMemoryHealthy {
            suggestions.append("内存使用较高，建议清理缓存或调整配置")
        }
        
        return OSLogHealthReport(
            isEnabled: true,
            componentStatus: componentStatus,
            lastError: nil,
            suggestions: suggestions.isEmpty ? ["OSLog集成运行状态良好"] : suggestions
        )
    }
    
    // MARK: - Private Helper Methods
    
    /// 构建Console.app优化的消息格式
    /// - Parameters:
    ///   - message: 原始消息
    ///   - metadata: 元数据
    ///   - level: 日志级别
    /// - Returns: 优化后的消息
    private static func buildConsoleOptimizedMessage(
        message: String,
        metadata: [String: String],
        level: LogLevel
    ) -> String {
        var components: [String] = []
        
        // 添加级别标识符
        components.append("[\(level.shortName)]")
        
        // 添加原始消息
        components.append(message)
        
        // 添加结构化元数据
        if !metadata.isEmpty {
            let metadataString = metadata.map { "\($0.key):\($0.value)" }.joined(separator: " ")
            components.append("{\(metadataString)}")
        }
        
        return components.joined(separator: " ")
    }
    
    /// 构建结构化事件消息
    /// - Parameters:
    ///   - event: 事件名称
    ///   - properties: 事件属性
    /// - Returns: 结构化消息
    private static func buildStructuredEventMessage(event: String, properties: [String: Any]) -> String {
        var components: [String] = []
        
        // 事件标识
        components.append("EVENT[\(event)]")
        
        // 事件属性
        if !properties.isEmpty {
            let propertiesString = properties.map { key, value in
                "\(key)=\(value)"
            }.joined(separator: " ")
            components.append("PROPS{\(propertiesString)}")
        }
        
        return components.joined(separator: " ")
    }
}

// MARK: - Associated Object Keys

/// 关联对象键，用于存储OSLog集成器实例
private var OSLogIntegratorKey: UInt8 = 0

// MARK: - Health Check Types

/// OSLog健康状态报告
public struct OSLogHealthReport: Sendable {
    /// 是否启用OSLog集成
    public let isEnabled: Bool
    
    /// 各组件状态
    public let componentStatus: [OSLogComponentStatus]
    
    /// 最后的错误信息
    public let lastError: String?
    
    /// 改进建议
    public let suggestions: [String]
    
    /// 整体健康状态
    public var overallHealth: OSLogHealthStatus {
        guard isEnabled else { return .disabled }
        
        let unhealthyComponents = componentStatus.filter { !$0.isHealthy }
        if unhealthyComponents.isEmpty {
            return .healthy
        } else if unhealthyComponents.count == componentStatus.count {
            return .critical
        } else {
            return .warning
        }
    }
}

/// OSLog组件状态
public struct OSLogComponentStatus: Sendable {
    /// 组件名称
    public let component: String
    
    /// 是否健康
    public let isHealthy: Bool
    
    /// 状态消息
    public let message: String
}

/// OSLog健康状态
public enum OSLogHealthStatus: String, Sendable {
    case healthy = "healthy"    // 健康
    case warning = "warning"    // 警告
    case critical = "critical"  // 严重问题
    case disabled = "disabled"  // 未启用
    
    /// 状态描述
    public var description: String {
        switch self {
        case .healthy:
            return "OSLog集成运行正常"
        case .warning:
            return "OSLog集成存在警告"
        case .critical:
            return "OSLog集成存在严重问题"
        case .disabled:
            return "OSLog集成未启用"
        }
    }
}

// MARK: - Convenience Methods for Common Patterns

public extension SwiftyBeaver {
    
    /// 记录网络请求日志（Console.app优化）
    /// - Parameters:
    ///   - method: HTTP方法
    ///   - url: 请求URL
    ///   - statusCode: 响应状态码
    ///   - duration: 请求耗时
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func logNetworkRequest(
        method: String,
        url: String,
        statusCode: Int? = nil,
        duration: TimeInterval? = nil
    ) {
        let level: LogLevel = (statusCode ?? 200) >= 400 ? .error : .info
        var metadata: [String: String] = [
            "method": method,
            "url": url
        ]
        
        if let statusCode = statusCode {
            metadata["status"] = "\(statusCode)"
        }
        
        if let duration = duration {
            metadata["duration"] = "\(String(format: "%.3f", duration))s"
        }
        
        let message = statusCode != nil ? 
            "网络请求完成: \(method) \(url) -> \(statusCode!)" :
            "网络请求开始: \(method) \(url)"
            
        Self.logForConsoleApp(
            level: level,
            message: message,
            metadata: metadata,
            category: "Network"
        )
    }
    
    /// 记录用户操作日志（Console.app优化）
    /// - Parameters:
    ///   - action: 操作名称
    ///   - screen: 屏幕名称
    ///   - properties: 额外属性
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func logUserAction(
        action: String,
        screen: String? = nil,
        properties: [String: String] = [:]
    ) {
        var allProperties = properties
        if let screen = screen {
            allProperties["screen"] = screen
        }
        
        var mergedProperties: [String: Any] = ["action": action]
        for (key, value) in allProperties {
            mergedProperties[key] = value
        }
        
        Self.logStructuredEvent(
            level: .info,
            event: "user_action",
            properties: mergedProperties
        )
    }
    
    /// 记录性能指标日志
    /// - Parameters:
    ///   - metric: 指标名称
    ///   - value: 指标值
    ///   - unit: 单位
    ///   - context: 上下文信息
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    static func logPerformanceMetric(
        metric: String,
        value: Double,
        unit: String = "ms",
        context: [String: String] = [:]
    ) {
        var properties: [String: Any] = [
            "metric": metric,
            "value": value,
            "unit": unit
        ]
        
        for (key, contextValue) in context {
            properties[key] = contextValue
        }
        
        Self.logStructuredEvent(
            level: .info,
            event: "performance_metric",
            properties: properties
        )
    }
}
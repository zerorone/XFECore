//
//  OSLogIntegrationProtocol.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// OSLog集成协议，定义系统日志集成的标准接口
/// 
/// 设计原理：
/// - 遵循依赖倒置原则：高层模块不依赖低层实现细节
/// - 接口隔离原则：只包含OSLog集成必需的方法
/// - 单一职责原则：专注于OSLog系统集成功能
/// - 支持测试和模拟：便于单元测试和集成测试
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public protocol OSLogIntegrationProtocol: Sendable {
    
    // MARK: - Core Integration Properties
    
    /// 子系统标识符，用于Console.app分组显示
    var subsystem: String { get }
    
    /// 当前活跃的分类管理器
    var categoryManager: OSLogCategoryManagerProtocol { get }
    
    /// 性能优化器
    var performanceOptimizer: OSLogPerformanceOptimizerProtocol { get }
    
    /// 是否启用系统日志集成
    var isOSLogEnabled: Bool { get set }
    
    // MARK: - Logging Methods
    
    /// 发送日志到系统日志框架
    /// - Parameters:
    ///   - entry: 要发送的日志条目
    ///   - category: 可选的分类覆盖
    /// - Throws: 集成过程中的错误
    func logToOSLog(_ entry: LogEntry, category: String?) async throws
    
    /// 批量发送日志到系统日志框架
    /// - Parameter entries: 要发送的日志条目数组
    /// - Throws: 批量处理过程中的错误
    func batchLogToOSLog(_ entries: [LogEntry]) async throws
    
    // MARK: - Category Management
    
    /// 为指定上下文创建或获取分类
    /// - Parameters:
    ///   - context: 日志上下文（文件路径、函数名等）
    ///   - entry: 日志条目
    /// - Returns: 动态生成的分类名称
    func getCategoryForContext(_ context: LoggingContext, entry: LogEntry) -> String
    
    /// 注册自定义分类
    /// - Parameters:
    ///   - category: 分类名称
    ///   - pattern: 匹配模式
    func registerCategory(_ category: String, for pattern: CategoryPattern)
    
    // MARK: - Performance Management
    
    /// 启用高性能模式（减少开销）
    func enableHighPerformanceMode()
    
    /// 启用完整功能模式（包含所有元数据）
    func enableFullFeatureMode()
    
    /// 获取性能统计信息
    /// - Returns: OSLog集成性能统计
    func getPerformanceMetrics() -> OSLogPerformanceMetrics
    
    // MARK: - Configuration
    
    /// 配置OSLog集成参数
    /// - Parameter config: 配置参数
    func configure(with config: OSLogConfiguration)
    
    /// 重置OSLog集成状态
    func reset() async
}

// MARK: - Supporting Types

/// 日志上下文信息，用于动态分类生成
public struct LoggingContext: Sendable, Hashable {
    
    /// 文件路径
    public let filePath: String
    
    /// 函数名
    public let functionName: String
    
    /// 模块名（从文件路径推断）
    public let moduleName: String
    
    /// 类名（从函数名推断）
    public let className: String?
    
    public init(filePath: String, functionName: String) {
        self.filePath = filePath
        self.functionName = functionName
        
        // 推断模块名（从文件路径）
        let fileName = (filePath as NSString).lastPathComponent
        let nameWithoutExtension = (fileName as NSString).deletingPathExtension
        self.moduleName = nameWithoutExtension
        
        // 推断类名（从函数名）
        if functionName.contains(".") {
            let components = functionName.components(separatedBy: ".")
            self.className = components.first
        } else {
            self.className = nil
        }
    }
}

/// 分类匹配模式
public enum CategoryPattern: Sendable, Hashable {
    
    /// 文件名匹配
    case fileName(String)
    
    /// 文件路径包含
    case filePathContains(String)
    
    /// 函数名前缀
    case functionPrefix(String)
    
    /// 类名匹配
    case className(String)
    
    /// 自定义匹配函数
    case custom(@Sendable (LoggingContext) -> Bool)
    
    /// 检查上下文是否匹配模式
    /// - Parameter context: 日志上下文
    /// - Returns: 如果匹配返回true
    public func matches(_ context: LoggingContext) -> Bool {
        switch self {
        case .fileName(let name):
            return context.moduleName.caseInsensitiveCompare(name) == .orderedSame
            
        case .filePathContains(let substring):
            return context.filePath.localizedCaseInsensitiveContains(substring)
            
        case .functionPrefix(let prefix):
            return context.functionName.hasPrefix(prefix)
            
        case .className(let name):
            return context.className?.caseInsensitiveCompare(name) == .orderedSame
            
        case .custom(let matcher):
            return matcher(context)
        }
    }
    
    // MARK: - Hashable Implementation
    
    public static func == (lhs: CategoryPattern, rhs: CategoryPattern) -> Bool {
        switch (lhs, rhs) {
        case (.fileName(let lhsName), .fileName(let rhsName)):
            return lhsName == rhsName
        case (.filePathContains(let lhsPath), .filePathContains(let rhsPath)):
            return lhsPath == rhsPath
        case (.functionPrefix(let lhsPrefix), .functionPrefix(let rhsPrefix)):
            return lhsPrefix == rhsPrefix
        case (.className(let lhsClass), .className(let rhsClass)):
            return lhsClass == rhsClass
        case (.custom(_), .custom(_)):
            return false // 函数类型无法比较
        default:
            return false
        }
    }
    
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .fileName(let name):
            hasher.combine("fileName")
            hasher.combine(name)
        case .filePathContains(let path):
            hasher.combine("filePathContains")
            hasher.combine(path)
        case .functionPrefix(let prefix):
            hasher.combine("functionPrefix")
            hasher.combine(prefix)
        case .className(let className):
            hasher.combine("className")
            hasher.combine(className)
        case .custom(_):
            hasher.combine("custom")
        }
    }
}

/// OSLog配置参数
public struct OSLogConfiguration: Sendable, Codable {
    
    /// 子系统标识符
    public let subsystem: String
    
    /// 默认分类名称
    public let defaultCategory: String
    
    /// 是否启用智能分类
    public let enableSmartCategorization: Bool
    
    /// 是否包含元数据
    public let includeMetadata: Bool
    
    /// 是否使用结构化日志
    public let useStructuredLogging: Bool
    
    /// 最大分类数量（防止内存泄漏）
    public let maxCategories: Int
    
    /// 性能优化级别
    public let performanceLevel: PerformanceLevel
    
    /// 批处理配置
    public let batchConfig: BatchConfiguration
    
    public init(
        subsystem: String,
        defaultCategory: String = "General",
        enableSmartCategorization: Bool = true,
        includeMetadata: Bool = true,
        useStructuredLogging: Bool = true,
        maxCategories: Int = 50,
        performanceLevel: PerformanceLevel = .balanced,
        batchConfig: BatchConfiguration = BatchConfiguration()
    ) {
        self.subsystem = subsystem
        self.defaultCategory = defaultCategory
        self.enableSmartCategorization = enableSmartCategorization
        self.includeMetadata = includeMetadata
        self.useStructuredLogging = useStructuredLogging
        self.maxCategories = maxCategories
        self.performanceLevel = performanceLevel
        self.batchConfig = batchConfig
    }
}

/// 性能优化级别
public enum PerformanceLevel: String, Sendable, Codable, CaseIterable {
    
    /// 高性能模式：最少开销，基础功能
    case highPerformance = "high_performance"
    
    /// 平衡模式：性能与功能平衡
    case balanced = "balanced"
    
    /// 完整功能模式：所有功能，较高开销
    case fullFeature = "full_feature"
    
    /// 调试模式：包含所有调试信息
    case debug = "debug"
}

/// 批处理配置
public struct BatchConfiguration: Sendable, Codable {
    
    /// 批处理大小
    public let batchSize: Int
    
    /// 批处理超时（秒）
    public let batchTimeout: TimeInterval
    
    /// 是否启用批处理
    public let enableBatching: Bool
    
    /// 最大队列大小
    public let maxQueueSize: Int
    
    public init(
        batchSize: Int = 50,
        batchTimeout: TimeInterval = 1.0,
        enableBatching: Bool = true,
        maxQueueSize: Int = 1000
    ) {
        self.batchSize = batchSize
        self.batchTimeout = batchTimeout
        self.enableBatching = enableBatching
        self.maxQueueSize = maxQueueSize
    }
}

/// OSLog性能统计信息
public struct OSLogPerformanceMetrics: Sendable, Codable {
    
    /// 总处理日志数量
    public let totalProcessed: Int
    
    /// 平均处理时间（毫秒）
    public let averageProcessingTime: Double
    
    /// 批处理统计
    public let batchStats: BatchStats
    
    /// 分类缓存命中率
    public let categoryCacheHitRate: Double
    
    /// 内存使用情况
    public let memoryUsage: OSLogMemoryUsage
    
    /// 错误统计
    public let errorCount: Int
    
    /// 最后更新时间
    public let lastUpdated: Date
    
    public init(
        totalProcessed: Int = 0,
        averageProcessingTime: Double = 0.0,
        batchStats: BatchStats = BatchStats(),
        categoryCacheHitRate: Double = 0.0,
        memoryUsage: OSLogMemoryUsage = OSLogMemoryUsage(),
        errorCount: Int = 0,
        lastUpdated: Date = Date()
    ) {
        self.totalProcessed = totalProcessed
        self.averageProcessingTime = averageProcessingTime
        self.batchStats = batchStats
        self.categoryCacheHitRate = categoryCacheHitRate
        self.memoryUsage = memoryUsage
        self.errorCount = errorCount
        self.lastUpdated = lastUpdated
    }
}

/// 批处理统计
public struct BatchStats: Sendable, Codable {
    
    /// 批处理数量
    public let batchCount: Int
    
    /// 平均批大小
    public let averageBatchSize: Double
    
    /// 批处理成功率
    public let successRate: Double
    
    public init(
        batchCount: Int = 0,
        averageBatchSize: Double = 0.0,
        successRate: Double = 0.0
    ) {
        self.batchCount = batchCount
        self.averageBatchSize = averageBatchSize
        self.successRate = successRate
    }
}

/// OSLog内存使用统计
public struct OSLogMemoryUsage: Sendable, Codable {
    
    /// 分类缓存使用的内存（字节）
    public let categoryCache: Int
    
    /// 批处理队列使用的内存（字节）
    public let batchQueue: Int
    
    /// 总内存使用（字节）
    public let total: Int
    
    public init(
        categoryCache: Int = 0,
        batchQueue: Int = 0,
        total: Int = 0
    ) {
        self.categoryCache = categoryCache
        self.batchQueue = batchQueue
        self.total = total
    }
}

// MARK: - Supporting Protocols

/// 分类管理协议
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public protocol OSLogCategoryManagerProtocol: Sendable {
    
    /// 为上下文获取分类
    func getCategory(for context: LoggingContext, entry: LogEntry) -> String
    
    /// 注册自定义分类规则
    func registerCategory(_ category: String, for pattern: CategoryPattern)
    
    /// 清理未使用的分类缓存
    func cleanupUnusedCategories()
    
    /// 获取所有活跃分类
    func getActiveCategories() -> Set<String>
}

/// 性能优化协议
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public protocol OSLogPerformanceOptimizerProtocol: Sendable {
    
    /// 优化日志条目处理
    func optimizeEntry(_ entry: LogEntry) -> LogEntry
    
    /// 批量优化处理
    func optimizeBatch(_ entries: [LogEntry]) -> [LogEntry]
    
    /// 获取性能统计
    func getMetrics() -> OSLogPerformanceMetrics
    
    /// 重置性能统计
    func resetMetrics()
}
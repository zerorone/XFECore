//
//  LogLevel+OSLog.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// LogLevel与OSLog系统的集成扩展
/// 
/// 设计原理：
/// - 单一职责原则：专门负责LogLevel与OSLog的映射和转换
/// - 开闭原则：通过扩展添加新功能，不修改原有LogLevel定义
/// - 里氏替换原则：保持LogLevel原有行为的同时增加OSLog功能
/// - 接口隔离原则：只包含OSLog相关的扩展方法
/// - 依赖倒置原则：依赖OSLog抽象而非具体实现
/// 
/// 功能特性：
/// - 精确的LogLevel到OSLogType映射
/// - Console.app优化的显示格式
/// - 级别过滤和判断优化
/// - 系统日志最佳实践支持
@available(iOS 10.0, macOS 10.12, tvOS 10.0, watchOS 3.0, *)
public extension LogLevel {
    
    // MARK: - OSLog Type Mapping
    
    /// 转换为os.log对应的日志类型
    /// 
    /// 映射规则：
    /// - verbose/debug → .debug：开发时详细信息
    /// - info → .info：一般信息记录
    /// - warning → .default：警告和注意事项
    /// - error → .error：错误信息
    /// - critical/fault → .fault：严重错误和系统故障
    var osLogType: OSLogType {
        switch self {
        case .verbose, .debug:
            return .debug
        case .info:
            return .info
        case .warning:
            return .default
        case .error:
            return .error
        case .critical, .fault:
            return .fault
        }
    }
    
    /// 从OSLogType创建LogLevel
    /// - Parameter osLogType: os.log日志类型
    /// - Returns: 对应的SwiftyBeaver日志级别
    static func from(osLogType: OSLogType) -> LogLevel {
        switch osLogType {
        case .debug:
            return .debug
        case .info:
            return .info
        case .default:
            return .warning
        case .error:
            return .error
        case .fault:
            return .fault
        default:
            return .info // 安全的默认值
        }
    }
    
    // MARK: - Console.app Display Optimization
    
    /// Console.app中的显示优先级
    /// 数值越高，在Console.app中越容易被注意到
    var consoleDisplayPriority: Int {
        switch self {
        case .verbose:
            return 1
        case .debug:
            return 2
        case .info:
            return 3
        case .warning:
            return 4
        case .error:
            return 5
        case .critical:
            return 6
        case .fault:
            return 7
        }
    }
    
    /// Console.app中的显示颜色提示
    /// 提供语义化的颜色建议，便于在Console.app中识别
    var consoleColorHint: ConsoleColorHint {
        switch self {
        case .verbose:
            return .gray
        case .debug:
            return .blue
        case .info:
            return .green
        case .warning:
            return .yellow
        case .error:
            return .red
        case .critical:
            return .purple
        case .fault:
            return .redBackground
        }
    }
    
    /// Console.app搜索过滤器建议
    /// 提供在Console.app中快速过滤的查询字符串
    var consoleFilterQuery: String {
        switch self {
        case .verbose:
            return "eventType:logEvent AND messageType:debug"
        case .debug:
            return "eventType:logEvent AND messageType:debug"
        case .info:
            return "eventType:logEvent AND messageType:info"
        case .warning:
            return "eventType:logEvent AND messageType:default"
        case .error:
            return "eventType:logEvent AND messageType:error"
        case .critical, .fault:
            return "eventType:logEvent AND messageType:fault"
        }
    }
    
    // MARK: - OSLog Performance Optimization
    
    /// 是否应该在高性能模式下记录此级别的日志
    /// 高性能模式下，某些级别的日志可能被跳过以提升性能
    /// - Parameter performanceLevel: 当前性能级别
    /// - Returns: 如果应该记录返回true
    func shouldLogInPerformanceMode(_ performanceLevel: PerformanceLevel) -> Bool {
        switch performanceLevel {
        case .highPerformance:
            // 高性能模式：只记录警告及以上级别
            return self >= .warning
            
        case .balanced:
            // 平衡模式：记录info及以上级别
            return self >= .info
            
        case .fullFeature:
            // 完整功能模式：记录debug及以上级别
            return self >= .debug
            
        case .debug:
            // 调试模式：记录所有级别
            return true
        }
    }
    
    /// 获取级别对应的内存使用权重
    /// 用于内存压力下的日志优先级排序
    var memoryWeight: Double {
        switch self {
        case .verbose:
            return 0.1
        case .debug:
            return 0.3
        case .info:
            return 0.5
        case .warning:
            return 0.7
        case .error:
            return 0.9
        case .critical:
            return 1.0
        case .fault:
            return 1.2
        }
    }
    
    // MARK: - OSLog Integration Helpers
    
    /// 是否应该包含私有数据保护
    /// 在支持的平台上，敏感级别的日志应该使用私有数据保护
    @available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
    var shouldUsePrivateDataProtection: Bool {
        switch self {
        case .verbose, .debug:
            return false // 调试信息通常不包含敏感数据
        case .info:
            return false // 一般信息通常是公开的
        case .warning:
            return true  // 警告可能包含敏感的系统状态信息
        case .error, .critical, .fault:
            return true  // 错误信息可能包含敏感的内部状态
        }
    }
    
    /// 获取推荐的批量处理大小
    /// 不同级别的日志有不同的批量处理策略
    var recommendedBatchSize: Int {
        switch self {
        case .verbose:
            return 100 // verbose日志数量大，适合大批量处理
        case .debug:
            return 50  // debug日志较多，中等批量处理
        case .info:
            return 30  // info日志适中，小批量处理
        case .warning:
            return 20  // warning日志需要及时处理
        case .error:
            return 10  // error日志需要快速处理
        case .critical, .fault:
            return 1   // 关键日志立即处理，不批量
        }
    }
    
    /// 获取级别对应的处理超时时间（秒）
    /// 高优先级日志应该有更短的处理超时时间
    var processingTimeout: TimeInterval {
        switch self {
        case .verbose:
            return 10.0 // 最长超时
        case .debug:
            return 5.0
        case .info:
            return 3.0
        case .warning:
            return 2.0
        case .error:
            return 1.0
        case .critical, .fault:
            return 0.5  // 最短超时，紧急处理
        }
    }
    
    // MARK: - Level Filtering Optimization
    
    /// 检查当前级别是否应该在指定的最小级别下被记录
    /// 优化版本的shouldLog方法，针对OSLog使用场景优化
    /// - Parameters:
    ///   - minLevel: 最小日志级别
    ///   - context: 可选的上下文信息，用于更细粒度的过滤
    /// - Returns: 如果应该记录返回true
    func shouldLogToOSLog(minLevel: LogLevel, context: OSLogContext? = nil) -> Bool {
        // 基础级别检查
        guard self >= minLevel else { return false }
        
        // 上下文相关的额外检查
        if let context = context {
            // 在内存压力下，提高过滤门槛
            if context.memoryPressureLevel == .high && self < .warning {
                return false
            }
            
            if context.memoryPressureLevel == .critical && self < .error {
                return false
            }
            
            // 在高频场景下，减少verbose和debug日志
            if context.isHighFrequencyContext && self <= .debug {
                return false
            }
            
            // 在生产环境中，更严格的级别控制
            if context.isProductionEnvironment && self < .info {
                return false
            }
        }
        
        return true
    }
    
    // MARK: - Category Suggestions
    
    /// 根据日志级别建议Console.app分类
    /// 不同级别的日志在Console.app中可能需要不同的分类策略
    var suggestedCategory: String {
        switch self {
        case .verbose, .debug:
            return "Debug"
        case .info:
            return "General"
        case .warning:
            return "Warnings"
        case .error:
            return "Errors"
        case .critical, .fault:
            return "Critical"
        }
    }
    
    /// 获取级别相关的子系统建议
    /// 某些级别的日志可能需要特定的子系统标识
    /// - Parameter baseSubsystem: 基础子系统标识
    /// - Returns: 建议的子系统标识
    func suggestedSubsystem(baseSubsystem: String) -> String {
        switch self {
        case .critical, .fault:
            return "\(baseSubsystem).critical"
        case .error:
            return "\(baseSubsystem).errors"
        default:
            return baseSubsystem
        }
    }
}

// MARK: - Supporting Types

/// Console.app颜色提示枚举
public enum ConsoleColorHint: String, CaseIterable, Sendable {
    case gray = "gray"
    case blue = "blue"
    case green = "green"
    case yellow = "yellow"
    case red = "red"
    case purple = "purple"
    case redBackground = "red_background"
    
    /// 对应的ANSI颜色代码（用于控制台输出）
    var ansiColorCode: String {
        switch self {
        case .gray:
            return "\u{001B}[37m"
        case .blue:
            return "\u{001B}[36m"
        case .green:
            return "\u{001B}[32m"
        case .yellow:
            return "\u{001B}[33m"
        case .red:
            return "\u{001B}[31m"
        case .purple:
            return "\u{001B}[35m"
        case .redBackground:
            return "\u{001B}[41m"
        }
    }
}

/// OSLog上下文信息，用于更精细的日志控制
public struct OSLogContext: Sendable {
    
    /// 内存压力级别
    public let memoryPressureLevel: OSLogMemoryPressureLevel
    
    /// 是否为高频上下文
    public let isHighFrequencyContext: Bool
    
    /// 是否为生产环境
    public let isProductionEnvironment: Bool
    
    /// 当前子系统标识
    public let subsystem: String
    
    /// 当前分类
    public let category: String
    
    public init(
        memoryPressureLevel: OSLogMemoryPressureLevel = .normal,
        isHighFrequencyContext: Bool = false,
        isProductionEnvironment: Bool = false,
        subsystem: String,
        category: String
    ) {
        self.memoryPressureLevel = memoryPressureLevel
        self.isHighFrequencyContext = isHighFrequencyContext
        self.isProductionEnvironment = isProductionEnvironment
        self.subsystem = subsystem
        self.category = category
    }
}

/// OSLog内存压力级别
public enum OSLogMemoryPressureLevel: String, CaseIterable, Sendable {
    case normal = "normal"
    case moderate = "moderate"  
    case high = "high"
    case critical = "critical"
}

// MARK: - Level Set Extensions

public extension Set where Element == LogLevel {
    
    /// 转换为OSLogType集合
    var osLogTypes: Set<OSLogType> {
        return Set(self.map { $0.osLogType })
    }
    
    /// 获取最高优先级的级别
    var highestPriority: LogLevel? {
        return self.max()
    }
    
    /// 获取最低优先级的级别
    var lowestPriority: LogLevel? {
        return self.min()
    }
    
    /// 检查集合是否包含错误级别的日志
    var containsErrorLevel: Bool {
        return self.contains { $0.isError }
    }
    
    /// 检查集合是否包含关键级别的日志
    var containsCriticalLevel: Bool {
        return self.contains { $0.isCritical }
    }
    
    /// 过滤出适合在高性能模式下记录的级别
    /// - Parameter performanceLevel: 性能级别
    /// - Returns: 过滤后的级别集合
    func filterForPerformanceMode(_ performanceLevel: PerformanceLevel) -> Set<LogLevel> {
        return Set(self.filter { $0.shouldLogInPerformanceMode(performanceLevel) })
    }
}

// MARK: - Array Extensions for Batch Processing

public extension Array where Element == LogLevel {
    
    /// 按Console.app显示优先级排序
    /// - Parameter ascending: 是否升序排列，默认为false（降序，高优先级在前）
    /// - Returns: 排序后的数组
    func sortedByConsoleDisplayPriority(ascending: Bool = false) -> [LogLevel] {
        return self.sorted { lhs, rhs in
            if ascending {
                return lhs.consoleDisplayPriority < rhs.consoleDisplayPriority
            } else {
                return lhs.consoleDisplayPriority > rhs.consoleDisplayPriority
            }
        }
    }
    
    /// 按内存权重排序
    /// - Parameter ascending: 是否升序排列，默认为false（降序，高权重在前）
    /// - Returns: 排序后的数组
    func sortedByMemoryWeight(ascending: Bool = false) -> [LogLevel] {
        return self.sorted { lhs, rhs in
            if ascending {
                return lhs.memoryWeight < rhs.memoryWeight
            } else {
                return lhs.memoryWeight > rhs.memoryWeight
            }
        }
    }
    
    /// 计算推荐的批量处理大小
    /// 基于数组中所有级别的推荐批量大小计算平均值
    /// - Returns: 推荐的批量大小
    func recommendedBatchSize() -> Int {
        guard !isEmpty else { return 50 }
        
        let totalRecommendedSize = self.map { $0.recommendedBatchSize }.reduce(0, +)
        return totalRecommendedSize / count
    }
    
    /// 计算最短的处理超时时间
    /// 取数组中所有级别的最短超时时间，确保及时处理高优先级日志
    /// - Returns: 最短超时时间
    func shortestProcessingTimeout() -> TimeInterval {
        guard !isEmpty else { return 5.0 }
        
        return self.map { $0.processingTimeout }.min() ?? 5.0
    }
}
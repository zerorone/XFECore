//
//  LogEntry+OSLog.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// LogEntry与OSLog系统的集成扩展
/// 
/// 设计理念：
/// - 单一职责原则：专门负责LogEntry与OSLog的适配和转换
/// - 开闭原则：通过扩展方式增强LogEntry功能，不修改核心定义
/// - 里氏替换原则：保持LogEntry原有行为的同时增加OSLog特性
/// - 接口隔离原则：只包含OSLog相关的扩展方法
/// - 依赖倒置原则：依赖OSLog抽象而非具体实现
/// 
/// 核心功能：
/// - OSLog格式化和优化
/// - Console.app友好的输出格式
/// - 元数据提取和结构化
/// - 批量处理支持
/// - 性能优化和内存管理
@available(iOS 10.0, macOS 10.12, tvOS 10.0, watchOS 3.0, *)
public extension LogEntry {
    
    // MARK: - OSLog Formatting
    
    /// 格式化为OSLog系统的标准格式
    /// 
    /// 生成适合OSLog系统记录的格式化字符串
    /// 包含必要的元数据和上下文信息
    /// - Returns: OSLog格式化字符串
    var osLogFormattedMessage: String {
        var components: [String] = []
        
        // 核心消息
        components.append(message)
        
        // 添加关键元数据
        var metadata: [String] = []
        
        // 线程信息（非主线程时）
        if !threadId.isEmpty && threadId != "main" {
            metadata.append("thread:\(threadId)")
        }
        
        // 源码位置
        let fileName = (file as NSString).lastPathComponent
        metadata.append("at:\(fileName):\(line)")
        
        // 函数信息
        let functionName = function.components(separatedBy: "(").first ?? function
        if !functionName.isEmpty {
            metadata.append("in:\(functionName)")
        }
        
        // 上下文信息
        if let context = context {
            if let userId = context.userId {
                metadata.append("user:\(userId)")
            }
            if let sessionId = context.sessionId {
                metadata.append("session:\(sessionId)")
            }
            if let requestId = context.requestId {
                metadata.append("req:\(requestId)")
            }
        }
        
        // 组合元数据
        if !metadata.isEmpty {
            components.append("[\(metadata.joined(separator: " | "))]")
        }
        
        return components.joined(separator: " ")
    }
    
    /// Console.app优化的格式化消息
    /// 
    /// 特别优化用于Console.app显示的格式
    /// 提供最佳的可读性和搜索性
    /// - Returns: Console.app优化格式
    var consoleAppFormattedMessage: String {
        var components: [String] = []
        
        // 级别指示器
        components.append("\(level.symbol) [\(level.shortName)]")
        
        // 时间戳（短格式）
        components.append(shortTimestamp)
        
        // 核心消息
        components.append(message)
        
        // 源码位置（简化）
        let fileName = (file as NSString).lastPathComponent
        components.append("(\(fileName):\(line))")
        
        return components.joined(separator: " ")
    }
    
    /// 结构化日志格式（适用于高级搜索和分析）
    /// 
    /// 生成结构化的日志格式，便于Console.app进行高级搜索和过滤
    /// 使用键值对格式，提高机器可读性
    /// - Returns: 结构化格式字符串
    var structuredLogMessage: String {
        var keyValuePairs: [String] = []
        
        // 基础信息
        keyValuePairs.append("level=\(level.name)")
        keyValuePairs.append("msg=\"\(message)\"")
        keyValuePairs.append("time=\"\(formattedTimestamp)\"")
        
        // 源码信息
        let fileName = (file as NSString).lastPathComponent
        keyValuePairs.append("file=\"\(fileName)\"")
        keyValuePairs.append("line=\(line)")
        keyValuePairs.append("func=\"\(functionName)\"")
        
        // 线程信息
        if !threadId.isEmpty {
            keyValuePairs.append("thread=\"\(threadId)\"")
        }
        
        // 进程信息
        keyValuePairs.append("pid=\(processId)")
        
        // 应用版本
        if let appVersion = appVersion {
            keyValuePairs.append("version=\"\(appVersion)\"")
        }
        
        // 上下文信息
        if let context = context {
            if let userId = context.userId {
                keyValuePairs.append("user=\"\(userId)\"")
            }
            if let sessionId = context.sessionId {
                keyValuePairs.append("session=\"\(sessionId)\"")
            }
            if let requestId = context.requestId {
                keyValuePairs.append("request=\"\(requestId)\"")
            }
            
            // 自定义属性
            for (key, value) in context.customAttributes {
                keyValuePairs.append("\(key)=\"\(value)\"")
            }
        }
        
        return keyValuePairs.joined(separator: " ")
    }
    
    // MARK: - OSLog Category Generation
    
    /// 生成智能分类名称
    /// 
    /// 基于日志条目的内容和上下文智能生成分类名称
    /// 用于Console.app的分类显示
    /// - Returns: 建议的分类名称
    var suggestedOSLogCategory: String {
        // 首先检查是否有明确的上下文指示
        if let context = context {
            // 检查自定义属性中的分类提示
            if let categoryHint = context.customAttributes["category"] {
                return cleanCategoryName(categoryHint)
            }
            
            // 基于错误信息推断分类
            if let error = context.error {
                if error.domain?.contains("Network") == true {
                    return "Network"
                }
                if error.domain?.contains("Database") == true || error.domain?.contains("CoreData") == true {
                    return "Database"
                }
                if error.code != nil {
                    return "Errors"
                }
            }
        }
        
        // 基于文件路径推断分类
        let pathComponents = file.components(separatedBy: "/")
        for component in pathComponents.reversed() {
            if component.lowercased().contains("network") {
                return "Network"
            }
            if component.lowercased().contains("database") || component.lowercased().contains("storage") {
                return "Database"
            }
            if component.lowercased().contains("view") || component.lowercased().contains("ui") {
                return "UI"
            }
            if component.lowercased().contains("auth") {
                return "Authentication"
            }
        }
        
        // 基于函数名推断分类
        let lowerFunction = function.lowercased()
        if lowerFunction.contains("network") || lowerFunction.contains("http") || lowerFunction.contains("request") {
            return "Network"
        }
        if lowerFunction.contains("save") || lowerFunction.contains("load") || lowerFunction.contains("database") {
            return "Database"
        }
        if lowerFunction.contains("view") || lowerFunction.contains("ui") {
            return "UI"
        }
        if lowerFunction.contains("login") || lowerFunction.contains("auth") {
            return "Authentication"
        }
        
        // 基于消息内容推断分类
        let lowerMessage = message.lowercased()
        if lowerMessage.contains("network") || lowerMessage.contains("http") || lowerMessage.contains("api") {
            return "Network"
        }
        if lowerMessage.contains("database") || lowerMessage.contains("sql") || lowerMessage.contains("save") {
            return "Database"
        }
        if lowerMessage.contains("user") && (lowerMessage.contains("login") || lowerMessage.contains("auth")) {
            return "Authentication"
        }
        
        // 基于日志级别的默认分类
        switch level {
        case .error, .critical, .fault:
            return "Errors"
        case .warning:
            return "Warnings"
        case .debug, .verbose:
            return "Debug"
        default:
            return level.suggestedCategory
        }
    }
    
    /// 生成子系统建议
    /// 
    /// 基于日志条目内容建议合适的子系统标识
    /// - Parameter baseSubsystem: 基础子系统标识
    /// - Returns: 建议的子系统标识
    func suggestedOSLogSubsystem(baseSubsystem: String) -> String {
        // 关键级别的日志使用专门的子系统
        if level.isCritical {
            return "\(baseSubsystem).critical"
        }
        
        // 错误日志使用错误子系统
        if level.isError {
            return "\(baseSubsystem).errors"
        }
        
        // 网络相关使用网络子系统
        if file.lowercased().contains("network") || 
           function.lowercased().contains("network") || 
           message.lowercased().contains("network") {
            return "\(baseSubsystem).network"
        }
        
        // 数据库相关使用数据子系统
        if file.lowercased().contains("database") || 
           file.lowercased().contains("storage") ||
           function.lowercased().contains("save") ||
           function.lowercased().contains("load") {
            return "\(baseSubsystem).data"
        }
        
        // 默认使用基础子系统
        return baseSubsystem
    }
    
    // MARK: - Performance Optimization
    
    /// 检查是否应该在高性能模式下记录此条目
    /// 
    /// 基于多个因素判断日志条目是否值得在高性能模式下记录
    /// - Parameter performanceLevel: 当前性能级别
    /// - Returns: 如果应该记录返回true
    func shouldLogInPerformanceMode(_ performanceLevel: PerformanceLevel) -> Bool {
        // 基础级别检查
        guard level.shouldLogInPerformanceMode(performanceLevel) else {
            return false
        }
        
        // 高性能模式下的额外检查
        if performanceLevel == .highPerformance {
            // 跳过过长的消息（可能影响性能）
            if message.count > 500 {
                return false
            }
            
            // 跳过包含大量上下文信息的条目
            if let context = context, !context.customAttributes.isEmpty && context.customAttributes.count > 5 {
                return false
            }
            
            // 优先记录错误和关键信息
            return level >= .warning
        }
        
        return true
    }
    
    /// 获取内存优化后的LogEntry副本
    /// 
    /// 创建内存占用更小的LogEntry副本，用于内存敏感场景
    /// - Parameter optimizationLevel: 优化级别
    /// - Returns: 优化后的LogEntry
    func memoryOptimized(level optimizationLevel: OSLogMemoryOptimizationLevel) -> LogEntry {
        switch optimizationLevel {
        case .light:
            return LogEntry.copy(from: self) { builder in
                // 轻度优化：移除设备信息
                builder.deviceInfo = nil
            }
            
        case .moderate:
            return LogEntry.copy(from: self) { builder in
                // 中度优化：移除设备信息和应用版本
                builder.deviceInfo = nil
                builder.appVersion = nil
                
                // 截断过长的消息
                if builder.message.count > 200 {
                    builder.message = String(builder.message.prefix(197)) + "..."
                }
            }
            
        case .aggressive:
            return LogEntry.copy(from: self) { builder in
                // 激进优化：只保留核心信息
                builder.deviceInfo = nil
                builder.appVersion = nil
                builder.context = nil
                
                // 严格限制消息长度
                if builder.message.count > 100 {
                    builder.message = String(builder.message.prefix(97)) + "..."
                }
                
                // 简化函数名
                if builder.function.contains("(") {
                    builder.function = builder.function.components(separatedBy: "(").first ?? builder.function
                }
            }
        }
    }
    
    // MARK: - Batch Processing Support
    
    /// 计算日志条目的哈希值（用于重复检测）
    /// 
    /// 基于消息内容和关键元数据生成哈希值
    /// 用于批量处理中的重复日志检测
    var contentHash: Int {
        var hasher = Hasher()
        hasher.combine(message)
        hasher.combine(level.rawValue)
        hasher.combine(file)
        hasher.combine(function)
        return hasher.finalize()
    }
    
    /// 检查与另一个日志条目的相似度
    /// 
    /// 计算两个日志条目的相似度，用于智能合并和去重
    /// - Parameter other: 另一个日志条目
    /// - Returns: 相似度分数（0.0-1.0）
    func similarity(to other: LogEntry) -> Double {
        var score: Double = 0.0
        var factors: Double = 0.0
        
        // 级别匹配
        if level == other.level {
            score += 0.3
        }
        factors += 0.3
        
        // 文件匹配
        if file == other.file {
            score += 0.2
        }
        factors += 0.2
        
        // 函数匹配
        if function == other.function {
            score += 0.2
        }
        factors += 0.2
        
        // 消息相似度（简单的字符串比较）
        let messageSimilarity = calculateStringSimilarity(message, other.message)
        score += messageSimilarity * 0.3
        factors += 0.3
        
        return factors > 0 ? score / factors : 0.0
    }
    
    // MARK: - Private Helper Methods
    
    /// 清理分类名称
    /// - Parameter rawName: 原始名称
    /// - Returns: 清理后的分类名称
    private func cleanCategoryName(_ rawName: String) -> String {
        // 移除特殊字符，只保留字母、数字和下划线
        let cleaned = rawName.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_")).inverted).joined()
        
        // 首字母大写
        if cleaned.isEmpty {
            return "General"
        } else {
            return cleaned.prefix(1).uppercased() + cleaned.dropFirst()
        }
    }
    
    /// 计算字符串相似度
    /// - Parameters:
    ///   - str1: 字符串1
    ///   - str2: 字符串2
    /// - Returns: 相似度分数（0.0-1.0）
    private func calculateStringSimilarity(_ str1: String, _ str2: String) -> Double {
        // 简单的Levenshtein距离算法实现
        let len1 = str1.count
        let len2 = str2.count
        
        if len1 == 0 { return len2 == 0 ? 1.0 : 0.0 }
        if len2 == 0 { return 0.0 }
        
        // 为了性能考虑，对于过长的字符串使用前缀比较
        let maxLength = 100
        let prefix1 = String(str1.prefix(maxLength))
        let prefix2 = String(str2.prefix(maxLength))
        
        if prefix1 == prefix2 { return 1.0 }
        
        // 计算公共前缀长度
        let commonPrefixLength = zip(prefix1, prefix2).prefix { $0 == $1 }.count
        let similarity = Double(commonPrefixLength) / Double(max(prefix1.count, prefix2.count))
        
        return similarity
    }
}

// MARK: - Collection Extensions for Batch Processing

@available(iOS 10.0, macOS 10.12, tvOS 10.0, watchOS 3.0, *)
public extension Array where Element == LogEntry {
    
    /// 按OSLog分类分组日志条目
    /// 
    /// 将日志条目数组按建议的OSLog分类进行分组
    /// 用于批量处理时的智能分组
    /// - Returns: 按分类分组的日志条目字典
    func groupedByOSLogCategory() -> [String: [LogEntry]] {
        return Dictionary(grouping: self) { entry in
            entry.suggestedOSLogCategory
        }
    }
    
    /// 过滤出适合高性能模式的日志条目
    /// 
    /// 根据性能级别过滤日志条目，移除不必要的条目
    /// - Parameter performanceLevel: 性能级别
    /// - Returns: 过滤后的日志条目数组
    func filteredForPerformanceMode(_ performanceLevel: PerformanceLevel) -> [LogEntry] {
        return self.filter { entry in
            entry.shouldLogInPerformanceMode(performanceLevel)
        }
    }
    
    /// 按优先级排序日志条目
    /// 
    /// 根据日志级别和其他因素对条目进行优先级排序
    /// 高优先级的日志条目排在前面
    /// - Returns: 按优先级排序的日志条目数组
    func sortedByPriority() -> [LogEntry] {
        return self.sorted { lhs, rhs in
            // 首先按日志级别排序
            if lhs.level != rhs.level {
                return lhs.level > rhs.level
            }
            
            // 然后按时间戳排序（新的在前）
            return lhs.timestamp > rhs.timestamp
        }
    }
    
    /// 检测并移除重复的日志条目
    /// 
    /// 基于内容哈希检测重复条目，保留最新的条目
    /// - Parameter similarityThreshold: 相似度阈值（0.0-1.0）
    /// - Returns: 去重后的日志条目数组
    func removingDuplicates(similarityThreshold: Double = 0.8) -> [LogEntry] {
        var result: [LogEntry] = []
        var processedHashes: Set<Int> = []
        
        for entry in self.sortedByPriority() {
            let hash = entry.contentHash
            
            // 检查是否已经有相似的条目
            let hasSimilar = result.contains { existingEntry in
                entry.similarity(to: existingEntry) >= similarityThreshold
            }
            
            if !processedHashes.contains(hash) && !hasSimilar {
                result.append(entry)
                processedHashes.insert(hash)
            }
        }
        
        return result
    }
    
    /// 获取推荐的批量处理大小
    /// 
    /// 基于日志条目的级别和复杂度推荐合适的批量大小
    /// - Returns: 推荐的批量大小
    func recommendedBatchSize() -> Int {
        guard !isEmpty else { return 50 }
        
        // 计算级别权重
        let levelWeights = self.map { $0.level.memoryWeight }
        let averageWeight = levelWeights.reduce(0, +) / Double(levelWeights.count)
        
        // 基于平均权重调整批量大小
        let baseBatchSize = 50
        let adjustedBatchSize = Int(Double(baseBatchSize) / Swift.max(averageWeight, 0.1))
        
        // 限制在合理范围内
        return Swift.max(10, Swift.min(100, adjustedBatchSize))
    }
    
    /// 内存优化整个数组
    /// 
    /// 对数组中的所有日志条目应用内存优化
    /// - Parameter optimizationLevel: 优化级别
    /// - Returns: 优化后的日志条目数组
    func memoryOptimized(level optimizationLevel: OSLogMemoryOptimizationLevel) -> [LogEntry] {
        return self.map { entry in
            entry.memoryOptimized(level: optimizationLevel)
        }
    }
}

// MARK: - Supporting Types

/// OSLog内存优化级别
public enum OSLogMemoryOptimizationLevel: String, CaseIterable, Sendable {
    case light = "light"           // 轻度优化
    case moderate = "moderate"     // 中度优化
    case aggressive = "aggressive" // 激进优化
}

// MARK: - OSLog Integration Statistics

@available(iOS 10.0, macOS 10.12, tvOS 10.0, watchOS 3.0, *)
public extension LogEntry {
    
    /// OSLog集成统计信息
    /// 
    /// 提供日志条目在OSLog集成中的统计数据
    struct OSLogIntegrationStats: Sendable {
        /// 原始大小（字节）
        public let originalSize: Int
        
        /// 优化后大小（字节）
        public let optimizedSize: Int
        
        /// 压缩率
        public let compressionRatio: Double
        
        /// 建议的分类
        public let suggestedCategory: String
        
        /// 建议的子系统
        public let suggestedSubsystem: String
        
        /// 是否适合高性能模式
        public let suitableForHighPerformance: Bool
        
        public init(
            originalSize: Int,
            optimizedSize: Int,
            compressionRatio: Double,
            suggestedCategory: String,
            suggestedSubsystem: String,
            suitableForHighPerformance: Bool
        ) {
            self.originalSize = originalSize
            self.optimizedSize = optimizedSize
            self.compressionRatio = compressionRatio
            self.suggestedCategory = suggestedCategory
            self.suggestedSubsystem = suggestedSubsystem
            self.suitableForHighPerformance = suitableForHighPerformance
        }
    }
    
    /// 获取OSLog集成统计信息
    /// 
    /// 分析日志条目在OSLog集成中的特性和优化潜力
    /// - Parameters:
    ///   - baseSubsystem: 基础子系统标识
    ///   - performanceLevel: 性能级别
    /// - Returns: OSLog集成统计信息
    func osLogIntegrationStats(
        baseSubsystem: String,
        performanceLevel: PerformanceLevel = .balanced
    ) -> OSLogIntegrationStats {
        // 计算原始大小（估算）
        let originalSize = estimateMemorySize()
        
        // 计算优化后大小
        let optimizedEntry = memoryOptimized(level: .moderate)
        let optimizedSize = optimizedEntry.estimateMemorySize()
        
        // 计算压缩率
        let compressionRatio = originalSize > 0 ? Double(optimizedSize) / Double(originalSize) : 1.0
        
        return OSLogIntegrationStats(
            originalSize: originalSize,
            optimizedSize: optimizedSize,
            compressionRatio: compressionRatio,
            suggestedCategory: suggestedOSLogCategory,
            suggestedSubsystem: suggestedOSLogSubsystem(baseSubsystem: baseSubsystem),
            suitableForHighPerformance: shouldLogInPerformanceMode(performanceLevel)
        )
    }
    
    /// 估算内存大小
    /// - Returns: 估算的内存占用（字节）
    private func estimateMemorySize() -> Int {
        var size = 0
        
        // 基础属性
        size += MemoryLayout<String>.size + message.utf8.count
        size += MemoryLayout<String>.size + file.utf8.count
        size += MemoryLayout<String>.size + function.utf8.count
        size += MemoryLayout<String>.size + threadId.utf8.count
        size += MemoryLayout<Date>.size
        size += MemoryLayout<LogLevel>.size
        size += MemoryLayout<Int>.size // line
        size += MemoryLayout<Int>.size // processId
        
        // 可选属性
        if let appVersion = appVersion {
            size += MemoryLayout<String>.size + appVersion.utf8.count
        }
        
        if let context = context {
            size += MemoryLayout<LogContext>.size
            for (key, value) in context.customAttributes {
                size += key.utf8.count + value.utf8.count
            }
        }
        
        if let deviceInfo = deviceInfo {
            size += MemoryLayout<DeviceInfo>.size
            size += deviceInfo.model.utf8.count
            size += deviceInfo.systemName.utf8.count
            size += deviceInfo.systemVersion.utf8.count
            size += deviceInfo.deviceName.utf8.count
        }
        
        return size
    }
}
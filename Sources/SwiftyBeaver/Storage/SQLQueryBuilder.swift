//
//  SQLQueryBuilder.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// SQL查询构建器，负责将LogQuery转换为类型安全的SQL语句
/// 
/// 遵循单一职责原则：专门负责SQL语句的构建和参数绑定
/// 提供SQL注入防护、参数化查询、复合条件支持等安全特性
/// 支持复杂查询条件的链式组合和自定义操作符
final class SQLQueryBuilder: @unchecked Sendable {
    
    // MARK: - Constants
    
    /// 基础表名
    private let tableName = "logs"
    
    /// 列名映射，确保类型安全
    private enum Column: String, CaseIterable {
        case id = "id"
        case timestamp = "timestamp" 
        case level = "level"
        case message = "message"
        case file = "file"
        case function = "function"
        case line = "line"
        case threadId = "thread_id"
        case processId = "process_id"
        case appVersion = "app_version"
        case deviceInfo = "device_info"
        case context = "context"
        case createdAt = "created_at"
    }
    
    // MARK: - Query Building Methods
    
    /// 构建SELECT查询语句
    /// - Parameter query: 查询条件对象
    /// - Returns: SQL语句和参数数组的元组
    func buildQuery(_ query: LogQuery) async -> (sql: String, parameters: [Any]) {
        var sql = "SELECT * FROM \(tableName)"
        var parameters: [Any] = []
        
        // 构建WHERE子句
        let (whereClause, whereParams) = await buildWhereClause(query)
        if !whereClause.isEmpty {
            sql += " WHERE \(whereClause)"
            parameters.append(contentsOf: whereParams)
        }
        
        // 构建ORDER BY子句
        if let orderBy = buildOrderByClause(query) {
            sql += " ORDER BY \(orderBy)"
        }
        
        // 构建LIMIT和OFFSET子句
        if let limit = query.limit {
            sql += " LIMIT ?"
            parameters.append(limit)
            
            if let offset = query.offset {
                sql += " OFFSET ?"
                parameters.append(offset)
            }
        }
        
        return (sql, parameters)
    }
    
    /// 构建COUNT查询语句
    /// - Parameter query: 查询条件对象
    /// - Returns: COUNT SQL语句和参数数组的元组
    func buildCountQuery(_ query: LogQuery) async -> (sql: String, parameters: [Any]) {
        var sql = "SELECT COUNT(*) FROM \(tableName)"
        var parameters: [Any] = []
        
        // 构建WHERE子句
        let (whereClause, whereParams) = await buildWhereClause(query)
        if !whereClause.isEmpty {
            sql += " WHERE \(whereClause)"
            parameters.append(contentsOf: whereParams)
        }
        
        return (sql, parameters)
    }
    
    /// 构建DELETE查询语句
    /// - Parameter query: 删除条件对象
    /// - Returns: DELETE SQL语句和参数数组的元组
    func buildDeleteQuery(_ query: LogQuery) async -> (sql: String, parameters: [Any]) {
        var sql = "DELETE FROM \(tableName)"
        var parameters: [Any] = []
        
        // 构建WHERE子句
        let (whereClause, whereParams) = await buildWhereClause(query)
        if !whereClause.isEmpty {
            sql += " WHERE \(whereClause)"
            parameters.append(contentsOf: whereParams)
        }
        
        // DELETE语句不支持ORDER BY和LIMIT (在SQLite中)
        // 如果需要限制删除数量，可以使用子查询
        if let limit = query.limit {
            sql = """
                DELETE FROM \(tableName) WHERE id IN (
                    SELECT id FROM \(tableName)
                    \(whereClause.isEmpty ? "" : "WHERE \(whereClause)")
                    \(buildOrderByClause(query).map { "ORDER BY \($0)" } ?? "")
                    LIMIT ?
                )
            """
            parameters.append(limit)
        }
        
        return (sql, parameters)
    }
    
    /// 构建索引创建语句
    /// - Returns: 索引创建SQL语句数组
    func buildIndexes() -> [String] {
        return [
            // 主要索引：支持按级别和时间排序的查询
            "CREATE INDEX IF NOT EXISTS idx_logs_level_timestamp ON \(tableName)(level, timestamp DESC);",
            
            // 时间索引：支持时间范围查询
            "CREATE INDEX IF NOT EXISTS idx_logs_timestamp ON \(tableName)(timestamp DESC);",
            
            // 线程索引：支持按线程查询
            "CREATE INDEX IF NOT EXISTS idx_logs_thread ON \(tableName)(thread_id, timestamp DESC);",
            
            // 文件索引：支持按文件查询
            "CREATE INDEX IF NOT EXISTS idx_logs_file ON \(tableName)(file);",
            
            // 函数索引：支持按函数查询
            "CREATE INDEX IF NOT EXISTS idx_logs_function ON \(tableName)(function);",
            
            // 创建时间索引：支持清理操作
            "CREATE INDEX IF NOT EXISTS idx_logs_created_at ON \(tableName)(created_at DESC);",
            
            // 复合索引：支持复杂查询场景
            "CREATE INDEX IF NOT EXISTS idx_logs_level_thread ON \(tableName)(level, thread_id, timestamp DESC);",
            
            // 消息全文搜索索引 (如果SQLite支持FTS)
            "CREATE VIRTUAL TABLE IF NOT EXISTS logs_fts USING fts5(message, content='\(tableName)', content_rowid='rowid');"
        ]
    }
    
    /// 构建表创建语句
    /// - Returns: 表创建SQL语句
    func buildCreateTableSQL() -> String {
        return """
        CREATE TABLE IF NOT EXISTS \(tableName) (
            \(Column.id.rawValue) TEXT PRIMARY KEY,
            \(Column.timestamp.rawValue) REAL NOT NULL,
            \(Column.level.rawValue) INTEGER NOT NULL,
            \(Column.message.rawValue) TEXT NOT NULL,
            \(Column.file.rawValue) TEXT NOT NULL,
            \(Column.function.rawValue) TEXT NOT NULL,
            \(Column.line.rawValue) INTEGER NOT NULL,
            \(Column.threadId.rawValue) TEXT NOT NULL,
            \(Column.processId.rawValue) INTEGER NOT NULL,
            \(Column.appVersion.rawValue) TEXT,
            \(Column.deviceInfo.rawValue) TEXT,
            \(Column.context.rawValue) TEXT,
            \(Column.createdAt.rawValue) REAL NOT NULL DEFAULT (strftime('%s', 'now')),
            
            -- 创建检查约束确保数据完整性
            CHECK (\(Column.level.rawValue) >= 0 AND \(Column.level.rawValue) <= 5),
            CHECK (\(Column.line.rawValue) > 0),
            CHECK (\(Column.timestamp.rawValue) > 0),
            CHECK (length(\(Column.id.rawValue)) > 0),
            CHECK (length(\(Column.message.rawValue)) > 0)
        );
        """
    }
}

// MARK: - Private Query Building Methods

private extension SQLQueryBuilder {
    
    /// 构建WHERE子句
    /// - Parameter query: 查询条件对象
    /// - Returns: WHERE子句和参数数组的元组
    func buildWhereClause(_ query: LogQuery) async -> (clause: String, parameters: [Any]) {
        var conditions: [String] = []
        var parameters: [Any] = []
        
        // 时间范围条件
        if let timeRange = query.timeRange {
            conditions.append("(\(Column.timestamp.rawValue) >= ? AND \(Column.timestamp.rawValue) <= ?)")
            parameters.append(timeRange.start.timeIntervalSince1970)
            parameters.append(timeRange.end.timeIntervalSince1970)
        }
        
        // 日志级别条件
        if let levels = query.levels, !levels.isEmpty {
            let placeholders = Array(repeating: "?", count: levels.count).joined(separator: ",")
            conditions.append("\(Column.level.rawValue) IN (\(placeholders))")
            parameters.append(contentsOf: levels.map { $0.rawValue })
        }
        
        // 文件路径条件
        if let filePaths = query.filePaths, !filePaths.isEmpty {
            let placeholders = Array(repeating: "?", count: filePaths.count).joined(separator: ",")
            conditions.append("\(Column.file.rawValue) IN (\(placeholders))")
            parameters.append(contentsOf: Array(filePaths) as [Any])
        }
        
        // 函数名条件
        if let functions = query.functions, !functions.isEmpty {
            let placeholders = Array(repeating: "?", count: functions.count).joined(separator: ",")
            conditions.append("\(Column.function.rawValue) IN (\(placeholders))")
            parameters.append(contentsOf: Array(functions))
        }
        
        // 消息内容搜索条件
        if let messageKeyword = query.messageContains, !messageKeyword.isEmpty {
            // 使用LIKE进行模糊匹配，支持SQL通配符
            conditions.append("\(Column.message.rawValue) LIKE ?")
            parameters.append("%\(escapeLikePattern(messageKeyword))%")
        }
        
        // 线程ID条件
        if let threadIds = query.threadIds, !threadIds.isEmpty {
            let placeholders = Array(repeating: "?", count: threadIds.count).joined(separator: ",")
            conditions.append("\(Column.threadId.rawValue) IN (\(placeholders))")
            parameters.append(contentsOf: Array(threadIds))
        }
        
        let whereClause = conditions.joined(separator: " AND ")
        return (whereClause, parameters)
    }
    
    /// 构建ORDER BY子句
    /// - Parameter query: 查询条件对象
    /// - Returns: ORDER BY子句字符串，如果没有排序条件则返回nil
    func buildOrderByClause(_ query: LogQuery) -> String? {
        guard let sortField = query.sortBy else {
            // 默认按时间戳降序排列
            return "\(Column.timestamp.rawValue) DESC"
        }
        
        let columnName: String
        switch sortField {
        case .timestamp:
            columnName = Column.timestamp.rawValue
        case .level:
            columnName = Column.level.rawValue
        case .file:
            columnName = Column.file.rawValue
        case .function:
            columnName = Column.function.rawValue
        case .line:
            columnName = Column.line.rawValue
        case .threadId:
            columnName = Column.threadId.rawValue
        }
        
        let sortOrder = query.sortOrder ?? .descending
        return "\(columnName) \(sortOrder.rawValue)"
    }
    
    /// 转义LIKE模式中的特殊字符
    /// - Parameter pattern: 原始搜索模式
    /// - Returns: 转义后的模式
    func escapeLikePattern(_ pattern: String) -> String {
        return pattern
            .replacingOccurrences(of: "\\", with: "\\\\")  // 转义反斜杠
            .replacingOccurrences(of: "%", with: "\\%")    // 转义百分号
            .replacingOccurrences(of: "_", with: "\\_")    // 转义下划线
    }
}

// MARK: - Query Validation

extension SQLQueryBuilder {
    
    /// 验证查询条件的合法性
    /// - Parameter query: 要验证的查询条件
    /// - Returns: 验证结果，包含错误信息（如果有）
    func validateQuery(_ query: LogQuery) -> QueryValidationResult {
        var errors: [String] = []
        
        // 验证时间范围
        if let timeRange = query.timeRange {
            if timeRange.start >= timeRange.end {
                errors.append("时间范围无效：开始时间必须早于结束时间")
            }
            
            // 检查时间范围是否过大（防止性能问题）
            let maxTimeRange: TimeInterval = 365 * 24 * 3600 // 一年
            if timeRange.duration > maxTimeRange {
                errors.append("时间范围过大：最大支持一年范围的查询")
            }
        }
        
        // 验证LIMIT值
        if let limit = query.limit {
            if limit <= 0 {
                errors.append("LIMIT值必须大于0")
            } else if limit > 10000 {
                errors.append("LIMIT值过大：最大支持10000条记录")
            }
        }
        
        // 验证OFFSET值
        if let offset = query.offset {
            if offset < 0 {
                errors.append("OFFSET值不能为负数")
            } else if offset > 1000000 {
                errors.append("OFFSET值过大：最大支持1000000偏移量")
            }
        }
        
        // 验证消息搜索关键词
        if let messageKeyword = query.messageContains {
            if messageKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors.append("消息搜索关键词不能为空")
            } else if messageKeyword.count < 2 {
                errors.append("消息搜索关键词长度至少为2个字符")
            } else if messageKeyword.count > 200 {
                errors.append("消息搜索关键词长度不能超过200个字符")
            }
        }
        
        // 验证集合大小
        if let levels = query.levels, levels.count > 10 {
            errors.append("日志级别过滤条件过多：最大支持10个级别")
        }
        
        if let filePaths = query.filePaths, filePaths.count > 50 {
            errors.append("文件路径过滤条件过多：最大支持50个路径")
        }
        
        if let functions = query.functions, functions.count > 50 {
            errors.append("函数名过滤条件过多：最大支持50个函数")
        }
        
        if let threadIds = query.threadIds, threadIds.count > 20 {
            errors.append("线程ID过滤条件过多：最大支持20个线程")
        }
        
        return QueryValidationResult(
            isValid: errors.isEmpty,
            errors: errors,
            warnings: generateWarnings(for: query)
        )
    }
    
    /// 生成查询性能警告
    /// - Parameter query: 查询条件
    /// - Returns: 性能警告数组
    private func generateWarnings(for query: LogQuery) -> [String] {
        var warnings: [String] = []
        
        // 检查可能影响性能的查询条件
        if query.messageContains != nil && query.timeRange == nil {
            warnings.append("消息内容搜索建议结合时间范围以提高性能")
        }
        
        if let limit = query.limit, limit > 1000 && query.sortBy == nil {
            warnings.append("大量结果查询建议指定排序条件以提高一致性")
        }
        
        if query.timeRange == nil && query.levels == nil && query.limit == nil {
            warnings.append("无限制查询可能返回大量数据，建议添加过滤条件")
        }
        
        return warnings
    }
}

// MARK: - Query Analysis

extension SQLQueryBuilder {
    
    /// 分析查询的复杂度
    /// - Parameter query: 要分析的查询条件
    /// - Returns: 查询复杂度分析结果
    func analyzeQueryComplexity(_ query: LogQuery) -> QueryComplexityAnalysis {
        var complexity = 0
        var estimatedCost = 1.0
        var indexUsage: [String] = []
        
        // 分析时间范围条件
        if query.timeRange != nil {
            complexity += 1
            estimatedCost *= 0.1  // 时间索引大幅降低成本
            indexUsage.append("idx_logs_timestamp")
        }
        
        // 分析级别条件
        if let levels = query.levels {
            complexity += 1
            estimatedCost *= Double(levels.count) / 6.0  // 假设有6个级别
            indexUsage.append("idx_logs_level_timestamp")
        }
        
        // 分析文件路径条件
        if let filePaths = query.filePaths {
            complexity += 1
            estimatedCost *= Double(filePaths.count) / 100.0  // 假设平均100个文件
        }
        
        // 分析消息搜索条件（成本最高）
        if query.messageContains != nil {
            complexity += 3  // 全文搜索复杂度更高
            estimatedCost *= 10.0  // 全文搜索成本很高
        }
        
        // 分析排序和分页
        if query.sortBy != nil {
            complexity += 1
            if query.limit != nil {
                estimatedCost *= 0.5  // LIMIT可以减少排序成本
            }
        }
        
        return QueryComplexityAnalysis(
            complexity: complexity,
            estimatedCost: estimatedCost,
            recommendedIndexes: indexUsage,
            performanceLevel: determinePerformanceLevel(complexity: complexity, cost: estimatedCost)
        )
    }
    
    /// 确定查询性能级别
    /// - Parameters:
    ///   - complexity: 复杂度得分
    ///   - cost: 估算成本
    /// - Returns: 性能级别
    private func determinePerformanceLevel(complexity: Int, cost: Double) -> QueryPerformanceLevel {
        if complexity <= 2 && cost <= 1.0 {
            return .excellent
        } else if complexity <= 4 && cost <= 5.0 {
            return .good
        } else if complexity <= 6 && cost <= 20.0 {
            return .moderate
        } else if complexity <= 8 && cost <= 100.0 {
            return .slow
        } else {
            return .verySlow
        }
    }
}

// MARK: - Supporting Types

/// 查询验证结果
public struct QueryValidationResult: Sendable {
    /// 查询是否有效
    public let isValid: Bool
    
    /// 错误信息列表
    public let errors: [String]
    
    /// 警告信息列表
    public let warnings: [String]
    
    /// 是否有警告
    public var hasWarnings: Bool {
        return !warnings.isEmpty
    }
}

/// 查询复杂度分析结果
public struct QueryComplexityAnalysis: Sendable {
    /// 复杂度得分 (0-10)
    public let complexity: Int
    
    /// 估算执行成本
    public let estimatedCost: Double
    
    /// 推荐使用的索引
    public let recommendedIndexes: [String]
    
    /// 性能级别
    public let performanceLevel: QueryPerformanceLevel
}

/// 查询性能级别
public enum QueryPerformanceLevel: String, CaseIterable, Sendable {
    case excellent = "极优"
    case good = "良好" 
    case moderate = "一般"
    case slow = "较慢"
    case verySlow = "很慢"
    
    /// 性能级别对应的颜色（用于UI展示）
    public var color: String {
        switch self {
        case .excellent: return "green"
        case .good: return "lightgreen" 
        case .moderate: return "yellow"
        case .slow: return "orange"
        case .verySlow: return "red"
        }
    }
    
    /// 性能建议
    public var recommendation: String {
        switch self {
        case .excellent:
            return "查询性能极佳，可以放心使用"
        case .good:
            return "查询性能良好，执行效率较高"
        case .moderate:
            return "查询性能一般，建议优化查询条件"
        case .slow:
            return "查询性能较慢，强烈建议添加索引或优化条件"
        case .verySlow:
            return "查询性能很慢，请重新设计查询策略"
        }
    }
}
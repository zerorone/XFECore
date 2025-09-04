//
//  StorageProtocol.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 存储协议定义，负责日志持久化存储的CRUD操作
/// 
/// 遵循单一职责原则：专门负责数据存储操作
/// 支持批量处理和事务操作，提供高性能存储能力
/// 支持依赖注入，可替换不同存储实现（SQLite、文件等）
public protocol StorageProtocol: Sendable {
    
    // MARK: - Basic CRUD Operations
    
    /// 保存单个日志条目
    /// - Parameter entry: 要保存的日志条目
    /// - Throws: 存储错误
    func save(_ entry: LogEntry) async throws
    
    /// 批量保存日志条目
    /// - Parameter entries: 要保存的日志条目数组
    /// - Throws: 存储错误
    /// - Note: 使用事务确保数据一致性，支持高性能批量写入
    func saveBatch(_ entries: [LogEntry]) async throws
    
    /// 根据ID查询日志条目
    /// - Parameter id: 日志条目ID
    /// - Returns: 匹配的日志条目，不存在时返回nil
    /// - Throws: 查询错误
    func findById(_ id: String) async throws -> LogEntry?
    
    /// 查询日志条目
    /// - Parameter query: 查询条件
    /// - Returns: 匹配的日志条目数组
    /// - Throws: 查询错误
    func query(_ query: LogQuery) async throws -> [LogEntry]
    
    /// 统计日志条目数量
    /// - Parameter query: 查询条件
    /// - Returns: 匹配条件的日志条目数量
    /// - Throws: 查询错误
    func count(_ query: LogQuery) async throws -> Int
    
    /// 删除日志条目
    /// - Parameter query: 删除条件
    /// - Returns: 被删除的条目数量
    /// - Throws: 删除错误
    func delete(_ query: LogQuery) async throws -> Int
    
    // MARK: - Transaction Support
    
    /// 在事务中执行操作
    /// - Parameter operation: 要在事务中执行的操作
    /// - Returns: 操作结果
    /// - Throws: 事务执行错误
    /// - Note: 确保ACID特性，支持事务回滚
    func transaction<T>(_ operation: @escaping () async throws -> T) async throws -> T
    
    // MARK: - Storage Management
    
    /// 初始化存储
    /// - Throws: 初始化错误
    /// - Note: 创建必要的存储结构（表、索引等）
    func initialize() async throws
    
    /// 关闭存储连接
    /// - Throws: 关闭错误
    /// - Note: 清理资源，确保数据完整性
    func close() async throws
    
    /// 获取存储统计信息
    /// - Returns: 存储统计数据
    /// - Throws: 获取统计错误
    func getStatistics() async throws -> StorageStatistics
    
    // MARK: - Performance Optimization
    
    /// 清理过期数据
    /// - Parameter olderThan: 清理指定时间之前的数据
    /// - Returns: 被清理的条目数量
    /// - Throws: 清理错误
    func cleanup(olderThan: Date) async throws -> Int
    
    /// 优化存储性能
    /// - Throws: 优化错误
    /// - Note: 执行索引重建、统计信息更新等优化操作
    func optimize() async throws
}

// MARK: - Supporting Types

/// 日志查询条件构建器
public struct LogQuery: Sendable {
    
    /// 时间范围过滤
    public var timeRange: DateInterval?
    
    /// 日志级别过滤
    public var levels: Set<LogLevel>?
    
    /// 文件路径过滤
    public var filePaths: Set<String>?
    
    /// 函数名过滤
    public var functions: Set<String>?
    
    /// 关键词搜索
    public var messageContains: String?
    
    /// 线程ID过滤
    public var threadIds: Set<String>?
    
    /// 排序方式
    public var sortBy: SortField?
    
    /// 排序方向
    public var sortOrder: SortOrder?
    
    /// 限制条数
    public var limit: Int?
    
    /// 跳过条数
    public var offset: Int?
    
    public init() {}
}

/// 排序字段枚举
public enum SortField: String, CaseIterable, Sendable {
    case timestamp = "timestamp"
    case level = "level"
    case file = "file"
    case function = "function"
    case line = "line"
    case threadId = "threadId"
}

/// 排序方向枚举
public enum SortOrder: String, CaseIterable, Sendable {
    case ascending = "ASC"
    case descending = "DESC"
}

/// 存储统计信息
public struct StorageStatistics: Sendable, Codable {
    
    /// 总日志条目数
    public let totalEntries: Int
    
    /// 存储占用空间（字节）
    public let storageSize: Int64
    
    /// 最早日志时间
    public let oldestEntry: Date?
    
    /// 最新日志时间
    public let newestEntry: Date?
    
    /// 各级别日志数量统计
    public let levelCounts: [LogLevel: Int]
    
    /// 今日新增日志数量
    public let todayCount: Int
    
    /// 平均查询响应时间（毫秒）
    public let averageQueryTime: Double
    
    /// 最后优化时间
    public let lastOptimized: Date?
    
    public init(
        totalEntries: Int,
        storageSize: Int64,
        oldestEntry: Date?,
        newestEntry: Date?,
        levelCounts: [LogLevel: Int],
        todayCount: Int,
        averageQueryTime: Double,
        lastOptimized: Date?
    ) {
        self.totalEntries = totalEntries
        self.storageSize = storageSize
        self.oldestEntry = oldestEntry
        self.newestEntry = newestEntry
        self.levelCounts = levelCounts
        self.todayCount = todayCount
        self.averageQueryTime = averageQueryTime
        self.lastOptimized = lastOptimized
    }
}

// MARK: - Storage Error Types

/// 存储操作错误
public enum StorageError: LocalizedError, Sendable {
    
    /// 初始化失败
    case initializationFailed(String)
    
    /// 连接失败
    case connectionFailed(String)
    
    /// 写入失败
    case writeFailed(String)
    
    /// 读取失败
    case readFailed(String)
    
    /// 事务失败
    case transactionFailed(String)
    
    /// 数据损坏
    case dataCorrupted(String)
    
    /// 存储空间不足
    case insufficientSpace
    
    /// 操作超时
    case timeout
    
    /// 未知错误
    case unknown(Error)
    
    public var errorDescription: String? {
        switch self {
        case .initializationFailed(let message):
            return "存储初始化失败: \(message)"
        case .connectionFailed(let message):
            return "存储连接失败: \(message)"
        case .writeFailed(let message):
            return "数据写入失败: \(message)"
        case .readFailed(let message):
            return "数据读取失败: \(message)"
        case .transactionFailed(let message):
            return "事务执行失败: \(message)"
        case .dataCorrupted(let message):
            return "数据损坏: \(message)"
        case .insufficientSpace:
            return "存储空间不足"
        case .timeout:
            return "操作超时"
        case .unknown(let error):
            return "未知存储错误: \(error.localizedDescription)"
        }
    }
}

// MARK: - Query Builder Extension

public extension LogQuery {
    
    /// 设置时间范围过滤
    /// - Parameters:
    ///   - start: 开始时间
    ///   - end: 结束时间
    /// - Returns: 更新后的查询对象
    func timeRange(from start: Date, to end: Date) -> LogQuery {
        var query = self
        query.timeRange = DateInterval(start: start, end: end)
        return query
    }
    
    /// 设置日志级别过滤
    /// - Parameter levels: 要包含的日志级别集合
    /// - Returns: 更新后的查询对象
    func levels(_ levels: LogLevel...) -> LogQuery {
        var query = self
        query.levels = Set(levels)
        return query
    }
    
    /// 设置消息内容搜索
    /// - Parameter keyword: 搜索关键词
    /// - Returns: 更新后的查询对象
    func messageContains(_ keyword: String) -> LogQuery {
        var query = self
        query.messageContains = keyword
        return query
    }
    
    /// 设置排序方式
    /// - Parameters:
    ///   - field: 排序字段
    ///   - order: 排序方向
    /// - Returns: 更新后的查询对象
    func sortBy(_ field: SortField, order: SortOrder = .descending) -> LogQuery {
        var query = self
        query.sortBy = field
        query.sortOrder = order
        return query
    }
    
    /// 设置结果限制
    /// - Parameter count: 最大返回条数
    /// - Returns: 更新后的查询对象
    func limit(_ count: Int) -> LogQuery {
        var query = self
        query.limit = count
        return query
    }
    
    /// 设置结果偏移
    /// - Parameter count: 跳过的条数
    /// - Returns: 更新后的查询对象
    func offset(_ count: Int) -> LogQuery {
        var query = self
        query.offset = count
        return query
    }
}
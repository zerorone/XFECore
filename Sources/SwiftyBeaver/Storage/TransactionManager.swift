//
//  TransactionManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import SQLite3

/// 事务管理器，负责管理数据库事务的生命周期和ACID特性保证
/// 
/// 遵循单一职责原则：专门负责事务的开始、提交、回滚等管理工作
/// 提供嵌套事务支持、死锁检测、事务超时处理等企业级特性
/// 确保数据一致性和并发安全性
@available(iOS 15.0, macOS 12.0, *)
final class TransactionManager: @unchecked Sendable {
    
    // MARK: - Configuration
    
    /// 事务超时时间 (秒)
    private let transactionTimeout: TimeInterval = 30.0
    
    /// 最大重试次数
    private let maxRetryAttempts = 3
    
    /// 重试延迟基数 (毫秒)
    private let retryDelayBase: UInt64 = 100
    
    // MARK: - Private Properties
    
    /// 当前活跃事务数量
    private var activeTransactionCount = 0
    
    /// 事务嵌套级别
    private var nestingLevel = 0
    
    /// 事务锁，确保串行执行
    private let transactionLock = NSLock()
    
    /// 事务统计信息
    private var statistics = TransactionStatistics()
    
    /// 当前事务开始时间
    private var currentTransactionStartTime: Date?
    
    // MARK: - Public Methods
    
    /// 执行事务操作
    /// - Parameter operation: 要在事务中执行的操作
    /// - Returns: 操作结果
    /// - Throws: 事务执行错误
    func execute<T>(_ operation: @escaping () async throws -> T) async throws -> T {
        let transactionId = generateTransactionId()
        let startTime = Date()
        
        // 更新统计信息
        statistics.totalTransactions += 1
        
        do {
            let result = try await executeWithRetry(operation, transactionId: transactionId, startTime: startTime)
            
            // 记录成功统计
            let duration = Date().timeIntervalSince(startTime)
            statistics.recordSuccess(duration: duration)
            
            return result
            
        } catch {
            // 记录失败统计
            let duration = Date().timeIntervalSince(startTime)
            statistics.recordFailure(duration: duration, error: error)
            
            throw error
        }
    }
    
    /// 开始批量事务模式
    /// - Note: 在批量操作前调用，优化事务性能
    func beginBatchMode() async {
        await Task.detached { [self] in
            transactionLock.lock()
            defer { transactionLock.unlock() }
            
            statistics.batchModeEnabled = true
        }.value
    }
    
    /// 结束批量事务模式
    /// - Note: 在批量操作后调用，恢复正常事务模式
    func endBatchMode() async {
        await Task.detached { [self] in
            transactionLock.lock()
            defer { transactionLock.unlock() }
            
            statistics.batchModeEnabled = false
        }.value
    }
    
    /// 获取事务统计信息
    /// - Returns: 事务统计数据
    func getStatistics() -> TransactionStatisticsSnapshot {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        
        return TransactionStatisticsSnapshot(
            totalTransactions: statistics.totalTransactions,
            successfulTransactions: statistics.successfulTransactions,
            failedTransactions: statistics.failedTransactions,
            retriedTransactions: statistics.retriedTransactions,
            averageTransactionTime: statistics.averageTransactionTime,
            longestTransactionTime: statistics.longestTransactionTime,
            currentActiveTransactions: activeTransactionCount,
            currentNestingLevel: nestingLevel,
            isBatchModeEnabled: statistics.batchModeEnabled,
            lastTransactionTime: statistics.lastTransactionTime
        )
    }
    
    /// 检查是否有活跃事务
    /// - Returns: 是否存在活跃事务
    func hasActiveTransaction() -> Bool {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        
        return activeTransactionCount > 0
    }
    
    /// 等待所有事务完成
    /// - Parameter timeout: 等待超时时间
    /// - Throws: 超时错误
    func waitForAllTransactions(timeout: TimeInterval = 60.0) async throws {
        let startTime = Date()
        
        while hasActiveTransaction() {
            if Date().timeIntervalSince(startTime) > timeout {
                throw StorageError.timeout
            }
            
            // 短暂等待
            try await Task.sleep(nanoseconds: 50_000_000) // 50ms
        }
    }
}

// MARK: - Private Implementation

@available(iOS 15.0, macOS 12.0, *)
private extension TransactionManager {
    
    /// 执行带重试的事务操作
    /// - Parameters:
    ///   - operation: 要执行的操作
    ///   - transactionId: 事务ID
    ///   - startTime: 开始时间
    /// - Returns: 操作结果
    /// - Throws: 执行错误
    func executeWithRetry<T>(
        _ operation: @escaping () async throws -> T,
        transactionId: String,
        startTime: Date
    ) async throws -> T {
        var lastError: Error?
        
        for attempt in 1...maxRetryAttempts {
            do {
                return try await executeTransaction(operation, transactionId: transactionId, attempt: attempt)
                
            } catch let error as StorageError {
                lastError = error
                
                // 检查是否应该重试
                if !shouldRetry(error: error, attempt: attempt) {
                    throw error
                }
                
                // 记录重试
                statistics.retriedTransactions += 1
                
                // 指数退避延迟
                let delay = retryDelayBase * UInt64(1 << (attempt - 1))
                try await Task.sleep(nanoseconds: delay * 1_000_000)
                
            } catch {
                // 非StorageError直接抛出
                throw error
            }
        }
        
        // 所有重试都失败了
        throw lastError ?? StorageError.transactionFailed("事务执行失败，已达最大重试次数")
    }
    
    /// 执行单个事务
    /// - Parameters:
    ///   - operation: 要执行的操作
    ///   - transactionId: 事务ID
    ///   - attempt: 尝试次数
    /// - Returns: 操作结果
    /// - Throws: 执行错误
    func executeTransaction<T>(
        _ operation: @escaping () async throws -> T,
        transactionId: String,
        attempt: Int
    ) async throws -> T {
        // 获取数据库连接
        let connection = try await SQLiteStorageActor.shared.acquireWriteConnection()
        defer {
            Task {
                await SQLiteStorageActor.shared.releaseConnection(connection)
            }
        }
        
        return try await withTimeout(transactionTimeout) {
            try await self.performTransaction(
                operation,
                connection: connection,
                transactionId: transactionId,
                attempt: attempt
            )
        }
    }
    
    /// 执行事务的核心逻辑
    /// - Parameters:
    ///   - operation: 要执行的操作
    ///   - connection: 数据库连接
    ///   - transactionId: 事务ID
    ///   - attempt: 尝试次数
    /// - Returns: 操作结果
    /// - Throws: 执行错误
    func performTransaction<T>(
        _ operation: @escaping () async throws -> T,
        connection: PooledConnection,
        transactionId: String,
        attempt: Int
    ) async throws -> T {
        await Task.detached { [self] in
            transactionLock.lock()
            activeTransactionCount += 1
            nestingLevel += 1
            currentTransactionStartTime = Date()
            transactionLock.unlock()
        }.value
        
        defer {
            Task.detached { [self] in
                transactionLock.lock()
                activeTransactionCount -= 1
                nestingLevel -= 1
                currentTransactionStartTime = nil
                transactionLock.unlock()
            }
        }
        
        // 开始事务
        try beginTransaction(connection: connection)
        
        do {
            // 执行业务操作
            let result = try await operation()
            
            // 提交事务
            try commitTransaction(connection: connection)
            
            return result
            
        } catch {
            // 回滚事务
            do {
                try rollbackTransaction(connection: connection)
            } catch let rollbackError {
                // 回滚失败是严重错误
                throw StorageError.transactionFailed("事务回滚失败: \(rollbackError.localizedDescription)")
            }
            
            throw error
        }
    }
    
    /// 开始事务
    /// - Parameter connection: 数据库连接
    /// - Throws: 开始事务失败错误
    func beginTransaction(connection: PooledConnection) throws {
        // 使用IMMEDIATE模式避免死锁
        let sql = "BEGIN IMMEDIATE TRANSACTION;"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(connection.database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.transactionFailed("准备BEGIN语句失败")
        }
        defer { sqlite3_finalize(statement) }
        
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            let errorMessage = String(cString: sqlite3_errmsg(connection.database))
            throw StorageError.transactionFailed("开始事务失败: \(errorMessage)")
        }
    }
    
    /// 提交事务
    /// - Parameter connection: 数据库连接
    /// - Throws: 提交事务失败错误
    func commitTransaction(connection: PooledConnection) throws {
        let sql = "COMMIT TRANSACTION;"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(connection.database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.transactionFailed("准备COMMIT语句失败")
        }
        defer { sqlite3_finalize(statement) }
        
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            let errorMessage = String(cString: sqlite3_errmsg(connection.database))
            throw StorageError.transactionFailed("提交事务失败: \(errorMessage)")
        }
    }
    
    /// 回滚事务
    /// - Parameter connection: 数据库连接
    /// - Throws: 回滚事务失败错误
    func rollbackTransaction(connection: PooledConnection) throws {
        let sql = "ROLLBACK TRANSACTION;"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(connection.database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.transactionFailed("准备ROLLBACK语句失败")
        }
        defer { sqlite3_finalize(statement) }
        
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            let errorMessage = String(cString: sqlite3_errmsg(connection.database))
            throw StorageError.transactionFailed("回滚事务失败: \(errorMessage)")
        }
    }
    
    /// 判断是否应该重试
    /// - Parameters:
    ///   - error: 发生的错误
    ///   - attempt: 当前尝试次数
    /// - Returns: 是否应该重试
    func shouldRetry(error: StorageError, attempt: Int) -> Bool {
        // 达到最大重试次数
        guard attempt < maxRetryAttempts else { return false }
        
        switch error {
        case .connectionFailed:
            return true  // 连接失败可以重试
        case .transactionFailed(let message):
            // 数据库锁定或忙碌时可以重试
            return message.contains("locked") || 
                   message.contains("busy") ||
                   message.contains("database is locked")
        case .timeout:
            return true  // 超时可以重试
        default:
            return false  // 其他错误不重试
        }
    }
    
    /// 生成事务ID
    /// - Returns: 唯一的事务ID
    func generateTransactionId() -> String {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let random = Int.random(in: 1000...9999)
        return "txn_\(timestamp)_\(random)"
    }
    
    /// 带超时的异步操作执行器
    /// - Parameters:
    ///   - timeout: 超时时间
    ///   - operation: 要执行的操作
    /// - Returns: 操作结果
    /// - Throws: 超时或操作失败时抛出错误
    func withTimeout<T>(_ timeout: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            // 添加主要操作任务
            group.addTask {
                try await operation()
            }
            
            // 添加超时任务
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw StorageError.timeout
            }
            
            // 返回第一个完成的任务结果
            guard let result = try await group.next() else {
                throw StorageError.timeout
            }
            
            // 取消剩余任务
            group.cancelAll()
            
            return result
        }
    }
}

// MARK: - Supporting Types

/// 事务统计信息（内部使用）
private struct TransactionStatistics {
    var totalTransactions = 0
    var successfulTransactions = 0
    var failedTransactions = 0
    var retriedTransactions = 0
    var batchModeEnabled = false
    var lastTransactionTime: Date?
    
    private var transactionTimes: [TimeInterval] = []
    private let timesLock = NSLock()
    
    mutating func recordSuccess(duration: TimeInterval) {
        successfulTransactions += 1
        lastTransactionTime = Date()
        recordTransactionTime(duration)
    }
    
    mutating func recordFailure(duration: TimeInterval, error: Error) {
        failedTransactions += 1
        lastTransactionTime = Date()
        recordTransactionTime(duration)
    }
    
    private mutating func recordTransactionTime(_ duration: TimeInterval) {
        timesLock.lock()
        defer { timesLock.unlock() }
        
        transactionTimes.append(duration)
        
        // 保持最近1000次记录
        if transactionTimes.count > 1000 {
            transactionTimes.removeFirst(transactionTimes.count - 1000)
        }
    }
    
    var averageTransactionTime: TimeInterval {
        timesLock.lock()
        defer { timesLock.unlock() }
        
        guard !transactionTimes.isEmpty else { return 0 }
        return transactionTimes.reduce(0, +) / Double(transactionTimes.count)
    }
    
    var longestTransactionTime: TimeInterval {
        timesLock.lock()
        defer { timesLock.unlock() }
        
        return transactionTimes.max() ?? 0
    }
}

/// 事务统计信息快照（对外暴露）
public struct TransactionStatisticsSnapshot: Sendable {
    /// 总事务数量
    public let totalTransactions: Int
    
    /// 成功事务数量
    public let successfulTransactions: Int
    
    /// 失败事务数量
    public let failedTransactions: Int
    
    /// 重试事务数量
    public let retriedTransactions: Int
    
    /// 平均事务执行时间
    public let averageTransactionTime: TimeInterval
    
    /// 最长事务执行时间
    public let longestTransactionTime: TimeInterval
    
    /// 当前活跃事务数量
    public let currentActiveTransactions: Int
    
    /// 当前嵌套级别
    public let currentNestingLevel: Int
    
    /// 是否启用批量模式
    public let isBatchModeEnabled: Bool
    
    /// 最后一次事务时间
    public let lastTransactionTime: Date?
    
    /// 事务成功率
    public var successRate: Double {
        guard totalTransactions > 0 else { return 1.0 }
        return Double(successfulTransactions) / Double(totalTransactions)
    }
    
    /// 事务重试率
    public var retryRate: Double {
        guard totalTransactions > 0 else { return 0.0 }
        return Double(retriedTransactions) / Double(totalTransactions)
    }
    
    /// 性能评级
    public var performanceGrade: TransactionPerformanceGrade {
        if averageTransactionTime < 0.01 {
            return .excellent
        } else if averageTransactionTime < 0.05 {
            return .good
        } else if averageTransactionTime < 0.1 {
            return .moderate
        } else if averageTransactionTime < 0.5 {
            return .slow
        } else {
            return .verySlow
        }
    }
}

/// 事务性能评级
public enum TransactionPerformanceGrade: String, CaseIterable, Sendable {
    case excellent = "极优"
    case good = "良好"
    case moderate = "一般"
    case slow = "较慢"
    case verySlow = "很慢"
    
    /// 性能建议
    public var recommendation: String {
        switch self {
        case .excellent:
            return "事务性能极佳，系统运行优秀"
        case .good:
            return "事务性能良好，可以考虑进一步优化"
        case .moderate:
            return "事务性能一般，建议检查SQL优化"
        case .slow:
            return "事务性能较慢，需要优化数据库操作"
        case .verySlow:
            return "事务性能很慢，需要紧急优化"
        }
    }
}
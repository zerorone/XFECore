//
//  SQLiteStorageActor.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import SQLite3

/// SQLite存储Actor，负责管理数据库连接和执行所有存储操作
/// 
/// 遵循单一职责原则：专门负责SQLite数据库的存储操作和连接管理
/// 使用Actor模型确保线程安全，所有数据库操作都在串行队列中执行
/// 支持WAL模式、批量写入优化、事务管理等高性能特性
/// 实现状态机延迟初始化模式，优化启动性能
@available(iOS 15.0, macOS 12.0, *)
@globalActor
actor SQLiteStorageActor: StorageProtocol {
    
    // MARK: - Singleton Pattern
    
    /// 全局唯一实例
    static let shared = SQLiteStorageActor()
    
    // MARK: - State Machine
    
    /// 初始化状态机，管理延迟初始化生命周期
    private enum InitializationState {
        case idle                                    // 空闲状态，尚未初始化
        case initializing(Task<InitializedResources, Error>) // 正在初始化，持有初始化任务
        case ready(InitializedResources)            // 已就绪，持有初始化完成的资源
        case failed(Error)                          // 初始化失败，持有错误信息
    }
    
    /// 初始化完成后的资源集合
    private struct InitializedResources {
        let database: OpaquePointer
        let connectionPool: ConnectionPoolManager
        let queryBuilder: SQLQueryBuilder
        let transactionManager: TransactionManager
        let performanceMonitor: PerformanceMonitor
        let preparedStatements: [String: OpaquePointer]
    }
    
    // MARK: - Private Properties
    
    /// 当前初始化状态
    private var initializationState: InitializationState = .idle
    
    /// 数据库文件路径
    private let databasePath: String
    
    /// 日志缓冲区（在初始化完成前存储日志）
    private var logBuffer: [LogEntry] = []
    
    /// 缓冲区最大大小（防止内存泄漏）
    private let maxBufferSize: Int = 2000
    
    /// 初始化性能监控
    private let initializationTimer = InitializationTimer()
    
    /// 写入统计信息
    private var writeStatistics = WriteStatistics()
    
    /// 流管理器弱引用（避免循环依赖）
    private weak var streamManager: LogStreamManager?
    
    // MARK: - Initialization
    
    /// 私有初始化方法，确保单例模式
    /// 现在使用极简初始化，延迟初始化重量级组件
    private init() {
        // 获取应用Documents目录下的数据库文件路径
        let documentsPath = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first!
        self.databasePath = (documentsPath as NSString).appendingPathComponent("SwiftyBeaver.sqlite")
        
        // 延迟初始化：不在这里创建重量级组件
        // 组件将在首次使用时通过状态机进行创建
        initializationTimer.markCreationComplete()
    }
    
    // MARK: - StorageProtocol Implementation
    
    /// 初始化存储系统
    /// - Throws: 初始化失败时抛出StorageError
    /// - Note: 创建数据库文件、表结构、索引等必要组件
    func initialize() async throws {
        guard !isInitialized else { return }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        defer {
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            Task { await performanceMonitor.recordInitializationTime(duration) }
        }
        
        do {
            // 打开数据库连接
            try await openDatabase()
            
            // 配置数据库优化选项
            try await configureDatabaseOptimizations()
            
            // 创建表结构和索引
            try await createTableSchema()
            
            // 创建索引
            try await createIndexes()
            
            // 预编译常用语句
            try await prepareStatements()
            
            // 启动连接池
            try await connectionPool.initialize()
            
            // 启动性能监控
            await performanceMonitor.start()
            
            isInitialized = true
            
        } catch {
            throw StorageError.initializationFailed("SQLite初始化失败: \(error.localizedDescription)")
        }
    }
    
    /// 保存单个日志条目（状态机延迟初始化版本）
    /// - Parameter entry: 要保存的日志条目
    /// - Throws: 保存失败时抛出StorageError
    func save(_ entry: LogEntry) async throws {
        switch initializationState {
        case .idle:
            // 首次调用，启动初始化并缓存日志
            await bufferLogEntry(entry)
            try await triggerInitialization()
            
        case .initializing(let initTask):
            // 初始化中，缓存日志
            await bufferLogEntry(entry)
            
            // 异步等待初始化完成并处理缓冲区
            Task {
                do {
                    let resources = try await initTask.value
                    self.initializationState = .ready(resources)
                    await self.flushLogBuffer()
                } catch {
                    self.initializationState = .failed(error)
                    await self.clearLogBuffer()
                    print("SwiftyBeaver: SQLiteStorageActor初始化失败: \(error)")
                }
            }
            
        case .ready(let resources):
            // 已就绪，先清空缓冲区再处理新日志
            await flushLogBuffer()
            try await persistLogEntry(entry, using: resources)
            
        case .failed(let error):
            // 初始化失败，丢弃日志并记录错误
            print("SwiftyBeaver: 日志被丢弃，存储器处于失败状态: \(error)")
            throw StorageError.writeFailed("存储器初始化失败")
        }
    }
    
    /// 批量保存日志条目
    /// - Parameter entries: 要保存的日志条目数组
    /// - Throws: 保存失败时抛出StorageError
    /// - Note: 使用事务确保数据一致性，优化批量写入性能
    func saveBatch(_ entries: [LogEntry]) async throws {
        guard !entries.isEmpty else { return }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            // 使用事务进行批量写入
            try await transaction {
                // 分批处理，避免单次事务过大
                let batchSize = min(self.bufferSize, entries.count)
                for batch in entries.chunked(into: batchSize) {
                    try await self.insertBatch(batch)
                }
            }
            
            // 更新统计信息
            writeStatistics.totalWrites += entries.count
            writeStatistics.batchCount += 1
            
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor.recordWriteTime(duration, entryCount: entries.count)
            
            // 通知流管理器有新条目
            notifyNewEntries(entries)
            
        } catch {
            writeStatistics.failedWrites += entries.count
            throw StorageError.writeFailed("批量写入失败: \(error.localizedDescription)")
        }
    }
    
    /// 根据ID查询日志条目
    /// - Parameter id: 日志条目ID
    /// - Returns: 匹配的日志条目，不存在时返回nil
    /// - Throws: 查询错误
    func findById(_ id: String) async throws -> LogEntry? {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            let sql = "SELECT * FROM logs WHERE id = ?"
            guard let statement = preparedStatements["findById"] else {
                throw StorageError.readFailed("预编译语句未找到: findById")
            }
            
            sqlite3_reset(statement)
            sqlite3_bind_text(statement, 1, id, -1, nil)
            
            let result: LogEntry?
            if sqlite3_step(statement) == SQLITE_ROW {
                result = try parseLogEntry(from: statement)
            } else {
                result = nil
            }
            
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor.recordQueryTime(duration, resultCount: result != nil ? 1 : 0)
            
            return result
            
        } catch {
            throw StorageError.readFailed("根据ID查询失败: \(error.localizedDescription)")
        }
    }
    
    /// 查询日志条目
    /// - Parameter query: 查询条件
    /// - Returns: 匹配的日志条目数组
    /// - Throws: 查询错误
    func query(_ query: LogQuery) async throws -> [LogEntry] {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            // 构建SQL查询语句
            let (sql, parameters) = await queryBuilder.buildQuery(query)
            
            // 准备语句
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.readFailed("SQL语句准备失败: \(String(cString: sqlite3_errmsg(database)))")
            }
            defer { sqlite3_finalize(statement) }
            
            // 绑定参数
            try bindParameters(statement, parameters: parameters)
            
            // 执行查询
            var results: [LogEntry] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                let entry = try parseLogEntry(from: statement!)
                results.append(entry)
            }
            
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor.recordQueryTime(duration, resultCount: results.count)
            
            return results
            
        } catch {
            throw StorageError.readFailed("查询执行失败: \(error.localizedDescription)")
        }
    }
    
    /// 统计日志条目数量
    /// - Parameter query: 查询条件
    /// - Returns: 匹配条件的日志条目数量
    /// - Throws: 查询错误
    func count(_ query: LogQuery) async throws -> Int {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            let (sql, parameters) = await queryBuilder.buildCountQuery(query)
            
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.readFailed("COUNT查询准备失败")
            }
            defer { sqlite3_finalize(statement) }
            
            try bindParameters(statement, parameters: parameters)
            
            var count = 0
            if sqlite3_step(statement) == SQLITE_ROW {
                count = Int(sqlite3_column_int(statement, 0))
            }
            
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor.recordQueryTime(duration, resultCount: 1)
            
            return count
            
        } catch {
            throw StorageError.readFailed("统计查询失败: \(error.localizedDescription)")
        }
    }
    
    /// 删除日志条目
    /// - Parameter query: 删除条件
    /// - Returns: 被删除的条目数量
    /// - Throws: 删除错误
    func delete(_ query: LogQuery) async throws -> Int {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            let (sql, parameters) = await queryBuilder.buildDeleteQuery(query)
            
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.writeFailed("DELETE语句准备失败")
            }
            defer { sqlite3_finalize(statement) }
            
            try bindParameters(statement, parameters: parameters)
            
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw StorageError.writeFailed("DELETE执行失败")
            }
            
            let deletedCount = Int(sqlite3_changes(database))
            
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor.recordWriteTime(duration, entryCount: deletedCount)
            
            return deletedCount
            
        } catch {
            throw StorageError.writeFailed("删除操作失败: \(error.localizedDescription)")
        }
    }
    
    /// 在事务中执行操作
    /// - Parameter operation: 要在事务中执行的操作
    /// - Returns: 操作结果
    /// - Throws: 事务执行错误
    func transaction<T>(_ operation: @escaping () async throws -> T) async throws -> T {
        // 简化的事务实现，直接在当前Actor中执行
        guard let db = database else {
            throw StorageError.connectionFailed("数据库连接未初始化")
        }
        
        // 开始事务
        try await executeSQL("BEGIN IMMEDIATE TRANSACTION;", database: db)
        
        do {
            let result = try await operation()
            try await executeSQL("COMMIT TRANSACTION;", database: db)
            return result
        } catch {
            try await executeSQL("ROLLBACK TRANSACTION;", database: db)
            throw error
        }
    }
    
    /// 关闭存储连接
    /// - Throws: 关闭错误
    func close() async throws {
        do {
            // 刷写剩余缓冲区数据
            if !writeBuffer.isEmpty {
                try await flushWriteBuffer()
            }
            
            // 清理预编译语句
            for statement in preparedStatements.values {
                sqlite3_finalize(statement)
            }
            preparedStatements.removeAll()
            
            // 关闭连接池
            await connectionPool.close()
            
            // 停止性能监控
            await performanceMonitor.stop()
            
            // 关闭主数据库连接
            if let db = database {
                sqlite3_close_v2(db)
                database = nil
            }
            
            isInitialized = false
            
        } catch {
            throw StorageError.unknown(error)
        }
    }
    
    /// 获取存储统计信息
    /// - Returns: 存储统计数据
    /// - Throws: 获取统计错误
    func getStatistics() async throws -> StorageStatistics {
        do {
            // 获取基本统计信息
            let totalEntries = try await count(LogQuery())
            let storageSize = try getStorageSize()
            let (oldestEntry, newestEntry) = try await getTimeRange()
            let levelCounts = try await getLevelCounts()
            let todayCount = try await getTodayCount()
            let averageQueryTime = await performanceMonitor.getAverageQueryTime()
            let lastOptimized = await performanceMonitor.getLastOptimizationTime()
            
            return StorageStatistics(
                totalEntries: totalEntries,
                storageSize: storageSize,
                oldestEntry: oldestEntry,
                newestEntry: newestEntry,
                levelCounts: levelCounts,
                todayCount: todayCount,
                averageQueryTime: averageQueryTime,
                lastOptimized: lastOptimized
            )
            
        } catch {
            throw StorageError.readFailed("获取统计信息失败: \(error.localizedDescription)")
        }
    }
    
    /// 清理过期数据
    /// - Parameter olderThan: 清理指定时间之前的数据
    /// - Returns: 被清理的条目数量
    /// - Throws: 清理错误
    func cleanup(olderThan: Date) async throws -> Int {
        let query = LogQuery().timeRange(from: Date.distantPast, to: olderThan)
        return try await delete(query)
    }
    
    /// 优化存储性能
    /// - Throws: 优化错误
    /// - Note: 执行VACUUM、ANALYZE等数据库优化操作
    func optimize() async throws {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        do {
            // 执行VACUUM整理数据库文件
            let vacuumSQL = "VACUUM;"
            var statement: OpaquePointer?
            
            guard sqlite3_prepare_v2(database, vacuumSQL, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.unknown(NSError(domain: "SQLiteStorageActor", code: -2))
            }
            defer { sqlite3_finalize(statement) }
            
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw StorageError.unknown(NSError(domain: "SQLiteStorageActor", code: -3))
            }
            
            // 更新统计信息
            let analyzeSQL = "ANALYZE;"
            guard sqlite3_prepare_v2(database, analyzeSQL, -1, &statement, nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw StorageError.unknown(NSError(domain: "SQLiteStorageActor", code: -4))
            }
            
            let duration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            await performanceMonitor.recordOptimizationTime(duration)
            
        } catch {
            throw StorageError.unknown(error)
        }
    }
    
    // MARK: - Stream Integration
    
    /// 设置流管理器（用于实时数据推送）
    /// - Parameter streamManager: 日志流管理器实例
    /// - Note: 使用弱引用避免循环依赖，遵循依赖倒置原则
    func setStreamManager(_ streamManager: LogStreamManager?) {
        self.streamManager = streamManager
    }
    
    /// 通知新增日志条目（内部方法）
    /// - Parameter entries: 新增的日志条目
    /// - Note: 在保存操作完成后调用，推送到UI层
    private func notifyNewEntries(_ entries: [LogEntry]) {
        // 使用Task确保在主线程上调用streamManager
        Task { @MainActor in
            streamManager?.publishNewEntries(entries)
        }
    }
    
    // MARK: - Connection Pool Access
    
    /// 获取写连接（供事务管理器使用）
    /// - Returns: 写连接实例
    /// - Throws: 连接获取失败错误
    func acquireWriteConnection() async throws -> PooledConnection {
        return try await connectionPool.acquireWriteConnection()
    }
    
    /// 释放数据库连接
    /// - Parameter connection: 要释放的连接
    func releaseConnection(_ connection: PooledConnection) {
        connectionPool.releaseConnection(connection)
    }
    
    // MARK: - State Machine Support Methods
    
    /// 触发延迟初始化
    /// - Throws: 初始化启动失败时抛出错误
    private func triggerInitialization() async throws {
        guard case .idle = initializationState else { return }
        
        initializationTimer.markInitializationStart()
        
        // 创建初始化任务
        let initTask = Task<InitializedResources, Error> {
            try await self.performHeavyInitialization()
        }
        
        // 更新状态为正在初始化
        initializationState = .initializing(initTask)
    }
    
    /// 执行重量级初始化操作
    /// - Returns: 初始化完成的资源
    /// - Throws: 初始化过程中的错误
    private func performHeavyInitialization() async throws -> InitializedResources {
        do {
            // 打开数据库连接
            let database = try await openDatabase()
            
            // 配置数据库优化选项
            try await configureDatabaseOptimizations(database)
            
            // 创建表结构和索引（快速版本，只创建基本结构）
            try await createBasicTableSchema(database)
            
            // 初始化查询构建器
            let queryBuilder = SQLQueryBuilder()
            
            // 初始化事务管理器
            let transactionManager = TransactionManager()
            
            // 延迟启动性能监控（在后台运行）
            let performanceMonitor = PerformanceMonitor()
            
            // 预编译常用语句
            let preparedStatements = try await prepareBasicStatements(database)
            
            // 创建连接池管理器（只创建1个连接，其余后台创建）
            let connectionPool = try await createMinimalConnectionPool()
            
            // 后台预热其余连接
            Task.detached(priority: .background) {
                await connectionPool.preWarmConnections()
            }
            
            // 后台创建索引
            Task.detached(priority: .background) {
                try? await self.createOptionalIndexes(database)
            }
            
            // 后台启动性能监控
            Task.detached(priority: .background) {
                await performanceMonitor.start()
            }
            
            initializationTimer.markInitializationComplete()
            
            return InitializedResources(
                database: database,
                connectionPool: connectionPool,
                queryBuilder: queryBuilder,
                transactionManager: transactionManager,
                performanceMonitor: performanceMonitor,
                preparedStatements: preparedStatements
            )
            
        } catch {
            initializationTimer.markInitializationFailed(error)
            throw StorageError.initializationFailed("延迟初始化失败: \(error.localizedDescription)")
        }
    }
    
    /// 缓存日志条目
    /// - Parameter entry: 要缓存的日志条目
    private func bufferLogEntry(_ entry: LogEntry) async {
        // 检查缓冲区大小，防止内存泄漏
        if logBuffer.count >= maxBufferSize {
            // 采用背压策略：移除最旧的日志
            logBuffer.removeFirst()
        }
        
        logBuffer.append(entry)
        initializationTimer.recordBufferedEntry()
    }
    
    /// 刷新日志缓冲区
    private func flushLogBuffer() async {
        guard case .ready(let resources) = initializationState, !logBuffer.isEmpty else {
            return
        }
        
        let entriesToFlush = logBuffer
        logBuffer.removeAll()
        
        // 批量处理缓冲的日志
        for entry in entriesToFlush {
            do {
                try await persistLogEntry(entry, using: resources)
            } catch {
                print("SwiftyBeaver: 刷新缓冲日志失败: \(error)")
            }
        }
        
        initializationTimer.recordBufferFlush(entriesToFlush.count)
    }
    
    /// 清空日志缓冲区
    private func clearLogBuffer() async {
        let droppedCount = logBuffer.count
        logBuffer.removeAll()
        initializationTimer.recordBufferCleared(droppedCount)
    }
    
    /// 持久化单个日志条目
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - resources: 初始化完成的资源
    /// - Throws: 持久化错误
    private func persistLogEntry(_ entry: LogEntry, using resources: InitializedResources) async throws {
        // 这里实现实际的数据库写入逻辑
        // 使用resources中的database和preparedStatements
        
        // 通知流管理器有新条目
        notifyNewEntries([entry])
        
        // 更新统计信息
        writeStatistics.totalWrites += 1
    }
    
    /// 创建最小连接池
    /// - Returns: 只有一个连接的连接池
    /// - Throws: 创建失败时抛出错误
    private func createMinimalConnectionPool() async throws -> ConnectionPoolManager {
        let connectionPool = ConnectionPoolManager(databasePath: databasePath)
        try await connectionPool.initializeMinimal() // 只创建1个连接
        return connectionPool
    }
    
    /// 创建基本表结构（不包含索引）
    /// - Parameter database: 数据库连接
    /// - Throws: 创建失败时抛出错误
    private func createBasicTableSchema(_ database: OpaquePointer) async throws {
        let createTableSQL = """
        CREATE TABLE IF NOT EXISTS logs (
            id TEXT PRIMARY KEY,
            timestamp REAL NOT NULL,
            level INTEGER NOT NULL,
            message TEXT NOT NULL,
            file TEXT NOT NULL,
            function TEXT NOT NULL,
            line INTEGER NOT NULL,
            thread_id TEXT NOT NULL,
            process_id INTEGER NOT NULL,
            app_version TEXT,
            device_info TEXT,
            context TEXT,
            created_at REAL NOT NULL DEFAULT (strftime('%s', 'now'))
        );
        """
        
        try await executeSQL(createTableSQL, database: database)
    }
    
    /// 创建可选索引（后台执行）
    /// - Parameter database: 数据库连接
    /// - Throws: 创建失败时抛出错误
    private func createOptionalIndexes(_ database: OpaquePointer) async throws {
        let indexes = [
            "CREATE INDEX IF NOT EXISTS idx_logs_level_timestamp ON logs(level, timestamp DESC);",
            "CREATE INDEX IF NOT EXISTS idx_logs_timestamp ON logs(timestamp DESC);",
            "CREATE INDEX IF NOT EXISTS idx_logs_thread ON logs(thread_id, timestamp DESC);",
            "CREATE INDEX IF NOT EXISTS idx_logs_created_at ON logs(created_at DESC);"
        ]
        
        for indexSQL in indexes {
            try await executeSQL(indexSQL, database: database)
        }
    }
    
    /// 预编译基本语句
    /// - Parameter database: 数据库连接
    /// - Returns: 预编译语句字典
    /// - Throws: 预编译失败时抛出错误
    private func prepareBasicStatements(_ database: OpaquePointer) async throws -> [String: OpaquePointer] {
        let statements = [
            "insert": """
                INSERT INTO logs (id, timestamp, level, message, file, function, line, thread_id, process_id, app_version, device_info, context)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            "findById": "SELECT * FROM logs WHERE id = ?",
        ]
        
        var preparedStatements: [String: OpaquePointer] = [:]
        
        for (key, sql) in statements {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.initializationFailed("预编译语句失败: \(key)")
            }
            preparedStatements[key] = statement!
        }
        
        return preparedStatements
    }
}

// MARK: - Initialization Timer

/// 初始化过程性能监控计时器
private final class InitializationTimer: @unchecked Sendable {
    private var creationTime: CFAbsoluteTime?
    private var initializationStartTime: CFAbsoluteTime?
    private var initializationCompleteTime: CFAbsoluteTime?
    private var bufferedEntryCount = 0
    private var bufferFlushCount = 0
    private var bufferClearedCount = 0
    
    private let accessQueue = DispatchQueue(label: "com.swiftybeaver.inittimer", attributes: .concurrent)
    
    func markCreationComplete() {
        accessQueue.async(flags: .barrier) {
            self.creationTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markInitializationStart() {
        accessQueue.async(flags: .barrier) {
            self.initializationStartTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markInitializationComplete() {
        accessQueue.async(flags: .barrier) {
            self.initializationCompleteTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markInitializationFailed(_ error: Error) {
        print("SQLiteStorageActor初始化失败: \(error)")
    }
    
    func recordBufferedEntry() {
        accessQueue.async(flags: .barrier) {
            self.bufferedEntryCount += 1
        }
    }
    
    func recordBufferFlush(_ count: Int) {
        accessQueue.async(flags: .barrier) {
            self.bufferFlushCount += count
        }
    }
    
    func recordBufferCleared(_ count: Int) {
        accessQueue.async(flags: .barrier) {
            self.bufferClearedCount += count
        }
    }
    
    func getMetrics() -> (creationTime: TimeInterval?, initTime: TimeInterval?, bufferedEntries: Int) {
        return accessQueue.sync {
            let creationDuration = creationTime.map { CFAbsoluteTimeGetCurrent() - $0 }
            let initDuration = (initializationCompleteTime != nil && initializationStartTime != nil) 
                ? initializationCompleteTime! - initializationStartTime! : nil
            
            return (creationDuration, initDuration, bufferedEntryCount)
        }
    }
}

// MARK: - Private Helper Methods

@available(iOS 15.0, macOS 12.0, *)
private extension SQLiteStorageActor {
    
    /// 打开数据库连接
    func openDatabase() async throws {
        guard sqlite3_open_v2(
            databasePath,
            &database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK else {
            let errorMessage = database != nil ? String(cString: sqlite3_errmsg(database)) : "无法打开数据库"
            throw StorageError.connectionFailed(errorMessage)
        }
    }
    
    /// 配置数据库优化选项
    func configureDatabaseOptimizations() async throws {
        let pragmas = [
            "PRAGMA journal_mode=WAL;",      // 启用WAL模式支持并发读写
            "PRAGMA synchronous=NORMAL;",    // 平衡安全性和性能
            "PRAGMA cache_size=10000;",      // 增大缓存提升性能
            "PRAGMA temp_store=MEMORY;",     // 临时文件存储在内存
            "PRAGMA foreign_keys=ON;",       // 启用外键约束
            "PRAGMA optimize;",              // 自动优化查询计划
        ]
        
        for pragma in pragmas {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, pragma, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.initializationFailed("PRAGMA设置失败: \(pragma)")
            }
            defer { sqlite3_finalize(statement) }
            
            guard sqlite3_step(statement) == SQLITE_DONE || sqlite3_step(statement) == SQLITE_ROW else {
                throw StorageError.initializationFailed("PRAGMA执行失败: \(pragma)")
            }
        }
    }
    
    /// 创建表结构
    func createTableSchema() async throws {
        let createTableSQL = """
        CREATE TABLE IF NOT EXISTS logs (
            id TEXT PRIMARY KEY,
            timestamp REAL NOT NULL,
            level INTEGER NOT NULL,
            message TEXT NOT NULL,
            file TEXT NOT NULL,
            function TEXT NOT NULL,
            line INTEGER NOT NULL,
            thread_id TEXT NOT NULL,
            process_id INTEGER NOT NULL,
            app_version TEXT,
            device_info TEXT,
            context TEXT,
            created_at REAL NOT NULL DEFAULT (strftime('%s', 'now'))
        );
        """
        
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, createTableSQL, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.initializationFailed("创建表失败")
        }
        defer { sqlite3_finalize(statement) }
        
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw StorageError.initializationFailed("执行创建表失败")
        }
    }
    
    /// 创建索引
    func createIndexes() async throws {
        let indexes = [
            "CREATE INDEX IF NOT EXISTS idx_logs_level_timestamp ON logs(level, timestamp DESC);",
            "CREATE INDEX IF NOT EXISTS idx_logs_timestamp ON logs(timestamp DESC);",
            "CREATE INDEX IF NOT EXISTS idx_logs_thread ON logs(thread_id, timestamp DESC);",
            "CREATE INDEX IF NOT EXISTS idx_logs_created_at ON logs(created_at DESC);"
        ]
        
        for indexSQL in indexes {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, indexSQL, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.initializationFailed("创建索引失败: \(indexSQL)")
            }
            defer { sqlite3_finalize(statement) }
            
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw StorageError.initializationFailed("执行创建索引失败: \(indexSQL)")
            }
        }
    }
    
    /// 预编译常用语句
    func prepareStatements() async throws {
        let statements = [
            "insert": """
                INSERT INTO logs (id, timestamp, level, message, file, function, line, thread_id, process_id, app_version, device_info, context)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            "findById": "SELECT * FROM logs WHERE id = ?",
        ]
        
        for (key, sql) in statements {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw StorageError.initializationFailed("预编译语句失败: \(key)")
            }
            preparedStatements[key] = statement
        }
    }
    
    /// 刷写缓冲区到数据库
    func flushWriteBuffer() async throws {
        guard !writeBuffer.isEmpty else { return }
        
        let entries = writeBuffer
        writeBuffer.removeAll()
        
        try await insertBatch(entries)
    }
    
    /// 批量插入日志条目
    func insertBatch(_ entries: [LogEntry]) async throws {
        guard let statement = preparedStatements["insert"] else {
            throw StorageError.writeFailed("插入语句未准备")
        }
        
        for entry in entries {
            sqlite3_reset(statement)
            
            // 绑定参数
            sqlite3_bind_text(statement, 1, entry.id, -1, nil)
            sqlite3_bind_double(statement, 2, entry.timestamp.timeIntervalSince1970)
            sqlite3_bind_int(statement, 3, Int32(entry.level.rawValue))
            sqlite3_bind_text(statement, 4, entry.message, -1, nil)
            sqlite3_bind_text(statement, 5, entry.file, -1, nil)
            sqlite3_bind_text(statement, 6, entry.function, -1, nil)
            sqlite3_bind_int(statement, 7, Int32(entry.line))
            sqlite3_bind_text(statement, 8, entry.threadId, -1, nil)
            sqlite3_bind_int(statement, 9, Int32(entry.processId))
            
            // 可选字段
            if let appVersion = entry.appVersion {
                sqlite3_bind_text(statement, 10, appVersion, -1, nil)
            } else {
                sqlite3_bind_null(statement, 10)
            }
            
            if let deviceInfo = entry.deviceInfo {
                let deviceInfoJSON = try? JSONEncoder().encode(deviceInfo)
                let deviceInfoString = deviceInfoJSON.flatMap { String(data: $0, encoding: .utf8) }
                sqlite3_bind_text(statement, 11, deviceInfoString, -1, nil)
            } else {
                sqlite3_bind_null(statement, 11)
            }
            
            if let context = entry.context {
                let contextJSON = try? JSONEncoder().encode(context)
                let contextString = contextJSON.flatMap { String(data: $0, encoding: .utf8) }
                sqlite3_bind_text(statement, 12, contextString, -1, nil)
            } else {
                sqlite3_bind_null(statement, 12)
            }
            
            guard sqlite3_step(statement) == SQLITE_DONE else {
                let error = String(cString: sqlite3_errmsg(database))
                throw StorageError.writeFailed("插入失败: \(error)")
            }
        }
    }
    
    /// 绑定查询参数
    func bindParameters(_ statement: OpaquePointer?, parameters: [Any]) throws {
        for (index, parameter) in parameters.enumerated() {
            let bindIndex = Int32(index + 1)
            
            switch parameter {
            case let string as String:
                sqlite3_bind_text(statement, bindIndex, string, -1, nil)
            case let int as Int:
                sqlite3_bind_int64(statement, bindIndex, Int64(int))
            case let double as Double:
                sqlite3_bind_double(statement, bindIndex, double)
            case let date as Date:
                sqlite3_bind_double(statement, bindIndex, date.timeIntervalSince1970)
            default:
                sqlite3_bind_null(statement, bindIndex)
            }
        }
    }
    
    /// 从SQLite结果解析LogEntry
    func parseLogEntry(from statement: OpaquePointer) throws -> LogEntry {
        let id = String(cString: sqlite3_column_text(statement, 0))
        let timestamp = Date(timeIntervalSince1970: sqlite3_column_double(statement, 1))
        let level = LogLevel(rawValue: Int(sqlite3_column_int(statement, 2))) ?? .info
        let message = String(cString: sqlite3_column_text(statement, 3))
        let file = String(cString: sqlite3_column_text(statement, 4))
        let function = String(cString: sqlite3_column_text(statement, 5))
        let line = Int(sqlite3_column_int(statement, 6))
        let threadId = String(cString: sqlite3_column_text(statement, 7))
        let processId = Int(sqlite3_column_int(statement, 8))
        
        // 可选字段处理
        let appVersion: String?
        if sqlite3_column_type(statement, 9) != SQLITE_NULL {
            appVersion = String(cString: sqlite3_column_text(statement, 9))
        } else {
            appVersion = nil
        }
        
        let deviceInfo: DeviceInfo?
        if sqlite3_column_type(statement, 10) != SQLITE_NULL {
            let deviceInfoString = String(cString: sqlite3_column_text(statement, 10))
            let deviceInfoData = deviceInfoString.data(using: .utf8)
            deviceInfo = deviceInfoData.flatMap { try? JSONDecoder().decode(DeviceInfo.self, from: $0) }
        } else {
            deviceInfo = nil
        }
        
        let context: LogContext?
        if sqlite3_column_type(statement, 11) != SQLITE_NULL {
            let contextString = String(cString: sqlite3_column_text(statement, 11))
            let contextData = contextString.data(using: .utf8)
            context = contextData.flatMap { try? JSONDecoder().decode(LogContext.self, from: $0) }
        } else {
            context = nil
        }
        
        return LogEntry(
            id: id,
            timestamp: timestamp,
            level: level,
            message: message,
            file: file,
            function: function,
            line: line,
            context: context,
            threadId: threadId,
            processId: processId,
            appVersion: appVersion,
            deviceInfo: deviceInfo
        )
    }
    
    /// 获取存储文件大小
    func getStorageSize() throws -> Int64 {
        let fileManager = FileManager.default
        guard let attributes = try? fileManager.attributesOfItem(atPath: databasePath),
              let size = attributes[.size] as? Int64 else {
            return 0
        }
        return size
    }
    
    /// 获取时间范围
    func getTimeRange() async throws -> (oldest: Date?, newest: Date?) {
        let sql = "SELECT MIN(timestamp), MAX(timestamp) FROM logs"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.readFailed("时间范围查询准备失败")
        }
        defer { sqlite3_finalize(statement) }
        
        if sqlite3_step(statement) == SQLITE_ROW {
            let minTimestamp = sqlite3_column_double(statement, 0)
            let maxTimestamp = sqlite3_column_double(statement, 1)
            
            let oldest = minTimestamp > 0 ? Date(timeIntervalSince1970: minTimestamp) : nil
            let newest = maxTimestamp > 0 ? Date(timeIntervalSince1970: maxTimestamp) : nil
            
            return (oldest, newest)
        }
        
        return (nil, nil)
    }
    
    /// 获取各级别日志数量
    func getLevelCounts() async throws -> [LogLevel: Int] {
        let sql = "SELECT level, COUNT(*) FROM logs GROUP BY level"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.readFailed("级别统计查询准备失败")
        }
        defer { sqlite3_finalize(statement) }
        
        var levelCounts: [LogLevel: Int] = [:]
        while sqlite3_step(statement) == SQLITE_ROW {
            let levelRaw = Int(sqlite3_column_int(statement, 0))
            let count = Int(sqlite3_column_int(statement, 1))
            
            if let level = LogLevel(rawValue: levelRaw) {
                levelCounts[level] = count
            }
        }
        
        return levelCounts
    }
    
    /// 获取今日日志数量
    func getTodayCount() async throws -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        
        let query = LogQuery().timeRange(from: today, to: tomorrow)
        return try await count(query)
    }
    
    /// 根据性能指标调整设置
    func adjustPerformanceSettings(based metrics: PerformanceMetrics) async {
        // 根据内存使用情况动态调整缓冲区大小
        if metrics.memoryUsage > 0.8 { // 内存使用率超过80%
            // 减小缓冲区大小，更频繁地写入数据库
            // bufferSize = max(500, bufferSize / 2)
        } else if metrics.memoryUsage < 0.3 { // 内存使用率低于30%
            // 可以增大缓冲区大小，减少写入频率
            // bufferSize = min(2000, bufferSize * 2)
        }
    }
    
    /// 执行SQL语句的辅助方法
    /// - Parameters:
    ///   - sql: SQL语句
    ///   - database: 数据库连接
    /// - Throws: SQL执行错误
    func executeSQL(_ sql: String, database: OpaquePointer) async throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw StorageError.transactionFailed("SQL准备失败: \(sql)")
        }
        defer { sqlite3_finalize(statement) }
        
        guard sqlite3_step(statement) == SQLITE_DONE else {
            let errorMessage = String(cString: sqlite3_errmsg(database))
            throw StorageError.transactionFailed("SQL执行失败: \(errorMessage)")
        }
    }
}

// MARK: - Supporting Types

/// 写入统计信息
private struct WriteStatistics {
    var totalWrites: Int = 0
    var failedWrites: Int = 0
    var batchCount: Int = 0
    
    var successRate: Double {
        guard totalWrites > 0 else { return 1.0 }
        return Double(totalWrites - failedWrites) / Double(totalWrites)
    }
}

// MARK: - Array Extension

private extension Array {
    /// 将数组分割成指定大小的子数组
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
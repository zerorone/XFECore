//
//  ConnectionPoolManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import SQLite3

/// 连接池管理器，负责管理SQLite数据库连接的生命周期
/// 
/// 遵循单一职责原则：专门负责数据库连接的创建、复用、销毁等管理工作
/// 支持读写分离，提供高并发性能优化
/// 实现连接健康检查、自动重连、负载均衡等企业级特性
final class ConnectionPoolManager: @unchecked Sendable {
    
    // MARK: - Configuration
    
    /// 最大读连接数
    private let maxReadConnections: Int = 8
    
    /// 最大写连接数 (SQLite建议单写连接)
    private let maxWriteConnections: Int = 1
    
    /// 连接超时时间 (秒)
    private let connectionTimeout: TimeInterval = 30.0
    
    /// 健康检查间隔 (秒)
    private let healthCheckInterval: TimeInterval = 60.0
    
    // MARK: - Properties
    
    /// 数据库文件路径
    private let databasePath: String
    
    /// 读连接池
    private var readConnectionPool: [PooledConnection] = []
    
    /// 写连接池
    private var writeConnectionPool: [PooledConnection] = []
    
    /// 连接池锁，确保线程安全
    private let poolLock = NSLock()
    
    /// 健康检查定时器
    private var healthCheckTimer: Timer?
    
    /// 连接池初始化状态
    private var isInitialized = false
    
    /// 统计信息
    private var statistics = PoolStatistics()
    
    // MARK: - Initialization
    
    /// 初始化连接池管理器
    /// - Parameter databasePath: 数据库文件路径
    init(databasePath: String) {
        self.databasePath = databasePath
    }
    
    deinit {
        Task {
            await close()
        }
    }
    
    // MARK: - Public Methods
    
    /// 初始化连接池（完整版本）
    /// - Throws: 初始化失败时抛出错误
    func initialize() async throws {
        guard !isInitialized else { return }
        
        poolLock.lock()
        defer { poolLock.unlock() }
        
        do {
            // 预创建读连接
            for i in 0..<maxReadConnections {
                let connection = try createConnection(isReadOnly: true, connectionId: "read_\(i)")
                readConnectionPool.append(connection)
            }
            
            // 预创建写连接
            for i in 0..<maxWriteConnections {
                let connection = try createConnection(isReadOnly: false, connectionId: "write_\(i)")
                writeConnectionPool.append(connection)
            }
            
            // 启动健康检查定时器
            startHealthCheck()
            
            isInitialized = true
            statistics.poolInitializedAt = Date()
            
        } catch {
            // 清理已创建的连接
            await cleanupConnections()
            throw StorageError.initializationFailed("连接池初始化失败: \(error.localizedDescription)")
        }
    }
    
    /// 最小初始化（只创建1个连接）
    /// - Throws: 初始化失败时抛出错误
    func initializeMinimal() async throws {
        guard !isInitialized else { return }
        
        poolLock.lock()
        defer { poolLock.unlock() }
        
        do {
            // 只创建1个写连接用于基本功能
            let connection = try createConnection(isReadOnly: false, connectionId: "write_0")
            writeConnectionPool.append(connection)
            
            isInitialized = true
            statistics.poolInitializedAt = Date()
            
        } catch {
            // 清理已创建的连接
            await cleanupConnections()
            throw StorageError.initializationFailed("连接池最小初始化失败: \(error.localizedDescription)")
        }
    }
    
    /// 预热其余连接（后台执行）
    func preWarmConnections() async {
        guard isInitialized else { return }
        
        // 预热读连接
        for i in 0..<maxReadConnections {
            do {
                let connection = try createConnection(isReadOnly: true, connectionId: "read_\(i)")
                poolLock.lock()
                readConnectionPool.append(connection)
                poolLock.unlock()
                
                // 给其他任务让出时间
                await Task.yield()
                
            } catch {
                print("预热读连接失败: \(error)")
            }
        }
        
        // 启动健康检查定时器
        poolLock.lock()
        startHealthCheck()
        poolLock.unlock()
    }
    
    /// 获取读连接
    /// - Returns: 可用的读连接
    /// - Throws: 无法获取连接时抛出错误
    func acquireReadConnection() async throws -> PooledConnection {
        let startTime = Date()
        defer {
            let duration = Date().timeIntervalSince(startTime)
            statistics.recordAcquisitionTime(duration, isRead: true)
        }
        
        guard isInitialized else {
            throw StorageError.connectionFailed("连接池未初始化")
        }
        
        return try await withTimeout(connectionTimeout) {
            while true {
                poolLock.lock()
                
                // 查找可用的读连接
                for (index, connection) in readConnectionPool.enumerated() {
                    if connection.isAvailable && connection.isHealthy {
                        readConnectionPool[index].acquire()
                        poolLock.unlock()
                        statistics.totalReadAcquisitions += 1
                        return connection
                    }
                }
                
                poolLock.unlock()
                
                // 如果没有可用连接，等待一小段时间后重试
                try await Task.sleep(nanoseconds: 10_000_000) // 10ms
            }
        }
    }
    
    /// 获取写连接
    /// - Returns: 可用的写连接
    /// - Throws: 无法获取连接时抛出错误
    func acquireWriteConnection() async throws -> PooledConnection {
        let startTime = Date()
        defer {
            let duration = Date().timeIntervalSince(startTime)
            statistics.recordAcquisitionTime(duration, isRead: false)
        }
        
        guard isInitialized else {
            throw StorageError.connectionFailed("连接池未初始化")
        }
        
        return try await withTimeout(connectionTimeout) {
            while true {
                poolLock.lock()
                
                // 查找可用的写连接
                for (index, connection) in writeConnectionPool.enumerated() {
                    if connection.isAvailable && connection.isHealthy {
                        writeConnectionPool[index].acquire()
                        poolLock.unlock()
                        statistics.totalWriteAcquisitions += 1
                        return connection
                    }
                }
                
                poolLock.unlock()
                
                // 如果没有可用连接，等待一小段时间后重试
                try await Task.sleep(nanoseconds: 10_000_000) // 10ms
            }
        }
    }
    
    /// 释放连接
    /// - Parameter connection: 要释放的连接
    func releaseConnection(_ connection: PooledConnection) {
        poolLock.lock()
        defer { poolLock.unlock() }
        
        // 查找并释放读连接
        for (index, poolConnection) in readConnectionPool.enumerated() {
            if poolConnection.id == connection.id {
                readConnectionPool[index].release()
                statistics.totalReadReleases += 1
                return
            }
        }
        
        // 查找并释放写连接
        for (index, poolConnection) in writeConnectionPool.enumerated() {
            if poolConnection.id == connection.id {
                writeConnectionPool[index].release()
                statistics.totalWriteReleases += 1
                return
            }
        }
    }
    
    /// 获取连接池统计信息
    /// - Returns: 连接池统计数据
    func getStatistics() -> ConnectionPoolStatistics {
        poolLock.lock()
        defer { poolLock.unlock() }
        
        let availableReadConnections = readConnectionPool.filter { $0.isAvailable }.count
        let availableWriteConnections = writeConnectionPool.filter { $0.isAvailable }.count
        let healthyConnections = (readConnectionPool + writeConnectionPool).filter { $0.isHealthy }.count
        
        return ConnectionPoolStatistics(
            totalReadConnections: readConnectionPool.count,
            totalWriteConnections: writeConnectionPool.count,
            availableReadConnections: availableReadConnections,
            availableWriteConnections: availableWriteConnections,
            healthyConnections: healthyConnections,
            totalAcquisitions: statistics.totalReadAcquisitions + statistics.totalWriteAcquisitions,
            totalReleases: statistics.totalReadReleases + statistics.totalWriteReleases,
            averageAcquisitionTime: statistics.averageAcquisitionTime,
            poolInitializedAt: statistics.poolInitializedAt,
            lastHealthCheck: statistics.lastHealthCheck
        )
    }
    
    /// 关闭连接池
    func close() async {
        poolLock.lock()
        defer { poolLock.unlock() }
        
        // 停止健康检查
        healthCheckTimer?.invalidate()
        healthCheckTimer = nil
        
        // 清理所有连接
        await cleanupConnections()
        
        isInitialized = false
    }
}

// MARK: - Private Methods

private extension ConnectionPoolManager {
    
    /// 创建新的数据库连接
    /// - Parameters:
    ///   - isReadOnly: 是否为只读连接
    ///   - connectionId: 连接标识符
    /// - Returns: 新创建的连接
    /// - Throws: 连接创建失败时抛出错误
    func createConnection(isReadOnly: Bool, connectionId: String) throws -> PooledConnection {
        var database: OpaquePointer?
        
        // 配置连接标志
        let flags = isReadOnly ? 
            (SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX) :
            (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX)
        
        // 打开数据库连接
        guard sqlite3_open_v2(databasePath, &database, flags, nil) == SQLITE_OK else {
            let errorMessage = database != nil ? String(cString: sqlite3_errmsg(database)) : "无法创建数据库连接"
            sqlite3_close_v2(database)
            throw StorageError.connectionFailed(errorMessage)
        }
        
        guard let db = database else {
            throw StorageError.connectionFailed("数据库连接指针为空")
        }
        
        // 配置连接优化参数
        try configureConnection(db, isReadOnly: isReadOnly)
        
        return PooledConnection(
            id: connectionId,
            database: db,
            isReadOnly: isReadOnly,
            createdAt: Date()
        )
    }
    
    /// 配置连接优化参数
    /// - Parameters:
    ///   - database: 数据库连接
    ///   - isReadOnly: 是否为只读连接
    /// - Throws: 配置失败时抛出错误
    func configureConnection(_ database: OpaquePointer, isReadOnly: Bool) throws {
        let pragmas: [String]
        
        if isReadOnly {
            // 只读连接的优化配置
            pragmas = [
                "PRAGMA cache_size=5000;",        // 较小的缓存，节省内存
                "PRAGMA temp_store=MEMORY;",      // 临时文件存储在内存
                "PRAGMA query_only=ON;",          // 确保只读模式
            ]
        } else {
            // 读写连接的优化配置
            pragmas = [
                "PRAGMA journal_mode=WAL;",       // 启用WAL模式
                "PRAGMA synchronous=NORMAL;",     // 平衡安全性和性能
                "PRAGMA cache_size=10000;",       // 更大的缓存
                "PRAGMA temp_store=MEMORY;",      // 临时文件存储在内存
                "PRAGMA foreign_keys=ON;",        // 启用外键约束
            ]
        }
        
        for pragma in pragmas {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, pragma, -1, &statement, nil) == SQLITE_OK else {
                sqlite3_finalize(statement)
                throw StorageError.connectionFailed("PRAGMA设置失败: \(pragma)")
            }
            
            let result = sqlite3_step(statement)
            sqlite3_finalize(statement)
            
            guard result == SQLITE_DONE || result == SQLITE_ROW else {
                throw StorageError.connectionFailed("PRAGMA执行失败: \(pragma)")
            }
        }
    }
    
    /// 启动健康检查定时器
    func startHealthCheck() {
        healthCheckTimer = Timer.scheduledTimer(withTimeInterval: healthCheckInterval, repeats: true) { [weak self] _ in
            Task {
                await self?.performHealthCheck()
            }
        }
    }
    
    /// 执行健康检查
    func performHealthCheck() async {
        poolLock.lock()
        let allConnections = readConnectionPool + writeConnectionPool
        poolLock.unlock()
        
        for connection in allConnections {
            await checkConnectionHealth(connection)
        }
        
        statistics.lastHealthCheck = Date()
    }
    
    /// 检查单个连接的健康状态
    /// - Parameter connection: 要检查的连接
    func checkConnectionHealth(_ connection: PooledConnection) async {
        let healthCheckSQL = "SELECT 1"
        var statement: OpaquePointer?
        
        let isHealthy = sqlite3_prepare_v2(connection.database, healthCheckSQL, -1, &statement, nil) == SQLITE_OK &&
                       sqlite3_step(statement) == SQLITE_ROW &&
                       sqlite3_column_int(statement, 0) == 1
        
        sqlite3_finalize(statement)
        
        poolLock.lock()
        
        // 更新连接健康状态
        if let index = readConnectionPool.firstIndex(where: { $0.id == connection.id }) {
            readConnectionPool[index].updateHealthStatus(isHealthy)
        } else if let index = writeConnectionPool.firstIndex(where: { $0.id == connection.id }) {
            writeConnectionPool[index].updateHealthStatus(isHealthy)
        }
        
        poolLock.unlock()
        
        // 如果连接不健康，尝试重新创建
        if !isHealthy {
            await recreateConnection(connection)
        }
    }
    
    /// 重新创建不健康的连接
    /// - Parameter connection: 要重新创建的连接
    func recreateConnection(_ connection: PooledConnection) async {
        poolLock.lock()
        defer { poolLock.unlock() }
        
        // 关闭旧连接
        sqlite3_close_v2(connection.database)
        
        do {
            // 创建新连接
            let newConnection = try createConnection(
                isReadOnly: connection.isReadOnly,
                connectionId: connection.id
            )
            
            // 替换连接池中的连接
            if let index = readConnectionPool.firstIndex(where: { $0.id == connection.id }) {
                readConnectionPool[index] = newConnection
            } else if let index = writeConnectionPool.firstIndex(where: { $0.id == connection.id }) {
                writeConnectionPool[index] = newConnection
            }
            
            statistics.connectionRecreations += 1
            
        } catch {
            // 连接重新创建失败，记录错误
            print("连接重新创建失败: \(connection.id), 错误: \(error)")
        }
    }
    
    /// 清理所有连接
    func cleanupConnections() async {
        // 关闭所有读连接
        for connection in readConnectionPool {
            sqlite3_close_v2(connection.database)
        }
        readConnectionPool.removeAll()
        
        // 关闭所有写连接
        for connection in writeConnectionPool {
            sqlite3_close_v2(connection.database)
        }
        writeConnectionPool.removeAll()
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

/// 连接池中的连接对象
final class PooledConnection: @unchecked Sendable {
    /// 连接唯一标识符
    let id: String
    
    /// SQLite数据库连接指针
    let database: OpaquePointer
    
    /// 是否为只读连接
    let isReadOnly: Bool
    
    /// 连接创建时间
    let createdAt: Date
    
    /// 连接是否可用（未被占用）
    private(set) var isAvailable = true
    
    /// 连接是否健康
    private(set) var isHealthy = true
    
    /// 最后使用时间
    private(set) var lastUsedAt: Date?
    
    /// 使用次数统计
    private(set) var useCount = 0
    
    /// 连接锁
    private let connectionLock = NSLock()
    
    init(id: String, database: OpaquePointer, isReadOnly: Bool, createdAt: Date) {
        self.id = id
        self.database = database
        self.isReadOnly = isReadOnly
        self.createdAt = createdAt
    }
    
    /// 获取连接（标记为占用状态）
    func acquire() {
        connectionLock.lock()
        defer { connectionLock.unlock() }
        
        isAvailable = false
        lastUsedAt = Date()
        useCount += 1
    }
    
    /// 释放连接（标记为可用状态）
    func release() {
        connectionLock.lock()
        defer { connectionLock.unlock() }
        
        isAvailable = true
    }
    
    /// 更新健康状态
    /// - Parameter healthy: 是否健康
    func updateHealthStatus(_ healthy: Bool) {
        connectionLock.lock()
        defer { connectionLock.unlock() }
        
        isHealthy = healthy
    }
    
    /// 获取连接使用时长
    var connectionAge: TimeInterval {
        return Date().timeIntervalSince(createdAt)
    }
    
    /// 获取空闲时长
    var idleTime: TimeInterval {
        guard let lastUsed = lastUsedAt else { return connectionAge }
        return Date().timeIntervalSince(lastUsed)
    }
}

/// 连接池统计信息
struct PoolStatistics {
    var totalReadAcquisitions = 0
    var totalWriteAcquisitions = 0
    var totalReadReleases = 0
    var totalWriteReleases = 0
    var connectionRecreations = 0
    var poolInitializedAt: Date?
    var lastHealthCheck: Date?
    
    private var acquisitionTimes: [TimeInterval] = []
    private let acquisitionTimesLock = NSLock()
    
    mutating func recordAcquisitionTime(_ duration: TimeInterval, isRead: Bool) {
        acquisitionTimesLock.lock()
        defer { acquisitionTimesLock.unlock() }
        
        acquisitionTimes.append(duration)
        
        // 保持最近1000次记录
        if acquisitionTimes.count > 1000 {
            acquisitionTimes.removeFirst(acquisitionTimes.count - 1000)
        }
    }
    
    var averageAcquisitionTime: TimeInterval {
        acquisitionTimesLock.lock()
        defer { acquisitionTimesLock.unlock() }
        
        guard !acquisitionTimes.isEmpty else { return 0 }
        return acquisitionTimes.reduce(0, +) / Double(acquisitionTimes.count)
    }
}

/// 连接池统计信息（对外暴露的不可变版本）
public struct ConnectionPoolStatistics: Sendable {
    public let totalReadConnections: Int
    public let totalWriteConnections: Int
    public let availableReadConnections: Int
    public let availableWriteConnections: Int
    public let healthyConnections: Int
    public let totalAcquisitions: Int
    public let totalReleases: Int
    public let averageAcquisitionTime: TimeInterval
    public let poolInitializedAt: Date?
    public let lastHealthCheck: Date?
    
    /// 连接利用率
    public var utilizationRate: Double {
        let totalConnections = totalReadConnections + totalWriteConnections
        let availableConnections = availableReadConnections + availableWriteConnections
        guard totalConnections > 0 else { return 0 }
        return Double(totalConnections - availableConnections) / Double(totalConnections)
    }
    
    /// 连接健康率
    public var healthRate: Double {
        let totalConnections = totalReadConnections + totalWriteConnections
        guard totalConnections > 0 else { return 0 }
        return Double(healthyConnections) / Double(totalConnections)
    }
}
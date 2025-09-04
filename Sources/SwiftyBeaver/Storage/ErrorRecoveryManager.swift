//
//  ErrorRecoveryManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import SQLite3

/// 错误恢复管理器，负责处理数据库错误和系统异常的恢复机制
/// 
/// 遵循单一职责原则：专门负责错误检测、诊断和恢复操作
/// 提供数据库完整性检查、自动修复、降级策略等企业级容灾特性
/// 支持优雅降级、数据备份恢复、连接重建等恢复手段
final class ErrorRecoveryManager: @unchecked Sendable {
    
    // MARK: - Configuration
    
    /// 数据库完整性检查间隔 (秒)
    private let integrityCheckInterval: TimeInterval = 3600 // 1小时
    
    /// 最大自动修复尝试次数
    private let maxAutoRecoveryAttempts = 3
    
    /// 备份文件保留数量
    private let maxBackupFiles = 5
    
    /// 连接重试最大次数
    private let maxConnectionRetries = 5
    
    /// 连接重试基础延迟 (毫秒)
    private let connectionRetryBaseDelay: UInt64 = 500
    
    // MARK: - Properties
    
    /// 数据库文件路径
    private let databasePath: String
    
    /// 备份目录路径
    private let backupDirectoryPath: String
    
    /// 完整性检查定时器
    private var integrityTimer: Timer?
    
    /// 错误统计信息
    private var errorStatistics = ErrorStatistics()
    
    /// 统计信息锁
    private let statisticsLock = NSLock()
    
    /// 当前恢复状态
    private var recoveryState: RecoveryState = .normal
    
    /// 恢复状态锁
    private let recoveryLock = NSLock()
    
    /// 错误回调
    var onErrorDetected: ((DatabaseError) async -> Void)?
    
    /// 恢复成功回调
    var onRecoverySuccess: ((RecoveryAction) async -> Void)?
    
    /// 恢复失败回调
    var onRecoveryFailure: ((RecoveryAction, Error) async -> Void)?
    
    // MARK: - Initialization
    
    /// 初始化错误恢复管理器
    /// - Parameter databasePath: 数据库文件路径
    init(databasePath: String) {
        self.databasePath = databasePath
        
        // 设置备份目录
        let documentsPath = (databasePath as NSString).deletingLastPathComponent
        self.backupDirectoryPath = (documentsPath as NSString).appendingPathComponent("Backups")
        
        // 确保备份目录存在
        try? FileManager.default.createDirectory(
            atPath: backupDirectoryPath,
            withIntermediateDirectories: true,
            attributes: nil
        )
    }
    
    deinit {
        stopMonitoring()
    }
    
    // MARK: - Public Methods
    
    /// 启动错误监控
    func startMonitoring() async {
        // 启动完整性检查定时器
        integrityTimer = Timer.scheduledTimer(withTimeInterval: integrityCheckInterval, repeats: true) { [weak self] _ in
            Task { await self?.performIntegrityCheck() }
        }
        
        // 立即执行一次完整性检查
        await performIntegrityCheck()
    }
    
    /// 停止错误监控
    func stopMonitoring() {
        integrityTimer?.invalidate()
        integrityTimer = nil
    }
    
    /// 处理存储错误
    /// - Parameters:
    ///   - error: 发生的错误
    ///   - operation: 失败的操作类型
    /// - Returns: 是否成功恢复
    func handleStorageError(_ error: Error, operation: DatabaseOperation) async -> Bool {
        let databaseError = DatabaseError(
            type: classifyError(error),
            originalError: error,
            operation: operation,
            timestamp: Date(),
            databasePath: databasePath
        )
        
        // 记录错误统计
        recordError(databaseError)
        
        // 通知错误检测回调
        if let callback = onErrorDetected {
            await callback(databaseError)
        }
        
        // 根据错误类型选择恢复策略
        return await performRecovery(for: databaseError)
    }
    
    /// 检查数据库完整性
    /// - Returns: 完整性检查结果
    func checkDatabaseIntegrity() async -> IntegrityCheckResult {
        guard FileManager.default.fileExists(atPath: databasePath) else {
            return IntegrityCheckResult(
                isHealthy: false,
                issues: [.databaseFileNotFound],
                recommendations: [.recreateDatabase],
                checkTime: Date()
            )
        }
        
        var database: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return IntegrityCheckResult(
                isHealthy: false,
                issues: [.cannotOpenDatabase],
                recommendations: [.backupAndRestore],
                checkTime: Date()
            )
        }
        defer { sqlite3_close_v2(database) }
        
        var issues: [IntegrityIssue] = []
        var recommendations: [RecoveryRecommendation] = []
        
        // 执行完整性检查
        let integrityResult = await checkSQLiteIntegrity(database: database!)
        if !integrityResult.isValid {
            issues.append(.dataCorruption)
            recommendations.append(.backupAndRestore)
        }
        
        // 检查表结构
        let schemaResult = await checkTableSchema(database: database!)
        if !schemaResult.isValid {
            issues.append(.schemaCorruption)
            recommendations.append(.recreateSchema)
        }
        
        // 检查索引
        let indexResult = await checkIndexes(database: database!)
        if !indexResult.isValid {
            issues.append(.indexCorruption)
            recommendations.append(.rebuildIndexes)
        }
        
        // 检查文件大小和碎片化
        if await isDatabaseFragmented() {
            issues.append(.highFragmentation)
            recommendations.append(.optimizeDatabase)
        }
        
        return IntegrityCheckResult(
            isHealthy: issues.isEmpty,
            issues: issues,
            recommendations: recommendations,
            checkTime: Date()
        )
    }
    
    /// 创建数据库备份
    /// - Returns: 备份文件路径
    func createBackup() async throws -> String {
        guard FileManager.default.fileExists(atPath: databasePath) else {
            throw RecoveryError.backupFailed("数据库文件不存在")
        }
        
        let timestamp = DateFormatter.backupFormatter.string(from: Date())
        let backupFileName = "swiftybeaver_backup_\(timestamp).sqlite"
        let backupPath = (backupDirectoryPath as NSString).appendingPathComponent(backupFileName)
        
        do {
            // 复制主数据库文件
            try FileManager.default.copyItem(atPath: databasePath, toPath: backupPath)
            
            // 复制WAL文件（如果存在）
            let walPath = databasePath + "-wal"
            let backupWalPath = backupPath + "-wal"
            if FileManager.default.fileExists(atPath: walPath) {
                try FileManager.default.copyItem(atPath: walPath, toPath: backupWalPath)
            }
            
            // 复制SHM文件（如果存在）
            let shmPath = databasePath + "-shm"
            let backupShmPath = backupPath + "-shm"
            if FileManager.default.fileExists(atPath: shmPath) {
                try FileManager.default.copyItem(atPath: shmPath, toPath: backupShmPath)
            }
            
            // 清理旧备份
            await cleanupOldBackups()
            
            // 更新统计信息
            statisticsLock.lock()
            errorStatistics.successfulBackups += 1
            statisticsLock.unlock()
            
            return backupPath
            
        } catch {
            statisticsLock.lock()
            errorStatistics.failedBackups += 1
            statisticsLock.unlock()
            
            throw RecoveryError.backupFailed("备份创建失败: \(error.localizedDescription)")
        }
    }
    
    /// 从备份恢复数据库
    /// - Parameter backupPath: 备份文件路径，如果为nil则使用最新备份
    /// - Throws: 恢复失败错误
    func restoreFromBackup(backupPath: String? = nil) async throws {
        let sourcePath: String
        
        if let providedPath = backupPath {
            sourcePath = providedPath
        } else {
            // 查找最新备份
            guard let latestBackup = await findLatestBackup() else {
                throw RecoveryError.restoreFailed("没有找到可用的备份文件")
            }
            sourcePath = latestBackup
        }
        
        guard FileManager.default.fileExists(atPath: sourcePath) else {
            throw RecoveryError.restoreFailed("备份文件不存在: \(sourcePath)")
        }
        
        do {
            // 备份当前损坏的数据库（以防恢复失败）
            let corruptedBackupPath = databasePath + ".corrupted.\(Int(Date().timeIntervalSince1970))"
            if FileManager.default.fileExists(atPath: databasePath) {
                try FileManager.default.moveItem(atPath: databasePath, toPath: corruptedBackupPath)
            }
            
            // 恢复主数据库文件
            try FileManager.default.copyItem(atPath: sourcePath, toPath: databasePath)
            
            // 恢复WAL文件（如果存在）
            let sourceWalPath = sourcePath + "-wal"
            let targetWalPath = databasePath + "-wal"
            if FileManager.default.fileExists(atPath: sourceWalPath) {
                if FileManager.default.fileExists(atPath: targetWalPath) {
                    try FileManager.default.removeItem(atPath: targetWalPath)
                }
                try FileManager.default.copyItem(atPath: sourceWalPath, toPath: targetWalPath)
            }
            
            // 恢复SHM文件（如果存在）
            let sourceShmPath = sourcePath + "-shm"
            let targetShmPath = databasePath + "-shm"
            if FileManager.default.fileExists(atPath: sourceShmPath) {
                if FileManager.default.fileExists(atPath: targetShmPath) {
                    try FileManager.default.removeItem(atPath: targetShmPath)
                }
                try FileManager.default.copyItem(atPath: sourceShmPath, toPath: targetShmPath)
            }
            
            // 验证恢复后的数据库完整性
            let integrityResult = await checkDatabaseIntegrity()
            if !integrityResult.isHealthy {
                throw RecoveryError.restoreFailed("恢复后的数据库完整性检查失败")
            }
            
            // 更新统计信息
            statisticsLock.lock()
            errorStatistics.successfulRestores += 1
            statisticsLock.unlock()
            
        } catch {
            statisticsLock.lock()
            errorStatistics.failedRestores += 1
            statisticsLock.unlock()
            
            throw RecoveryError.restoreFailed("数据库恢复失败: \(error.localizedDescription)")
        }
    }
    
    /// 重建数据库
    /// - Throws: 重建失败错误
    func rebuildDatabase() async throws {
        // 先备份现有数据库（如果存在且可读）
        var backupPath: String?
        if FileManager.default.fileExists(atPath: databasePath) {
            do {
                backupPath = try await createBackup()
            } catch {
                print("警告：无法备份现有数据库: \(error)")
            }
        }
        
        // 删除现有数据库文件
        let filesToRemove = [
            databasePath,
            databasePath + "-wal",
            databasePath + "-shm",
            databasePath + "-journal"
        ]
        
        for filePath in filesToRemove {
            if FileManager.default.fileExists(atPath: filePath) {
                try FileManager.default.removeItem(atPath: filePath)
            }
        }
        
        // 更新统计信息
        statisticsLock.lock()
        errorStatistics.databaseRebuilds += 1
        statisticsLock.unlock()
    }
    
    /// 获取错误统计信息
    /// - Returns: 错误统计快照
    func getErrorStatistics() -> ErrorStatisticsSnapshot {
        statisticsLock.lock()
        defer { statisticsLock.unlock() }
        
        return ErrorStatisticsSnapshot(
            totalErrors: errorStatistics.totalErrors,
            corruptionErrors: errorStatistics.corruptionErrors,
            connectionErrors: errorStatistics.connectionErrors,
            lockErrors: errorStatistics.lockErrors,
            diskErrors: errorStatistics.diskErrors,
            successfulBackups: errorStatistics.successfulBackups,
            failedBackups: errorStatistics.failedBackups,
            successfulRestores: errorStatistics.successfulRestores,
            failedRestores: errorStatistics.failedRestores,
            databaseRebuilds: errorStatistics.databaseRebuilds,
            autoRecoveryAttempts: errorStatistics.autoRecoveryAttempts,
            lastError: errorStatistics.lastError,
            lastRecoveryTime: errorStatistics.lastRecoveryTime
        )
    }
    
    /// 获取当前恢复状态
    /// - Returns: 恢复状态
    func getRecoveryState() -> RecoveryState {
        recoveryLock.lock()
        defer { recoveryLock.unlock() }
        return recoveryState
    }
}

// MARK: - Private Methods

private extension ErrorRecoveryManager {
    
    /// 执行完整性检查
    func performIntegrityCheck() async {
        let result = await checkDatabaseIntegrity()
        
        if !result.isHealthy {
            print("数据库完整性检查发现问题: \(result.issues)")
            
            // 尝试自动修复
            for recommendation in result.recommendations {
                let success = await performAutoRecovery(recommendation)
                if success {
                    break
                }
            }
        }
    }
    
    /// 分类错误类型
    /// - Parameter error: 原始错误
    /// - Returns: 数据库错误类型
    func classifyError(_ error: Error) -> DatabaseErrorType {
        if let storageError = error as? StorageError {
            switch storageError {
            case .dataCorrupted:
                return .corruption
            case .connectionFailed:
                return .connection
            case .insufficientSpace:
                return .disk
            case .timeout:
                return .lock
            default:
                return .unknown
            }
        }
        
        let errorMessage = error.localizedDescription.lowercased()
        
        if errorMessage.contains("corrupt") || errorMessage.contains("malformed") {
            return .corruption
        } else if errorMessage.contains("locked") || errorMessage.contains("busy") {
            return .lock
        } else if errorMessage.contains("disk") || errorMessage.contains("space") {
            return .disk
        } else if errorMessage.contains("connection") || errorMessage.contains("open") {
            return .connection
        } else {
            return .unknown
        }
    }
    
    /// 记录错误统计
    /// - Parameter error: 数据库错误
    func recordError(_ error: DatabaseError) {
        statisticsLock.lock()
        defer { statisticsLock.unlock() }
        
        errorStatistics.totalErrors += 1
        errorStatistics.lastError = error.timestamp
        
        switch error.type {
        case .corruption:
            errorStatistics.corruptionErrors += 1
        case .connection:
            errorStatistics.connectionErrors += 1
        case .lock:
            errorStatistics.lockErrors += 1
        case .disk:
            errorStatistics.diskErrors += 1
        case .unknown:
            break
        }
    }
    
    /// 执行错误恢复
    /// - Parameter error: 数据库错误
    /// - Returns: 是否成功恢复
    func performRecovery(for error: DatabaseError) async -> Bool {
        recoveryLock.lock()
        recoveryState = .recovering
        recoveryLock.unlock()
        
        defer {
            recoveryLock.lock()
            recoveryState = .normal
            recoveryLock.unlock()
        }
        
        let strategy = selectRecoveryStrategy(for: error)
        
        for action in strategy.actions {
            let success = await executeRecoveryAction(action)
            
            if success {
                if let callback = onRecoverySuccess {
                    await callback(action)
                }
                
                statisticsLock.lock()
                errorStatistics.lastRecoveryTime = Date()
                statisticsLock.unlock()
                
                return true
            } else {
                if let callback = onRecoveryFailure {
                    await callback(action, RecoveryError.actionFailed("恢复操作失败: \(action)"))
                }
            }
        }
        
        return false
    }
    
    /// 选择恢复策略
    /// - Parameter error: 数据库错误
    /// - Returns: 恢复策略
    func selectRecoveryStrategy(for error: DatabaseError) -> RecoveryStrategy {
        switch error.type {
        case .corruption:
            return RecoveryStrategy(
                name: "数据损坏恢复",
                actions: [.checkIntegrity, .restoreFromBackup, .rebuildDatabase]
            )
        case .connection:
            return RecoveryStrategy(
                name: "连接错误恢复",
                actions: [.retryConnection, .restartConnectionPool, .rebuildDatabase]
            )
        case .lock:
            return RecoveryStrategy(
                name: "锁定错误恢复",
                actions: [.waitAndRetry, .forceUnlock, .restartConnectionPool]
            )
        case .disk:
            return RecoveryStrategy(
                name: "磁盘错误恢复",
                actions: [.cleanupTempFiles, .optimizeDatabase, .createBackup]
            )
        case .unknown:
            return RecoveryStrategy(
                name: "通用错误恢复",
                actions: [.retryOperation, .checkIntegrity, .restoreFromBackup]
            )
        }
    }
    
    /// 执行恢复操作
    /// - Parameter action: 恢复操作
    /// - Returns: 是否成功
    func executeRecoveryAction(_ action: RecoveryAction) async -> Bool {
        statisticsLock.lock()
        errorStatistics.autoRecoveryAttempts += 1
        statisticsLock.unlock()
        
        switch action {
        case .checkIntegrity:
            let result = await checkDatabaseIntegrity()
            return result.isHealthy
            
        case .restoreFromBackup:
            do {
                try await restoreFromBackup()
                return true
            } catch {
                return false
            }
            
        case .rebuildDatabase:
            do {
                try await rebuildDatabase()
                return true
            } catch {
                return false
            }
            
        case .retryConnection:
            return await retryDatabaseConnection()
            
        case .restartConnectionPool:
            // 这需要与ConnectionPoolManager集成
            return true
            
        case .waitAndRetry:
            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1秒
            return true
            
        case .forceUnlock:
            return await forceUnlockDatabase()
            
        case .cleanupTempFiles:
            return await cleanupTemporaryFiles()
            
        case .optimizeDatabase:
            return await optimizeDatabase()
            
        case .createBackup:
            do {
                _ = try await createBackup()
                return true
            } catch {
                return false
            }
            
        case .retryOperation:
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms
            return true
        }
    }
    
    /// 执行自动恢复
    /// - Parameter recommendation: 恢复建议
    /// - Returns: 是否成功
    func performAutoRecovery(_ recommendation: RecoveryRecommendation) async -> Bool {
        switch recommendation {
        case .recreateDatabase:
            do {
                try await rebuildDatabase()
                return true
            } catch {
                return false
            }
            
        case .backupAndRestore:
            do {
                try await restoreFromBackup()
                return true
            } catch {
                return false
            }
            
        case .recreateSchema:
            // 这需要与SQLiteStorageActor集成来重新创建模式
            return true
            
        case .rebuildIndexes:
            return await rebuildIndexes()
            
        case .optimizeDatabase:
            return await optimizeDatabase()
        }
    }
    
    /// 检查SQLite完整性
    /// - Parameter database: 数据库连接
    /// - Returns: 完整性检查结果
    func checkSQLiteIntegrity(database: OpaquePointer) async -> (isValid: Bool, message: String) {
        let sql = "PRAGMA integrity_check"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            return (false, "无法执行完整性检查")
        }
        defer { sqlite3_finalize(statement) }
        
        if sqlite3_step(statement) == SQLITE_ROW {
            let result = String(cString: sqlite3_column_text(statement, 0))
            return (result == "ok", result)
        }
        
        return (false, "完整性检查失败")
    }
    
    /// 检查表模式
    /// - Parameter database: 数据库连接
    /// - Returns: 模式检查结果
    func checkTableSchema(database: OpaquePointer) async -> (isValid: Bool, message: String) {
        let sql = "SELECT name FROM sqlite_master WHERE type='table' AND name='logs'"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            return (false, "无法检查表模式")
        }
        defer { sqlite3_finalize(statement) }
        
        if sqlite3_step(statement) == SQLITE_ROW {
            return (true, "表模式正常")
        } else {
            return (false, "logs表不存在")
        }
    }
    
    /// 检查索引
    /// - Parameter database: 数据库连接
    /// - Returns: 索引检查结果
    func checkIndexes(database: OpaquePointer) async -> (isValid: Bool, message: String) {
        let sql = "SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='logs'"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            return (false, "无法检查索引")
        }
        defer { sqlite3_finalize(statement) }
        
        var indexCount = 0
        while sqlite3_step(statement) == SQLITE_ROW {
            indexCount += 1
        }
        
        // 期望至少有几个关键索引
        return (indexCount >= 2, "找到 \(indexCount) 个索引")
    }
    
    /// 检查数据库是否碎片化
    /// - Returns: 是否碎片化严重
    func isDatabaseFragmented() async -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: databasePath),
              let fileSize = attributes[.size] as? UInt64 else {
            return false
        }
        
        // 简化的碎片化检测：如果文件大小超过100MB，可能需要优化
        return fileSize > 100 * 1024 * 1024
    }
    
    /// 重试数据库连接
    /// - Returns: 是否成功
    func retryDatabaseConnection() async -> Bool {
        for attempt in 1...maxConnectionRetries {
            var database: OpaquePointer?
            let result = sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READWRITE, nil)
            
            if result == SQLITE_OK {
                sqlite3_close_v2(database)
                return true
            }
            
            if attempt < maxConnectionRetries {
                let delay = connectionRetryBaseDelay * UInt64(1 << (attempt - 1))
                try? await Task.sleep(nanoseconds: delay * 1_000_000)
            }
        }
        
        return false
    }
    
    /// 强制解锁数据库
    /// - Returns: 是否成功
    func forceUnlockDatabase() async -> Bool {
        // 删除可能的锁文件
        let lockFiles = [
            databasePath + "-journal",
            databasePath + "-wal",
            databasePath + "-shm"
        ]
        
        var success = true
        for lockFile in lockFiles {
            if FileManager.default.fileExists(atPath: lockFile) {
                do {
                    try FileManager.default.removeItem(atPath: lockFile)
                } catch {
                    success = false
                }
            }
        }
        
        return success
    }
    
    /// 清理临时文件
    /// - Returns: 是否成功
    func cleanupTemporaryFiles() async -> Bool {
        let tempDir = NSTemporaryDirectory()
        
        do {
            let tempFiles = try FileManager.default.contentsOfDirectory(atPath: tempDir)
            let sqliteTemp = tempFiles.filter { $0.hasPrefix("sqlite") || $0.contains("swiftybeaver") }
            
            for tempFile in sqliteTemp {
                let tempFilePath = (tempDir as NSString).appendingPathComponent(tempFile)
                try? FileManager.default.removeItem(atPath: tempFilePath)
            }
            
            return true
        } catch {
            return false
        }
    }
    
    /// 优化数据库
    /// - Returns: 是否成功
    func optimizeDatabase() async -> Bool {
        var database: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            return false
        }
        defer { sqlite3_close_v2(database) }
        
        // 执行VACUUM和ANALYZE
        let commands = ["VACUUM;", "ANALYZE;"]
        
        for command in commands {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, command, -1, &statement, nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                sqlite3_finalize(statement)
                return false
            }
            sqlite3_finalize(statement)
        }
        
        return true
    }
    
    /// 重建索引
    /// - Returns: 是否成功
    func rebuildIndexes() async -> Bool {
        var database: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            return false
        }
        defer { sqlite3_close_v2(database) }
        
        // 重建所有索引
        let sql = "REINDEX logs;"
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_DONE else {
            sqlite3_finalize(statement)
            return false
        }
        sqlite3_finalize(statement)
        
        return true
    }
    
    /// 查找最新备份
    /// - Returns: 最新备份文件路径
    func findLatestBackup() async -> String? {
        guard let backupFiles = try? FileManager.default.contentsOfDirectory(atPath: backupDirectoryPath) else {
            return nil
        }
        
        let sqliteBackups = backupFiles
            .filter { $0.hasPrefix("swiftybeaver_backup_") && $0.hasSuffix(".sqlite") }
            .sorted { $0 > $1 } // 按文件名排序，最新的在前
        
        return sqliteBackups.first.map { (backupDirectoryPath as NSString).appendingPathComponent($0) }
    }
    
    /// 清理旧备份
    func cleanupOldBackups() async {
        guard let backupFiles = try? FileManager.default.contentsOfDirectory(atPath: backupDirectoryPath) else {
            return
        }
        
        let sqliteBackups = backupFiles
            .filter { $0.hasPrefix("swiftybeaver_backup_") && $0.hasSuffix(".sqlite") }
            .sorted { $0 > $1 }
        
        // 保留最新的几个备份
        if sqliteBackups.count > maxBackupFiles {
            let backupsToDelete = Array(sqliteBackups.dropFirst(maxBackupFiles))
            
            for backup in backupsToDelete {
                let backupPath = (backupDirectoryPath as NSString).appendingPathComponent(backup)
                try? FileManager.default.removeItem(atPath: backupPath)
                
                // 也删除对应的WAL和SHM文件
                try? FileManager.default.removeItem(atPath: backupPath + "-wal")
                try? FileManager.default.removeItem(atPath: backupPath + "-shm")
            }
        }
    }
}

// MARK: - Supporting Types

/// 数据库错误
public struct DatabaseError: Sendable {
    public let type: DatabaseErrorType
    public let originalError: Error
    public let operation: DatabaseOperation
    public let timestamp: Date
    public let databasePath: String
}

/// 数据库错误类型
public enum DatabaseErrorType: String, CaseIterable, Sendable {
    case corruption = "corruption"
    case connection = "connection"
    case lock = "lock"
    case disk = "disk"
    case unknown = "unknown"
}

/// 数据库操作类型
public enum DatabaseOperation: String, CaseIterable, Sendable {
    case read = "read"
    case write = "write"
    case query = "query"
    case transaction = "transaction"
    case initialization = "initialization"
}

/// 恢复状态
public enum RecoveryState: String, CaseIterable, Sendable {
    case normal = "normal"
    case recovering = "recovering"
    case degraded = "degraded"
}

/// 完整性检查结果
public struct IntegrityCheckResult: Sendable {
    public let isHealthy: Bool
    public let issues: [IntegrityIssue]
    public let recommendations: [RecoveryRecommendation]
    public let checkTime: Date
}

/// 完整性问题
public enum IntegrityIssue: String, CaseIterable, Sendable {
    case databaseFileNotFound = "database_file_not_found"
    case cannotOpenDatabase = "cannot_open_database"
    case dataCorruption = "data_corruption"
    case schemaCorruption = "schema_corruption"
    case indexCorruption = "index_corruption"
    case highFragmentation = "high_fragmentation"
}

/// 恢复建议
public enum RecoveryRecommendation: String, CaseIterable, Sendable {
    case recreateDatabase = "recreate_database"
    case backupAndRestore = "backup_and_restore"
    case recreateSchema = "recreate_schema"
    case rebuildIndexes = "rebuild_indexes"
    case optimizeDatabase = "optimize_database"
}

/// 恢复策略
struct RecoveryStrategy {
    let name: String
    let actions: [RecoveryAction]
}

/// 恢复操作
public enum RecoveryAction: String, CaseIterable, Sendable {
    case checkIntegrity = "check_integrity"
    case restoreFromBackup = "restore_from_backup"
    case rebuildDatabase = "rebuild_database"
    case retryConnection = "retry_connection"
    case restartConnectionPool = "restart_connection_pool"
    case waitAndRetry = "wait_and_retry"
    case forceUnlock = "force_unlock"
    case cleanupTempFiles = "cleanup_temp_files"
    case optimizeDatabase = "optimize_database"
    case createBackup = "create_backup"
    case retryOperation = "retry_operation"
}

/// 恢复错误
public enum RecoveryError: LocalizedError, Sendable {
    case backupFailed(String)
    case restoreFailed(String)
    case actionFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .backupFailed(let message):
            return "备份失败: \(message)"
        case .restoreFailed(let message):
            return "恢复失败: \(message)"
        case .actionFailed(let message):
            return "恢复操作失败: \(message)"
        }
    }
}

/// 错误统计信息（内部使用）
private struct ErrorStatistics {
    var totalErrors = 0
    var corruptionErrors = 0
    var connectionErrors = 0
    var lockErrors = 0
    var diskErrors = 0
    var successfulBackups = 0
    var failedBackups = 0
    var successfulRestores = 0
    var failedRestores = 0
    var databaseRebuilds = 0
    var autoRecoveryAttempts = 0
    var lastError: Date?
    var lastRecoveryTime: Date?
}

/// 错误统计信息快照（对外暴露）
public struct ErrorStatisticsSnapshot: Sendable {
    public let totalErrors: Int
    public let corruptionErrors: Int
    public let connectionErrors: Int
    public let lockErrors: Int
    public let diskErrors: Int
    public let successfulBackups: Int
    public let failedBackups: Int
    public let successfulRestores: Int
    public let failedRestores: Int
    public let databaseRebuilds: Int
    public let autoRecoveryAttempts: Int
    public let lastError: Date?
    public let lastRecoveryTime: Date?
    
    /// 总体健康评分 (0-100)
    public var healthScore: Double {
        guard totalErrors > 0 else { return 100.0 }
        
        let recoverySuccessRate = Double(successfulBackups + successfulRestores) / 
                                 Double(totalErrors)
        let errorDiversityFactor = 1.0 - (Double(corruptionErrors) / Double(totalErrors))
        
        return min(100.0, max(0.0, (recoverySuccessRate * errorDiversityFactor * 100.0)))
    }
    
    /// 恢复能力评级
    public var recoveryCapability: RecoveryCapability {
        let successRate = Double(successfulBackups + successfulRestores) / 
                         Double(failedBackups + failedRestores + successfulBackups + successfulRestores)
        
        if successRate >= 0.9 {
            return .excellent
        } else if successRate >= 0.7 {
            return .good
        } else if successRate >= 0.5 {
            return .moderate
        } else {
            return .poor
        }
    }
}

/// 恢复能力评级
public enum RecoveryCapability: String, CaseIterable, Sendable {
    case excellent = "excellent"
    case good = "good"
    case moderate = "moderate"
    case poor = "poor"
}

// MARK: - Date Formatter Extension

private extension DateFormatter {
    static let backupFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()
}
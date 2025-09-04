//
//  LogStreamCoordinator.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 日志流协调器，负责管理存储层和流管理器的集成
/// 
/// 遵循单一职责原则：专门负责LogStreamManager和SQLiteStorageActor的协调工作
/// 实现依赖倒置原则：依赖于抽象的StorageProtocol而非具体实现
/// 使用工厂模式创建和配置所有相关组件
@available(iOS 15.0, macOS 12.0, *)
@MainActor
public final class LogStreamCoordinator {
    
    // MARK: - Public Properties
    
    /// 流管理器实例（UI层使用）
    public let streamManager: LogStreamManager
    
    /// 存储实例（内部使用）
    private let storage: StorageProtocol
    
    /// 单例实例
    public static let shared = LogStreamCoordinator()
    
    // MARK: - Initialization
    
    /// 私有初始化方法，确保单例模式
    private init() {
        // 获取存储实例
        self.storage = SQLiteStorageActor.shared
        
        // 创建流管理器
        self.streamManager = LogStreamManager(storage: storage)
        
        // 建立双向关联
        setupIntegration()
    }
    
    // MARK: - Public Methods
    
    /// 启动日志系统
    /// - Throws: 启动失败时抛出错误
    public func start() async throws {
        // 1. 初始化存储系统
        try await storage.initialize()
        
        // 2. 设置流管理器集成
        if let sqliteStorage = storage as? SQLiteStorageActor {
            await sqliteStorage.setStreamManager(streamManager)
        }
        
        // 3. 启动实时数据流
        try await streamManager.startStreaming()
    }
    
    /// 停止日志系统
    public func stop() async throws {
        // 1. 停止数据流
        await streamManager.stopStreaming()
        
        // 2. 关闭存储连接
        try await storage.close()
    }
    
    /// 获取系统健康状况
    /// - Returns: 系统健康状况报告
    public func getHealthStatus() async -> SystemHealthStatus {
        do {
            let storageStats = try await storage.getStatistics()
            let memoryUsage = streamManager.getMemoryUsage()
            
            return SystemHealthStatus(
                isStorageHealthy: storageStats.averageQueryTime < 100, // 查询时间<100ms
                isMemoryHealthy: memoryUsage.isHealthy, // 内存<50MB
                isStreamHealthy: await checkStreamHealth(),
                storageStats: storageStats,
                memoryUsage: memoryUsage,
                lastCheck: Date()
            )
        } catch {
            return SystemHealthStatus(
                isStorageHealthy: false,
                isMemoryHealthy: false,
                isStreamHealthy: false,
                storageStats: nil,
                memoryUsage: streamManager.getMemoryUsage(),
                lastCheck: Date(),
                error: error
            )
        }
    }
    
    // MARK: - Private Methods
    
    /// 设置组件间的集成
    private func setupIntegration() {
        // 这里可以添加更多的集成逻辑
        // 比如错误处理、性能监控等
    }
    
    /// 检查数据流健康状况
    private func checkStreamHealth() async -> Bool {
        // 检查数据流是否正常工作
        // 可以通过测试查询或检查订阅者状态来判断
        let testQuery = LogQuery().limit(1)
        
        do {
            _ = try await storage.query(testQuery)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Supporting Types

/// 系统健康状况报告
public struct SystemHealthStatus {
    /// 存储系统是否健康
    public let isStorageHealthy: Bool
    
    /// 内存使用是否健康
    public let isMemoryHealthy: Bool
    
    /// 数据流是否健康
    public let isStreamHealthy: Bool
    
    /// 存储统计信息
    public let storageStats: StorageStatistics?
    
    /// 内存使用信息
    public let memoryUsage: MemoryUsage
    
    /// 检查时间
    public let lastCheck: Date
    
    /// 错误信息（如果有）
    public let error: Error?
    
    /// 整体健康状况
    public var isOverallHealthy: Bool {
        isStorageHealthy && isMemoryHealthy && isStreamHealthy
    }
    
    public init(
        isStorageHealthy: Bool,
        isMemoryHealthy: Bool,
        isStreamHealthy: Bool,
        storageStats: StorageStatistics?,
        memoryUsage: MemoryUsage,
        lastCheck: Date,
        error: Error? = nil
    ) {
        self.isStorageHealthy = isStorageHealthy
        self.isMemoryHealthy = isMemoryHealthy
        self.isStreamHealthy = isStreamHealthy
        self.storageStats = storageStats
        self.memoryUsage = memoryUsage
        self.lastCheck = lastCheck
        self.error = error
    }
    
    /// 生成健康报告摘要
    public func generateSummary() -> String {
        var components: [String] = []
        
        if isOverallHealthy {
            components.append("✅ 系统整体健康")
        } else {
            components.append("⚠️ 系统存在问题")
        }
        
        if !isStorageHealthy {
            components.append("🗄️ 存储性能异常")
        }
        
        if !isMemoryHealthy {
            components.append("🧠 内存使用过高")
        }
        
        if !isStreamHealthy {
            components.append("📡 数据流异常")
        }
        
        if let storageStats = storageStats {
            components.append("📊 总条目: \(storageStats.totalEntries)")
            components.append("⏱️ 查询时间: \(String(format: "%.1fms", storageStats.averageQueryTime))")
        }
        
        components.append("💾 内存使用: \(String(format: "%.1fMB", memoryUsage.estimatedMemoryMB))")
        
        return components.joined(separator: "\n")
    }
}
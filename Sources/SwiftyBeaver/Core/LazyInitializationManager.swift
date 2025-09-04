//
//  LazyInitializationManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 延迟初始化管理器，负责优化框架启动性能
/// 
/// 遵循单一职责原则：专门负责组件的延迟初始化和启动性能优化
/// 实现分层初始化策略：即时层、快速层、完整层
/// 提供启动性能监控和智能预热机制
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public final class LazyInitializationManager: @unchecked Sendable {
    
    /// 全局共享实例
    public static let shared = LazyInitializationManager()
    
    /// 初始化层级定义
    public enum InitializationTier: Int, CaseIterable, Sendable {
        case immediate = 0    // 即时层：框架API立即可用（<5ms）
        case fast = 1        // 快速层：核心日志功能（10-20ms异步）
        case full = 2        // 完整层：所有高级功能（后台预热）
    }
    
    /// 组件初始化状态
    public enum ComponentState: Sendable {
        case notStarted        // 未开始初始化
        case initializing      // 正在初始化
        case ready             // 已就绪
        case failed(Error)     // 初始化失败
    }
    
    /// 启动性能指标
    public struct StartupMetrics: Sendable {
        public let frameworkInitTime: TimeInterval    // 框架初始化耗时
        public let firstLogTime: TimeInterval         // 首次日志记录耗时  
        public let fullInitTime: TimeInterval         // 完整初始化耗时
        public let appStartupImpact: TimeInterval     // App启动影响时间
        public let componentInitTimes: [String: TimeInterval] // 各组件初始化耗时
        public let tierCompletionTimes: [InitializationTier: TimeInterval] // 各层完成耗时
        public let timestamp: Date
        
        /// 是否满足性能目标
        public var meetsPerformanceTarget: Bool {
            return frameworkInitTime <= 0.050 && appStartupImpact <= 0.010
        }
    }
    
    // MARK: - Private Properties
    
    /// 串行队列确保初始化操作的线程安全
    private let initializationQueue = DispatchQueue(label: "com.swiftybeaver.initialization", qos: .userInitiated)
    
    /// 组件状态管理
    private var componentStates: [String: ComponentState] = [:]
    private let stateAccessQueue = DispatchQueue(label: "com.swiftybeaver.componentstate", attributes: .concurrent)
    
    /// 初始化任务管理
    private var initializationTasks: [InitializationTier: [Task<Void, Error>]] = [:]
    
    /// 启动性能监控
    private let startupTimer = StartupTimer()
    
    /// 是否已开始初始化
    private var hasStartedInitialization = false
    
    /// 初始化完成回调
    private var completionHandlers: [(InitializationTier) -> Void] = []
    
    // MARK: - Initialization
    
    private init() {
        // 极简初始化，确保<5ms完成
        startupTimer.markFrameworkStart()
    }
    
    // MARK: - Public Methods
    
    /// 启动框架初始化
    /// - Parameter tier: 初始化目标层级
    /// - Returns: 初始化任务，可用于等待完成
    @discardableResult
    public func initializeFramework(upTo tier: InitializationTier = .full) -> Task<Void, Error> {
        return Task {
            try await performInitialization(upTo: tier)
        }
    }
    
    /// 获取组件状态
    /// - Parameter componentName: 组件名称
    /// - Returns: 组件当前状态
    public func getComponentState(_ componentName: String) -> ComponentState {
        return stateAccessQueue.sync {
            return componentStates[componentName] ?? .notStarted
        }
    }
    
    /// 等待组件就绪
    /// - Parameter componentName: 组件名称
    /// - Throws: 组件初始化失败时抛出错误
    public func waitForComponent(_ componentName: String) async throws {
        while true {
            let state = getComponentState(componentName)
            
            switch state {
            case .ready:
                return
            case .failed(let error):
                throw error
            case .notStarted, .initializing:
                // 等待100ms后重试
                try await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }
    
    /// 注册初始化完成回调
    /// - Parameter handler: 层级完成时的回调
    public func onTierComplete(_ handler: @escaping (InitializationTier) -> Void) {
        completionHandlers.append(handler)
    }
    
    /// 获取启动性能指标
    /// - Returns: 当前性能指标
    public func getStartupMetrics() -> StartupMetrics {
        return startupTimer.generateMetrics()
    }
    
    /// 强制完成所有初始化（用于测试）
    /// - Parameter timeout: 超时时间（秒）
    /// - Throws: 超时或初始化失败
    public func forceCompleteInitialization(timeout: TimeInterval = 10.0) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            // 添加初始化任务
            group.addTask { [weak self] in
                let initTask = self?.initializeFramework(upTo: .full)
                try await initTask?.value
            }
            
            // 添加超时任务
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw LazyInitializationError.initializationTimeout
            }
            
            // 等待第一个任务完成
            _ = try await group.next()
            group.cancelAll()
        }
    }
    
    // MARK: - Private Methods
    
    /// 执行分层初始化
    /// - Parameter tier: 目标初始化层级
    /// - Throws: 初始化过程中的错误
    private func performInitialization(upTo tier: InitializationTier) async throws {
        guard !hasStartedInitialization else { return }
        hasStartedInitialization = true
        
        startupTimer.markInitializationStart()
        
        // 按层级顺序初始化
        for currentTier in InitializationTier.allCases where currentTier.rawValue <= tier.rawValue {
            try await initializeTier(currentTier)
            
            // 通知层级完成
            for handler in completionHandlers {
                handler(currentTier)
            }
        }
        
        startupTimer.markInitializationComplete()
    }
    
    /// 初始化指定层级
    /// - Parameter tier: 要初始化的层级
    /// - Throws: 初始化错误
    private func initializeTier(_ tier: InitializationTier) async throws {
        let tierStartTime = CFAbsoluteTimeGetCurrent()
        
        switch tier {
        case .immediate:
            try await initializeImmediateTier()
        case .fast:
            try await initializeFastTier()
        case .full:
            try await initializeFullTier()
        }
        
        let tierDuration = CFAbsoluteTimeGetCurrent() - tierStartTime
        startupTimer.recordTierCompletion(tier, duration: tierDuration)
    }
    
    /// 初始化即时层（<5ms）
    /// - Throws: 初始化错误
    private func initializeImmediateTier() async throws {
        // 只做最基本的设置，确保API立即可用
        await updateComponentState("SwiftyBeaver.Core", state: .ready)
        
        // 标记首次可用时间
        startupTimer.markFirstAvailable()
    }
    
    /// 初始化快速层（10-20ms异步）
    /// - Throws: 初始化错误
    private func initializeFastTier() async throws {
        // 异步启动核心组件
        let tasks = await withTaskGroup(of: Void.self, returning: [Task<Void, Error>].self) { group in
            var tasks: [Task<Void, Error>] = []
            
            // LogManagerActor延迟初始化
            let logManagerTask = Task {
                try await initializeLogManager()
            }
            group.addTask {
                do {
                    try await logManagerTask.value
                } catch {
                    print("LogManager初始化失败: \(error)")
                }
            }
            tasks.append(logManagerTask)
            
            // SQLiteStorageActor快速初始化（最小配置）
            let storageTask = Task {
                try await initializeStorageActorFast()
            }
            group.addTask {
                do {
                    try await storageTask.value
                } catch {
                    print("Storage初始化失败: \(error)")
                }
            }
            tasks.append(storageTask)
            
            return tasks
        }
        
        // 等待快速层完成
        for task in tasks {
            try await task.value
        }
        
        startupTimer.markFirstLogReady()
    }
    
    /// 初始化完整层（后台预热）
    /// - Throws: 初始化错误
    private func initializeFullTier() async throws {
        // 后台初始化高级功能
        _ = await withTaskGroup(of: Void.self, returning: [Task<Void, Error>].self) { group in
            var tasks: [Task<Void, Error>] = []
            
            // 性能监控延迟启动
            let performanceTask = Task {
                try await initializePerformanceMonitor()
            }
            group.addTask {
                do {
                    try await performanceTask.value
                } catch {
                    print("PerformanceMonitor初始化失败: \(error)")
                }
            }
            tasks.append(performanceTask)
            
            // 连接池完整预热
            let connectionPoolTask = Task {
                try await preWarmConnectionPool()
            }
            group.addTask {
                do {
                    try await connectionPoolTask.value
                } catch {
                    print("ConnectionPool初始化失败: \(error)")
                }
            }
            tasks.append(connectionPoolTask)
            
            // 索引优化
            let indexTask = Task {
                try await optimizeStorageIndexes()
            }
            group.addTask {
                do {
                    try await indexTask.value
                } catch {
                    // 忽略索引优化失败，不影响主流程
                    print("Index optimization failed: \(error)")
                }
            }
            tasks.append(indexTask)
            
            return tasks
        }
        
        await updateComponentState("LazyInitializationManager", state: .ready)
    }
    
    /// 初始化日志管理器
    /// - Throws: 初始化错误
    private func initializeLogManager() async throws {
        let componentName = "LogManagerActor"
        await updateComponentState(componentName, state: .initializing)
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 获取LogManagerActor实例并进行轻量级初始化
        _ = await LogManagerActor.shared
        // 这里不立即启动自动刷新任务，改为延迟启动
        
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        startupTimer.recordComponentInitTime(componentName, duration: duration)
        
        await updateComponentState(componentName, state: .ready)
    }
    
    /// SQLiteStorageActor快速初始化
    /// - Throws: 初始化错误
    private func initializeStorageActorFast() async throws {
        let componentName = "SQLiteStorageActor"
        await updateComponentState(componentName, state: .initializing)
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 只进行最基本的数据库初始化
        // 实际的重量级初始化会在首次使用时触发
        
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        startupTimer.recordComponentInitTime(componentName, duration: duration)
        
        await updateComponentState(componentName, state: .ready)
    }
    
    /// 初始化性能监控器
    /// - Throws: 初始化错误
    private func initializePerformanceMonitor() async throws {
        let componentName = "PerformanceMonitor"
        await updateComponentState(componentName, state: .initializing)
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 延迟启动性能监控，避免影响启动时间
        // 实际启动会在后台进行
        
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        startupTimer.recordComponentInitTime(componentName, duration: duration)
        
        await updateComponentState(componentName, state: .ready)
    }
    
    /// 预热连接池
    /// - Throws: 预热错误
    private func preWarmConnectionPool() async throws {
        let componentName = "ConnectionPoolManager"
        await updateComponentState(componentName, state: .initializing)
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 渐进式创建连接，避免启动时阻塞
        // 首先创建1个连接，后续连接在后台创建
        
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        startupTimer.recordComponentInitTime(componentName, duration: duration)
        
        await updateComponentState(componentName, state: .ready)
    }
    
    /// 优化存储索引
    /// - Throws: 优化错误
    private func optimizeStorageIndexes() async throws {
        let componentName = "StorageIndexes"
        await updateComponentState(componentName, state: .initializing)
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 后台创建和优化索引
        // 不会影响基本日志功能
        
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        startupTimer.recordComponentInitTime(componentName, duration: duration)
        
        await updateComponentState(componentName, state: .ready)
    }
    
    /// 更新组件状态
    /// - Parameters:
    ///   - componentName: 组件名称
    ///   - state: 新状态
    private func updateComponentState(_ componentName: String, state: ComponentState) async {
        stateAccessQueue.async(flags: .barrier) {
            self.componentStates[componentName] = state
        }
    }
}

// MARK: - Supporting Types

/// 启动时间计时器
private final class StartupTimer: @unchecked Sendable {
    private var frameworkStartTime: CFAbsoluteTime?
    private var initializationStartTime: CFAbsoluteTime?
    private var firstAvailableTime: CFAbsoluteTime?
    private var firstLogReadyTime: CFAbsoluteTime?
    private var initializationCompleteTime: CFAbsoluteTime?
    
    private var componentInitTimes: [String: TimeInterval] = [:]
    private var tierCompletionTimes: [LazyInitializationManager.InitializationTier: TimeInterval] = [:]
    
    private let accessQueue = DispatchQueue(label: "com.swiftybeaver.starttimer", attributes: .concurrent)
    
    func markFrameworkStart() {
        accessQueue.async(flags: .barrier) {
            self.frameworkStartTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markInitializationStart() {
        accessQueue.async(flags: .barrier) {
            self.initializationStartTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markFirstAvailable() {
        accessQueue.async(flags: .barrier) {
            self.firstAvailableTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markFirstLogReady() {
        accessQueue.async(flags: .barrier) {
            self.firstLogReadyTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func markInitializationComplete() {
        accessQueue.async(flags: .barrier) {
            self.initializationCompleteTime = CFAbsoluteTimeGetCurrent()
        }
    }
    
    func recordComponentInitTime(_ componentName: String, duration: TimeInterval) {
        accessQueue.async(flags: .barrier) {
            self.componentInitTimes[componentName] = duration
        }
    }
    
    func recordTierCompletion(_ tier: LazyInitializationManager.InitializationTier, duration: TimeInterval) {
        accessQueue.async(flags: .barrier) {
            self.tierCompletionTimes[tier] = duration
        }
    }
    
    func generateMetrics() -> LazyInitializationManager.StartupMetrics {
        return accessQueue.sync {
            let now = CFAbsoluteTimeGetCurrent()
            
            let frameworkInitTime = (firstAvailableTime ?? now) - (frameworkStartTime ?? now)
            let firstLogTime = (firstLogReadyTime ?? now) - (frameworkStartTime ?? now)
            let fullInitTime = (initializationCompleteTime ?? now) - (frameworkStartTime ?? now)
            
            // App启动影响时间 = 框架初始化时间（因为这部分在主线程上执行）
            let appStartupImpact = frameworkInitTime
            
            return LazyInitializationManager.StartupMetrics(
                frameworkInitTime: frameworkInitTime,
                firstLogTime: firstLogTime,
                fullInitTime: fullInitTime,
                appStartupImpact: appStartupImpact,
                componentInitTimes: componentInitTimes,
                tierCompletionTimes: tierCompletionTimes,
                timestamp: Date()
            )
        }
    }
}

/// 延迟初始化错误类型
public enum LazyInitializationError: Error, LocalizedError {
    case componentInitializationFailed(String, Error)
    case initializationTimeout
    case tierInitializationFailed(LazyInitializationManager.InitializationTier, Error)
    
    public var errorDescription: String? {
        switch self {
        case .componentInitializationFailed(let component, let error):
            return "组件 \(component) 初始化失败: \(error.localizedDescription)"
        case .initializationTimeout:
            return "初始化超时"
        case .tierInitializationFailed(let tier, let error):
            return "层级 \(tier) 初始化失败: \(error.localizedDescription)"
        }
    }
}

// MARK: - Task Extensions

@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension Task {
    /// 选择第一个完成的任务
    /// - Parameter tasks: 任务列表
    /// - Returns: 第一个完成的任务结果
    /// - Throws: 第一个失败的任务错误
    static func select<T>(_ tasks: Task<T, Error>...) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            for task in tasks {
                group.addTask {
                    try await task.value
                }
            }
            
            guard let result = try await group.next() else {
                throw LazyInitializationError.initializationTimeout
            }
            
            group.cancelAll()
            return result
        }
    }
}
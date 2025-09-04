//
//  OSLogCompatibilityLayer.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// OSLog兼容性层，处理不同iOS版本和平台的兼容性问题
/// 
/// 设计目标：
/// - 单一职责原则：专门处理平台和版本兼容性
/// - 开闭原则：通过协议扩展支持新平台特性
/// - 里氏替换原则：提供一致的接口抽象
/// - 接口隔离原则：分离不同平台的特定功能
/// - 依赖倒置原则：依赖抽象接口而非具体实现
/// 
/// 兼容性处理：
/// - iOS 10.0+ 基础OSLog支持
/// - iOS 14.0+ Logger API支持 
/// - macOS 11.0+ 完整功能支持
/// - 优雅降级和功能检测
/// - Console.app集成优化
@available(iOS 10.0, macOS 10.12, tvOS 10.0, watchOS 3.0, *)
public actor OSLogCompatibilityLayer {
    
    // MARK: - Platform Detection
    
    /// 当前运行平台
    public let currentPlatform: Platform
    
    /// 支持的OSLog特性
    public let supportedFeatures: OSLogFeatures
    
    /// 系统版本信息
    public let systemVersion: SystemVersion
    
    // MARK: - Compatibility State
    
    /// 是否支持结构化日志
    public let supportsStructuredLogging: Bool
    
    /// 是否支持Logger API（iOS 14.0+）
    public let supportsLoggerAPI: Bool
    
    /// 是否支持私有数据保护
    public let supportsPrivateDataProtection: Bool
    
    /// 是否支持动态字符串插值
    public let supportsDynamicStringInterpolation: Bool
    
    /// Console.app集成级别
    public let consoleIntegrationLevel: ConsoleIntegrationLevel
    
    // MARK: - Internal Components
    
    /// 平台特定的OSLog包装器
    private let osLogWrapper: OSLogWrapperProtocol
    
    /// 特性检测器
    private let featureDetector: FeatureDetector
    
    /// 兼容性适配器
    private let compatibilityAdapter: CompatibilityAdapter
    
    // MARK: - Initialization
    
    /// 初始化兼容性层
    public init() {
        // 检测当前平台
        self.currentPlatform = Self.detectCurrentPlatform()
        
        // 检测系统版本
        self.systemVersion = Self.detectSystemVersion()
        
        // 初始化特性检测器
        self.featureDetector = FeatureDetector(platform: currentPlatform, version: systemVersion)
        
        // 检测支持的特性
        self.supportedFeatures = featureDetector.detectSupportedFeatures()
        
        // 设置兼容性标志
        self.supportsStructuredLogging = supportedFeatures.contains(.structuredLogging)
        self.supportsLoggerAPI = supportedFeatures.contains(.loggerAPI)
        self.supportsPrivateDataProtection = supportedFeatures.contains(.privateDataProtection)
        self.supportsDynamicStringInterpolation = supportedFeatures.contains(.dynamicStringInterpolation)
        
        // 确定Console.app集成级别
        self.consoleIntegrationLevel = Self.determineConsoleIntegrationLevel(
            platform: currentPlatform,
            features: supportedFeatures
        )
        
        // 创建平台特定的OSLog包装器
        self.osLogWrapper = Self.createOSLogWrapper(
            platform: currentPlatform,
            features: supportedFeatures
        )
        
        // 初始化兼容性适配器
        self.compatibilityAdapter = CompatibilityAdapter(
            platform: currentPlatform,
            features: supportedFeatures,
            wrapper: osLogWrapper
        )
    }
    
    // MARK: - Unified Logging Interface
    
    /// 统一的日志发送接口，自动处理平台兼容性
    /// - Parameters:
    ///   - message: 日志消息
    ///   - level: 日志级别
    ///   - subsystem: 子系统标识
    ///   - category: 分类名称
    ///   - metadata: 可选的元数据
    /// - Throws: 兼容性处理中的错误
    public func sendLog(
        message: String,
        level: LogLevel,
        subsystem: String,
        category: String,
        metadata: [String: String]? = nil
    ) async throws {
        // 通过兼容性适配器发送日志
        try await compatibilityAdapter.sendLog(
            message: message,
            level: level,
            subsystem: subsystem,
            category: category,
            metadata: metadata
        )
    }
    
    /// 批量发送日志（如果平台支持）
    /// - Parameters:
    ///   - entries: 日志条目数组
    ///   - subsystem: 子系统标识
    /// - Throws: 批量发送过程中的错误
    public func sendBatchLogs(
        entries: [LogEntry],
        subsystem: String
    ) async throws {
        try await compatibilityAdapter.sendBatchLogs(entries: entries, subsystem: subsystem)
    }
    
    // MARK: - Feature Detection Methods
    
    /// 检查特定特性是否可用
    /// - Parameter feature: 要检查的特性
    /// - Returns: 如果特性可用返回true
    public func isFeatureAvailable(_ feature: OSLogFeature) -> Bool {
        return supportedFeatures.contains(feature)
    }
    
    /// 获取推荐的日志配置（基于平台能力）
    /// - Returns: 推荐的配置
    public func getRecommendedConfiguration() -> OSLogConfiguration {
        return compatibilityAdapter.getRecommendedConfiguration()
    }
    
    /// 获取Console.app最优显示配置
    /// - Returns: Console.app配置建议
    public func getConsoleDisplayConfiguration() -> ConsoleDisplayConfiguration {
        switch consoleIntegrationLevel {
        case .basic:
            return ConsoleDisplayConfiguration(
                useStructuredLogging: false,
                includeMetadata: false,
                maxMessageLength: 200,
                enableBatching: false
            )
            
        case .enhanced:
            return ConsoleDisplayConfiguration(
                useStructuredLogging: true,
                includeMetadata: true,
                maxMessageLength: 500,
                enableBatching: true
            )
            
        case .full:
            return ConsoleDisplayConfiguration(
                useStructuredLogging: true,
                includeMetadata: true,
                maxMessageLength: -1, // 无限制
                enableBatching: true
            )
        }
    }
    
    // MARK: - Platform-Specific Optimizations
    
    /// 获取平台特定的性能优化建议
    /// - Returns: 性能优化建议
    public func getPerformanceOptimizations() -> PerformanceOptimizations {
        switch currentPlatform {
        case .iOS:
            return iOSPerformanceOptimizations()
        case .macOS:
            return macOSPerformanceOptimizations()
        case .tvOS:
            return tvOSPerformanceOptimizations()
        case .watchOS:
            return watchOSPerformanceOptimizations()
        }
    }
    
    // MARK: - Private Platform Detection Methods
    
    /// 检测当前运行平台
    /// - Returns: 当前平台
    private static func detectCurrentPlatform() -> Platform {
        #if os(iOS)
        return .iOS
        #elseif os(macOS)
        return .macOS
        #elseif os(tvOS)
        return .tvOS
        #elseif os(watchOS)
        return .watchOS
        #else
        return .iOS // 默认回退
        #endif
    }
    
    /// 检测系统版本
    /// - Returns: 系统版本信息
    private static func detectSystemVersion() -> SystemVersion {
        let processInfo = ProcessInfo.processInfo
        let version = processInfo.operatingSystemVersion
        
        return SystemVersion(
            major: version.majorVersion,
            minor: version.minorVersion,
            patch: version.patchVersion
        )
    }
    
    /// 确定Console.app集成级别
    /// - Parameters:
    ///   - platform: 运行平台
    ///   - features: 支持的特性
    /// - Returns: Console.app集成级别
    private static func determineConsoleIntegrationLevel(
        platform: Platform,
        features: OSLogFeatures
    ) -> ConsoleIntegrationLevel {
        // macOS通常有最好的Console.app支持
        if platform == .macOS && features.contains(.loggerAPI) {
            return .full
        }
        
        // iOS 14.0+有增强支持
        if features.contains(.loggerAPI) && features.contains(.structuredLogging) {
            return .enhanced
        }
        
        // 其他情况使用基础支持
        return .basic
    }
    
    /// 创建平台特定的OSLog包装器
    /// - Parameters:
    ///   - platform: 运行平台
    ///   - features: 支持的特性
    /// - Returns: OSLog包装器
    private static func createOSLogWrapper(
        platform: Platform,
        features: OSLogFeatures
    ) -> OSLogWrapperProtocol {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *),
           features.contains(.loggerAPI) {
            return ModernOSLogWrapper()
        } else {
            return LegacyOSLogWrapper()
        }
    }
    
    // MARK: - Platform-Specific Performance Optimizations
    
    /// iOS平台性能优化
    /// - Returns: iOS优化建议
    private func iOSPerformanceOptimizations() -> PerformanceOptimizations {
        return PerformanceOptimizations(
            recommendedBatchSize: 50,
            maxMemoryUsage: 5 * 1024 * 1024, // 5MB
            enableAsyncProcessing: true,
            usePrivateDataProtection: supportsPrivateDataProtection,
            maxConcurrentLogs: 10
        )
    }
    
    /// macOS平台性能优化
    /// - Returns: macOS优化建议
    private func macOSPerformanceOptimizations() -> PerformanceOptimizations {
        return PerformanceOptimizations(
            recommendedBatchSize: 100,
            maxMemoryUsage: 20 * 1024 * 1024, // 20MB
            enableAsyncProcessing: true,
            usePrivateDataProtection: supportsPrivateDataProtection,
            maxConcurrentLogs: 20
        )
    }
    
    /// tvOS平台性能优化
    /// - Returns: tvOS优化建议
    private func tvOSPerformanceOptimizations() -> PerformanceOptimizations {
        return PerformanceOptimizations(
            recommendedBatchSize: 30,
            maxMemoryUsage: 3 * 1024 * 1024, // 3MB
            enableAsyncProcessing: true,
            usePrivateDataProtection: supportsPrivateDataProtection,
            maxConcurrentLogs: 5
        )
    }
    
    /// watchOS平台性能优化
    /// - Returns: watchOS优化建议
    private func watchOSPerformanceOptimizations() -> PerformanceOptimizations {
        return PerformanceOptimizations(
            recommendedBatchSize: 10,
            maxMemoryUsage: 1024 * 1024, // 1MB
            enableAsyncProcessing: false, // watchOS资源有限
            usePrivateDataProtection: supportsPrivateDataProtection,
            maxConcurrentLogs: 2
        )
    }
}

// MARK: - Supporting Types

/// 运行平台枚举
public enum Platform: String, CaseIterable, Sendable {
    case iOS = "iOS"
    case macOS = "macOS"
    case tvOS = "tvOS"
    case watchOS = "watchOS"
}

/// 系统版本信息
public struct SystemVersion: Sendable, Equatable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    
    /// 版本字符串表示
    public var versionString: String {
        return "\(major).\(minor).\(patch)"
    }
    
    /// 检查是否满足最低版本要求
    /// - Parameters:
    ///   - major: 主版本号
    ///   - minor: 次版本号
    ///   - patch: 补丁版本号
    /// - Returns: 如果满足要求返回true
    public func isAtLeast(major: Int, minor: Int = 0, patch: Int = 0) -> Bool {
        if self.major > major { return true }
        if self.major < major { return false }
        
        if self.minor > minor { return true }
        if self.minor < minor { return false }
        
        return self.patch >= patch
    }
}

/// OSLog特性枚举
public enum OSLogFeature: String, CaseIterable, Sendable {
    case basicLogging = "basic_logging"
    case loggerAPI = "logger_api"
    case structuredLogging = "structured_logging"
    case privateDataProtection = "private_data_protection"
    case dynamicStringInterpolation = "dynamic_string_interpolation"
    case categorization = "categorization"
    case subsystems = "subsystems"
    case signposts = "signposts"
    case activities = "activities"
}

/// OSLog特性集合
public typealias OSLogFeatures = Set<OSLogFeature>

/// Console.app集成级别
public enum ConsoleIntegrationLevel: String, Sendable {
    case basic = "basic"        // 基础日志显示
    case enhanced = "enhanced"  // 增强结构化显示
    case full = "full"         // 完整功能支持
}

/// Console.app显示配置
public struct ConsoleDisplayConfiguration: Sendable {
    public let useStructuredLogging: Bool
    public let includeMetadata: Bool
    public let maxMessageLength: Int
    public let enableBatching: Bool
    
    public init(
        useStructuredLogging: Bool,
        includeMetadata: Bool,
        maxMessageLength: Int,
        enableBatching: Bool
    ) {
        self.useStructuredLogging = useStructuredLogging
        self.includeMetadata = includeMetadata
        self.maxMessageLength = maxMessageLength
        self.enableBatching = enableBatching
    }
}

/// 性能优化建议
public struct PerformanceOptimizations: Sendable {
    public let recommendedBatchSize: Int
    public let maxMemoryUsage: Int
    public let enableAsyncProcessing: Bool
    public let usePrivateDataProtection: Bool
    public let maxConcurrentLogs: Int
    
    public init(
        recommendedBatchSize: Int,
        maxMemoryUsage: Int,
        enableAsyncProcessing: Bool,
        usePrivateDataProtection: Bool,
        maxConcurrentLogs: Int
    ) {
        self.recommendedBatchSize = recommendedBatchSize
        self.maxMemoryUsage = maxMemoryUsage
        self.enableAsyncProcessing = enableAsyncProcessing
        self.usePrivateDataProtection = usePrivateDataProtection
        self.maxConcurrentLogs = maxConcurrentLogs
    }
}

// MARK: - Feature Detection

/// 特性检测器
private struct FeatureDetector {
    let platform: Platform
    let version: SystemVersion
    
    /// 检测支持的OSLog特性
    /// - Returns: 支持的特性集合
    func detectSupportedFeatures() -> OSLogFeatures {
        var features: OSLogFeatures = [.basicLogging, .subsystems, .categorization]
        
        // 检测Logger API支持（iOS 14.0+, macOS 11.0+, tvOS 14.0+, watchOS 7.0+）
        if supportsLoggerAPI() {
            features.insert(.loggerAPI)
            features.insert(.structuredLogging)
            features.insert(.privateDataProtection)
            features.insert(.dynamicStringInterpolation)
        }
        
        // 检测Signposts支持（iOS 12.0+, macOS 10.14+, tvOS 12.0+, watchOS 5.0+）
        if supportsSignposts() {
            features.insert(.signposts)
        }
        
        // 检测Activities支持（iOS 10.0+, macOS 10.12+, tvOS 10.0+, watchOS 3.0+）
        if supportsActivities() {
            features.insert(.activities)
        }
        
        return features
    }
    
    /// 检查是否支持Logger API
    /// - Returns: 支持返回true
    private func supportsLoggerAPI() -> Bool {
        switch platform {
        case .iOS:
            return version.isAtLeast(major: 14, minor: 0)
        case .macOS:
            return version.isAtLeast(major: 11, minor: 0)
        case .tvOS:
            return version.isAtLeast(major: 14, minor: 0)
        case .watchOS:
            return version.isAtLeast(major: 7, minor: 0)
        }
    }
    
    /// 检查是否支持Signposts
    /// - Returns: 支持返回true
    private func supportsSignposts() -> Bool {
        switch platform {
        case .iOS:
            return version.isAtLeast(major: 12, minor: 0)
        case .macOS:
            return version.isAtLeast(major: 10, minor: 14)
        case .tvOS:
            return version.isAtLeast(major: 12, minor: 0)
        case .watchOS:
            return version.isAtLeast(major: 5, minor: 0)
        }
    }
    
    /// 检查是否支持Activities
    /// - Returns: 支持返回true
    private func supportsActivities() -> Bool {
        switch platform {
        case .iOS:
            return version.isAtLeast(major: 10, minor: 0)
        case .macOS:
            return version.isAtLeast(major: 10, minor: 12)
        case .tvOS:
            return version.isAtLeast(major: 10, minor: 0)
        case .watchOS:
            return version.isAtLeast(major: 3, minor: 0)
        }
    }
}

// MARK: - OSLog Wrapper Protocols

/// OSLog包装器协议
private protocol OSLogWrapperProtocol: Sendable {
    func log(message: String, level: LogLevel, subsystem: String, category: String) async throws
    func logWithMetadata(message: String, level: LogLevel, subsystem: String, category: String, metadata: [String: String]) async throws
}

/// 现代OSLog包装器（iOS 14.0+）
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
private struct ModernOSLogWrapper: OSLogWrapperProtocol {
    
    func log(message: String, level: LogLevel, subsystem: String, category: String) async throws {
        let logger = Logger(subsystem: subsystem, category: category)
        
        switch level {
        case .verbose, .debug:
            logger.debug("\(message, privacy: .public)")
        case .info:
            logger.info("\(message, privacy: .public)")
        case .warning:
            logger.warning("\(message, privacy: .public)")
        case .error:
            logger.error("\(message, privacy: .public)")
        case .critical, .fault:
            logger.fault("\(message, privacy: .public)")
        }
    }
    
    func logWithMetadata(message: String, level: LogLevel, subsystem: String, category: String, metadata: [String: String]) async throws {
        let logger = Logger(subsystem: subsystem, category: category)
        
        // 构建带元数据的消息
        var fullMessage = message
        if !metadata.isEmpty {
            let metadataString = metadata.map { "\($0.key):\($0.value)" }.joined(separator: ", ")
            fullMessage += " [\(metadataString)]"
        }
        
        switch level {
        case .verbose, .debug:
            logger.debug("\(fullMessage, privacy: .public)")
        case .info:
            logger.info("\(fullMessage, privacy: .public)")
        case .warning:
            logger.warning("\(fullMessage, privacy: .public)")
        case .error:
            logger.error("\(fullMessage, privacy: .public)")
        case .critical, .fault:
            logger.fault("\(fullMessage, privacy: .public)")
        }
    }
}

/// 传统OSLog包装器（iOS 10.0+）
private struct LegacyOSLogWrapper: OSLogWrapperProtocol {
    
    func log(message: String, level: LogLevel, subsystem: String, category: String) async throws {
        let osLog = OSLog(subsystem: subsystem, category: category)
        let osLogType = level.osLogType
        
        os_log("%{public}@", log: osLog, type: osLogType, message)
    }
    
    func logWithMetadata(message: String, level: LogLevel, subsystem: String, category: String, metadata: [String: String]) async throws {
        let osLog = OSLog(subsystem: subsystem, category: category)
        let osLogType = level.osLogType
        
        // 构建带元数据的消息
        var fullMessage = message
        if !metadata.isEmpty {
            let metadataString = metadata.map { "\($0.key):\($0.value)" }.joined(separator: ", ")
            fullMessage += " [\(metadataString)]"
        }
        
        os_log("%{public}@", log: osLog, type: osLogType, fullMessage)
    }
}

// MARK: - Compatibility Adapter

/// 兼容性适配器，统一不同平台的日志接口
private struct CompatibilityAdapter {
    let platform: Platform
    let features: OSLogFeatures
    let wrapper: OSLogWrapperProtocol
    
    /// 发送日志
    func sendLog(
        message: String,
        level: LogLevel,
        subsystem: String,
        category: String,
        metadata: [String: String]? = nil
    ) async throws {
        if let metadata = metadata, !metadata.isEmpty {
            try await wrapper.logWithMetadata(
                message: message,
                level: level,
                subsystem: subsystem,
                category: category,
                metadata: metadata
            )
        } else {
            try await wrapper.log(
                message: message,
                level: level,
                subsystem: subsystem,
                category: category
            )
        }
    }
    
    /// 批量发送日志
    func sendBatchLogs(entries: [LogEntry], subsystem: String) async throws {
        // 根据平台能力决定批量处理策略
        if features.contains(.loggerAPI) {
            // 现代平台：可以并发处理
            await withTaskGroup(of: Void.self) { group in
                for entry in entries {
                    group.addTask {
                        do {
                            let context = LoggingContext(filePath: entry.file, functionName: entry.function)
                            let category = context.moduleName.isEmpty ? "General" : context.moduleName
                            
                            try await sendLog(
                                message: entry.message,
                                level: entry.level,
                                subsystem: subsystem,
                                category: category,
                                metadata: extractMetadata(from: entry)
                            )
                        } catch {
                            // 错误处理（可以记录到错误日志）
                        }
                    }
                }
            }
        } else {
            // 传统平台：顺序处理
            for entry in entries {
                let context = LoggingContext(filePath: entry.file, functionName: entry.function)
                let category = context.moduleName.isEmpty ? "General" : context.moduleName
                
                try await sendLog(
                    message: entry.message,
                    level: entry.level,
                    subsystem: subsystem,
                    category: category,
                    metadata: extractMetadata(from: entry)
                )
            }
        }
    }
    
    /// 获取推荐配置
    func getRecommendedConfiguration() -> OSLogConfiguration {
        let batchConfig: BatchConfiguration
        let performanceLevel: PerformanceLevel
        
        // 根据平台和特性确定配置
        if features.contains(.loggerAPI) {
            batchConfig = BatchConfiguration(
                batchSize: platform == .watchOS ? 10 : 50,
                batchTimeout: 1.0,
                enableBatching: true,
                maxQueueSize: platform == .watchOS ? 100 : 1000
            )
            performanceLevel = .balanced
        } else {
            batchConfig = BatchConfiguration(
                batchSize: 20,
                batchTimeout: 2.0,
                enableBatching: false, // 传统平台不启用批量处理
                maxQueueSize: 200
            )
            performanceLevel = .highPerformance
        }
        
        return OSLogConfiguration(
            subsystem: Bundle.main.bundleIdentifier ?? "com.swiftybeaver.app",
            defaultCategory: "General",
            enableSmartCategorization: features.contains(.loggerAPI),
            includeMetadata: features.contains(.structuredLogging),
            useStructuredLogging: features.contains(.structuredLogging),
            maxCategories: platform == .watchOS ? 20 : 50,
            performanceLevel: performanceLevel,
            batchConfig: batchConfig
        )
    }
    
    /// 从日志条目提取元数据
    /// - Parameter entry: 日志条目
    /// - Returns: 元数据字典
    private func extractMetadata(from entry: LogEntry) -> [String: String]? {
        guard features.contains(.structuredLogging) else { return nil }
        
        var metadata: [String: String] = [:]
        
        // 添加基础元数据
        if !entry.threadId.isEmpty && entry.threadId != "main" {
            metadata["thread"] = entry.threadId
        }
        
        // 添加源码位置
        let fileName = (entry.file as NSString).lastPathComponent
        metadata["source"] = "\(fileName):\(entry.line)"
        
        // 添加上下文信息
        if let context = entry.context {
            if let userId = context.userId {
                metadata["user"] = userId
            }
            if let sessionId = context.sessionId {
                metadata["session"] = sessionId
            }
            if let requestId = context.requestId {
                metadata["request"] = requestId
            }
        }
        
        return metadata.isEmpty ? nil : metadata
    }
}
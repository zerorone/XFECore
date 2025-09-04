//
//  LoggerProtocol.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 统一日志接口协议
///
/// 定义所有日志操作的标准规范，为SwiftyBeaver框架提供一致的日志记录接口。
/// 支持现代Swift并发模型，遵循SOLID设计原则，提供类型安全的日志记录能力。
///
/// ## 设计原则
/// - **单一职责**: 专门负责日志记录的核心接口定义
/// - **依赖反转**: 支持依赖注入，可替换具体实现
/// - **异步优先**: 基于Swift并发模型，提供高性能异步操作
/// - **类型安全**: 所有方法都是类型安全的，支持`Sendable`协议
///
/// ## 实现类
/// SwiftyBeaver框架提供以下实现：
/// - ``LogManagerActor`` - 基于Actor的现代并发实现
/// - ``SimpleLogManager`` - 传统GCD队列实现（兼容旧系统）
///
/// ## 基本使用
/// ```swift
/// // 使用现代Actor实现
/// let logger: LoggerProtocol = LogManagerActor.shared
/// 
/// // 异步日志记录
/// try await logger.info("用户登录成功")
/// try await logger.error("数据库连接失败")
/// 
/// // 同步便利方法
/// logger.log(level: .warning, message: "内存使用率过高")
/// ```
///
/// ## 依赖注入示例
/// ```swift
/// class UserService {
///     private let logger: LoggerProtocol
///     
///     init(logger: LoggerProtocol) {
///         self.logger = logger
///     }
///     
///     func loginUser() async throws {
///         try await logger.info("开始用户登录流程")
///         // ... 业务逻辑
///         try await logger.info("用户登录成功")
///     }
/// }
/// 
/// // 注入具体实现
/// let userService = UserService(logger: LogManagerActor.shared)
/// ```
///
/// ## 自定义实现
/// ```swift
/// @MainActor
/// class CustomLogger: LoggerProtocol {
///     var minLevel: LogLevel = .info
///     
///     func verbose(_ message: @autoclosure () -> Any, 
///                 file: String, function: String, line: Int, 
///                 context: Any?) async throws {
///         guard shouldLog(level: .verbose) else { return }
///         await sendToCustomDestination(level: .verbose, message: message())
///     }
///     
///     // ... 实现其他必需方法
/// }
/// ```
///
/// - Note: 协议标记为`@MainActor`以确保线程安全，所有实现类都在主actor上下文中运行
/// - Important: 实现类应该处理所有可能的错误，避免异常传播到调用方
/// - SeeAlso: ``LogLevel``, ``LogManagerActor``, ``SwiftyBeaver``
@MainActor
public protocol LoggerProtocol: Sendable {
    
    // MARK: - Core Logging Methods
    
    /// 记录详细调试信息（最低优先级）
    ///
    /// 用于记录非常详细的调试信息，通常只在深度调试时使用。
    /// 这些日志在生产环境中通常被过滤掉以减少噪音。
    ///
    /// ## 使用场景
    /// - 详细的算法执行步骤
    /// - 数据结构状态变化
    /// - 细粒度的性能分析点
    /// - 第三方库集成调试
    ///
    /// ## 性能考虑
    /// 使用`@autoclosure`确保只有在需要记录时才会评估消息内容。
    ///
    /// - Parameters:
    ///   - message: 日志消息内容，使用`@autoclosure`延迟求值
    ///   - file: 调用文件路径，默认为`#file`
    ///   - function: 调用函数名，默认为`#function`
    ///   - line: 调用行号，默认为`#line`
    ///   - context: 附加上下文信息，用于传递结构化数据
    ///
    /// - Throws: 日志记录过程中的错误，如目标不可用等
    /// - Note: 此级别在发布版本中通常被禁用
    func verbose(_ message: @autoclosure () -> Any, 
                file: String, 
                function: String, 
                line: Int, 
                context: Any?) async throws
    
    /// 记录调试信息
    /// - Parameters:
    ///   - message: 日志消息内容
    ///   - file: 调用文件路径
    ///   - function: 调用函数名
    ///   - line: 调用行号
    ///   - context: 附加上下文信息
    func debug(_ message: @autoclosure () -> Any, 
              file: String, 
              function: String, 
              line: Int, 
              context: Any?) async throws
    
    /// 记录一般信息
    /// - Parameters:
    ///   - message: 日志消息内容
    ///   - file: 调用文件路径
    ///   - function: 调用函数名
    ///   - line: 调用行号
    ///   - context: 附加上下文信息
    func info(_ message: @autoclosure () -> Any, 
             file: String, 
             function: String, 
             line: Int, 
             context: Any?) async throws
    
    /// 记录警告信息
    /// - Parameters:
    ///   - message: 日志消息内容
    ///   - file: 调用文件路径
    ///   - function: 调用函数名
    ///   - line: 调用行号
    ///   - context: 附加上下文信息
    func warning(_ message: @autoclosure () -> Any, 
                file: String, 
                function: String, 
                line: Int, 
                context: Any?) async throws
    
    /// 记录错误信息
    /// - Parameters:
    ///   - message: 日志消息内容
    ///   - file: 调用文件路径
    ///   - function: 调用函数名
    ///   - line: 调用行号
    ///   - context: 附加上下文信息
    func error(_ message: @autoclosure () -> Any, 
              file: String, 
              function: String, 
              line: Int, 
              context: Any?) async throws
    
    /// 记录严重错误信息
    /// - Parameters:
    ///   - message: 日志消息内容
    ///   - file: 调用文件路径
    ///   - function: 调用函数名
    ///   - line: 调用行号
    ///   - context: 附加上下文信息
    func critical(_ message: @autoclosure () -> Any, 
                 file: String, 
                 function: String, 
                 line: Int, 
                 context: Any?) async throws
    
    // MARK: - Synchronous Convenience Methods
    
    /// 通用日志记录方法
    ///
    /// 根据指定的日志级别记录消息。这是一个同步方法，内部会创建Task
    /// 转发到对应的异步方法执行实际的日志记录。
    ///
    /// ## 工作原理
    /// 1. 检查日志级别是否满足最小级别要求
    /// 2. 预先评估`@autoclosure`消息以避免捕获问题
    /// 3. 创建`Task`在MainActor上下文中执行异步日志记录
    /// 4. 根据级别路由到相应的具体日志方法
    ///
    /// ## 使用示例
    /// ```swift
    /// // 动态级别日志
    /// let currentLevel: LogLevel = shouldDebug ? .debug : .info
    /// logger.log(level: currentLevel, message: "动态级别消息")
    ///
    /// // 条件日志记录
    /// if complexCondition {
    ///     logger.log(level: .warning, message: "复杂条件满足")
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - level: 日志级别，决定消息的重要性和处理方式
    ///   - message: 日志消息内容，使用`@autoclosure`延迟求值
    ///   - file: 调用文件路径，默认为`#file`
    ///   - function: 调用函数名，默认为`#function`
    ///   - line: 调用行号，默认为`#line`
    ///   - context: 附加上下文信息，可传递结构化数据
    ///
    /// - Note: 此方法不会抛出异常，内部错误会被静默处理
    /// - Important: 异步执行不会阻塞调用线程，但可能存在轻微延迟
    func log(level: LogLevel, 
            message: @autoclosure () -> Any,
            file: String,
            function: String, 
            line: Int,
            context: Any?)
    
    // MARK: - Configuration Management
    
    /// 当前最小日志级别阈值
    ///
    /// 控制哪些级别的日志消息会被实际处理。低于此级别的消息将被忽略，
    /// 从而提高性能并减少不必要的输出。
    ///
    /// ## 级别层次
    /// ```
    /// verbose (0) < debug (1) < info (2) < warning (3) < error (4) < critical (5)
    /// ```
    ///
    /// ## 环境配置建议
    /// - **开发环境**: `.verbose` 或 `.debug` - 显示所有调试信息
    /// - **测试环境**: `.info` - 显示重要操作和状态
    /// - **生产环境**: `.warning` 或 `.error` - 只显示问题和错误
    ///
    /// ## 动态调整示例
    /// ```swift
    /// #if DEBUG
    /// logger.minLevel = .verbose
    /// #else
    /// logger.minLevel = .warning
    /// #endif
    ///
    /// // 运行时调整
    /// if UserDefaults.standard.bool(forKey: "debugMode") {
    ///     logger.minLevel = .debug
    /// }
    /// ```
    ///
    /// - Note: 修改此属性会立即影响后续的日志过滤行为
    var minLevel: LogLevel { get set }
    
    /// 检查指定级别的日志是否应该被记录
    ///
    /// 根据当前的`minLevel`设置判断给定级别的日志消息是否应该被处理。
    /// 这是一个性能优化方法，可以在昂贵的日志消息构建之前进行检查。
    ///
    /// ## 使用场景
    /// ```swift
    /// // 避免昂贵的计算
    /// if logger.shouldLog(level: .debug) {
    ///     let expensiveDebugInfo = performComplexAnalysis()
    ///     try await logger.debug("分析结果: \(expensiveDebugInfo)")
    /// }
    ///
    /// // 条件批量日志
    /// if logger.shouldLog(level: .verbose) {
    ///     for item in largeDataSet {
    ///         try await logger.verbose("处理项目: \(item.description)")
    ///     }
    /// }
    /// ```
    ///
    /// ## 性能优势
    /// - 避免不必要的字符串插值
    /// - 跳过复杂的数据序列化
    /// - 减少内存分配和CPU使用
    ///
    /// - Parameter level: 要检查的日志级别
    /// - Returns: 如果应该记录返回`true`，否则返回`false`
    ///
    /// - Note: 默认实现比较级别的rawValue，子类可以重写以实现更复杂的逻辑
    func shouldLog(level: LogLevel) -> Bool
}

// MARK: - Default Implementations

public extension LoggerProtocol {
    
    /// 默认实现：检查日志级别是否应该被记录
    func shouldLog(level: LogLevel) -> Bool {
        return level.rawValue >= minLevel.rawValue
    }
    
    /// 默认实现：同步日志方法
    func log(level: LogLevel, 
            message: @autoclosure () -> Any,
            file: String = #file,
            function: String = #function, 
            line: Int = #line,
            context: Any? = nil) {
        
        // 检查日志级别
        guard shouldLog(level: level) else { return }
        
        // 在Task外部评估autoclosure，避免escaping捕获问题
        let evaluatedMessage = message()
        
        // 转发到对应的异步方法
        Task { @MainActor in
            do {
                switch level {
                case .verbose:
                    try await verbose(evaluatedMessage, file: file, function: function, line: line, context: context)
                case .debug:
                    try await debug(evaluatedMessage, file: file, function: function, line: line, context: context)
                case .info:
                    try await info(evaluatedMessage, file: file, function: function, line: line, context: context)
                case .warning:
                    try await warning(evaluatedMessage, file: file, function: function, line: line, context: context)
                case .error:
                    try await error(evaluatedMessage, file: file, function: function, line: line, context: context)
                case .critical, .fault:
                    try await critical(evaluatedMessage, file: file, function: function, line: line, context: context)
                }
            } catch {
                // 静默处理日志错误，避免影响主程序
                #if DEBUG
                print("LoggerProtocol Error: \(error)")
                #endif
            }
        }
    }
}

// MARK: - Convenience Extensions

public extension LoggerProtocol {
    
    /// 便利方法：记录详细调试信息（使用默认参数）
    func verbose(_ message: @autoclosure () -> Any, 
                file: String = #file,
                function: String = #function,
                line: Int = #line,
                context: Any? = nil) async throws {
        try await verbose(message(), file: file, function: function, line: line, context: context)
    }
    
    /// 便利方法：记录调试信息（使用默认参数）
    func debug(_ message: @autoclosure () -> Any,
              file: String = #file,
              function: String = #function,
              line: Int = #line,
              context: Any? = nil) async throws {
        try await debug(message(), file: file, function: function, line: line, context: context)
    }
    
    /// 便利方法：记录一般信息（使用默认参数）
    func info(_ message: @autoclosure () -> Any,
             file: String = #file,
             function: String = #function,
             line: Int = #line,
             context: Any? = nil) async throws {
        try await info(message(), file: file, function: function, line: line, context: context)
    }
    
    /// 便利方法：记录警告信息（使用默认参数）
    func warning(_ message: @autoclosure () -> Any,
                file: String = #file,
                function: String = #function,
                line: Int = #line,
                context: Any? = nil) async throws {
        try await warning(message(), file: file, function: function, line: line, context: context)
    }
    
    /// 便利方法：记录错误信息（使用默认参数）
    func error(_ message: @autoclosure () -> Any,
              file: String = #file,
              function: String = #function,
              line: Int = #line,
              context: Any? = nil) async throws {
        try await error(message(), file: file, function: function, line: line, context: context)
    }
    
    /// 便利方法：记录严重错误信息（使用默认参数）
    func critical(_ message: @autoclosure () -> Any,
                 file: String = #file,
                 function: String = #function,
                 line: Int = #line,
                 context: Any? = nil) async throws {
        try await critical(message(), file: file, function: function, line: line, context: context)
    }
}
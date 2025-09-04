//
//  SwiftyBeaver.swift
//  SwiftyBeaver
//
//  Created by Sebastian Kreutzberger (Twitter @skreutzb) on 28.11.15.
//  Copyright © 2015 Sebastian Kreutzberger
//  Some rights reserved: http://opensource.org/licenses/MIT
//

import Foundation

/// SwiftyBeaver是一个功能强大、高性能的Swift日志框架，支持现代并发和多目标输出。
///
/// SwiftyBeaver为iOS、macOS、tvOS和watchOS应用提供完整的日志解决方案，支持控制台、文件、
/// 云端和系统日志等多种输出目标。框架采用现代Swift并发特性，确保线程安全和高性能。
///
/// ## 核心特性
/// - 现代并发支持：基于Swift Actor模型，确保线程安全
/// - 多目标输出：支持控制台、文件、云端和系统日志
/// - 高性能存储：SQLite + WAL模式，批量处理能力达15,000+条/秒
/// - 实时监控：SwiftUI日志查看器，支持实时流式更新
/// - OSLog集成：无缝集成系统日志，支持Console.app可视化
///
/// ## 基础使用
/// ```swift
/// import SwiftyBeaver
/// let log = SwiftyBeaver.self
/// 
/// // 添加控制台目标
/// let console = ConsoleDestination()
/// log.addDestination(console)
/// 
/// // 记录不同级别的日志
/// log.verbose("详细调试信息")
/// log.info("应用启动完成")
/// log.error("网络请求失败")
/// ```
///
/// ## 现代并发使用
/// ```swift
/// @available(iOS 13.0, *)
/// let logManager = LogManagerActor.shared
/// try await logManager.info("异步日志消息")
/// ```
///
/// - Important: 从v2.0开始，推荐使用``LogManagerActor``进行现代并发日志操作
/// - Note: 对于需要支持iOS 13以下系统的项目，可继续使用传统的静态方法
/// - Warning: 在生产环境中建议设置适当的日志级别，避免性能影响
open class SwiftyBeaver {

    /// SwiftyBeaver框架的版本字符串
    ///
    /// 用于识别当前使用的框架版本，便于调试和兼容性检查。
    /// 版本号遵循[语义化版本规范](https://semver.org)。
    ///
    /// - Note: 发布新版本时需要同步更新此值
    public static let version = "2.1.1"  // UPDATE ON RELEASE!
    
    /// SwiftyBeaver框架的构建版本号
    ///
    /// 数字版本号，用于精确的版本比较和内部版本控制。
    /// 计算方式：主版本*1000 + 次版本*100 + 修订版本*10
    ///
    /// - Note: 发布新版本时需要同步更新此值
    /// - Example: 版本2.1.1对应构建号2110
    public static let build = 2110 // version 1.6.2 -> 1620, UPDATE ON RELEASE!

    /// 日志级别枚举，定义日志消息的重要性和优先级
    ///
    /// 日志级别从低到高排列，用于控制日志输出的详细程度。在生产环境中，
    /// 通常设置较高的最小日志级别以减少性能影响和日志噪声。
    ///
    /// ## 级别说明
    /// - ``verbose``: 非常详细的调试信息，通常只在开发阶段使用
    /// - ``debug``: 调试信息，帮助诊断问题和理解程序流程
    /// - ``info``: 一般信息，记录重要的程序状态和业务流程
    /// - ``warning``: 警告信息，表示潜在问题但不影响正常运行
    /// - ``error``: 错误信息，记录可恢复的错误情况
    /// - ``critical``: 严重错误，可能导致程序功能受限
    /// - ``fault``: 系统故障，最高优先级错误
    ///
    /// ## 使用建议
    /// ```swift
    /// #if DEBUG
    ///     console.minLevel = .verbose  // 开发环境显示所有日志
    /// #else
    ///     console.minLevel = .info     // 生产环境只显示重要信息
    /// #endif
    /// ```
    ///
    /// - Note: 级别越高，优先级越高，数值越大
    /// - Important: 选择合适的日志级别对性能和可维护性都很重要
    public enum Level: Int, CaseIterable, CustomStringConvertible {
        /// 详细调试信息 (最低优先级)
        ///
        /// 用于记录非常详细的程序执行信息，如函数调用、变量值变化等。
        /// 通常只在开发和深度调试时使用。
        case verbose = 0
        
        /// 调试信息 (低优先级)
        ///
        /// 用于记录有助于调试和诊断问题的信息，如条件分支、循环状态等。
        /// 在开发和测试阶段很有用。
        case debug = 1
        
        /// 一般信息 (普通优先级)
        ///
        /// 用于记录应用的重要状态变化和业务流程，如用户操作、服务启动等。
        /// 适合在生产环境中使用。
        case info = 2
        
        /// 警告信息 (中等优先级)
        ///
        /// 用于记录潜在问题或需要注意的情况，如配置缺失、性能警告等。
        /// 不会阻止程序正常运行，但需要关注。
        case warning = 3
        
        /// 错误信息 (高优先级)
        ///
        /// 用于记录可恢复的错误情况，如网络请求失败、文件读取错误等。
        /// 程序可以继续运行，但某些功能可能受影响。
        case error = 4
        
        /// 严重错误 (很高优先级)
        ///
        /// 用于记录严重的错误情况，可能导致应用功能受限或不稳定。
        /// 需要立即关注和处理。
        case critical = 5
        
        /// 系统故障 (最高优先级)
        ///
        /// 用于记录系统级故障，可能导致应用崩溃或无法继续运行。
        /// 这是最严重的日志级别，需要紧急处理。
        case fault = 6
        
        /// 日志级别的字符串描述
        public var description: String {
            switch self {
            case .verbose: return "VERBOSE"
            case .debug: return "DEBUG"
            case .info: return "INFO"
            case .warning: return "WARNING"
            case .error: return "ERROR"
            case .critical: return "CRITICAL"
            case .fault: return "FAULT"
            }
        }
    }

    /// 当前激活的日志目标集合
    ///
    /// 包含所有已注册的日志输出目标，如控制台、文件、云端等。
    /// 日志消息会同时发送到所有激活的目标进行处理。
    ///
    /// - Note: 此属性是只读的，使用``addDestination(_:)``和``removeDestination(_:)``方法进行修改
    /// - Important: 修改操作是线程安全的，使用内部队列进行同步
    public private(set) static var destinations = Set<BaseDestination>()
    
    /// 用于同步访问destinations的私有队列
    ///
    /// 采用并发队列设计：
    /// - 读取操作：并发执行，提高性能
    /// - 写入操作：使用barrier确保独占访问，保证线程安全
    ///
    /// - Note: 这是内部实现细节，不应直接访问
    private static let queue = DispatchQueue(label: "destination queue", attributes: .concurrent)
    
    /// 延迟初始化管理器（iOS 13.0+支持）
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    private static let lazyInitManager = LazyInitializationManager.shared
    
    /// 框架是否已启动初始化
    private static var hasStartedInitialization = false
    private static let initializationLock = NSLock()

    // MARK: - Destination Management
    
    /// 添加日志输出目标到活跃目标集合
    ///
    /// 将指定的日志目标添加到当前活跃的目标集合中。日志消息将会同时发送到所有
    /// 已添加的目标进行处理。每个目标只能添加一次，重复添加会被忽略。
    ///
    /// ## 使用示例
    /// ```swift
    /// let console = ConsoleDestination()
    /// let success = SwiftyBeaver.addDestination(console)
    /// if success {
    ///     print("控制台目标添加成功")
    /// }
    /// 
    /// // 配置目标属性
    /// console.format = "$DHH:mm:ss$d $L $N.$F:$l - $M"
    /// console.minLevel = .info
    /// ```
    ///
    /// - Parameter destination: 要添加的日志目标实例，必须继承自``BaseDestination``
    /// - Returns: 添加成功返回`true`，目标已存在时返回`false`
    /// - Note: 此操作是线程安全的，使用内部队列进行同步
    /// - Important: 同一个目标实例只能添加一次，基于对象相等性判断
    @discardableResult
    open class func addDestination(_ destination: BaseDestination) -> Bool {
        return queue.sync(flags: DispatchWorkItemFlags.barrier) {
            if destinations.contains(destination) {
                return false
            }
            destinations.insert(destination)
            return true
        }
    }

    /// 从活跃目标集合中移除指定的日志目标
    ///
    /// 移除指定的日志目标后，后续的日志消息将不再发送到该目标。
    /// 如果目标不存在于集合中，操作会被忽略。
    ///
    /// ## 使用示例
    /// ```swift
    /// let console = ConsoleDestination()
    /// SwiftyBeaver.addDestination(console)
    /// 
    /// // 稍后移除
    /// let removed = SwiftyBeaver.removeDestination(console)
    /// if removed {
    ///     print("控制台目标移除成功")
    /// }
    /// ```
    ///
    /// - Parameter destination: 要移除的日志目标实例
    /// - Returns: 移除成功返回`true`，目标不存在时返回`false`
    /// - Note: 此操作是线程安全的，使用内部队列进行同步
    @discardableResult
    open class func removeDestination(_ destination: BaseDestination) -> Bool {
        return queue.sync(flags: DispatchWorkItemFlags.barrier) {
            if destinations.contains(destination) == false {
                return false
            }
            destinations.remove(destination)
            return true
        }
    }

    /// 清空所有活跃的日志目标
    ///
    /// 移除所有已添加的日志目标，清空目标集合。调用此方法后，
    /// 日志消息将不会输出到任何目标，直到重新添加目标。
    ///
    /// ## 使用场景
    /// ```swift
    /// // 重新初始化日志系统
    /// SwiftyBeaver.removeAllDestinations()
    /// 
    /// // 添加新的目标配置
    /// let newConsole = ConsoleDestination()
    /// SwiftyBeaver.addDestination(newConsole)
    /// ```
    ///
    /// - Important: 此操作会立即清空所有目标，确保在需要重新配置时使用
    /// - Note: 此操作是线程安全的，使用内部队列进行同步
    open class func removeAllDestinations() {
        queue.sync(flags: DispatchWorkItemFlags.barrier) {
            destinations.removeAll()
        }
    }

    /// 获取当前活跃的日志目标数量
    ///
    /// 返回当前已添加的日志目标总数，用于监控和调试目的。
    ///
    /// ## 使用示例
    /// ```swift
    /// let count = SwiftyBeaver.countDestinations()
    /// print("当前有 \(count) 个活跃的日志目标")
    /// 
    /// if count == 0 {
    ///     print("警告：没有配置任何日志目标")
    /// }
    /// ```
    ///
    /// - Returns: 当前活跃目标的数量
    /// - Note: 此操作是线程安全的，使用并发队列进行读取
    open class func countDestinations() -> Int {
        return queue.sync { destinations.count }
    }

    /// 获取当前线程名称
    ///
    /// 返回当前执行线程的名称，用于日志消息中的线程标识。
    /// 主线程返回空字符串，其他线程返回队列名称或线程描述。
    ///
    /// ## 使用示例
    /// ```swift
    /// let thread = SwiftyBeaver.threadName()
    /// print("当前线程: \(thread.isEmpty ? "主线程" : thread)")
    /// ```
    ///
    /// - Returns: 线程名称字符串，主线程返回空字符串
    /// - Note: Linux 平台暂不支持线程名称获取，返回空字符串
    open class func threadName() -> String {

        #if os(Linux)
            // on 9/30/2016 not yet implemented in server-side Swift:
            // > import Foundation
            // > Thread.isMainThread
            return ""
        #else
            if Thread.isMainThread {
                return ""
            } else {
                let name = __dispatch_queue_get_label(nil)
                return String(cString: name, encoding: .utf8) ?? Thread.current.description
            }
        #endif
    }

    // MARK: Levels

    /// 记录详细调试信息（最低优先级）
    ///
    /// 用于记录通常不重要的详细信息，适用于深度调试场景。
    /// 这些日志通常只在开发调试时使用，生产环境中可能被过滤。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.verbose("用户浏览商品详情页面")
    /// SwiftyBeaver.verbose("缓存命中率: \(hitRate)%")
    /// SwiftyBeaver.verbose("网络请求参数: \(parameters)")
    /// ```
    ///
    /// - Parameters:
    ///   - message: 要记录的消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Note: 使用`@autoclosure`确保只有在需要时才会计算消息内容，提高性能
    open class func verbose(_ message: @autoclosure () -> Any,
        file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .verbose, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .verbose, message: message, file: file, function: function, line: line, context: context)
        #endif
    }

    /// 记录调试信息（低优先级）
    ///
    /// 用于记录开发过程中有用的调试信息，帮助开发者理解程序执行流程。
    /// 通常在开发和测试阶段使用，生产环境可能会被过滤。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.debug("开始处理用户请求")
    /// SwiftyBeaver.debug("数据库查询结果: \(results.count) 条记录")
    /// SwiftyBeaver.debug("API响应时间: \(duration)ms")
    /// ```
    ///
    /// - Parameters:
    ///   - message: 要记录的调试消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Note: DEBUG级别日志对性能影响较小，适合在开发版本中保留
    open class func debug(_ message: @autoclosure () -> Any,
        file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .debug, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .debug, message: message, file: file, function: function, line: line, context: context)
        #endif
    }

    /// 记录一般信息（正常优先级）
    ///
    /// 用于记录程序正常运行过程中的重要事件和状态变化。
    /// 这些信息对于了解系统运行状况很有价值，通常在生产环境中保留。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.info("应用启动完成")
    /// SwiftyBeaver.info("用户 \(username) 登录成功")
    /// SwiftyBeaver.info("处理了 \(count) 个订单")
    /// ```
    ///
    /// ## 适用场景
    /// - 应用程序生命周期事件
    /// - 用户行为跟踪
    /// - 业务流程关键节点
    /// - 系统状态变化通知
    ///
    /// - Parameters:
    ///   - message: 要记录的信息消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Note: INFO级别是生产环境的推荐日志级别
    open class func info(_ message: @autoclosure () -> Any,
        file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .info, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .info, message: message, file: file, function: function, line: line, context: context)
        #endif
    }

    /// 记录警告信息（高优先级）
    ///
    /// 用于记录可能导致问题但不会立即影响系统运行的情况。
    /// 这些警告需要关注，可能预示着潜在的问题或需要优化的地方。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.warning("数据库连接池使用率超过 80%")
    /// SwiftyBeaver.warning("内存使用率较高: \(memoryUsage)MB")
    /// SwiftyBeaver.warning("网络请求超时，将使用缓存数据")
    /// ```
    ///
    /// ## 适用场景
    /// - 资源使用率警告（内存、CPU、磁盘）
    /// - 性能降级通知
    /// - 不理想的数据状态
    /// - 可恢复的错误情况
    ///
    /// - Parameters:
    ///   - message: 要记录的警告消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Important: WARNING级别的日志应该及时处理，防止问题恶化
    open class func warning(_ message: @autoclosure () -> Any,
        file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .warning, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .warning, message: message, file: file, function: function, line: line, context: context)
        #endif
    }

    /// 记录错误信息（最高优先级）
    ///
    /// 用于记录可能影响系统功能正常运行的错误事件。
    /// 这些错误需要立即关注和处理，可能需要紧急干预。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.error("数据库连接失败: \(error.localizedDescription)")
    /// SwiftyBeaver.error("用户认证失败，无法访问受保护的资源")
    /// SwiftyBeaver.error("网络请求失败 (HTTP \(statusCode))")
    /// ```
    ///
    /// ## 适用场景
    /// - 数据库连接错误
    /// - 网络请求失败
    /// - 文件操作错误
    /// - 业务逻辑异常
    /// - 第三方服务不可用
    ///
    /// - Parameters:
    ///   - message: 要记录的错误消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Important: ERROR级别的日志应该触发监控报警和紧急响应流程
    open class func error(_ message: @autoclosure () -> Any,
        file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .error, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .error, message: message, file: file, function: function, line: line, context: context)
        #endif
    }
    
    /// 记录严重错误信息（最高优先级）
    ///
    /// 用于记录可能导致系统崩溃或严重功能陷碍的关键错误。
    /// 这些错误需要立即采取行动，通常伴随着紧急事件响应。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.critical("系统内存严重不足，应用即将崩溃")
    /// SwiftyBeaver.critical("安全系统被破坏，检测到未授权访问")
    /// SwiftyBeaver.critical("数据库主从切换失败")
    /// ```
    ///
    /// ## 适用场景
    /// - 系统资源极度缺乏
    /// - 安全漏洞被利用
    /// - 核心服务完全不可用
    /// - 数据丢失风险
    ///
    /// - Parameters:
    ///   - message: 要记录的严重错误消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Warning: CRITICAL级别应该保留给最严重的系统错误，过度使用会降低其重要性
    open class func critical(_ message: @autoclosure () -> Any,
                             file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .critical, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .critical, message: message, file: file, function: function, line: line, context: context)
        #endif
    }
    
    /// 记录系统故障信息（最高优先级）
    ///
    /// 用于记录系统故障和不可恢复的错误情况。
    /// 与`critical`类似，但更侧重于硬件故障和系统级别的问题。
    ///
    /// ## 使用示例
    /// ```swift
    /// SwiftyBeaver.fault("硬盘读取错误，数据可能已损坏")
    /// SwiftyBeaver.fault("内存校验失败，检测到硬件故障")
    /// SwiftyBeaver.fault("网络适配器无法初始化")
    /// ```
    ///
    /// ## 适用场景
    /// - 硬件设备故障
    /// - 内存损坏或数据损失
    /// - 系统资源不可用
    /// - 不可恢复的关键故障
    ///
    /// - Parameters:
    ///   - message: 要记录的系统故障消息，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Warning: FAULT级别仅应用于真正的系统故障情况
    open class func fault(_ message: @autoclosure () -> Any,
                          file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        custom(level: .fault, message: message(), file: file, function: function, line: line, context: context)
        #else
        custom(level: .fault, message: message, file: file, function: function, line: line, context: context)
        #endif
    }

    /// 自定义日志记录方法
    ///
    /// 手动指定日志级别和参数的低级别日志方法。
    /// 主要供其他框架和高级用户使用，不建议直接使用。
    ///
    /// ## 使用示例
    /// ```swift
    /// // 不推荐的直接使用
    /// SwiftyBeaver.custom(level: .info, message: "自定义消息")
    /// 
    /// // 推荐使用具体的日志方法
    /// SwiftyBeaver.info("正常信息")
    /// SwiftyBeaver.error("错误信息")
    /// ```
    ///
    /// ## 框架集成示例
    /// ```swift
    /// // 在自定义日志框架中使用
    /// public func logWithLevel(_ level: LogLevel, _ message: String) {
    ///     let swiftyLevel: SwiftyBeaver.Level = convertLevel(level)
    ///     SwiftyBeaver.custom(level: swiftyLevel, message: message)
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - level: 日志级别，使用`SwiftyBeaver.Level`枚举值
    ///   - message: 要记录的消息内容，使用`@autoclosure`实现延迟求值
    ///   - file: 源文件路径，默认为调用位置的文件路径
    ///   - function: 函数名称，默认为调用位置的函数名
    ///   - line: 行号，默认为调用位置的行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Note: 建议使用具体的日志方法（`verbose`、`debug`、`info`等）而非此方法
    /// - Important: 仅限框架开发者和高级用户使用
    open class func custom(level: SwiftyBeaver.Level, message: @autoclosure () -> Any,
                             file: String = #file, function: String = #function, line: Int = #line, context: Any? = nil) {
        #if swift(>=5)
        dispatch_send(level: level, message: message(), thread: threadName(),
                      file: file, function: function, line: line, context: context)
        #else
        dispatch_send(level: level, message: message, thread: threadName(),
                      file: file, function: function, line: line, context: context)
        #endif
    }

    /// internal helper which dispatches send to dedicated queue if minLevel is ok
    class func dispatch_send(level: SwiftyBeaver.Level, message: @autoclosure () -> Any,
        thread: String, file: String, function: String, line: Int, context: Any?) {
        
        // 触发延迟初始化（仅在首次日志记录时执行）
        triggerLazyInitializationIfNeeded()
        
        var resolvedMessage: String?
        let destinations = queue.sync { self.destinations }
        for dest in destinations {

            guard let queue = dest.queue else {
                continue
            }

            resolvedMessage = resolvedMessage == nil && dest.hasMessageFilters() ? "\(message())" : resolvedMessage
            if dest.shouldLevelBeLogged(level, path: file, function: function, message: resolvedMessage) {
                // try to convert msg object to String and put it on queue
                let msgStr = resolvedMessage == nil ? "\(message())" : resolvedMessage!
                let f = stripParams(function: function)

                if dest.asynchronously {
                    queue.async {
                        _ = dest.send(level, msg: msgStr, thread: thread, file: file, function: f, line: line, context: context)
                    }
                } else {
                    queue.sync {
                        _ = dest.send(level, msg: msgStr, thread: thread, file: file, function: f, line: line, context: context)
                    }
                }
            }
        }
    }
    
    /// 触发延迟初始化（仅在iOS 13.0+支持）
    private class func triggerLazyInitializationIfNeeded() {
        if #available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *) {
            initializationLock.lock()
            defer { initializationLock.unlock() }
            
            guard !hasStartedInitialization else { return }
            hasStartedInitialization = true
            
            // 异步启动初始化，避免阻塞当前日志调用
            Task.detached(priority: .userInitiated) {
                do {
                    try await lazyInitManager.initializeFramework(upTo: .fast)
                } catch {
                    print("SwiftyBeaver: 延迟初始化失败 - \(error)")
                }
            }
        }
    }

    /// flush all destinations to make sure all logging messages have been written out
    /// returns after all messages flushed or timeout seconds
    /// returns: true if all messages flushed, false if timeout or error occurred
    public class func flush(secondTimeout: Int64) -> Bool {
        let grp = DispatchGroup()
        let destinations = queue.sync { self.destinations }
        for dest in destinations {
            guard let queue = dest.queue else {
                continue
            }
            grp.enter()
            if dest.asynchronously {
                queue.async {
                    dest.flush()
                    grp.leave()
                }
            } else {
                queue.sync {
                    dest.flush()
                    grp.leave()
                }
            }
        }
        return grp.wait(timeout: .now() + .seconds(Int(secondTimeout))) == .success
    }

    /// removes the parameters from a function because it looks weird with a single param
    class func stripParams(function: String) -> String {
        var f = function
        if let indexOfBrace = f.find("(") {
            #if swift(>=4.0)
            f = String(f[..<indexOfBrace])
            #else
            f = f.substring(to: indexOfBrace)
            #endif
        }
        f += "()"
        return f
    }
    
    // MARK: - Startup Performance API
    
    /// 获取启动性能指标（iOS 13.0+）
    /// - Returns: 启动性能指标，旧版本系统返回nil
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    public class func getStartupMetrics() -> LazyInitializationManager.StartupMetrics {
        return lazyInitManager.getStartupMetrics()
    }
    
    /// 强制完成所有初始化（用于测试，iOS 13.0+）
    /// - Parameter timeout: 超时时间（秒）
    /// - Throws: 超时或初始化失败
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    public class func forceCompleteInitialization(timeout: TimeInterval = 10.0) async throws {
        try await lazyInitManager.forceCompleteInitialization(timeout: timeout)
    }
    
    /// 检查是否达到性能目标
    ///
    /// 检验框架初始化是否符合性能基准：初始化时间<50ms，
    /// 对App启动影响<10ms。帮助开发者验证性能优化效果。
    ///
    /// ## 使用示例
    /// ```swift
    /// if #available(iOS 13.0, *) {
    ///     let meetsTarget = SwiftyBeaver.meetsPerformanceTarget()
    ///     if !meetsTarget {
    ///         print("警告: SwiftyBeaver 初始化性能未达标")
    ///         
    ///         let metrics = SwiftyBeaver.getStartupMetrics()
    ///         print("当前初始化耗时: \(metrics.totalInitTime)ms")
    ///     }
    /// }
    /// ```
    ///
    /// ## 性能目标详情
    /// - **初始化时间**: <50ms（包括所有设置和资源初始化）
    /// - **App启动影响**: <10ms（在主线程上的阻塞时间）
    /// - **内存开销**: <1MB（初始化内存使用）
    ///
    /// - Returns: 满足所有性能目标返回`true`，否则返回`false`
    /// - Note: 仅在支持现代并发的系统上可用
    /// - Important: 该方法应该在初始化后调用才能获得准确结果
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    public class func meetsPerformanceTarget() -> Bool {
        return lazyInitManager.getStartupMetrics().meetsPerformanceTarget
    }
}

// MARK: Sendable

@available(iOS 8.0, macOS 10.10, tvOS 9.0, watchOS 2.0, *)
extension SwiftyBeaver.Level: Sendable {}

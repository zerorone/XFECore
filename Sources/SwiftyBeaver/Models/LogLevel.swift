//
//  LogLevel.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import os.log

/// 日志级别枚举，定义日志消息的重要程度和优先级
///
/// `LogLevel`是SwiftyBeaver框架的核心枚举，定义了七个不同的日志级别，
/// 从最低优先级的`verbose`到最高优先级的`fault`。每个级别都有特定的使用场景，
/// 并提供丰富的显示属性和过滤功能。
///
/// ## 设计原则
/// - **开闭原则**: 可扩展新级别，不修改现有级别定义
/// - **系统兼容**: 完全兼容`os.log`系统日志级别映射
/// - **类型安全**: 强类型枚举，编译时检查，避免无效级别
/// - **性能优化**: 原始值递增设计，支持高效的级别比较和过滤
///
/// ## 级别层次结构
/// ```
/// verbose (0) ← 最低优先级，开发调试专用
///    ↓
/// debug (1)   ← 调试信息，开发环境使用
///    ↓
/// info (2)    ← 一般信息，生产环境起始级别
///    ↓
/// warning (3) ← 警告信息，需要注意的问题
///    ↓
/// error (4)   ← 错误信息，程序异常但可继续
///    ↓
/// critical (5) ← 严重错误，影响核心功能
///    ↓
/// fault (6)   ← 系统故障，最高优先级
/// ```
///
/// ## 基本使用
/// ```swift
/// // 设置日志级别过滤
/// let console = ConsoleDestination()
/// console.minLevel = .info  // 只显示info及以上级别
///
/// // 级别比较
/// let currentLevel = LogLevel.debug
/// if currentLevel >= .info {
///     print("显示此消息")
/// }
///
/// // 字符串转换
/// let level = LogLevel.from(string: "WARNING") // Optional(.warning)
/// print(level?.name) // "WARNING"
/// ```
///
/// ## 环境配置建议
/// ```swift
/// // 开发环境配置
/// #if DEBUG
/// let minLevel: LogLevel = .verbose  // 显示所有调试信息
/// #else
/// let minLevel: LogLevel = .warning  // 生产环境只显示警告和错误
/// #endif
///
/// // 动态调整级别
/// func configureLogging(for environment: Environment) {
///     let level: LogLevel = switch environment {
///         case .development: .debug
///         case .testing: .info
///         case .staging: .warning
///         case .production: .error
///     }
///     SwiftyBeaver.destinations.forEach { $0.minLevel = level }
/// }
/// ```
///
/// ## 高级过滤示例
/// ```swift
/// // 获取特定范围的级别
/// let debugLevels = LogLevel.verbose.andAbove().filter { $0.isDebug }
/// // [.verbose, .debug]
///
/// let errorLevels = LogLevel.error.andAbove()
/// // [.error, .critical, .fault]
///
/// // 使用预定义级别集合
/// let isProductionLevel = LogLevel.productionLevels.contains(.info) // true
/// let isDebugLevel = LogLevel.debugLevels.contains(.error) // false
/// ```
///
/// ## 颜色和符号支持
/// ```swift
/// // 控制台彩色输出
/// let level = LogLevel.error
/// print("\(level.colorCode)\(level.symbol) \(level.name)\(LogLevel.resetColor)")
/// // 输出: 红色的 "❌ ERROR" 文本
///
/// // 简洁显示
/// print("[\(level.shortName)] 日志消息") // [E] 日志消息
/// ```
///
/// ## 与os.log集成
/// LogLevel枚举与Apple的统一日志系统完全兼容：
/// ```swift
/// import os.log
///
/// let logger = Logger(subsystem: "com.app", category: "network")
/// let level = LogLevel.warning
/// 
/// // 自动映射到对应的os.log级别
/// level.logToOSLog(logger, message: "网络连接超时")
/// ```
///
/// ## 性能考虑
/// - 级别比较是O(1)操作，基于整数rawValue
/// - `shouldLog`方法避免不必要的消息构建
/// - 静态属性提供预计算的级别集合，避免重复创建
///
/// - Note: 所有级别都是`Sendable`的，可以安全地在并发环境中使用
/// - Important: 修改级别设置会立即影响所有使用该级别的日志目标
/// - SeeAlso: ``SwiftyBeaver/Level``, ``LoggerProtocol``, ``BaseDestination/minLevel``
public enum LogLevel: Int, CaseIterable, Sendable, Codable, Comparable {
    
    /// 详细调试信息，用于最细粒度的调试输出
    ///
    /// **适用场景:**
    /// - 深度调试复杂算法的执行步骤
    /// - 详细的网络请求响应数据
    /// - 数据结构内部状态变化跟踪
    /// - 第三方库集成调试信息
    ///
    /// **性能影响:** 最高，仅在开发调试时启用
    ///
    /// **符号:** 💬 **颜色:** 白色 **简写:** V
    case verbose = 0
    
    /// 调试信息，用于开发过程中的一般调试输出
    ///
    /// **适用场景:**
    /// - 函数调用链跟踪
    /// - 变量值的中间状态检查
    /// - 业务逻辑执行路径验证
    /// - 性能计时点标记
    ///
    /// **性能影响:** 高，通常在开发和测试环境启用
    ///
    /// **符号:** 🐛 **颜色:** 青色 **简写:** D
    case debug = 1
    
    /// 一般信息，用于记录应用程序的正常运行状态
    ///
    /// **适用场景:**
    /// - 应用启动和关闭事件
    /// - 重要业务操作完成通知
    /// - 系统配置变更记录
    /// - 用户操作审计日志
    ///
    /// **性能影响:** 中，生产环境推荐的最低级别
    ///
    /// **符号:** ℹ️ **颜色:** 绿色 **简写:** I
    case info = 2
    
    /// 警告信息，表示潜在问题或需要注意的情况
    ///
    /// **适用场景:**
    /// - API调用超时但已重试成功
    /// - 配置文件缺少可选参数
    /// - 资源使用率接近阈值
    /// - 过时功能使用提醒
    ///
    /// **性能影响:** 低，建议在生产环境保持启用
    ///
    /// **符号:** ⚠️ **颜色:** 黄色 **简写:** W
    case warning = 3
    
    /// 错误信息，表示发生异常但应用程序可以继续运行
    ///
    /// **适用场景:**
    /// - 网络请求失败
    /// - 文件读写权限问题
    /// - 数据格式验证失败
    /// - 第三方服务不可用
    ///
    /// **性能影响:** 低，生产环境必须启用
    ///
    /// **符号:** ❌ **颜色:** 红色 **简写:** E
    case error = 4
    
    /// 严重错误，表示影响核心功能的重大问题
    ///
    /// **适用场景:**
    /// - 数据库连接完全失败
    /// - 核心服务不可用
    /// - 安全认证失败
    /// - 内存不足导致功能异常
    ///
    /// **性能影响:** 极低，始终应该启用
    ///
    /// **符号:** 🔥 **颜色:** 紫色 **简写:** C
    case critical = 5
    
    /// 系统故障，表示最高优先级的致命错误
    ///
    /// **适用场景:**
    /// - 应用程序即将崩溃
    /// - 数据完整性受到威胁
    /// - 系统资源耗尽
    /// - 无法恢复的致命错误
    ///
    /// **性能影响:** 无，必须始终启用记录
    ///
    /// **符号:** 💀 **颜色:** 红色背景 **简写:** F
    case fault = 6
    
    // MARK: - Display Properties
    
    /// 级别的标准显示名称，全大写格式
    ///
    /// 返回该级别的标准英文名称，适用于日志输出、配置文件和API接口。
    /// 所有名称都采用大写格式，确保一致性和可读性。
    ///
    /// ## 返回值映射
    /// - `.verbose` → `"VERBOSE"`
    /// - `.debug` → `"DEBUG"`
    /// - `.info` → `"INFO"`
    /// - `.warning` → `"WARNING"`
    /// - `.error` → `"ERROR"`
    /// - `.critical` → `"CRITICAL"`
    /// - `.fault` → `"FAULT"`
    ///
    /// ## 使用示例
    /// ```swift
    /// let level = LogLevel.warning
    /// print("当前级别: \(level.name)")  // "当前级别: WARNING"
    ///
    /// // 用于日志格式化
    /// let message = "\(level.name): 操作完成"  // "WARNING: 操作完成"
    /// ```
    ///
    /// - Returns: 级别的标准显示名称
    /// - Note: 这个名称与`description`属性返回相同的值
    /// - SeeAlso: ``shortName``, ``symbol``
    public var name: String {
        switch self {
        case .verbose:
            return "VERBOSE"
        case .debug:
            return "DEBUG"
        case .info:
            return "INFO"
        case .warning:
            return "WARNING"
        case .error:
            return "ERROR"
        case .critical:
            return "CRITICAL"
        case .fault:
            return "FAULT"
        }
    }
    
    /// 级别的可视化符号，用于增强日志输出的可读性
    ///
    /// 每个日志级别都有对应的表情符号，在控制台输出中提供直观的视觉识别。
    /// 这些符号在Xcode控制台和支持Unicode的终端中都能正确显示。
    ///
    /// ## 符号映射
    /// - `.verbose` → `💬` (对话气泡，表示详细交流)
    /// - `.debug` → `🐛` (虫子，表示调试除错)  
    /// - `.info` → `ℹ️` (信息符号，表示一般信息)
    /// - `.warning` → `⚠️` (警告标志，表示注意事项)
    /// - `.error` → `❌` (错误标记，表示操作失败)
    /// - `.critical` → `🔥` (火焰，表示紧急情况)
    /// - `.fault` → `💀` (骷髅，表示致命错误)
    ///
    /// ## 使用示例
    /// ```swift
    /// let level = LogLevel.error
    /// print("\(level.symbol) 发生错误: \(errorMessage)")
    /// // 输出: ❌ 发生错误: 网络连接失败
    ///
    /// // 与颜色码结合使用
    /// print("\(level.colorCode)\(level.symbol) \(level.name)\(LogLevel.resetColor)")
    /// // 输出: 红色的 "❌ ERROR"
    /// ```
    ///
    /// - Returns: 表示该级别的Unicode表情符号
    /// - Note: 符号设计遵循直觉性原则，便于快速识别日志重要程度
    /// - SeeAlso: ``name``, ``colorCode``, ``shortName``
    public var symbol: String {
        switch self {
        case .verbose:
            return "💬"
        case .debug:
            return "🐛"
        case .info:
            return "ℹ️"
        case .warning:
            return "⚠️"
        case .error:
            return "❌"
        case .critical:
            return "🔥"
        case .fault:
            return "💀"
        }
    }
    
    /// 级别的单字符简短标识，用于紧凑格式的日志输出
    ///
    /// 提供每个日志级别的单字符缩写，适用于空间受限的显示场景，
    /// 如移动设备界面、紧凑的日志格式或表格显示。
    ///
    /// ## 简写映射
    /// - `.verbose` → `V` (Verbose)
    /// - `.debug` → `D` (Debug)
    /// - `.info` → `I` (Info)  
    /// - `.warning` → `W` (Warning)
    /// - `.error` → `E` (Error)
    /// - `.critical` → `C` (Critical)
    /// - `.fault` → `F` (Fault)
    ///
    /// ## 使用示例
    /// ```swift
    /// let level = LogLevel.warning
    /// print("[\(level.shortName)] \(message)")  // [W] 内存使用率过高
    ///
    /// // 表格格式日志
    /// let logEntry = "\(timestamp) [\(level.shortName)] \(function): \(message)"
    /// // 2024-03-15 14:30:25 [W] validateInput: 参数格式异常
    ///
    /// // 状态指示器
    /// let statusIndicator = level.shortName  // 在UI中显示单字符状态
    /// ```
    ///
    /// ## 设计考虑
    /// 选择这些字符是基于以下原则：
    /// - 唯一性：每个级别都有独特的首字符
    /// - 直观性：字符与级别名称直接对应
    /// - 可读性：在不同字体下都清晰可辨
    ///
    /// - Returns: 表示该级别的单字符标识
    /// - Note: 所有简写都使用大写字母，确保视觉一致性
    /// - SeeAlso: ``name``, ``symbol``
    public var shortName: String {
        switch self {
        case .verbose:
            return "V"
        case .debug:
            return "D"
        case .info:
            return "I"
        case .warning:
            return "W"
        case .error:
            return "E"
        case .critical:
            return "C"
        case .fault:
            return "F"
        }
    }
    
    // MARK: - Color Support
    
    /// 级别对应的ANSI颜色转义序列，用于终端彩色输出
    ///
    /// 为每个日志级别提供专用的颜色编码，在支持ANSI转义序列的终端中
    /// 实现彩色日志输出。颜色选择基于直觉性和可读性原则。
    ///
    /// ## 颜色映射
    /// - `.verbose` → 白色 `\u{001B}[37m` (低调，不干扰其他信息)
    /// - `.debug` → 青色 `\u{001B}[36m` (醒目但不刺眼，适合调试)
    /// - `.info` → 绿色 `\u{001B}[32m` (正面，表示正常状态)
    /// - `.warning` → 黄色 `\u{001B}[33m` (注意，需要留意)
    /// - `.error` → 红色 `\u{001B}[31m` (危险，表示错误)
    /// - `.critical` → 紫色 `\u{001B}[35m` (严重，区别于一般错误)
    /// - `.fault` → 红色背景 `\u{001B}[41m` (最高警报，背景高亮)
    ///
    /// ## 使用示例
    /// ```swift
    /// let level = LogLevel.error
    /// let coloredMessage = "\(level.colorCode)\(message)\(LogLevel.resetColor)"
    /// print(coloredMessage)  // 打印红色文本
    ///
    /// // 完整的彩色日志格式
    /// func printColoredLog(_ level: LogLevel, _ message: String) {
    ///     print("\(level.colorCode)[\(level.name)]\(LogLevel.resetColor) \(message)")
    /// }
    /// ```
    ///
    /// ## 兼容性考虑
    /// - **支持环境**: Unix/Linux终端, macOS Terminal, VS Code集成终端
    /// - **不支持环境**: Windows命令提示符(需要启用ANSI支持)
    /// - **自动检测**: 可通过环境变量`TERM`检测终端类型
    ///
    /// ## 最佳实践
    /// ```swift
    /// // 检测颜色支持
    /// let supportsColor = ProcessInfo.processInfo.environment["TERM"] != nil
    /// let colorPrefix = supportsColor ? level.colorCode : ""
    /// let colorSuffix = supportsColor ? LogLevel.resetColor : ""
    /// print("\(colorPrefix)\(message)\(colorSuffix)")
    /// ```
    ///
    /// - Returns: ANSI颜色转义序列字符串
    /// - Important: 使用颜色码后必须调用``resetColor``重置，避免影响后续输出
    /// - SeeAlso: ``resetColor``, ``symbol``
    public var colorCode: String {
        switch self {
        case .verbose:
            return "\u{001B}[37m"     // 白色
        case .debug:
            return "\u{001B}[36m"     // 青色
        case .info:
            return "\u{001B}[32m"     // 绿色
        case .warning:
            return "\u{001B}[33m"     // 黄色
        case .error:
            return "\u{001B}[31m"     // 红色
        case .critical:
            return "\u{001B}[35m"     // 紫色
        case .fault:
            return "\u{001B}[41m"     // 红色背景
        }
    }
    
    /// ANSI颜色重置序列，用于恢复终端默认颜色
    ///
    /// 这个静态常量包含标准的ANSI重置序列`\u{001B}[0m`，用于清除所有
    /// 之前应用的颜色、样式和格式设置，将终端输出恢复到默认状态。
    ///
    /// ## 重要性
    /// 在使用任何``colorCode``后，必须使用此重置序列来避免颜色"污染"
    /// 后续的输出内容。不正确的重置可能导致整个终端会话的输出都
    /// 保持在错误的颜色状态。
    ///
    /// ## 使用示例
    /// ```swift
    /// let level = LogLevel.error
    /// 
    /// // 错误用法 - 不重置颜色
    /// print("\(level.colorCode)错误消息")  // 后续所有输出都是红色!
    /// 
    /// // 正确用法 - 及时重置
    /// print("\(level.colorCode)错误消息\(LogLevel.resetColor)")
    /// print("这行是正常颜色")  // ✓ 正常显示
    /// 
    /// // 封装成函数的最佳实践
    /// func colorPrint(_ message: String, level: LogLevel) {
    ///     print("\(level.colorCode)\(message)\(LogLevel.resetColor)")
    /// }
    /// ```
    ///
    /// ## 技术细节
    /// - **序列值**: `\u{001B}[0m` (ESC[0m)
    /// - **功能**: 重置所有SGR(Select Graphic Rendition)参数
    /// - **影响**: 清除颜色、粗体、斜体、下划线等所有文本修饰
    ///
    /// - Note: 这是所有支持ANSI转义序列的终端的标准重置码
    /// - Important: 每次使用颜色码后都应该使用此常量重置
    /// - SeeAlso: ``colorCode``
    public static let resetColor = "\u{001B}[0m"
    
    // MARK: - os.log Integration
    // OSLog相关功能已移至 LogLevel+OSLog.swift 扩展中
    
    // MARK: - Priority Assessment
    
    /// 检查是否为调试级别，包括verbose和debug级别
    ///
    /// 调试级别通常用于开发和测试阶段，包含详细的程序执行信息。
    /// 这些级别在生产环境中通常被过滤掉以减少日志噪音并提升性能。
    ///
    /// ## 包含的级别
    /// - `.verbose` - 最详细的调试信息
    /// - `.debug` - 一般调试信息
    ///
    /// ## 使用场景
    /// ```swift
    /// let level = LogLevel.debug
    /// 
    /// if level.isDebug {
    ///     // 执行昂贵的调试信息收集
    ///     let debugInfo = collectDetailedSystemState()
    ///     log(level, "系统状态: \(debugInfo)")
    /// }
    /// 
    /// // 环境配置示例
    /// #if DEBUG
    /// destinations.forEach { destination in
    ///     destination.minLevel = .verbose  // 开发环境显示所有调试
    /// }
    /// #else
    /// destinations.forEach { destination in
    ///     // 生产环境过滤调试级别
    ///     if !destination.allowsDebugLevels {
    ///         destination.minLevel = .info
    ///     }
    /// }
    /// #endif
    /// ```
    ///
    /// ## 性能优化
    /// 使用此属性来避免在非调试级别时进行昂贵的操作：
    /// ```swift
    /// func logComplexDebugInfo(_ level: LogLevel) {
    ///     guard level.isDebug else { return }  // 快速退出
    ///     
    ///     let expensiveData = performComplexAnalysis()
    ///     SwiftyBeaver.log(level, message: "分析结果: \(expensiveData)")
    /// }
    /// ```
    ///
    /// - Returns: 如果级别为verbose或debug返回`true`，否则返回`false`
    /// - Note: 此属性可用于条件编译和性能优化
    /// - SeeAlso: ``isError``, ``isCritical``, ``debugLevels``
    public var isDebug: Bool {
        switch self {
        case .verbose, .debug:
            return true
        default:
            return false
        }
    }
    
    /// 检查是否为信息级别
    ///
    /// 信息级别表示应用程序的正常运行状态，是生产环境推荐的最低日志级别。
    ///
    /// - Returns: 如果级别为info返回`true`，否则返回`false`
    /// - SeeAlso: ``isDebug``, ``isWarning``
    public var isInfo: Bool {
        return self == .info
    }
    
    /// 检查是否为警告级别
    ///
    /// 警告级别表示需要注意但不影响程序正常运行的情况。
    ///
    /// - Returns: 如果级别为warning返回`true`，否则返回`false`
    /// - SeeAlso: ``isInfo``, ``isError``
    public var isWarning: Bool {
        return self == .warning
    }
    
    /// 检查是否为错误级别，包括所有表示异常或故障的级别
    ///
    /// 错误级别包括一般错误、严重错误和系统故障，表示程序运行中的异常情况。
    ///
    /// ## 包含的级别
    /// - `.error` - 一般错误，程序可继续运行
    /// - `.critical` - 严重错误，影响核心功能
    /// - `.fault` - 系统故障，最严重的错误
    ///
    /// - Returns: 如果级别为error、critical或fault返回`true`，否则返回`false`
    /// - SeeAlso: ``isCritical``, ``errorLevels``
    public var isError: Bool {
        switch self {
        case .error, .critical, .fault:
            return true
        default:
            return false
        }
    }
    
    /// 检查是否为关键级别，包括最严重的错误情况
    ///
    /// 关键级别表示可能导致系统不稳定或数据丢失的严重问题，
    /// 需要立即关注和处理。
    ///
    /// ## 包含的级别
    /// - `.critical` - 严重错误，影响核心功能
    /// - `.fault` - 系统故障，致命错误
    ///
    /// - Returns: 如果级别为critical或fault返回`true`，否则返回`false`
    /// - SeeAlso: ``isError``, ``errorLevels``
    public var isCritical: Bool {
        switch self {
        case .critical, .fault:
            return true
        default:
            return false
        }
    }
    
    // MARK: - Level Filtering
    
    /// 检查当前级别是否满足指定的最小日志级别要求
    ///
    /// 这是日志过滤系统的核心方法，通过比较当前级别与最小级别来决定
    /// 是否应该处理日志消息。只有当前级别等于或高于最小级别时才会记录。
    ///
    /// ## 过滤逻辑
    /// 基于级别的rawValue进行比较：
    /// ```
    /// verbose(0) < debug(1) < info(2) < warning(3) < error(4) < critical(5) < fault(6)
    /// ```
    ///
    /// ## 使用示例
    /// ```swift
    /// let currentLevel = LogLevel.warning
    /// let minLevel = LogLevel.info
    /// 
    /// if currentLevel.shouldLog(minLevel: minLevel) {
    ///     // warning(3) >= info(2) → true，会记录
    ///     print("记录此警告消息")
    /// }
    /// 
    /// // 批量检查示例
    /// let levels: [LogLevel] = [.verbose, .debug, .info, .warning, .error]
    /// let minLevel = LogLevel.info
    /// 
    /// let validLevels = levels.filter { $0.shouldLog(minLevel: minLevel) }
    /// // 结果: [.info, .warning, .error]
    /// ```
    ///
    /// ## 性能优化应用
    /// ```swift
    /// func expensiveLogging(_ level: LogLevel, minLevel: LogLevel) {
    ///     guard level.shouldLog(minLevel: minLevel) else {
    ///         return  // 快速退出，避免昂贵操作
    ///     }
    ///     
    ///     let expensiveData = performComplexCalculation()
    ///     log(level, "计算结果: \(expensiveData)")
    /// }
    /// ```
    ///
    /// - Parameter minLevel: 最小日志级别阈值
    /// - Returns: 如果当前级别应该被记录返回`true`，否则返回`false`
    /// - Note: 此方法是O(1)操作，基于整数比较
    /// - SeeAlso: ``LoggerProtocol/shouldLog(level:)``, ``BaseDestination/minLevel``
    public func shouldLog(minLevel: LogLevel) -> Bool {
        return self >= minLevel
    }
    
    /// 获取所有等于或高于当前级别的级别
    /// - Returns: 级别数组
    public func andAbove() -> [LogLevel] {
        return LogLevel.allCases.filter { $0 >= self }
    }
    
    /// 获取所有等于或低于当前级别的级别
    /// - Returns: 级别数组
    public func andBelow() -> [LogLevel] {
        return LogLevel.allCases.filter { $0 <= self }
    }
    
    // MARK: - String Conversion
    
    /// 从字符串创建日志级别
    /// - Parameter string: 级别字符串（不区分大小写）
    /// - Returns: 对应的日志级别，无法识别时返回nil
    public static func from(string: String) -> LogLevel? {
        let normalizedString = string.uppercased()
        
        switch normalizedString {
        case "VERBOSE", "V":
            return .verbose
        case "DEBUG", "D":
            return .debug
        case "INFO", "I", "INFORMATION":
            return .info
        case "WARNING", "W", "WARN":
            return .warning
        case "ERROR", "E", "ERR":
            return .error
        case "CRITICAL", "C", "CRIT":
            return .critical
        case "FAULT", "F", "FATAL":
            return .fault
        default:
            return nil
        }
    }
    
    // MARK: - Comparable Implementation
    
    public static func < (lhs: LogLevel, rhs: LogLevel) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

// MARK: - CustomStringConvertible

extension LogLevel: CustomStringConvertible {
    
    public var description: String {
        return name
    }
}

// MARK: - CustomDebugStringConvertible

extension LogLevel: CustomDebugStringConvertible {
    
    public var debugDescription: String {
        return "LogLevel.\(name.lowercased())(\(rawValue))"
    }
}

// MARK: - Hashable

extension LogLevel: Hashable {
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(rawValue)
    }
}

// MARK: - Static Convenience Properties

public extension LogLevel {
    
    /// 所有调试级别（verbose, debug）
    static let debugLevels: Set<LogLevel> = [.verbose, .debug]
    
    /// 所有信息级别（info, warning）
    static let infoLevels: Set<LogLevel> = [.info, .warning]
    
    /// 所有错误级别（error, critical, fault）
    static let errorLevels: Set<LogLevel> = [.error, .critical, .fault]
    
    /// 生产环境推荐级别（info及以上）
    static let productionLevels: Set<LogLevel> = [.info, .warning, .error, .critical, .fault]
    
    /// 开发环境推荐级别（debug及以上）
    static let developmentLevels: Set<LogLevel> = [.debug, .info, .warning, .error, .critical, .fault]
}
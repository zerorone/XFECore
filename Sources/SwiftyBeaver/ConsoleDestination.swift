//
//  ConsoleDestination.swift
//  SwiftyBeaver
//
//  Created by Sebastian Kreutzberger on 05.12.15.
//  Copyright © 2015 Sebastian Kreutzberger
//  Some rights reserved: http://opensource.org/licenses/MIT
//

import Foundation
#if canImport(OSLog)
import OSLog
#endif

/// 控制台日志输出目标
///
/// 将日志消息输出到Xcode控制台、终端或系统日志的目标类。
/// 支持多种输出方式和丰富的颜色配置，是开发调试的首选日志目标。
///
/// ## 主要特性
/// - **多种输出方式**: 支持`print`、`NSLog`和`os.Logger`
/// - **颜色支持**: Xcode表情符号或终端ANSI颜色
/// - **高性能**: 异步处理，不影响主线程性能
/// - **跨平台**: 支持iOS、macOS、Linux等平台
///
/// ## 快速使用
/// ```swift
/// let console = ConsoleDestination()
/// SwiftyBeaver.addDestination(console)
/// 
/// SwiftyBeaver.info("Hello, SwiftyBeaver!")
/// // 输出: 🟦 14:32:15.123 INFO ViewController.viewDidLoad:25 - Hello, SwiftyBeaver!
/// ```
///
/// ## 高级配置
/// ```swift
/// let console = ConsoleDestination()
/// 
/// // 使用系统Logger（推荐用于生产环境）
/// console.logPrintWay = .logger(subsystem: "com.myapp", category: "network")
/// 
/// // 使用终端颜色（适用于命令行工具）
/// console.useTerminalColors = true
/// 
/// // 自定义格式
/// console.format = "[$L] $M"
/// console.minLevel = .info
/// 
/// SwiftyBeaver.addDestination(console)
/// ```
///
/// ## 输出方式对比
/// | 方式 | 性能 | 系统集成 | 过滤支持 | 推荐场景 |
/// |------|------|----------|----------|---------|
/// | `.print` | 高 | 无 | 无 | 开发调试 |
/// | `.nslog` | 中 | 好 | 基础 | 兼容性要求高 |
/// | `.logger` | 高 | 优秀 | 丰富 | 生产环境 |
///
/// - Note: 默认使用表情符号颜色，在Xcode中有更好的视觉效果
/// - Important: 在生产环境建议使用`.logger`方式以获得最佳的系统集成
open class ConsoleDestination: BaseDestination {
    /// 控制台输出方式枚举
    ///
    /// 定义日志消息输出到控制台的不同方式，每种方式有不同的特性和适用场景。
    ///
    /// ## 各方式特点
    /// - `.print`: 最快的输出方式，直接使用`print()`函数
    /// - `.nslog`: 使用`NSLog`，包含时间戳和进程信息
    /// - `.logger`: 使用现代的`os.Logger` API，支持系统日志级别映射
    ///
    /// ## 使用示例
    /// ```swift
    /// let console = ConsoleDestination()
    /// 
    /// // 开发环境：快速输出
    /// console.logPrintWay = .print
    /// 
    /// // 需要系统集成
    /// console.logPrintWay = .logger(subsystem: "com.example.myapp", category: "ui")
    /// ```
    public enum LogPrintWay {
        /// 使用系统Logger API输出，支持子系统和类别分类
        /// - Parameters:
        ///   - subsystem: 应用或库的子系统标识符
        ///   - category: 日志消息的类别标识符
        case logger(subsystem: String, category: String)
        /// 使用NSLog函数输出，包含时间戳和进程信息
        case nslog
        /// 使用print函数输出，最简单快速的方式
        case print
    }
    
    /// 控制台日志输出方式
    ///
    /// 设置日志消息输出到控制台的具体方式。不同方式适用于不同的开发和部署场景。
    ///
    /// ## 方式选择指南
    /// ```swift
    /// // 开发调试：使用print（默认）
    /// console.logPrintWay = .print
    /// 
    /// // 生产环境：使用系统Logger
    /// console.logPrintWay = .logger(subsystem: "com.company.app", 
    ///                               category: "network")
    /// 
    /// // 需要兼容性：使用NSLog
    /// console.logPrintWay = .nslog
    /// ```
    ///
    /// ## 性能考虑
    /// - `.print`: 最快，但无系统集成
    /// - `.logger`: 性能好，有完整的系统支持
    /// - `.nslog`: 较慢，但兼容性最佳
    ///
    /// - Note: 默认为`.print`模式，适合快速开发调试
    /// - Important: 生产环境推荐使用`.logger`以获得系统日志的完整功能
    public var logPrintWay: LogPrintWay = .print
    /// 是否使用NSLog输出
    ///
    /// 设置为`true`时自动将`logPrintWay`切换到`.nslog`模式。
    /// 这是一个便捷属性，等同于设置`logPrintWay = .nslog`。
    ///
    /// ## NSLog的特点
    /// - 包含完整的时间戳信息
    /// - 显示进程名称和PID
    /// - 集成到系统控制台应用
    /// - 性能相对较慢
    ///
    /// ## 使用场景
    /// ```swift
    /// let console = ConsoleDestination()
    /// console.useNSLog = true  // 等同于 logPrintWay = .nslog
    /// ```
    ///
    /// - Note: 设置此属性会自动更新`logPrintWay`属性
    /// - Deprecated: 推荐直接设置`logPrintWay`属性以获得更明确的控制
    public var useNSLog = false {
        didSet {
            if useNSLog {
                logPrintWay = .nslog
            }
        }
    }
    /// 是否使用终端兼容的ANSI颜色
    ///
    /// 控制颜色输出格式：`false`使用Xcode兼容的表情符号，`true`使用ANSI颜色码。
    /// 根据运行环境选择合适的颜色模式以获得最佳的视觉效果。
    ///
    /// ## 颜色模式对比
    /// **Xcode模式** (`false`, 默认):
    /// - 🟦 INFO、🟩 DEBUG、🟨 WARNING、🟥 ERROR
    /// - 在Xcode控制台中有更好的视觉效果
    /// - 支持深色/浅色主题自动适应
    ///
    /// **终端模式** (`true`):
    /// - 使用ANSI颜色转义序列
    /// - 适用于终端、SSH、CI/CD环境
    /// - 颜色更加丰富和细腻
    ///
    /// ## 使用示例
    /// ```swift
    /// let console = ConsoleDestination()
    /// 
    /// // 在Xcode中开发
    /// console.useTerminalColors = false  // 默认，使用表情符号
    /// 
    /// // 在终端或服务器上运行
    /// console.useTerminalColors = true   // 使用ANSI颜色
    /// ```
    ///
    /// ## 自动检测示例
    /// ```swift
    /// let console = ConsoleDestination()
    /// // 根据环境自动选择
    /// console.useTerminalColors = ProcessInfo.processInfo.environment["TERM"] != nil
    /// ```
    ///
    /// - Note: 更改此属性会立即重新配置所有级别的颜色
    /// - Important: 在CI/CD或服务器环境中应设置为`true`以正确显示颜色
    public var useTerminalColors: Bool = false {
        didSet {
            if useTerminalColors {
                // use Terminal colors
                reset = "\u{001b}[0m"
                escape = "\u{001b}[38;5;"
                levelColor.verbose = "251m"     // silver
                levelColor.debug = "35m"        // green
                levelColor.info = "38m"         // blue
                levelColor.warning = "178m"     // yellow
                levelColor.error = "197m"       // red
                levelColor.critical = "197m"    // red
                levelColor.fault = "197m"       // red
            } else {
                // use colored Emojis for better visual distinction
                // of log level for Xcode 8
                levelColor.verbose = "⬜️ "     // silver
                levelColor.debug = "🟩 "        // green
                levelColor.info = "🟦 "         // blue
                levelColor.warning = "🟨 "     // yellow
                levelColor.error = "🟥 "       // red
                levelColor.critical = "🟥 "    // red
                levelColor.fault = "🟥 "       // red
            }
        }
    }

    override public var defaultHashValue: Int { return 1 }

    public override init() {
        super.init()
        levelColor.verbose = "⬜️ "     // silver
        levelColor.debug = "🟩 "        // green
        levelColor.info = "🟦 "         // blue
        levelColor.warning = "🟨 "     // yellow
        levelColor.error = "🟥 "       // red
        levelColor.critical = "🟥 "    // red
        levelColor.fault = "🟥 "       // red
    }

    /// 发送日志消息到控制台
    ///
    /// 重写基类方法，将格式化的日志消息输出到控制台。根据`logPrintWay`设置
    /// 选择不同的输出方式，并应用相应的颜色和格式。
    ///
    /// ## 输出流程
    /// 1. 调用父类进行消息格式化
    /// 2. 根据`logPrintWay`选择输出方式
    /// 3. 在相应的输出通道中显示消息
    ///
    /// ## 平台差异
    /// - **macOS/iOS**: 支持所有输出方式和颜色模式
    /// - **Linux**: 仅支持`print`方式，无颜色
    ///
    /// ## 输出示例
    /// ```
    /// // useTerminalColors = false (默认)
    /// 🟦 14:32:15.123 INFO AppDelegate.application:42 - 应用启动完成
    ///
    /// // useTerminalColors = true
    /// \u001B[38;5;38m14:32:15.123 INFO AppDelegate.application:42 - 应用启动完成\u001B[0m
    ///
    /// // logPrintWay = .nslog
    /// 2023-10-15 14:32:15.123 MyApp[1234:567890] INFO AppDelegate.application:42 - 应用启动完成
    /// ```
    ///
    /// - Parameters:
    ///   - level: 日志级别，用于选择颜色和系统日志级别映射
    ///   - msg: 原始日志消息
    ///   - thread: 产生日志的线程标识
    ///   - file: 源代码文件路径
    ///   - function: 调用函数名称
    ///   - line: 代码行号
    ///   - context: 额外的上下文信息
    ///
    /// - Returns: 格式化后的完整日志消息，如果处理失败返回`nil`
    ///
    /// - Note: Linux平台只支持基本的`print`输出，不支持颜色和`NSLog`
    override open func send(_ level: SwiftyBeaver.Level, msg: String, thread: String,
                                file: String, function: String, line: Int, context: Any? = nil) -> String? {
        let formattedString = super.send(level, msg: msg, thread: thread, file: file, function: function, line: line, context: context)

        if let message = formattedString {
#if os(Linux)
            print(message)
#else
            switch logPrintWay {
            case let .logger(subsystem, category):
                _logger(message: message, level: level, subsystem: subsystem, category: category)
            case .nslog:
                _nslog(message: message)
            case .print:
                _print(message: message)
            }
#endif
        }
        return formattedString
    }

    private func _logger(message: String, level: SwiftyBeaver.Level, subsystem: String, category: String) {
#if canImport(OSLog)
        if #available(macOS 11.0, iOS 14.0, watchOS 7.0, tvOS 14.0, *) {
            let logger = Logger(subsystem: subsystem, category: category)
            switch level {
            case .verbose:
                logger.trace("\(message)")
            case .debug:
                logger.debug("\(message)")
            case .info:
                logger.info("\(message)")
            case .warning:
                logger.warning("\(message)")
            case .error:
                logger.error("\(message)")
            case .critical:
                logger.critical("\(message)")
            case .fault:
                logger.fault("\(message)")
            }
        } else {
            _print(message: message)
        }
#else
        _print(message: message)
#endif
    }
    
    private func _nslog(message: String) {
        NSLog("%@", message)
    }
    
    private func _print(message: String) {
        print(message)
    }
}

//
//  BaseDestination.swift
//  SwiftyBeaver
//
//  Created by Sebastian Kreutzberger (Twitter @skreutzb) on 05.12.15.
//  Copyright © 2015 Sebastian Kreutzberger
//  Some rights reserved: http://opensource.org/licenses/MIT
//

import Foundation
import Dispatch

// store operating system / platform
#if os(iOS)
let OS = "iOS"
#elseif os(OSX)
let OS = "OSX"
#elseif os(watchOS)
let OS = "watchOS"
#elseif os(tvOS)
let OS = "tvOS"
#elseif os(Linux)
let OS = "Linux"
#elseif os(FreeBSD)
let OS = "FreeBSD"
#elseif os(Windows)
let OS = "Windows"
#elseif os(Android)
let OS = "Android"
#else
let OS = "Unknown"
#endif

/// 日志目标基类
///
/// 所有具体日志目标类的基础类，提供通用的格式化、过滤和处理功能。
/// 不应直接使用，而应使用其子类如`ConsoleDestination`、`FileDestination`等。
///
/// ## 体系架构
/// ```
/// BaseDestination
/// ├── ConsoleDestination  // 控制台输出
/// ├── FileDestination     // 文件输出
/// ├── OSLogDestination    // 系统日志输出
/// └── CustomDestination   // 自定义目标
/// ```
///
/// ## 主要功能
/// - **格式化引擎**: 支持灵活的日志消息格式定制
/// - **异步处理**: 在独立队列中处理日志，避免阻塞主线程
/// - **级别过滤**: 支持最低级别设定和自定义过滤器
/// - **多平台支持**: 兼容iOS、macOS、Linux等平台
///
/// ## 继承指南
/// ```swift
/// class MyCustomDestination: BaseDestination {
///     override var defaultHashValue: Int { return 999 }
///     
///     override func send(_ level: SwiftyBeaver.Level, msg: String, 
///                       thread: String, file: String, function: String, 
///                       line: Int, context: Any?) -> String? {
///         let formattedMessage = super.send(level, msg: msg, thread: thread, 
///                                          file: file, function: function, 
///                                          line: line, context: context)
///         // 自定义处理逻辑
///         return formattedMessage
///     }
/// }
/// ```
///
/// - Important: 必须在子类中重写`defaultHashValue`属性以确保唯一性
/// - Note: 所有子类都会自动获得独立的序列化执行队列
open class BaseDestination: Hashable, Equatable {

    /// 日志消息格式模式
    ///
    /// 定义日志输出的格式模式，支持丰富的占位符和自定义选项。
    ///
    /// ## 常用占位符
    /// - `$D` / `$d`: 日期格式化（如 `$DHH:mm:ss$d`）
    /// - `$L`: 日志级别（INFO、ERROR等）
    /// - `$M`: 日志消息内容
    /// - `$N`: 文件名称（不包括路径）
    /// - `$F`: 函数名称
    /// - `$l`: 行号
    /// - `$C` / `$c`: 颜色开始/结束标记
    ///
    /// ## 格式示例
    /// ```swift
    /// // 默认格式: 时间 级别 文件.函数:行号 - 消息
    /// format = "$DHH:mm:ss.SSS$d $C$L$c $N.$F:$l - $M"
    /// // 输出: 14:32:15.123 INFO ViewController.viewDidLoad:25 - App started
    ///
    /// // JSON格式
    /// format = "$J" 
    ///
    /// // 简洁格式
    /// format = "[$L] $M"
    /// // 输出: [INFO] App started
    /// ```
    ///
    /// - Note: 以`$J`开头的格式将生成JSON输出
open var format = "$DHH:mm:ss.SSS$d $C$L$c $N.$F:$l - $M"

    /// 是否异步处理日志
    ///
    /// 控制日志消息在独立的背景线程中处理，提高性能表现。
    /// 设置为`true`时，日志将在专用的序列化队列中处理。
    ///
    /// ## 性能影响
    /// - **异步模式** (`true`): 不会阻塞调用线程，性能最佳
    /// - **同步模式** (`false`): 会阻塞调用线程，但保证日志的立即处理
    ///
    /// ## 使用场景
    /// ```swift
    /// let destination = ConsoleDestination()
    /// destination.asynchronously = false  // 需要即时调试时
    /// destination.asynchronously = true   // 生产环境推荐
    /// ```
    ///
    /// - Note: 默认为`true`，推荐保持默认值以获得最佳性能
    open var asynchronously = true

    /// 最低日志级别过滤
    ///
    /// 设定该目标接受的最低日志级别。低于该级别的消息将被过滤不处理。
    ///
    /// ## 级别层次结构
    /// ```
    /// verbose (0) < debug (1) < info (2) < warning (3) < error (4) < critical (5) < fault (6)
    /// ```
    ///
    /// ## 常用设置
    /// ```swift
    /// let console = ConsoleDestination()
    /// console.minLevel = .debug     // 开发环境：显示调试及以上
    /// console.minLevel = .info      // 测试环境：显示信息及以上
    /// console.minLevel = .warning   // 生产环境：只显示警告及以上
    /// ```
    ///
    /// ## 环境适配示例
    /// ```swift
    /// #if DEBUG
    /// destination.minLevel = .verbose  // 调试版本显示所有
    /// #else
    /// destination.minLevel = .info     // 发布版本只显示重要信息
    /// #endif
    /// ```
    ///
    /// - Note: 默认为`verbose`，即接受所有级别的日志
open var minLevel = SwiftyBeaver.Level.verbose

    /// 自定义日志级别文字
    ///
    /// 为每个日志级别定义自定义的文字显示。可用于国际化或特定的命名风格。
    ///
    /// ## 使用示例
    /// ```swift
    /// let destination = ConsoleDestination()
    /// destination.levelString.info = "信息"     // 中文显示
    /// destination.levelString.error = "错误"    // 中文显示
    /// destination.levelString.debug = "DBG"      // 简化显示
    /// ```
    ///
    /// - Note: 每个级别的默认值为英文大写形式
    /// - SeeAlso: `LevelString`结构体包含所有可自定义的级别名称
open var levelString = LevelString()

    /// 自定义日志级别颜色
    ///
    /// 为每个日志级别设置颜色码。主要用于控制台输出，提高日志的可读性。
    ///
    /// ## 使用示例
    /// ```swift
    /// let console = ConsoleDestination()
    /// console.levelColor.error = "\u001B[31m"     // 红色
    /// console.levelColor.warning = "\u001B[33m"   // 黄色
    /// console.levelColor.info = "\u001B[36m"      // 青色
    /// console.levelColor.debug = "\u001B[32m"     // 绿色
    /// ```
    ///
    /// ## 常用ANSI颜色码
    /// - 红色: `"\u001B[31m"`
    /// - 绿色: `"\u001B[32m"`
    /// - 黄色: `"\u001B[33m"`
    /// - 蓝色: `"\u001B[34m"`
    /// - 紫色: `"\u001B[35m"`
    /// - 青色: `"\u001B[36m"`
    ///
    /// - Note: 默认值为空字符串（无颜色），需要在子类中手动设置
    /// - SeeAlso: `LevelColor`结构体包含所有可自定义的级别颜色
open var levelColor = LevelColor()

    /// 日期格式化日历
    ///
    /// 用于日期和时间格式化的日历对象。支持国际化和不同时区的日期显示。
    ///
    /// ## 使用示例
    /// ```swift
    /// let destination = FileDestination()
    /// 
    /// // 使用特定时区
    /// var calendar = Calendar.current
    /// calendar.timeZone = TimeZone(identifier: "UTC")!
    /// destination.calendar = calendar
    /// 
    /// // 使用不同的日历系统
    /// destination.calendar = Calendar(identifier: .chinese)
    /// ```
    ///
    /// - Note: 默认使用当前系统的日历设置
open var calendar = Calendar.current

    /// 日志级别文字配置结构
    ///
    /// 存储每个日志级别的文字显示。可以用于国际化或自定义命名约定。
    ///
    /// ## 使用示例
    /// ```swift
    /// var levelString = LevelString()
    /// levelString.info = "信息"         // 中文显示
    /// levelString.error = "ERR"         // 简化显示
    /// levelString.debug = "[DEBUG]"     // 加括号显示
    /// ```
public struct LevelString {
        /// 详细级别文字（默认: "VERBOSE"）
        public var verbose = "VERBOSE"
        /// 调试级别文字（默认: "DEBUG"）
        public var debug = "DEBUG"
        /// 信息级别文字（默认: "INFO"）
        public var info = "INFO"
        /// 警告级别文字（默认: "WARNING"）
        public var warning = "WARNING"
        /// 错误级别文字（默认: "ERROR"）
        public var error = "ERROR"
        /// 严重错误级别文字（默认: "CRITICAL"）
        public var critical = "CRITICAL"
        /// 系统故障级别文字（默认: "FAULT"）
        public var fault = "FAULT"
    }

    /// 日志级别颜色配置结构
    ///
    /// 存储每个日志级别的ANSI颜色码。主要用于终端和控制台输出的颜色化。
    ///
    /// ## ANSI颜色码参考
    /// - 默认情况下所有颜色都是空字符串（无颜色）
    /// - 建议的颜色配置在注释中给出：银色、绿色、蓝色、黄色、红色等
    ///
    /// ## 使用示例
    /// ```swift
    /// var levelColor = LevelColor()
    /// levelColor.error = "\u001B[31m"      // 设置红色
    /// levelColor.warning = "\u001B[33m"    // 设置黄色
    /// ```
public struct LevelColor {
        /// 详细级别颜色（默认无颜色，建议银色）
        public var verbose = ""     // silver
        /// 调试级别颜色（默认无颜色，建议绿色）
        public var debug = ""       // green
        /// 信息级别颜色（默认无颜色，建议蓝色）
        public var info = ""        // blue
        /// 警告级别颜色（默认无颜色，建议黄色）
        public var warning = ""     // yellow
        /// 错误级别颜色（默认无颜色，建议红色）
        public var error = ""       // red
        /// 严重错误级别颜色（默认无颜色，建议红色）
        public var critical = ""    // red
        /// 系统故障级别颜色（默认无颜色，建议红色）
        public var fault = ""       // red
    }

    var reset = ""
    var escape = ""

    var filters = [FilterType]()
    let formatter = DateFormatter()
    let startDate = Date()

    // each destination class must have an own hashValue Int
    #if swift(>=4.2)
    public func hash(into hasher: inout Hasher) {
        hasher.combine(defaultHashValue)
    }
    #else
    lazy public var hashValue: Int = self.defaultHashValue
    #endif

    open var defaultHashValue: Int {return 0}

    // each destination instance must have an own serial queue to ensure serial output
    // GCD gives it a prioritization between User Initiated and Utility
    var queue: DispatchQueue? //dispatch_queue_t?
    var debugPrint = false // set to true to debug the internal filter logic of the class

    public init() {
        let uuid = NSUUID().uuidString
        let queueLabel = "swiftybeaver-queue-" + uuid
        queue = DispatchQueue(label: queueLabel, target: queue)
    }

    /// 发送格式化的日志消息到目标
    ///
    /// 核心的日志处理方法，负责格式化和发送日志消息到具体的目标。
    /// 所有继承类都会重写此方法来实现特定的输出逻辑。
    ///
    /// ## 工作流程
    /// 1. 根据格式模式判断输出类型（JSON或文本）
    /// 2. 应用格式化规则和占位符替换
    /// 3. 返回格式化后的消息供子类进一步处理
    ///
    /// ## 格式化支持
    /// - **文本格式**: 使用`formatMessage`处理占位符替换
    /// - **JSON格式**: 当格式以`$J`开头时，生成结构化JSON输出
    /// - **颜色支持**: 自动应用级别颜色（如果配置）
    /// - **日期时间**: 支持灵活的日期时间格式化
    ///
    /// ## 子类重写示例
    /// ```swift
    /// override func send(_ level: SwiftyBeaver.Level, msg: String, 
    ///                   thread: String, file: String, function: String, 
    ///                   line: Int, context: Any?) -> String? {
    ///     // 调用父类进行格式化
    ///     guard let formattedMessage = super.send(level, msg: msg, thread: thread, 
    ///                                             file: file, function: function, 
    ///                                             line: line, context: context) else {
    ///         return nil
    ///     }
    ///     
    ///     // 执行特定的输出操作
    ///     performOutput(formattedMessage)
    ///     return formattedMessage
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - level: 日志级别，用于确定格式化样式和过滤
    ///   - msg: 原始日志消息内容
    ///   - thread: 产生日志的线程名称
    ///   - file: 源文件路径
    ///   - function: 调用日志的函数名
    ///   - line: 调用日志的代码行号
    ///   - context: 可选的上下文对象，用于传递额外信息
    ///
    /// - Returns: 格式化后的日志消息字符串，如果处理失败返回`nil`
    ///
    /// - Note: 这是一个模板方法，子类应该调用`super.send()`获取格式化消息再进行处理
    /// - Important: 此方法不负责实际的输出操作，只负责格式化，输出由子类实现
    open func send(_ level: SwiftyBeaver.Level, msg: String, thread: String, file: String,
                   function: String, line: Int, context: Any? = nil) -> String? {

        if format.hasPrefix("$J") {
            return messageToJSON(level, msg: msg, thread: thread,
                                 file: file, function: function, line: line, context: context)

        } else {
            return formatMessage(format, level: level, msg: msg, thread: thread,
                                 file: file, function: function, line: line, context: context)
        }
    }

    public func execute(synchronously: Bool, block: @escaping () -> Void) {
        guard let queue = queue else {
            fatalError("Queue not set")
        }
        if synchronously {
            queue.sync(execute: block)
        } else {
            queue.async(execute: block)
        }
    }

    public func executeSynchronously<T>(block: @escaping () throws -> T) rethrows -> T {
        guard let queue = queue else {
            fatalError("Queue not set")
        }
        return try queue.sync(execute: block)
    }

    ////////////////////////////////
    // MARK: Format
    ////////////////////////////////

    /// returns (padding length value, offset in string after padding info)
    private func parsePadding(_ text: String) -> (Int, Int) {
        // look for digits followed by a alpha character
        var s: String!
        var sign: Int = 1
        if text.firstChar == "-" {
            sign = -1
            s = String(text.suffix(from: text.index(text.startIndex, offsetBy: 1)))
        } else {
            s = text
        }
        let numStr = String(s.prefix { $0 >= "0" && $0 <= "9" })
        if let num = Int(numStr) {
            return (sign * num, (sign == -1 ? 1 : 0) + numStr.count)
        } else {
            return (0, 0)
        }
    }

    private func paddedString(_ text: String, _ toLength: Int, truncating: Bool = false) -> String {
        if toLength > 0 {
            // Pad to the left of the string
            if text.count > toLength {
                // Hm... better to use suffix or prefix?
                return truncating ? String(text.suffix(toLength)) : text
            } else {
                return "".padding(toLength: toLength - text.count, withPad: " ", startingAt: 0) + text
            }
        } else if toLength < 0 {
            // Pad to the right of the string
            let maxLength = truncating ? -toLength : max(-toLength, text.count)
            return text.padding(toLength: maxLength, withPad: " ", startingAt: 0)
        } else {
            return text
        }
    }

    /// returns the log message based on the format pattern
    func formatMessage(_ format: String, level: SwiftyBeaver.Level, msg: String, thread: String,
        file: String, function: String, line: Int, context: Any? = nil) -> String {

        var text = ""
        // Prepend a $I for 'ignore' or else the first character is interpreted as a format character
        // even if the format string did not start with a $.
        let phrases: [String] = ("$I" + format).components(separatedBy: "$")

        for phrase in phrases where !phrase.isEmpty {
            let (padding, offset) = parsePadding(phrase)
            let formatCharIndex = phrase.index(phrase.startIndex, offsetBy: offset)
            let formatChar = phrase[formatCharIndex]
            let rangeAfterFormatChar = phrase.index(formatCharIndex, offsetBy: 1)..<phrase.endIndex
            let remainingPhrase = phrase[rangeAfterFormatChar]

            switch formatChar {
            case "I":  // ignore
                text += remainingPhrase
            case "L":
                text += paddedString(levelWord(level), padding) + remainingPhrase
            case "M":
                text += paddedString(msg, padding) + remainingPhrase
            case "T":
                text += paddedString(thread, padding) + remainingPhrase
            case "N":
                // name of file without suffix
                text += paddedString(fileNameWithoutSuffix(file), padding) + remainingPhrase
            case "n":
                // name of file with suffix
                text += paddedString(fileNameOfFile(file), padding) + remainingPhrase
            case "F":
                text += paddedString(function, padding) + remainingPhrase
            case "l":
                text += paddedString(String(line), padding) + remainingPhrase
            case "D":
                // start of datetime format
                #if swift(>=3.2)
                text += paddedString(formatDate(String(remainingPhrase)), padding)
                #else
                text += paddedString(formatDate(remainingPhrase), padding)
                #endif
            case "d":
                text += remainingPhrase
            case "U":
                text += paddedString(uptime(), padding) + remainingPhrase
            case "Z":
                // start of datetime format in UTC timezone
                #if swift(>=3.2)
                text += paddedString(formatDate(String(remainingPhrase), timeZone: "UTC"), padding)
                #else
                text += paddedString(formatDate(remainingPhrase, timeZone: "UTC"), padding)
                #endif
            case "z":
                text += remainingPhrase
            case "C":
                // color code ("" on default)
                text += escape + colorForLevel(level) + remainingPhrase
            case "c":
                text += reset + remainingPhrase
            case "X":
                // add the context
                if let cx = context {
                    text += paddedString(String(describing: cx).trimmingCharacters(in: .whitespacesAndNewlines), padding) + remainingPhrase
                } else {
                    text += paddedString("", padding) + remainingPhrase
                }
            default:
                text += phrase
            }
        }
        // right trim only
        return text.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
    }

    /// returns the log payload as optional JSON string
    func messageToJSON(_ level: SwiftyBeaver.Level, msg: String,
        thread: String, file: String, function: String, line: Int, context: Any? = nil) -> String? {
        var dict: [String: Any] = [
            "timestamp": Date().timeIntervalSince1970,
            "level": level.rawValue,
            "message": msg,
            "thread": thread,
            "file": file,
            "function": function,
            "line": line
            ]
        if let cx = context {
            dict["context"] = cx
        }
        return jsonStringFromDict(dict)
    }

    /// returns the string of a level
    func levelWord(_ level: SwiftyBeaver.Level) -> String {

        var str = ""

        switch level {
        case .verbose:
            str = levelString.verbose
            
        case .debug:
            str = levelString.debug

        case .info:
            str = levelString.info

        case .warning:
            str = levelString.warning

        case .error:
            str = levelString.error

        case .critical:
            str = levelString.critical

        case .fault:
            str = levelString.fault
        }
        return str
    }

    /// returns color string for level
    func colorForLevel(_ level: SwiftyBeaver.Level) -> String {
        var color = ""

        switch level {
        case .verbose:
            color = levelColor.verbose
            
        case .debug:
            color = levelColor.debug

        case .info:
            color = levelColor.info

        case .warning:
            color = levelColor.warning

        case .error:
            color = levelColor.error

        case .critical:
            color = levelColor.critical
            
        case .fault:
            color = levelColor.fault
        }
        return color
    }

    /// returns the filename of a path
    func fileNameOfFile(_ file: String) -> String {
        let fileParts = file.components(separatedBy: "/")
        if let lastPart = fileParts.last {
            return lastPart
        }
        return ""
    }

    /// returns the filename without suffix (= file ending) of a path
    func fileNameWithoutSuffix(_ file: String) -> String {
        let fileName = fileNameOfFile(file)

        if !fileName.isEmpty {
            let fileNameParts = fileName.components(separatedBy: ".")
            if let firstPart = fileNameParts.first {
                return firstPart
            }
        }
        return ""
    }

    /// returns a formatted date string
    /// optionally in a given abbreviated timezone like "UTC"
    func formatDate(_ dateFormat: String, timeZone: String = "") -> String {
        if !timeZone.isEmpty {
            formatter.timeZone = TimeZone(abbreviation: timeZone)
        }
        formatter.calendar = calendar
        formatter.dateFormat = dateFormat
        //let dateStr = formatter.string(from: NSDate() as Date)
        let dateStr = formatter.string(from: Date())
        return dateStr
    }

    /// returns a uptime string
    func uptime() -> String {
        let interval = Date().timeIntervalSince(startDate)

        let hours = Int(interval) / 3600
        let minutes = Int(interval / 60) - Int(hours * 60)
        let seconds = Int(interval) - (Int(interval / 60) * 60)
        let milliseconds = Int(interval.truncatingRemainder(dividingBy: 1) * 1000)

        return String(format: "%0.2d:%0.2d:%0.2d.%03d", arguments: [hours, minutes, seconds, milliseconds])
    }

    /// returns the json-encoded string value
    /// after it was encoded by jsonStringFromDict
    func jsonStringValue(_ jsonString: String?, key: String) -> String {
        guard let str = jsonString else {
            return ""
        }

        // remove the leading {"key":" from the json string and the final }
        let offset = key.length + 5
        let endIndex = str.index(str.startIndex,
                                 offsetBy: str.length - 2)
        let range = str.index(str.startIndex, offsetBy: offset)..<endIndex
        #if swift(>=3.2)
        return String(str[range])
        #else
        return str[range]
        #endif
    }

    /// turns dict into JSON-encoded string
    func jsonStringFromDict(_ dict: [String: Any]) -> String? {
        var jsonString: String?

        // try to create JSON string
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: dict, options: [])
            jsonString = String(data: jsonData, encoding: .utf8)
        } catch {
            print("SwiftyBeaver could not create JSON from dict.")
        }
        return jsonString
    }

    ////////////////////////////////
    // MARK: Filters
    ////////////////////////////////

    /// Add a filter that determines whether or not a particular message will be logged to this destination
    public func addFilter(_ filter: FilterType) {
        filters.append(filter)
    }

    /// Remove a filter from the list of filters
    public func removeFilter(_ filter: FilterType) {
        #if swift(>=5)
        let index = filters.firstIndex {
            return ObjectIdentifier($0) == ObjectIdentifier(filter)
        }
        #else
        let index = filters.index {
            return ObjectIdentifier($0) == ObjectIdentifier(filter)
        }
        #endif

        guard let filterIndex = index else {
            return
        }

        filters.remove(at: filterIndex)
    }

    /// Answer whether the destination has any message filters
    /// returns boolean and is used to decide whether to resolve 
    /// the message before invoking shouldLevelBeLogged
    func hasMessageFilters() -> Bool {
        return !getFiltersTargeting(Filter.TargetType.Message(.Equals([], true)),
                                    fromFilters: self.filters).isEmpty
    }

    /// checks if level is at least minLevel or if a minLevel filter for that path does exist
    /// returns boolean and can be used to decide if a message should be logged or not
    func shouldLevelBeLogged(_ level: SwiftyBeaver.Level, path: String,
                             function: String, message: String? = nil) -> Bool {

        if filters.isEmpty {
            if level.rawValue >= minLevel.rawValue {
                if debugPrint {
                    print("filters are empty and level >= minLevel")
                }
                return true
            } else {
                if debugPrint {
                    print("filters are empty and level < minLevel")
                }
                return false
            }
        }

        let filterCheckResult = FilterValidator.validate(input: .init(filters: self.filters, level: level, path: path, function: function, message: message))

        // Exclusion filters match if they do NOT meet the filter condition (see Filter.apply(_:) method)
        switch filterCheckResult[.excluded] {
        case .some(.someFiltersMatch):
            // Exclusion filters are present and at least one of them matches the log entry
            if debugPrint {
                print("filters are not empty and message was excluded")
            }
            return false
        case .some(.allFiltersMatch), .some(.noFiltersMatchingType), .none: break
        }

        // If required filters exist, we should validate or invalidate the log if all of them pass or not
        switch filterCheckResult[.required] {
        case .some(.allFiltersMatch): return true
        case .some(.someFiltersMatch): return false
        case .some(.noFiltersMatchingType), .none: break
        }

        let checkLogLevel: () -> Bool = {
            // Check if the log message's level matches or exceeds the minLevel of the destination
            return level.rawValue >= self.minLevel.rawValue
        }

        // Non-required filters should only be applied if the log entry matches the filter condition (e.g. path)
        switch filterCheckResult[.nonRequired] {
        case .some(.allFiltersMatch): return true
        case .some(.noFiltersMatchingType), .none: return checkLogLevel()
        case .some(.someFiltersMatch(let partialMatchData)):
            if partialMatchData.fullMatchCount > 0 {
                // The log entry matches at least one filter condition and the destination's log level
                return true
            } else if partialMatchData.conditionMatchCount > 0 {
                // The log entry matches at least one filter condition, but does not match or exceed the destination's log level
                return false
            } else {
                // There is no filter with a matching filter condition. Check the destination's log level
                return checkLogLevel()
            }
        }
    }

    func getFiltersTargeting(_ target: Filter.TargetType, fromFilters: [FilterType]) -> [FilterType] {
        return fromFilters.filter { filter in
            return filter.getTarget() == target
        }
    }

  /**
    Triggered by main flush() method on each destination. Runs in background thread.
   Use for destinations that buffer log items, implement this function to flush those
   buffers to their final destination (web server...)
   */
  func flush() {
    // no implementation in base destination needed
  }
}

public func == (lhs: BaseDestination, rhs: BaseDestination) -> Bool {
    return ObjectIdentifier(lhs) == ObjectIdentifier(rhs)
}

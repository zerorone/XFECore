//
//  LogFormat.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 日志格式化器，负责将LogEntry转换为可读字符串
/// 
/// 遵循策略模式：不同的格式化策略可以互相替换
/// 支持模板化格式定义，灵活配置输出格式
public struct LogFormat: Sendable {
    
    /// 格式模板字符串
    public let template: String
    
    /// 日期格式化器
    public let dateFormatter: DateFormatter
    
    /// 是否包含颜色代码
    public let includeColors: Bool
    
    /// 是否包含文件路径
    public let includeFilePath: Bool
    
    /// 最大消息长度（0表示无限制）
    public let maxMessageLength: Int
    
    public init(
        template: String,
        dateFormat: String = "yyyy-MM-dd HH:mm:ss.SSS",
        includeColors: Bool = false,
        includeFilePath: Bool = true,
        maxMessageLength: Int = 0
    ) {
        self.template = template
        self.includeColors = includeColors
        self.includeFilePath = includeFilePath
        self.maxMessageLength = maxMessageLength
        
        // 创建日期格式化器
        let formatter = DateFormatter()
        formatter.dateFormat = dateFormat
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        self.dateFormatter = formatter
    }
    
    /// 格式化日志条目
    /// - Parameter entry: 要格式化的日志条目
    /// - Returns: 格式化后的字符串
    public func format(entry: LogEntry) -> String {
        var result = template
        
        // 替换时间戳
        result = result.replacingOccurrences(of: "$T", with: dateFormatter.string(from: entry.timestamp))
        result = result.replacingOccurrences(of: "$t", with: entry.shortTimestamp)
        
        // 替换级别信息
        if includeColors {
            result = result.replacingOccurrences(of: "$L", with: "\(entry.level.colorCode)\(entry.level.name)\(LogLevel.resetColor)")
            result = result.replacingOccurrences(of: "$l", with: "\(entry.level.colorCode)\(entry.level.shortName)\(LogLevel.resetColor)")
            result = result.replacingOccurrences(of: "$S", with: "\(entry.level.colorCode)\(entry.level.symbol)\(LogLevel.resetColor)")
        } else {
            result = result.replacingOccurrences(of: "$L", with: entry.level.name)
            result = result.replacingOccurrences(of: "$l", with: entry.level.shortName)
            result = result.replacingOccurrences(of: "$S", with: entry.level.symbol)
        }
        
        // 替换消息内容
        let message = maxMessageLength > 0 && entry.message.count > maxMessageLength
            ? String(entry.message.prefix(maxMessageLength)) + "..."
            : entry.message
        result = result.replacingOccurrences(of: "$M", with: message)
        
        // 替换文件信息
        if includeFilePath {
            result = result.replacingOccurrences(of: "$F", with: entry.file)
            result = result.replacingOccurrences(of: "$f", with: entry.fileName)
        } else {
            result = result.replacingOccurrences(of: "$F", with: entry.fileName)
            result = result.replacingOccurrences(of: "$f", with: entry.fileName)
        }
        
        // 替换函数信息
        result = result.replacingOccurrences(of: "$C", with: entry.function)
        result = result.replacingOccurrences(of: "$c", with: entry.functionName)
        
        // 替换行号
        result = result.replacingOccurrences(of: "$N", with: String(entry.line))
        
        // 替换线程信息
        result = result.replacingOccurrences(of: "$H", with: entry.threadId)
        
        // 替换进程ID
        result = result.replacingOccurrences(of: "$P", with: String(entry.processId))
        
        // 替换应用版本
        result = result.replacingOccurrences(of: "$V", with: entry.appVersion ?? "")
        
        // 替换上下文信息
        if let context = entry.context {
            result = result.replacingOccurrences(of: "$X", with: formatContext(context))
        } else {
            result = result.replacingOccurrences(of: "$X", with: "")
        }
        
        return result
    }
    
    /// 格式化上下文信息
    /// - Parameter context: 日志上下文
    /// - Returns: 格式化后的上下文字符串
    private func formatContext(_ context: LogContext) -> String {
        var parts: [String] = []
        
        if let userId = context.userId {
            parts.append("user=\(userId)")
        }
        
        if let sessionId = context.sessionId {
            parts.append("session=\(sessionId)")
        }
        
        if let requestId = context.requestId {
            parts.append("request=\(requestId)")
        }
        
        for (key, value) in context.customAttributes {
            parts.append("\(key)=\(value)")
        }
        
        if let error = context.error {
            parts.append("error=\(error.description)")
        }
        
        return parts.isEmpty ? "" : "[\(parts.joined(separator: ", "))]"
    }
}

// MARK: - Predefined Formats

public extension LogFormat {
    
    /// 默认格式：时间戳 级别 [文件:行号] 消息
    static let `default` = LogFormat(
        template: "$T $L [$f:$N] $M",
        includeColors: false,
        includeFilePath: false
    )
    
    /// 简洁格式：时间 级别符号 消息
    static let compact = LogFormat(
        template: "$t $S $M",
        dateFormat: "HH:mm:ss",
        includeColors: true,
        includeFilePath: false
    )
    
    /// 详细格式：时间戳 级别 线程 [文件:函数:行号] 消息 上下文
    static let verbose = LogFormat(
        template: "$T $L $H [$f:$c:$N] $M $X",
        includeColors: false,
        includeFilePath: false
    )
    
    /// 彩色格式：彩色级别和消息
    static let colored = LogFormat(
        template: "$T $L [$f:$N] $M",
        includeColors: true,
        includeFilePath: false
    )
    
    /// JSON格式：结构化JSON输出
    static let json = LogFormat(
        template: "{\"timestamp\":\"$T\",\"level\":\"$L\",\"message\":\"$M\",\"file\":\"$f\",\"line\":$N,\"thread\":\"$H\"}",
        includeColors: false,
        includeFilePath: false
    )
    
    /// 开发格式：适合开发环境的格式
    static let development = LogFormat(
        template: "$t $S $M [$f:$N]",
        dateFormat: "HH:mm:ss.SSS",
        includeColors: true,
        includeFilePath: false,
        maxMessageLength: 200
    )
    
    /// 生产格式：适合生产环境的格式
    static let production = LogFormat(
        template: "$T $L $H $M",
        includeColors: false,
        includeFilePath: false
    )
    
    /// 表格格式：对齐的表格样式
    static let table = LogFormat(
        template: "$T | $L | $H | $f:$N | $M",
        includeColors: false,
        includeFilePath: false
    )
    
    /// Console.app优化格式：结构化日志便于搜索和过滤
    /// 专门优化用于macOS/iOS Console.app查看
    static let consoleApp = LogFormat(
        template: "$M",  // Console.app会自动添加时间戳和级别
        includeColors: false,
        includeFilePath: false
    )
    
    /// Console.app详细格式：包含元数据的结构化日志
    static let consoleAppDetailed = LogFormat(
        template: "$M [$f:$N]",
        includeColors: false,
        includeFilePath: false
    )
    
    /// 系统日志格式：专门用于os.log集成
    /// 简洁但信息完整，便于系统工具处理
    static let systemLog = LogFormat(
        template: "$M",
        includeColors: false,
        includeFilePath: false,
        maxMessageLength: 1000  // 系统日志建议限制长度
    )
    
    /// 性能优化格式：最小化格式化开销
    /// 用于高性能场景，减少字符串处理成本
    static let highPerformance = LogFormat(
        template: "$M",
        dateFormat: "HH:mm:ss",
        includeColors: false,
        includeFilePath: false,
        maxMessageLength: 500
    )
    
    /// 调试格式：包含完整调试信息
    /// 用于开发调试，信息最详细
    static let detailed = LogFormat(
        template: "$M [$f:$c:$N] $X",
        includeColors: false,
        includeFilePath: false
    )
    
    /// 简单格式：仅包含消息内容
    /// 用于高度定制化场景
    static let simple = LogFormat(
        template: "$M",
        includeColors: false,
        includeFilePath: false
    )
}
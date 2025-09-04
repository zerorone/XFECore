//
//  RichTextFormatter.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif

/// 富文本格式化器，扩展LogFormat支持AttributedString
/// 
/// 遵循开闭原则：扩展LogFormat功能而不修改原有代码
/// 支持颜色、字体、样式等富文本格式
/// 为SwiftUI提供原生AttributedString支持
@available(iOS 15.0, macOS 12.0, *)
public struct RichTextFormatter: Sendable {
    
    // MARK: - Style Configuration
    
    /// 富文本样式配置
    public struct StyleConfig: Sendable {
        /// 字体配置
        public let fonts: FontConfig
        
        /// 颜色配置  
        public let colors: ColorConfig
        
        /// 布局配置
        public let layout: LayoutConfig
        
        public init(
            fonts: FontConfig = .default,
            colors: ColorConfig = .default,
            layout: LayoutConfig = .default
        ) {
            self.fonts = fonts
            self.colors = colors
            self.layout = layout
        }
    }
    
    /// 字体配置
    public struct FontConfig: Sendable {
        public let timestampFont: FontDescriptor
        public let levelFont: FontDescriptor
        public let messageFont: FontDescriptor
        public let locationFont: FontDescriptor
        
        public init(
            timestampFont: FontDescriptor = FontDescriptor(name: "SF Mono", size: 11, weight: .regular),
            levelFont: FontDescriptor = FontDescriptor(name: "SF Pro", size: 12, weight: .semibold),
            messageFont: FontDescriptor = FontDescriptor(name: "SF Pro", size: 13, weight: .regular),
            locationFont: FontDescriptor = FontDescriptor(name: "SF Mono", size: 10, weight: .light)
        ) {
            self.timestampFont = timestampFont
            self.levelFont = levelFont
            self.messageFont = messageFont
            self.locationFont = locationFont
        }
        
        public static let `default` = FontConfig()
    }
    
    /// 颜色配置
    public struct ColorConfig: Sendable {
        public let timestamp: ColorDescriptor
        public let verbose: ColorDescriptor
        public let debug: ColorDescriptor
        public let info: ColorDescriptor
        public let warning: ColorDescriptor
        public let error: ColorDescriptor
        public let location: ColorDescriptor
        public let background: ColorDescriptor?
        
        public init(
            timestamp: ColorDescriptor = .systemSecondary,
            verbose: ColorDescriptor = .systemTertiary,
            debug: ColorDescriptor = .systemBlue,
            info: ColorDescriptor = .systemPrimary,
            warning: ColorDescriptor = .systemOrange,
            error: ColorDescriptor = .systemRed,
            location: ColorDescriptor = .systemSecondary,
            background: ColorDescriptor? = nil
        ) {
            self.timestamp = timestamp
            self.verbose = verbose
            self.debug = debug
            self.info = info
            self.warning = warning
            self.error = error
            self.location = location
            self.background = background
        }
        
        public static let `default` = ColorConfig()
        
        /// 暗色主题配置
        public static let dark = ColorConfig(
            timestamp: .custom(red: 0.6, green: 0.6, blue: 0.6),
            verbose: .custom(red: 0.5, green: 0.5, blue: 0.5),
            debug: .custom(red: 0.4, green: 0.7, blue: 1.0),
            info: .custom(red: 0.9, green: 0.9, blue: 0.9),
            warning: .custom(red: 1.0, green: 0.7, blue: 0.0),
            error: .custom(red: 1.0, green: 0.3, blue: 0.3),
            location: .custom(red: 0.6, green: 0.6, blue: 0.6),
            background: .custom(red: 0.1, green: 0.1, blue: 0.1)
        )
    }
    
    /// 布局配置
    public struct LayoutConfig: Sendable {
        public let timestampWidth: Int
        public let levelWidth: Int
        public let maxMessageLength: Int
        public let indentation: Int
        public let lineSpacing: Double
        
        public init(
            timestampWidth: Int = 23,
            levelWidth: Int = 7,
            maxMessageLength: Int = 0,
            indentation: Int = 2,
            lineSpacing: Double = 1.2
        ) {
            self.timestampWidth = timestampWidth
            self.levelWidth = levelWidth
            self.maxMessageLength = maxMessageLength
            self.indentation = indentation
            self.lineSpacing = lineSpacing
        }
        
        public static let `default` = LayoutConfig()
    }
    
    // MARK: - Properties
    
    /// 样式配置
    public let styleConfig: StyleConfig
    
    /// 基础LogFormat（复用现有逻辑）
    public let baseFormat: LogFormat
    
    // MARK: - Initialization
    
    /// 初始化富文本格式化器
    /// - Parameters:
    ///   - styleConfig: 样式配置
    ///   - baseFormat: 基础格式配置
    public init(styleConfig: StyleConfig = .init(), baseFormat: LogFormat = .default) {
        self.styleConfig = styleConfig
        self.baseFormat = baseFormat
    }
    
    // MARK: - Public Methods
    
    /// 格式化日志条目为AttributedString
    /// - Parameter entry: 日志条目
    /// - Returns: 富文本字符串
    public func formatAttributed(_ entry: LogEntry) -> AttributedString {
        var result = AttributedString()
        
        // 1. 时间戳部分
        let timestampPart = formatTimestamp(entry)
        result.append(timestampPart)
        
        // 2. 日志级别部分
        let levelPart = formatLevel(entry.level)
        result.append(levelPart)
        
        // 3. 消息内容部分
        let messagePart = formatMessage(entry.message)
        result.append(messagePart)
        
        // 4. 位置信息部分（可选）
        if baseFormat.includeFilePath {
            let locationPart = formatLocation(entry)
            result.append(locationPart)
        }
        
        // 5. 应用背景色（如果有）
        if let backgroundColor = styleConfig.colors.background {
            result.backgroundColor = backgroundColor.systemColor
        }
        
        return result
    }
    
    /// 批量格式化日志条目
    /// - Parameter entries: 日志条目数组
    /// - Returns: 富文本字符串数组
    public func formatAttributedBatch(_ entries: [LogEntry]) -> [AttributedString] {
        return entries.map { formatAttributed($0) }
    }
    
    /// 格式化为紧凑显示模式（用于列表视图）
    /// - Parameter entry: 日志条目
    /// - Returns: 紧凑格式的富文本字符串
    public func formatCompact(_ entry: LogEntry) -> AttributedString {
        var result = AttributedString()
        
        // 紧凑模式：[时间] 级别 消息
        let timestamp = formatTimestamp(entry, compact: true)
        let level = formatLevel(entry.level, compact: true)  
        let message = formatMessage(entry.message, compact: true)
        
        result.append(timestamp)
        result.append(AttributedString(" "))
        result.append(level)
        result.append(AttributedString(" "))
        result.append(message)
        
        return result
    }
    
    // MARK: - Private Formatting Methods
    
    /// 格式化时间戳
    private func formatTimestamp(_ entry: LogEntry, compact: Bool = false) -> AttributedString {
        let timeString = compact ? entry.shortTimestamp : entry.formattedTimestamp
        var result = AttributedString(timeString)
        
        // 设置字体和颜色
        result.font = styleConfig.fonts.timestampFont.systemFont
        result.foregroundColor = styleConfig.colors.timestamp.systemColor
        
        if !compact {
            // 添加方括号
            result = AttributedString("[") + result + AttributedString("]")
        }
        
        return result
    }
    
    /// 格式化日志级别
    private func formatLevel(_ level: LogLevel, compact: Bool = false) -> AttributedString {
        let levelName = compact ? level.shortName : level.paddedName(width: styleConfig.layout.levelWidth)
        var result = AttributedString(levelName)
        
        // 根据级别设置颜色
        let color: ColorDescriptor
        switch level {
        case .verbose:
            color = styleConfig.colors.verbose
        case .debug:
            color = styleConfig.colors.debug
        case .info:
            color = styleConfig.colors.info
        case .warning:
            color = styleConfig.colors.warning
        case .error:
            color = styleConfig.colors.error
        case .critical:
            color = styleConfig.colors.error // 使用错误颜色作为临界级别
        case .fault:
            color = styleConfig.colors.error // 使用错误颜色作为故障级别
        }
        
        result.font = styleConfig.fonts.levelFont.systemFont
        result.foregroundColor = color.systemColor
        
        // 错误级别加粗显示
        if level == .error {
            result.inlinePresentationIntent = .stronglyEmphasized
        }
        
        return result
    }
    
    /// 格式化消息内容
    private func formatMessage(_ message: String, compact: Bool = false) -> AttributedString {
        var processedMessage = message
        
        // 应用长度限制
        let maxLength = compact ? 100 : styleConfig.layout.maxMessageLength
        if maxLength > 0 && processedMessage.count > maxLength {
            processedMessage = String(processedMessage.prefix(maxLength)) + "..."
        }
        
        var result = AttributedString(processedMessage)
        result.font = styleConfig.fonts.messageFont.systemFont
        result.foregroundColor = styleConfig.colors.info.systemColor
        
        return result
    }
    
    /// 格式化位置信息
    private func formatLocation(_ entry: LogEntry) -> AttributedString {
        let locationString = " \(entry.fileName):\(entry.line) \(entry.functionName)"
        var result = AttributedString(locationString)
        
        result.font = styleConfig.fonts.locationFont.systemFont
        result.foregroundColor = styleConfig.colors.location.systemColor
        
        return result
    }
}

// MARK: - Supporting Types

/// 字体描述符
public struct FontDescriptor: Sendable {
    public let name: String
    public let size: CGFloat
    public let weight: FontWeight
    
    public init(name: String, size: CGFloat, weight: FontWeight = .regular) {
        self.name = name
        self.size = size
        self.weight = weight
    }
    
    #if canImport(UIKit)
    public var systemFont: UIFont {
        return UIFont.systemFont(ofSize: size, weight: weight.uiWeight)
    }
    #elseif canImport(AppKit)
    public var systemFont: NSFont {
        return NSFont.systemFont(ofSize: size, weight: weight.nsWeight)
    }
    #endif
}

/// 字体权重
public enum FontWeight: Sendable {
    case ultraLight, light, regular, medium, semibold, bold, heavy, black
    
    #if canImport(UIKit)
    public var uiWeight: UIFont.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }
    #elseif canImport(AppKit)
    public var nsWeight: NSFont.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }
    #endif
}

/// 颜色描述符
public enum ColorDescriptor: Sendable {
    case systemPrimary
    case systemSecondary
    case systemTertiary
    case systemRed
    case systemOrange
    case systemYellow
    case systemGreen
    case systemBlue
    case systemIndigo
    case systemPurple
    case custom(red: Double, green: Double, blue: Double, alpha: Double = 1.0)
    
    #if canImport(UIKit)
    public var systemColor: UIColor {
        switch self {
        case .systemPrimary: return .label
        case .systemSecondary: return .secondaryLabel
        case .systemTertiary: return .tertiaryLabel
        case .systemRed: return .systemRed
        case .systemOrange: return .systemOrange
        case .systemYellow: return .systemYellow
        case .systemGreen: return .systemGreen
        case .systemBlue: return .systemBlue
        case .systemIndigo: return .systemIndigo
        case .systemPurple: return .systemPurple
        case .custom(let red, let green, let blue, let alpha):
            return UIColor(red: red, green: green, blue: blue, alpha: alpha)
        }
    }
    #elseif canImport(AppKit)
    public var systemColor: NSColor {
        switch self {
        case .systemPrimary: return .labelColor
        case .systemSecondary: return .secondaryLabelColor
        case .systemTertiary: return .tertiaryLabelColor
        case .systemRed: return .systemRed
        case .systemOrange: return .systemOrange
        case .systemYellow: return .systemYellow
        case .systemGreen: return .systemGreen
        case .systemBlue: return .systemBlue
        case .systemIndigo: 
            if #available(macOS 10.15, *) {
                return .systemIndigo
            } else {
                return NSColor(red: 0.35, green: 0.34, blue: 0.84, alpha: 1.0) // systemIndigo的近似值
            }
        case .systemPurple: return .systemPurple
        case .custom(let red, let green, let blue, let alpha):
            return NSColor(red: red, green: green, blue: blue, alpha: alpha)
        }
    }
    #endif
}

// MARK: - LogLevel Extensions

@available(iOS 15.0, macOS 12.0, *)
private extension LogLevel {
    
    /// 填充到指定宽度的名称
    func paddedName(width: Int) -> String {
        return name.padding(toLength: width, withPad: " ", startingAt: 0)
    }
}
//
//  TableFormatter.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 表格化日志格式器，将日志条目格式化为表格显示
/// 
/// 遵循策略模式：提供不同的表格格式化策略
/// 支持ASCII表格、CSV、JSON等多种导出格式
/// 为监控和分析工具提供结构化数据输出
public struct TableFormatter: Sendable {
    
    // MARK: - Configuration
    
    /// 表格配置
    public struct TableConfig: Sendable {
        /// 显示的列
        public let columns: [TableColumn]
        
        /// 列宽设置
        public let columnWidths: [TableColumn: Int]
        
        /// 表格样式
        public let style: TableStyle
        
        /// 最大行数（0表示无限制）
        public let maxRows: Int
        
        /// 排序配置
        public let sortBy: TableColumn?
        public let sortOrder: SortOrder
        
        public init(
            columns: [TableColumn] = TableColumn.allCases,
            columnWidths: [TableColumn: Int] = [:],
            style: TableStyle = .ascii,
            maxRows: Int = 0,
            sortBy: TableColumn? = .timestamp,
            sortOrder: SortOrder = .descending
        ) {
            self.columns = columns
            self.columnWidths = columnWidths
            self.style = style
            self.maxRows = maxRows
            self.sortBy = sortBy
            self.sortOrder = sortOrder
        }
        
        public static let `default` = TableConfig()
        public static let compact = TableConfig(
            columns: [.timestamp, .level, .message],
            columnWidths: [.timestamp: 23, .level: 7, .message: 80],
            style: .compact
        )
    }
    
    /// 表格列定义
    public enum TableColumn: String, CaseIterable, Sendable {
        case timestamp = "时间"
        case level = "级别" 
        case message = "消息"
        case file = "文件"
        case function = "函数"
        case line = "行号"
        case thread = "线程"
        case process = "进程"
        
        /// 默认列宽
        var defaultWidth: Int {
            switch self {
            case .timestamp: return 23
            case .level: return 7
            case .message: return 50
            case .file: return 20
            case .function: return 20
            case .line: return 6
            case .thread: return 12
            case .process: return 8
            }
        }
        
        /// 从LogEntry提取值
        func extractValue(from entry: LogEntry) -> String {
            switch self {
            case .timestamp:
                return entry.formattedTimestamp
            case .level:
                return entry.level.name
            case .message:
                return entry.message
            case .file:
                return entry.fileName
            case .function:
                return entry.functionName
            case .line:
                return "\(entry.line)"
            case .thread:
                return entry.threadId
            case .process:
                return "\(entry.processId)"
            }
        }
    }
    
    /// 表格样式
    public enum TableStyle: Sendable {
        case ascii      // ASCII字符表格
        case unicode    // Unicode字符表格
        case markdown   // Markdown表格格式
        case csv        // CSV格式
        case tsv        // Tab分隔格式
        case compact    // 紧凑格式
        case json       // JSON数组格式
        
        /// 边框字符
        var borderChars: BorderChars {
            switch self {
            case .ascii:
                return BorderChars(
                    topLeft: "+", topRight: "+", bottomLeft: "+", bottomRight: "+",
                    horizontal: "-", vertical: "|", cross: "+",
                    topJoin: "+", bottomJoin: "+", leftJoin: "+", rightJoin: "+"
                )
            case .unicode:
                return BorderChars(
                    topLeft: "┌", topRight: "┐", bottomLeft: "└", bottomRight: "┘",
                    horizontal: "─", vertical: "│", cross: "┼",
                    topJoin: "┬", bottomJoin: "┴", leftJoin: "├", rightJoin: "┤"
                )
            case .markdown:
                return BorderChars(
                    topLeft: "|", topRight: "|", bottomLeft: "|", bottomRight: "|",
                    horizontal: "-", vertical: "|", cross: "|",
                    topJoin: "|", bottomJoin: "|", leftJoin: "|", rightJoin: "|"
                )
            case .compact, .csv, .tsv, .json:
                return BorderChars() // 无边框
            }
        }
        
        /// 分隔符
        var separator: String {
            switch self {
            case .csv: return ","
            case .tsv: return "\t"
            case .compact: return " "
            default: return " | "
            }
        }
    }
    
    /// 边框字符集
    public struct BorderChars: Sendable {
        let topLeft, topRight, bottomLeft, bottomRight: String
        let horizontal, vertical, cross: String
        let topJoin, bottomJoin, leftJoin, rightJoin: String
        
        init(
            topLeft: String = "", topRight: String = "", bottomLeft: String = "", bottomRight: String = "",
            horizontal: String = "", vertical: String = "", cross: String = "",
            topJoin: String = "", bottomJoin: String = "", leftJoin: String = "", rightJoin: String = ""
        ) {
            self.topLeft = topLeft
            self.topRight = topRight
            self.bottomLeft = bottomLeft
            self.bottomRight = bottomRight
            self.horizontal = horizontal
            self.vertical = vertical
            self.cross = cross
            self.topJoin = topJoin
            self.bottomJoin = bottomJoin
            self.leftJoin = leftJoin
            self.rightJoin = rightJoin
        }
    }
    
    // MARK: - Properties
    
    /// 表格配置
    public let config: TableConfig
    
    // MARK: - Initialization
    
    /// 初始化表格格式器
    /// - Parameter config: 表格配置
    public init(config: TableConfig = .default) {
        self.config = config
    }
    
    // MARK: - Public Methods
    
    /// 格式化日志条目数组为表格字符串
    /// - Parameter entries: 日志条目数组
    /// - Returns: 表格格式的字符串
    public func formatTable(_ entries: [LogEntry]) -> String {
        guard !entries.isEmpty else { return "" }
        
        // 1. 预处理数据
        let processedEntries = preprocessEntries(entries)
        
        // 2. 根据样式选择格式化方法
        switch config.style {
        case .json:
            return formatAsJSON(processedEntries)
        case .csv:
            return formatAsCSV(processedEntries)
        case .tsv:
            return formatAsTSV(processedEntries)
        case .markdown:
            return formatAsMarkdown(processedEntries)
        case .compact:
            return formatAsCompact(processedEntries)
        case .ascii, .unicode:
            return formatAsASCII(processedEntries)
        }
    }
    
    /// 格式化为统计摘要表格
    /// - Parameter entries: 日志条目数组
    /// - Returns: 统计摘要表格
    public func formatSummaryTable(_ entries: [LogEntry]) -> String {
        let stats = generateStatistics(entries)
        return formatStatisticsTable(stats)
    }
    
    /// 导出为指定格式的文件内容
    /// - Parameters:
    ///   - entries: 日志条目数组
    ///   - format: 导出格式
    /// - Returns: 文件内容字符串
    public func export(_ entries: [LogEntry], as format: ExportFormat) -> String {
        let exportConfig = TableConfig(
            columns: config.columns,
            columnWidths: config.columnWidths,
            style: format.tableStyle,
            maxRows: config.maxRows,
            sortBy: config.sortBy,
            sortOrder: config.sortOrder
        )
        
        let formatter = TableFormatter(config: exportConfig)
        let content = formatter.formatTable(entries)
        
        // 添加文件头（如果需要）
        return format.addHeader(to: content, entryCount: entries.count)
    }
    
    // MARK: - Private Methods
    
    /// 预处理日志条目
    private func preprocessEntries(_ entries: [LogEntry]) -> [LogEntry] {
        var processed = entries
        
        // 排序
        if let sortColumn = config.sortBy {
            processed.sort { lhs, rhs in
                let lhsValue = sortColumn.extractValue(from: lhs)
                let rhsValue = sortColumn.extractValue(from: rhs)
                
                let result = lhsValue.localizedCompare(rhsValue)
                return config.sortOrder == .ascending ? result == .orderedAscending : result == .orderedDescending
            }
        }
        
        // 限制行数
        if config.maxRows > 0 && processed.count > config.maxRows {
            processed = Array(processed.prefix(config.maxRows))
        }
        
        return processed
    }
    
    /// 格式化为ASCII表格
    private func formatAsASCII(_ entries: [LogEntry]) -> String {
        var lines: [String] = []
        let borders = config.style.borderChars
        
        // 计算实际列宽
        let actualWidths = calculateColumnWidths(entries)
        
        // 表格顶部边框
        if !borders.horizontal.isEmpty {
            lines.append(buildBorderLine(actualWidths, borders: borders, position: .top))
        }
        
        // 表头
        lines.append(buildHeaderLine(actualWidths))
        
        // 表头底部边框
        if !borders.horizontal.isEmpty {
            lines.append(buildBorderLine(actualWidths, borders: borders, position: .middle))
        }
        
        // 数据行
        for entry in entries {
            lines.append(buildDataLine(entry, actualWidths))
        }
        
        // 表格底部边框
        if !borders.horizontal.isEmpty {
            lines.append(buildBorderLine(actualWidths, borders: borders, position: .bottom))
        }
        
        return lines.joined(separator: "\n")
    }
    
    /// 格式化为Markdown表格
    private func formatAsMarkdown(_ entries: [LogEntry]) -> String {
        var lines: [String] = []
        
        // 表头
        let headerCells = config.columns.map { "| \($0.rawValue) " }.joined() + "|"
        lines.append(headerCells)
        
        // 分隔线
        let separatorCells = config.columns.map { _ in "| :---" }.joined() + "|"
        lines.append(separatorCells)
        
        // 数据行
        for entry in entries {
            let dataCells = config.columns.map { column in
                let value = column.extractValue(from: entry)
                return "| \(value) "
            }.joined() + "|"
            lines.append(dataCells)
        }
        
        return lines.joined(separator: "\n")
    }
    
    /// 格式化为CSV
    private func formatAsCSV(_ entries: [LogEntry]) -> String {
        var lines: [String] = []
        
        // CSV表头
        let header = config.columns.map { $0.rawValue }.joined(separator: ",")
        lines.append(header)
        
        // CSV数据行
        for entry in entries {
            let row = config.columns.map { column in
                let value = column.extractValue(from: entry)
                return escapeCSVValue(value)
            }.joined(separator: ",")
            lines.append(row)
        }
        
        return lines.joined(separator: "\n")
    }
    
    /// 格式化为TSV
    private func formatAsTSV(_ entries: [LogEntry]) -> String {
        var lines: [String] = []
        
        // TSV表头
        let header = config.columns.map { $0.rawValue }.joined(separator: "\t")
        lines.append(header)
        
        // TSV数据行
        for entry in entries {
            let row = config.columns.map { column in
                let value = column.extractValue(from: entry)
                return value.replacingOccurrences(of: "\t", with: "    ") // 替换制表符
            }.joined(separator: "\t")
            lines.append(row)
        }
        
        return lines.joined(separator: "\n")
    }
    
    /// 格式化为紧凑格式
    private func formatAsCompact(_ entries: [LogEntry]) -> String {
        return entries.map { entry in
            config.columns.map { column in
                column.extractValue(from: entry)
            }.joined(separator: "  ")
        }.joined(separator: "\n")
    }
    
    /// 格式化为JSON
    private func formatAsJSON(_ entries: [LogEntry]) -> String {
        let jsonEntries = entries.map { entry in
            var dict: [String: Any] = [:]
            for column in config.columns {
                dict[column.rawValue] = column.extractValue(from: entry)
            }
            return dict
        }
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: jsonEntries, options: [.prettyPrinted])
            return String(data: jsonData, encoding: .utf8) ?? "[]"
        } catch {
            return "[]"
        }
    }
    
    /// 计算列宽
    private func calculateColumnWidths(_ entries: [LogEntry]) -> [TableColumn: Int] {
        var widths: [TableColumn: Int] = [:]
        
        for column in config.columns {
            // 从配置获取或使用默认宽度
            let configWidth = config.columnWidths[column] ?? column.defaultWidth
            
            // 计算实际内容需要的最大宽度
            let contentWidth = entries.reduce(column.rawValue.count) { maxWidth, entry in
                let value = column.extractValue(from: entry)
                return max(maxWidth, value.count)
            }
            
            // 使用配置宽度和内容宽度中的较大值
            widths[column] = max(configWidth, contentWidth)
        }
        
        return widths
    }
    
    /// 构建边框线
    private func buildBorderLine(_ widths: [TableColumn: Int], borders: BorderChars, position: BorderPosition) -> String {
        let leftChar: String
        let rightChar: String
        let joinChar: String
        
        switch position {
        case .top:
            leftChar = borders.topLeft
            rightChar = borders.topRight
            joinChar = borders.topJoin
        case .middle:
            leftChar = borders.leftJoin
            rightChar = borders.rightJoin
            joinChar = borders.cross
        case .bottom:
            leftChar = borders.bottomLeft
            rightChar = borders.bottomRight
            joinChar = borders.bottomJoin
        }
        
        var parts: [String] = []
        
        for column in config.columns {
            let width = widths[column] ?? column.defaultWidth
            let line = String(repeating: borders.horizontal, count: width + 2) // +2 for padding
            parts.append(line)
        }
        
        return leftChar + parts.joined(separator: joinChar) + rightChar
    }
    
    /// 构建表头行
    private func buildHeaderLine(_ widths: [TableColumn: Int]) -> String {
        let borders = config.style.borderChars
        let cells = config.columns.map { column in
            let width = widths[column] ?? column.defaultWidth
            return " \(column.rawValue.padding(toLength: width, withPad: " ", startingAt: 0)) "
        }
        return borders.vertical + cells.joined(separator: borders.vertical) + borders.vertical
    }
    
    /// 构建数据行
    private func buildDataLine(_ entry: LogEntry, _ widths: [TableColumn: Int]) -> String {
        let borders = config.style.borderChars
        let cells = config.columns.map { column in
            let value = column.extractValue(from: entry)
            let width = widths[column] ?? column.defaultWidth
            let truncated = value.count > width ? String(value.prefix(width - 3)) + "..." : value
            return " \(truncated.padding(toLength: width, withPad: " ", startingAt: 0)) "
        }
        return borders.vertical + cells.joined(separator: borders.vertical) + borders.vertical
    }
    
    /// 转义CSV值
    private func escapeCSVValue(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
    
    /// 生成统计信息
    private func generateStatistics(_ entries: [LogEntry]) -> LogStatistics {
        let totalCount = entries.count
        let levelCounts = Dictionary(grouping: entries, by: { $0.level })
            .mapValues { $0.count }
        
        return LogStatistics(
            totalCount: totalCount,
            todayCount: 0, // 暂时设为0，实际应该计算今日条目
            errorCount: levelCounts[.error] ?? 0,
            warningCount: levelCounts[.warning] ?? 0,
            averageQueryTime: 0.0, // 暂时设为0
            lastUpdate: Date()
        )
    }
    
    /// 格式化统计表格
    private func formatStatisticsTable(_ stats: LogStatistics) -> String {
        let data = [
            ("总条目数", "\(stats.totalCount)"),
            ("错误数", "\(stats.errorCount)"),
            ("警告数", "\(stats.warningCount)"),
            ("今日新增", "\(stats.todayCount)")
        ]
        
        var lines: [String] = []
        lines.append("┌─────────────┬──────────┐")
        lines.append("│ 统计项目    │ 数值     │")
        lines.append("├─────────────┼──────────┤")
        
        for (key, value) in data {
            let keyPadded = key.padding(toLength: 11, withPad: " ", startingAt: 0)
            let valuePadded = value.padding(toLength: 8, withPad: " ", startingAt: 0)
            lines.append("│ \(keyPadded) │ \(valuePadded) │")
        }
        
        lines.append("└─────────────┴──────────┘")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Supporting Types

/// 边框位置
private enum BorderPosition {
    case top, middle, bottom
}

/// 导出格式
public enum ExportFormat: String, CaseIterable, Sendable {
    case csv = "CSV"
    case tsv = "TSV"
    case json = "JSON"
    case markdown = "Markdown"
    case text = "Text"
    
    var tableStyle: TableFormatter.TableStyle {
        switch self {
        case .csv: return .csv
        case .tsv: return .tsv
        case .json: return .json
        case .markdown: return .markdown
        case .text: return .ascii
        }
    }
    
    var fileExtension: String {
        switch self {
        case .csv: return "csv"
        case .tsv: return "tsv"
        case .json: return "json"
        case .markdown: return "md"
        case .text: return "txt"
        }
    }
    
    func addHeader(to content: String, entryCount: Int) -> String {
        let timestamp = DateFormatter().string(from: Date())
        let header = "# SwiftyBeaver日志导出\n生成时间: \(timestamp)\n条目数量: \(entryCount)\n\n"
        
        switch self {
        case .markdown:
            return header + content
        case .json:
            return "{\n  \"metadata\": {\n    \"exportTime\": \"\(timestamp)\",\n    \"entryCount\": \(entryCount)\n  },\n  \"entries\": \(content)\n}"
        default:
            return "# 导出时间: \(timestamp), 条目数: \(entryCount)\n" + content
        }
    }
}
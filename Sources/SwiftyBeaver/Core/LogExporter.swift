//
//  LogExporter.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

/// 日志导出器，支持多种格式的日志数据导出
/// 
/// 遵循单一职责原则：专门负责日志数据的导出功能
/// 支持异步导出，防止UI阻塞
/// 提供灵活的过滤和格式化选项
public actor LogExporter {
    
    // MARK: - Types
    
    /// 导出配置
    public struct ExportConfig: Sendable {
        /// 导出格式
        public let format: ExportFormat
        
        /// 时间范围过滤
        public let timeRange: DateInterval?
        
        /// 日志级别过滤
        public let levels: Set<LogLevel>?
        
        /// 最大导出条目数（0表示无限制）
        public let maxEntries: Int
        
        /// 是否包含上下文信息
        public let includeContext: Bool
        
        /// 是否包含设备信息
        public let includeDeviceInfo: Bool
        
        /// 文件名前缀
        public let fileNamePrefix: String
        
        /// 压缩选项
        public let compressionEnabled: Bool
        
        public init(
            format: ExportFormat = .json,
            timeRange: DateInterval? = nil,
            levels: Set<LogLevel>? = nil,
            maxEntries: Int = 0,
            includeContext: Bool = true,
            includeDeviceInfo: Bool = false,
            fileNamePrefix: String = "swiftybeaver_logs",
            compressionEnabled: Bool = false
        ) {
            self.format = format
            self.timeRange = timeRange
            self.levels = levels
            self.maxEntries = maxEntries
            self.includeContext = includeContext
            self.includeDeviceInfo = includeDeviceInfo
            self.fileNamePrefix = fileNamePrefix
            self.compressionEnabled = compressionEnabled
        }
    }
    
    /// 导出进度信息
    public struct ExportProgress: Sendable {
        /// 已处理条目数
        public let processedEntries: Int
        
        /// 总条目数
        public let totalEntries: Int
        
        /// 当前阶段描述
        public let currentStage: String
        
        /// 进度百分比 (0.0 - 1.0)
        public var progress: Double {
            guard totalEntries > 0 else { return 0.0 }
            return Double(processedEntries) / Double(totalEntries)
        }
        
        /// 是否完成
        public var isCompleted: Bool {
            processedEntries >= totalEntries
        }
    }
    
    /// 导出结果
    public struct ExportResult: Sendable {
        /// 导出文件URL
        public let fileURL: URL
        
        /// 文件大小（字节）
        public let fileSize: Int64
        
        /// 导出条目数
        public let entryCount: Int
        
        /// 导出耗时（秒）
        public let duration: TimeInterval
        
        /// 导出格式
        public let format: ExportFormat
        
        /// 是否压缩
        public let isCompressed: Bool
    }
    
    // MARK: - Properties
    
    /// 存储协议依赖
    private let storage: StorageProtocol
    
    /// 表格格式器
    private let tableFormatter: TableFormatter
    
    /// 当前导出任务数
    private var activeExportTasks: Int = 0
    
    /// 最大并发导出任务数
    private let maxConcurrentExports: Int = 2
    
    // MARK: - Initialization
    
    /// 初始化日志导出器
    /// - Parameter storage: 存储协议实现
    public init(storage: StorageProtocol) {
        self.storage = storage
        self.tableFormatter = TableFormatter()
    }
    
    // MARK: - Public Methods
    
    /// 异步导出日志数据
    /// - Parameters:
    ///   - config: 导出配置
    ///   - destinationURL: 目标文件URL（可选，默认生成临时文件）
    ///   - progressHandler: 进度回调（在主线程调用）
    /// - Returns: 导出结果
    /// - Throws: 导出过程中的错误
    public func exportLogs(
        with config: ExportConfig,
        to destinationURL: URL? = nil,
        progressHandler: (@MainActor @Sendable (ExportProgress) -> Void)? = nil
    ) async throws -> ExportResult {
        
        // 检查并发限制
        guard activeExportTasks < maxConcurrentExports else {
            throw ExportError.tooManyActiveExports
        }
        
        activeExportTasks += 1
        defer { activeExportTasks -= 1 }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 1. 构建查询条件
        let query = buildQuery(from: config)
        
        // 2. 获取总条目数（用于进度计算）
        let totalCount = try await storage.count(query)
        guard totalCount > 0 else {
            throw ExportError.noDataToExport
        }
        
        await progressHandler?(ExportProgress(
            processedEntries: 0,
            totalEntries: totalCount,
            currentStage: "正在查询数据..."
        ))
        
        // 3. 分批查询数据
        let entries = try await queryEntriesInBatches(query: query, progressHandler: progressHandler)
        
        await progressHandler?(ExportProgress(
            processedEntries: entries.count,
            totalEntries: totalCount,
            currentStage: "正在格式化数据..."
        ))
        
        // 4. 格式化数据
        let formattedContent = try await formatEntries(entries, with: config)
        
        await progressHandler?(ExportProgress(
            processedEntries: entries.count,
            totalEntries: totalCount,
            currentStage: "正在写入文件..."
        ))
        
        // 5. 生成文件URL
        let outputURL = destinationURL ?? generateFileURL(for: config)
        
        // 6. 写入文件
        try await writeToFile(content: formattedContent, url: outputURL, compressed: config.compressionEnabled)
        
        // 7. 获取文件信息
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
        let fileSize = fileAttributes[.size] as? Int64 ?? 0
        
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        
        await progressHandler?(ExportProgress(
            processedEntries: entries.count,
            totalEntries: totalCount,
            currentStage: "导出完成"
        ))
        
        return ExportResult(
            fileURL: outputURL,
            fileSize: fileSize,
            entryCount: entries.count,
            duration: duration,
            format: config.format,
            isCompressed: config.compressionEnabled
        )
    }
    
    /// 快速导出（使用默认配置）
    /// - Parameters:
    ///   - entries: 要导出的日志条目
    ///   - format: 导出格式
    /// - Returns: 导出结果
    /// - Throws: 导出错误
    public func quickExport(
        entries: [LogEntry],
        format: ExportFormat = .json
    ) async throws -> ExportResult {
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        let config = ExportConfig(format: format)
        let formattedContent = try await formatEntries(entries, with: config)
        let outputURL = generateFileURL(for: config)
        
        try await writeToFile(content: formattedContent, url: outputURL, compressed: false)
        
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
        let fileSize = fileAttributes[.size] as? Int64 ?? 0
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        
        return ExportResult(
            fileURL: outputURL,
            fileSize: fileSize,
            entryCount: entries.count,
            duration: duration,
            format: format,
            isCompressed: false
        )
    }
    
    /// 获取支持的导出格式列表
    /// - Returns: 支持的格式数组
    public func getSupportedFormats() -> [ExportFormat] {
        return ExportFormat.allCases
    }
    
    /// 估算导出文件大小
    /// - Parameters:
    ///   - entryCount: 日志条目数
    ///   - format: 导出格式
    ///   - includeContext: 是否包含上下文
    /// - Returns: 估算的文件大小（字节）
    public func estimateFileSize(
        entryCount: Int,
        format: ExportFormat,
        includeContext: Bool = true
    ) -> Int64 {
        // 基于格式的平均条目大小估算
        let baseSize: Int = {
            switch format {
            case .json: return includeContext ? 800 : 400
            case .csv: return 200
            case .tsv: return 180
            case .text: return 300
            case .markdown: return 350
            }
        }()
        
        return Int64(entryCount * baseSize)
    }
    
    // MARK: - Private Methods
    
    /// 从配置构建查询条件
    private func buildQuery(from config: ExportConfig) -> LogQuery {
        var query = LogQuery()
        
        // 时间范围过滤
        if let timeRange = config.timeRange {
            query = query.timeRange(from: timeRange.start, to: timeRange.end)
        }
        
        // 级别过滤
        if let levels = config.levels {
            query.levels = levels
        }
        
        // 排序（按时间降序）
        query = query.sortBy(.timestamp, order: .descending)
        
        // 限制条目数
        if config.maxEntries > 0 {
            query = query.limit(config.maxEntries)
        }
        
        return query
    }
    
    /// 分批查询数据条目
    private func queryEntriesInBatches(
        query: LogQuery,
        progressHandler: (@MainActor @Sendable (ExportProgress) -> Void)?
    ) async throws -> [LogEntry] {
        
        var allEntries: [LogEntry] = []
        let batchSize = 1000
        var offset = 0
        let totalCount = try await storage.count(query)
        
        while true {
            let batchQuery = query.offset(offset).limit(batchSize)
            let batchEntries = try await storage.query(batchQuery)
            
            guard !batchEntries.isEmpty else { break }
            
            allEntries.append(contentsOf: batchEntries)
            offset += batchSize
            
            // 更新进度
            await progressHandler?(ExportProgress(
                processedEntries: allEntries.count,
                totalEntries: totalCount,
                currentStage: "正在查询数据 (\(allEntries.count)/\(totalCount))..."
            ))
            
            // 如果达到最大限制，停止查询
            if let maxEntries = query.limit, allEntries.count >= maxEntries {
                break
            }
        }
        
        return allEntries
    }
    
    /// 格式化日志条目
    private func formatEntries(_ entries: [LogEntry], with config: ExportConfig) async throws -> Data {
        switch config.format {
        case .json:
            return try await formatAsJSON(entries, config: config)
        case .csv:
            return try await formatAsCSV(entries, config: config)
        case .tsv:
            return try await formatAsTSV(entries, config: config)
        case .text:
            return try await formatAsText(entries, config: config)
        case .markdown:
            return try await formatAsMarkdown(entries, config: config)
        }
    }
    
    /// JSON格式化
    private func formatAsJSON(_ entries: [LogEntry], config: ExportConfig) async throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        
        let exportData: [String: Any] = [
            "metadata": [
                "exportTime": ISO8601DateFormatter().string(from: Date()),
                "entryCount": entries.count,
                "format": config.format.rawValue,
                "includeContext": config.includeContext,
                "includeDeviceInfo": config.includeDeviceInfo
            ],
            "entries": entries.map { entry in
                var dict = entry.toDictionary()
                
                // 根据配置过滤数据
                if !config.includeContext {
                    dict.removeValue(forKey: "context")
                }
                
                if !config.includeDeviceInfo {
                    dict.removeValue(forKey: "deviceInfo")
                }
                
                return dict
            }
        ]
        
        return try JSONSerialization.data(withJSONObject: exportData, options: [.prettyPrinted, .sortedKeys])
    }
    
    /// CSV格式化
    private func formatAsCSV(_ entries: [LogEntry], config: ExportConfig) async throws -> Data {
        var csvContent = ""
        
        // CSV头部
        var headers = ["timestamp", "level", "message", "file", "function", "line", "thread", "process"]
        
        if config.includeContext {
            headers.append(contentsOf: ["userId", "sessionId", "requestId"])
        }
        
        if config.includeDeviceInfo {
            headers.append(contentsOf: ["deviceName", "systemVersion"])
        }
        
        csvContent += headers.joined(separator: ",") + "\n"
        
        // CSV数据行
        for entry in entries {
            var row: [String] = [
                ISO8601DateFormatter().string(from: entry.timestamp),
                entry.level.name,
                escapeCSVValue(entry.message),
                escapeCSVValue(entry.fileName),
                escapeCSVValue(entry.functionName),
                "\(entry.line)",
                escapeCSVValue(entry.threadId),
                "\(entry.processId)"
            ]
            
            if config.includeContext {
                let context = entry.context
                row.append(contentsOf: [
                    escapeCSVValue(context?.userId ?? ""),
                    escapeCSVValue(context?.sessionId ?? ""),
                    escapeCSVValue(context?.requestId ?? "")
                ])
            }
            
            if config.includeDeviceInfo {
                let deviceInfo = entry.deviceInfo
                row.append(contentsOf: [
                    escapeCSVValue(deviceInfo?.deviceName ?? ""),
                    escapeCSVValue(deviceInfo?.systemVersion ?? "")
                ])
            }
            
            csvContent += row.joined(separator: ",") + "\n"
        }
        
        return csvContent.data(using: .utf8) ?? Data()
    }
    
    /// TSV格式化
    private func formatAsTSV(_ entries: [LogEntry], config: ExportConfig) async throws -> Data {
        let csvData = try await formatAsCSV(entries, config: config)
        let csvString = String(data: csvData, encoding: .utf8) ?? ""
        let tsvString = csvString.replacingOccurrences(of: ",", with: "\t")
        return tsvString.data(using: .utf8) ?? Data()
    }
    
    /// 文本格式化
    private func formatAsText(_ entries: [LogEntry], config: ExportConfig) async throws -> Data {
        var textContent = "SwiftyBeaver日志导出\n"
        textContent += "导出时间: \(ISO8601DateFormatter().string(from: Date()))\n"
        textContent += "条目数量: \(entries.count)\n"
        textContent += String(repeating: "=", count: 50) + "\n\n"
        
        for entry in entries {
            textContent += "[\(entry.formattedTimestamp)] \(entry.level.name.uppercased()): \(entry.message)\n"
            textContent += "位置: \(entry.fileName):\(entry.line) in \(entry.functionName)\n"
            textContent += "线程: \(entry.threadId), 进程: \(entry.processId)\n"
            
            if config.includeContext, let context = entry.context {
                if let userId = context.userId {
                    textContent += "用户: \(userId)\n"
                }
                if let sessionId = context.sessionId {
                    textContent += "会话: \(sessionId)\n"
                }
            }
            
            textContent += String(repeating: "-", count: 30) + "\n"
        }
        
        return textContent.data(using: .utf8) ?? Data()
    }
    
    /// Markdown格式化
    private func formatAsMarkdown(_ entries: [LogEntry], config: ExportConfig) async throws -> Data {
        let tableConfig = TableFormatter.TableConfig(
            style: .markdown,
            maxRows: entries.count
        )
        let formatter = TableFormatter(config: tableConfig)
        let tableContent = formatter.formatTable(entries)
        
        var markdownContent = "# SwiftyBeaver日志导出\n\n"
        markdownContent += "**导出时间**: \(ISO8601DateFormatter().string(from: Date()))\n\n"
        markdownContent += "**条目数量**: \(entries.count)\n\n"
        markdownContent += "## 日志数据\n\n"
        markdownContent += tableContent
        
        return markdownContent.data(using: .utf8) ?? Data()
    }
    
    /// 生成文件URL
    private func generateFileURL(for config: ExportConfig) -> URL {
        let timestamp = DateFormatter().apply {
            $0.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        }.string(from: Date())
        
        let fileName = "\(config.fileNamePrefix)_\(timestamp).\(config.format.fileExtension)"
        
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsURL.appendingPathComponent(fileName)
    }
    
    /// 写入文件
    private func writeToFile(content: Data, url: URL, compressed: Bool) async throws {
        if compressed {
            // 使用压缩写入
            let compressedData = try compressData(content)
            try compressedData.write(to: url)
        } else {
            // 直接写入
            try content.write(to: url)
        }
    }
    
    /// 压缩数据
    private func compressData(_ data: Data) throws -> Data {
        return try (data as NSData).compressed(using: .zlib) as Data
    }
    
    /// 转义CSV值
    private func escapeCSVValue(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}

// MARK: - Error Types

/// 导出错误
public enum ExportError: LocalizedError, Sendable {
    case noDataToExport
    case invalidConfiguration
    case tooManyActiveExports
    case fileWriteError(String)
    case compressionError(String)
    case formatError(String)
    
    public var errorDescription: String? {
        switch self {
        case .noDataToExport:
            return "没有可导出的数据"
        case .invalidConfiguration:
            return "导出配置无效"
        case .tooManyActiveExports:
            return "当前有太多活跃的导出任务，请稍后重试"
        case .fileWriteError(let message):
            return "文件写入失败: \(message)"
        case .compressionError(let message):
            return "数据压缩失败: \(message)"
        case .formatError(let message):
            return "数据格式化失败: \(message)"
        }
    }
}

// MARK: - Extensions

private extension DateFormatter {
    func apply(_ closure: (DateFormatter) -> Void) -> DateFormatter {
        closure(self)
        return self
    }
}
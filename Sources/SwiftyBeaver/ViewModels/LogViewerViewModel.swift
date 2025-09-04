//
//  LogViewerViewModel.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation
import Combine
import SwiftUI

/// 日志查看器视图模型，负责管理UI状态和用户交互
/// 
/// 遵循MVVM架构模式：视图状态管理与业务逻辑分离
/// 使用@MainActor确保UI更新的线程安全性
/// 集成LogStreamManager提供实时数据绑定
@available(iOS 15.0, macOS 12.0, *)
@MainActor
public final class LogViewerViewModel: ObservableObject {
    
    // MARK: - Published Properties (UI绑定)
    
    /// 当前显示的日志条目
    @Published public private(set) var logEntries: [LogEntry] = []
    
    /// 过滤后的日志条目（用于搜索和筛选）
    @Published public private(set) var filteredEntries: [LogEntry] = []
    
    /// 搜索关键词
    @Published public var searchText: String = ""
    
    /// 当前选择的日志级别过滤器
    @Published public var selectedLevels: Set<LogLevel> = Set(LogLevel.allCases)
    
    /// 时间范围过滤器
    @Published public var timeRange: DateInterval? = nil
    
    /// 是否启用实时更新
    @Published public var isLiveUpdateEnabled: Bool = true
    
    /// 是否正在加载数据
    @Published public var isLoading: Bool = false
    
    /// 错误信息
    @Published public var errorMessage: String? = nil
    
    /// 当前选中的日志条目
    @Published public var selectedEntry: LogEntry? = nil
    
    /// 显示模式（列表/表格）
    @Published public var displayMode: DisplayMode = .list
    
    /// 排序配置
    @Published public var sortField: SortField = .timestamp
    @Published public var sortOrder: SortOrder = .descending
    
    /// 虚拟滚动状态
    @Published public private(set) var virtualScrollState = VirtualScrollState()
    
    // MARK: - Private Properties
    
    /// 流管理器依赖（依赖注入）
    private let streamManager: LogStreamManager
    
    /// 订阅管理器
    private var cancellables = Set<AnyCancellable>()
    
    /// 分页管理器
    private var paginationManager = PaginationManager()
    
    /// 搜索防抖计时器
    private var searchDebounceTimer: Timer?
    
    /// 富文本格式器
    private let richTextFormatter = RichTextFormatter()
    
    /// 表格格式器
    private let tableFormatter = TableFormatter()
    
    /// 缓存管理器
    private var cacheManager = LogCacheManager()
    
    // MARK: - Initialization
    
    /// 初始化视图模型
    /// - Parameter streamManager: 日志流管理器
    public init(streamManager: LogStreamManager) {
        self.streamManager = streamManager
        setupBindings()
        setupReactiveUpdates()
    }
    
    // MARK: - Public Methods
    
    /// 开始数据加载
    public func startLoading() async {
        isLoading = true
        errorMessage = nil
        
        do {
            try await streamManager.startStreaming()
            await loadInitialData()
        } catch {
            errorMessage = "数据加载失败: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
    
    /// 停止数据加载
    public func stopLoading() async {
        await streamManager.stopStreaming()
        cancellables.removeAll()
    }
    
    /// 手动刷新数据
    public func refresh() async {
        await performQuery()
    }
    
    /// 应用过滤条件
    public func applyFilters() {
        Task {
            await performQuery()
        }
    }
    
    /// 清除所有过滤条件
    public func clearFilters() {
        searchText = ""
        selectedLevels = Set(LogLevel.allCases)
        timeRange = nil
        
        Task {
            await performQuery()
        }
    }
    
    /// 选择日志条目
    /// - Parameter entry: 要选择的日志条目
    public func selectEntry(_ entry: LogEntry) {
        selectedEntry = entry
    }
    
    /// 复制日志条目到剪贴板
    /// - Parameter entry: 要复制的日志条目
    public func copyEntry(_ entry: LogEntry, format: CopyFormat = .default) {
        let content = formatEntryForCopy(entry, format: format)
        
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = content
        #endif
    }
    
    /// 加载更多数据（分页）
    public func loadMoreData() async {
        guard paginationManager.canLoadMore else { return }
        
        let nextQuery = buildCurrentQuery()
            .offset(paginationManager.currentOffset)
            .limit(paginationManager.pageSize)
        
        await streamManager.performQuery(nextQuery)
        paginationManager.incrementPage()
    }
    
    /// 跳转到特定时间
    /// - Parameter date: 目标时间
    public func jumpToTime(_ date: Date) async {
        let query = buildCurrentQuery()
            .timeRange(from: date.addingTimeInterval(-3600), to: date.addingTimeInterval(3600))
            .sortBy(.timestamp, order: .ascending)
        
        await streamManager.performQuery(query)
    }
    
    /// 获取格式化的日志条目
    /// - Parameters:
    ///   - entry: 日志条目
    ///   - style: 格式化样式
    /// - Returns: 格式化后的内容
    public func getFormattedEntry(_ entry: LogEntry, style: FormattingStyle) -> Any {
        switch style {
        case .plain:
            return entry.formatted()
        case .rich:
            if #available(iOS 15.0, macOS 12.0, *) {
                return richTextFormatter.formatAttributed(entry)
            } else {
                return entry.formatted()
            }
        case .compact:
            if #available(iOS 15.0, macOS 12.0, *) {
                return richTextFormatter.formatCompact(entry)
            } else {
                return entry.formatted(with: .compact)
            }
        }
    }
    
    // MARK: - Virtual Scrolling Support
    
    /// 更新可见范围（虚拟滚动）
    /// - Parameter visibleRange: 当前可见的条目范围
    public func updateVisibleRange(_ visibleRange: Range<Int>) {
        virtualScrollState.visibleRange = visibleRange
        
        // 预加载逻辑
        if let lastVisibleIndex = visibleRange.last,
           lastVisibleIndex > filteredEntries.count - 10 {
            Task {
                await loadMoreData()
            }
        }
    }
    
    /// 估算条目高度（用于虚拟滚动）
    /// - Parameter entry: 日志条目
    /// - Returns: 预估高度
    public func estimateEntryHeight(_ entry: LogEntry) -> CGFloat {
        let baseHeight: CGFloat = 44
        let messageLines = ceil(Double(entry.message.count) / 80.0)
        return baseHeight + CGFloat(messageLines - 1) * 18
    }
    
    // MARK: - Private Methods
    
    /// 设置数据绑定
    private func setupBindings() {
        // 订阅查询结果
        streamManager.queryResultsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] entries in
                self?.handleQueryResults(entries)
            }
            .store(in: &cancellables)
        
        // 订阅新增条目（实时更新）
        streamManager.newEntriesPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newEntries in
                self?.handleNewEntries(newEntries)
            }
            .store(in: &cancellables)
    }
    
    /// 设置响应式更新
    private func setupReactiveUpdates() {
        // 搜索文本变化时自动过滤
        $searchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                Task {
                    await self?.performQuery()
                }
            }
            .store(in: &cancellables)
        
        // 级别过滤器变化时更新
        $selectedLevels
            .dropFirst() // 跳过初始值
            .sink { [weak self] _ in
                Task {
                    await self?.performQuery()
                }
            }
            .store(in: &cancellables)
        
        // 排序变化时更新
        Publishers.CombineLatest($sortField, $sortOrder)
            .dropFirst()
            .sink { [weak self] _ in
                Task {
                    await self?.performQuery()
                }
            }
            .store(in: &cancellables)
    }
    
    /// 加载初始数据
    private func loadInitialData() async {
        let initialQuery = LogQuery()
            .sortBy(.timestamp, order: .descending)
            .limit(paginationManager.pageSize)
        
        await streamManager.performQuery(initialQuery)
    }
    
    /// 处理查询结果
    private func handleQueryResults(_ entries: [LogEntry]) {
        // 更新主数据源
        if paginationManager.currentPage == 0 {
            logEntries = entries
        } else {
            // 追加分页数据
            logEntries.append(contentsOf: entries)
        }
        
        // 应用本地过滤
        applyLocalFilters()
        
        // 更新缓存
        cacheManager.updateCache(entries)
    }
    
    /// 处理新增条目（实时更新）
    private func handleNewEntries(_ newEntries: [LogEntry]) {
        guard isLiveUpdateEnabled else { return }
        
        // 插入新条目到开头（假设按时间降序排列）
        logEntries.insert(contentsOf: newEntries, at: 0)
        
        // 限制内存中的条目数量
        if logEntries.count > 10000 {
            logEntries.removeLast(logEntries.count - 10000)
        }
        
        // 重新应用过滤
        applyLocalFilters()
    }
    
    /// 执行查询
    private func performQuery() async {
        let query = buildCurrentQuery()
        paginationManager.reset() // 重置分页状态
        await streamManager.performQuery(query)
    }
    
    /// 构建当前查询条件
    private func buildCurrentQuery() -> LogQuery {
        var query = LogQuery()
        
        // 搜索关键词
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            query = query.messageContains(searchText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        
        // 级别过滤
        if selectedLevels != Set(LogLevel.allCases) {
            query.levels = selectedLevels
        }
        
        // 时间范围
        if let timeRange = timeRange {
            query = query.timeRange(from: timeRange.start, to: timeRange.end)
        }
        
        // 排序
        query = query.sortBy(sortField, order: sortOrder)
        
        // 分页
        query = query.limit(paginationManager.pageSize)
        
        return query
    }
    
    /// 应用本地过滤（在已加载数据上进行的快速过滤）
    private func applyLocalFilters() {
        filteredEntries = logEntries // 暂时不实现本地过滤，依赖服务端过滤
        updateVirtualScrollState()
    }
    
    /// 更新虚拟滚动状态
    private func updateVirtualScrollState() {
        virtualScrollState.totalItems = filteredEntries.count
        virtualScrollState.estimatedTotalHeight = CGFloat(filteredEntries.count) * 44 // 平均高度
    }
    
    /// 格式化条目用于复制
    private func formatEntryForCopy(_ entry: LogEntry, format: CopyFormat) -> String {
        switch format {
        case .default:
            return entry.formatted()
        case .json:
            return entry.toJSONString(prettyPrinted: true) ?? entry.formatted()
        case .csv:
            return "\(entry.formattedTimestamp),\(entry.level.name),\(entry.message),\(entry.fileName):\(entry.line)"
        }
    }
}

// MARK: - Supporting Types

/// 显示模式
public enum DisplayMode: String, CaseIterable, Sendable {
    case list = "列表"
    case table = "表格"
}

/// 格式化样式
public enum FormattingStyle: Sendable {
    case plain      // 纯文本
    case rich       // 富文本
    case compact    // 紧凑模式
}

/// 复制格式
public enum CopyFormat: String, CaseIterable, Sendable {
    case `default` = "默认"
    case json = "JSON"
    case csv = "CSV"
}

/// 虚拟滚动状态
public struct VirtualScrollState: Sendable {
    /// 总条目数
    public var totalItems: Int = 0
    
    /// 当前可见范围
    public var visibleRange: Range<Int> = 0..<0
    
    /// 预估总高度
    public var estimatedTotalHeight: CGFloat = 0
    
    /// 缓冲区大小（可见区域前后额外加载的条目数）
    public var bufferSize: Int = 20
}

/// 分页管理器
private class PaginationManager {
    /// 每页大小
    let pageSize: Int = 200
    
    /// 当前页码
    private(set) var currentPage: Int = 0
    
    /// 当前偏移量
    var currentOffset: Int {
        return currentPage * pageSize
    }
    
    /// 是否可以加载更多
    var canLoadMore: Bool = true
    
    /// 重置分页状态
    func reset() {
        currentPage = 0
        canLoadMore = true
    }
    
    /// 增加页码
    func incrementPage() {
        currentPage += 1
    }
    
    /// 设置加载完成
    func setLoadingComplete() {
        canLoadMore = false
    }
}

/// 日志缓存管理器
private class LogCacheManager {
    /// 最大缓存条目数
    private let maxCacheSize: Int = 5000
    
    /// 缓存的日志条目
    private var cachedEntries: [LogEntry] = []
    
    /// 更新缓存
    func updateCache(_ newEntries: [LogEntry]) {
        // 简单的LRU策略：新条目添加到前面，超出限制时移除旧条目
        cachedEntries.insert(contentsOf: newEntries, at: 0)
        
        if cachedEntries.count > maxCacheSize {
            cachedEntries.removeLast(cachedEntries.count - maxCacheSize)
        }
    }
    
    /// 清除缓存
    func clearCache() {
        cachedEntries.removeAll()
    }
}
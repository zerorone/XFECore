//
//  LogViewerView.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import SwiftUI
import Combine

/// SwiftUI日志查看器主视图，支持虚拟滚动和实时更新
/// 
/// 遵循MVVM架构：与LogViewerViewModel绑定
/// 实现虚拟滚动：优化大数据集显示性能
/// 支持搜索过滤：实时搜索和多条件筛选
@available(iOS 15.0, macOS 12.0, *)
public struct LogViewerView: View {
    
    // MARK: - Properties
    
    /// 视图模型绑定
    @ObservedObject private var viewModel: LogViewerViewModel
    
    /// 滚动位置跟踪
    @State private var scrollViewProxy: ScrollViewProxy?
    
    /// 显示搜索栏
    @State private var showingSearch: Bool = false
    
    /// 显示过滤器
    @State private var showingFilters: Bool = false
    
    /// 显示详情面板
    @State private var showingDetail: Bool = false
    
    /// 侧边栏可见性（macOS）
    #if canImport(SwiftUI) && os(macOS)
    @available(macOS 13.0, *)
    private var sidebarVisibility: NavigationSplitViewVisibility { .automatic }
    #endif
    
    /// 工具栏高度
    private let toolbarHeight: CGFloat = 44
    
    // MARK: - Initialization
    
    /// 初始化日志查看器视图
    /// - Parameter viewModel: 视图模型
    public init(viewModel: LogViewerViewModel) {
        self.viewModel = viewModel
    }
    
    // MARK: - Body
    
    public var body: some View {
        if #available(macOS 13.0, *) {
            NavigationSplitView(columnVisibility: $sidebarVisibility) {
                // 侧边栏：过滤器和统计
                sidebarContent
                    .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 300)
            } detail: {
                // 主内容区：日志列表
                mainContent
            }
            .navigationTitle("日志查看器")
            .toolbar(content: toolbarContent)
            .task {
                await viewModel.startLoading()
            }
            .onDisappear {
                Task {
                    await viewModel.stopLoading()
                }
            }
            .searchable(text: $viewModel.searchText, isPresented: $showingSearch, prompt: "搜索日志消息")
            .sheet(isPresented: $showingDetail) {
                if let selectedEntry = viewModel.selectedEntry {
                    LogDetailView(entry: selectedEntry, viewModel: viewModel)
                }
            }
        } else {
            NavigationView {
                // 侧边栏：过滤器和统计
                sidebarContent
                
                // 主内容区：日志列表
                mainContent
            }
            .navigationTitle("日志查看器")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("刷新") {
                        Task {
                            await viewModel.startLoading()
                        }
                    }
                }
            }
            .task {
                await viewModel.startLoading()
            }
            .onDisappear {
                Task {
                    await viewModel.stopLoading()
                }
            }
            .searchable(text: $viewModel.searchText, isPresented: $showingSearch, prompt: "搜索日志消息")
            .sheet(isPresented: $showingDetail) {
                if let selectedEntry = viewModel.selectedEntry {
                    LogDetailView(entry: selectedEntry, viewModel: viewModel)
                }
            }
        }
    }
    
    // MARK: - Sidebar Content
    
    @ViewBuilder
    private var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 快速统计
            quickStatsSection
            
            // 级别过滤器
            levelFilterSection
            
            // 时间范围过滤器
            timeRangeFilterSection
            
            // 操作按钮
            actionButtonsSection
            
            Spacer()
        }
        .padding()
    }
    
    @ViewBuilder
    private var quickStatsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("统计信息")
                .font(.headline)
                .foregroundColor(.primary)
            
            HStack {
                StatCard(title: "总数", value: "\(viewModel.filteredEntries.count)", color: .blue)
                StatCard(title: "错误", value: "\(viewModel.filteredEntries.filter { $0.level == .error }.count)", color: .red)
            }
            
            HStack {
                StatCard(title: "警告", value: "\(viewModel.filteredEntries.filter { $0.level == .warning }.count)", color: .orange)
                StatCard(title: "调试", value: "\(viewModel.filteredEntries.filter { $0.level == .debug }.count)", color: .green)
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(8)
    }
    
    @ViewBuilder
    private var levelFilterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("日志级别")
                .font(.headline)
            
            ForEach(LogLevel.allCases, id: \.self) { level in
                Toggle(isOn: Binding(
                    get: { viewModel.selectedLevels.contains(level) },
                    set: { isSelected in
                        if isSelected {
                            viewModel.selectedLevels.insert(level)
                        } else {
                            viewModel.selectedLevels.remove(level)
                        }
                    }
                )) {
                    HStack {
                        levelIcon(for: level)
                        Text(level.name)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var timeRangeFilterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("时间范围")
                .font(.headline)
            
            Button("最近1小时") {
                let now = Date()
                viewModel.timeRange = DateInterval(start: now.addingTimeInterval(-3600), end: now)
            }
            
            Button("最近1天") {
                let now = Date()
                viewModel.timeRange = DateInterval(start: now.addingTimeInterval(-86400), end: now)
            }
            
            Button("清除时间过滤") {
                viewModel.timeRange = nil
            }
        }
    }
    
    @ViewBuilder
    private var actionButtonsSection: some View {
        VStack(spacing: 8) {
            Button("刷新数据") {
                Task {
                    await viewModel.refresh()
                }
            }
            .buttonStyle(.bordered)
            
            Button("清除过滤") {
                viewModel.clearFilters()
            }
            .buttonStyle(.bordered)
            
            Toggle("实时更新", isOn: $viewModel.isLiveUpdateEnabled)
                .toggleStyle(.switch)
        }
    }
    
    // MARK: - Main Content
    
    @ViewBuilder
    private var mainContent: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // 工具栏
                if viewModel.displayMode == .table {
                    tableHeaderView
                        .frame(height: toolbarHeight)
                }
                
                // 内容区域
                contentArea
                    .frame(height: geometry.size.height - (viewModel.displayMode == .table ? toolbarHeight : 0))
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
    
    @ViewBuilder
    private var contentArea: some View {
        if viewModel.isLoading {
            loadingView
        } else if let errorMessage = viewModel.errorMessage {
            errorView(message: errorMessage)
        } else if viewModel.filteredEntries.isEmpty {
            emptyStateView
        } else {
            switch viewModel.displayMode {
            case .list:
                listView
            case .table:
                tableView
            }
        }
    }
    
    @ViewBuilder
    private var listView: some View {
        VirtualScrollView(
            items: viewModel.filteredEntries,
            content: { entry in
                LogEntryRow(entry: entry, viewModel: viewModel)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        viewModel.selectEntry(entry)
                        showingDetail = true
                    }
                    .contextMenu {
                        contextMenuItems(for: entry)
                    }
            }
        )
    }
    
    @ViewBuilder
    private var tableView: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(spacing: 1) {
                ForEach(viewModel.filteredEntries, id: \.id) { entry in
                    LogEntryTableRow(entry: entry, viewModel: viewModel)
                        .onTapGesture {
                            viewModel.selectEntry(entry)
                            showingDetail = true
                        }
                }
            }
        }
    }
    
    @ViewBuilder
    private var tableHeaderView: some View {
        HStack(spacing: 1) {
            TableHeaderCell(title: "时间", width: 150)
            TableHeaderCell(title: "级别", width: 80)
            TableHeaderCell(title: "消息", width: nil) // 自适应宽度
            TableHeaderCell(title: "位置", width: 200)
        }
        .background(Color.secondary.opacity(0.2))
    }
    
    @ViewBuilder
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("加载日志数据...")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    @ViewBuilder
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
            
            Text("加载失败")
                .font(.title2)
                .bold()
            
            Text(message)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button("重试") {
                Task {
                    await viewModel.startLoading()
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            
            Text("未找到日志")
                .font(.title2)
                .bold()
            
            Text("尝试调整搜索条件或过滤器")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Toolbar Content
    
    @ToolbarContentBuilder
    @available(macOS 13.0, *)
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            // 显示模式切换
            Picker("显示模式", selection: $viewModel.displayMode) {
                ForEach(DisplayMode.allCases, id: \.self) { mode in
                    Label(mode.rawValue, systemImage: mode == .list ? "list.bullet" : "tablecells")
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            
            // 搜索按钮
            Button {
                showingSearch.toggle()
            } label: {
                Image(systemName: "magnifyingglass")
            }
            
            // 过滤器按钮
            Button {
                showingFilters.toggle()
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .foregroundColor(hasActiveFilters ? .accentColor : .primary)
            }
        }
        
        ToolbarItemGroup(placement: .secondaryAction) {
            Button("导出") {
                // 导出功能将在LogExporter中实现
            }
            
            Button("设置") {
                // 设置功能
            }
        }
    }
    
    // MARK: - Context Menu
    
    @ViewBuilder
    private func contextMenuItems(for entry: LogEntry) -> some View {
        Button {
            viewModel.copyEntry(entry, format: .default)
        } label: {
            Label("复制", systemImage: "doc.on.clipboard")
        }
        
        Button {
            viewModel.copyEntry(entry, format: .json)
        } label: {
            Label("复制为JSON", systemImage: "curlybraces")
        }
        
        Button {
            viewModel.selectEntry(entry)
            showingDetail = true
        } label: {
            Label("查看详情", systemImage: "info.circle")
        }
        
        if entry.level.isError {
            Button {
                // 跳转到相关错误日志
            } label: {
                Label("查找相关错误", systemImage: "exclamationmark.triangle")
            }
        }
    }
    
    // MARK: - Helper Methods
    
    @ViewBuilder
    private func levelIcon(for level: LogLevel) -> some View {
        Image(systemName: level.systemImageName)
            .foregroundColor(level.displayColor)
    }
    
    private var hasActiveFilters: Bool {
        !viewModel.searchText.isEmpty ||
        viewModel.selectedLevels != Set(LogLevel.allCases) ||
        viewModel.timeRange != nil
    }
}

// MARK: - Supporting Views

/// 统计卡片
@available(iOS 15.0, macOS 12.0, *)
private struct StatCard: View {
    let title: String
    let value: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .center, spacing: 4) {
            Text(value)
                .font(.title2)
                .bold()
                .foregroundColor(color)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.1))
        .cornerRadius(6)
    }
}

/// 表格头部单元格
@available(iOS 15.0, macOS 12.0, *)
private struct TableHeaderCell: View {
    let title: String
    let width: CGFloat?
    
    var body: some View {
        Text(title)
            .font(.caption)
            .bold()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: width, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : width, alignment: .leading)
    }
}

// MARK: - LogLevel Extensions

@available(iOS 15.0, macOS 12.0, *)
private extension LogLevel {
    var systemImageName: String {
        switch self {
        case .verbose: return "text.bubble"
        case .debug: return "ladybug"
        case .info: return "info.circle"
        case .warning: return "exclamationmark.triangle"
        case .error: return "xmark.circle"
        case .critical: return "exclamationmark.octagon"
        case .fault: return "exclamationmark.square"
        }
    }
    
    var displayColor: Color {
        switch self {
        case .verbose: return .secondary
        case .debug: return .blue
        case .info: return .primary
        case .warning: return .orange
        case .error: return .red
        case .critical: return .purple
        case .fault: return .pink
        }
    }
}

// MARK: - Preview

@available(iOS 15.0, macOS 12.0, *)
#Preview {
    LogViewerView(
        viewModel: LogViewerViewModel(
            streamManager: LogStreamManager(storage: SQLiteStorageActor.shared)
        )
    )
}
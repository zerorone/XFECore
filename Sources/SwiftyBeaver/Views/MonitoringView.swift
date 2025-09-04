//
//  MonitoringView.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import SwiftUI
import Combine

/// 性能监控面板视图，显示实时系统性能指标
/// 
/// 遵循单一职责原则：专注于性能数据的可视化展示
/// 集成PerformanceMonitor和LogStreamManager的监控数据
/// 提供实时图表和趋势分析
@available(iOS 15.0, macOS 12.0, *)
public struct MonitoringView: View {
    
    // MARK: - Properties
    
    /// 流协调器引用（获取性能数据）
    private let coordinator: LogStreamCoordinator
    
    /// 性能数据状态
    @State private var systemHealth: SystemHealthStatus?
    
    /// 实时统计数据
    @State private var statistics: LogStatistics = LogStatistics()
    
    /// 内存使用数据
    @State private var memoryUsage: MemoryUsage = MemoryUsage(currentResultsCount: 0, cacheSize: 0, estimatedMemoryMB: 0)
    
    /// 历史性能数据（用于图表）
    @State private var performanceHistory: [PerformanceDataPoint] = []
    
    /// 自动刷新计时器
    @State private var refreshTimer: Timer?
    
    /// 是否自动刷新
    @State private var autoRefreshEnabled: Bool = true
    
    /// 刷新间隔（秒）
    @State private var refreshInterval: Double = 5.0
    
    /// 显示详细信息
    @State private var showingDetailedMetrics: Bool = false
    
    /// 警告阈值配置
    @State private var warningThresholds = UIPerformanceThresholds()
    
    // MARK: - Initialization
    
    @MainActor
    public init(coordinator: LogStreamCoordinator = .shared) {
        self.coordinator = coordinator
    }
    
    // MARK: - Body
    
    public var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // 顶部状态卡片
                systemStatusSection
                
                // 核心指标仪表板
                metricsOverviewSection
                
                // 性能图表
                performanceChartsSection
                
                // 详细指标（可展开）
                if showingDetailedMetrics {
                    detailedMetricsSection
                        .transition(.opacity.combined(with: .slide))
                }
                
                // 配置和操作
                controlsSection
            }
            .padding()
        }
        .navigationTitle("性能监控")
        .toolbar {
            toolbarContent
        }
        .onAppear {
            startMonitoring()
        }
        .onDisappear {
            stopMonitoring()
        }
        .refreshable {
            await refreshData()
        }
    }
    
    // MARK: - System Status Section
    
    @ViewBuilder
    private var systemStatusSection: some View {
        HStack(spacing: 16) {
            // 整体健康状态
            StatusCard(
                title: "系统状态",
                value: systemHealth?.isOverallHealthy == true ? "正常" : "异常",
                color: systemHealth?.isOverallHealthy == true ? .green : .red,
                icon: systemHealth?.isOverallHealthy == true ? "checkmark.circle" : "exclamationmark.triangle"
            )
            
            // 存储状态
            StatusCard(
                title: "存储",
                value: systemHealth?.isStorageHealthy == true ? "正常" : "异常",
                color: systemHealth?.isStorageHealthy == true ? .green : .orange,
                icon: "externaldrive"
            )
            
            // 内存状态
            StatusCard(
                title: "内存",
                value: systemHealth?.isMemoryHealthy == true ? "正常" : "警告",
                color: systemHealth?.isMemoryHealthy == true ? .green : .yellow,
                icon: "memorychip"
            )
        }
    }
    
    // MARK: - Metrics Overview Section
    
    @ViewBuilder
    private var metricsOverviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("核心指标")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            LazyVGrid(columns: [
                GridItem(.adaptive(minimum: 150))
            ], spacing: 12) {
                MetricCard(
                    title: "日志总数",
                    value: "\(statistics.totalCount)",
                    subtitle: "条",
                    trend: .stable,
                    color: .blue
                )
                
                MetricCard(
                    title: "今日新增",
                    value: "\(statistics.todayCount)",
                    subtitle: "条",
                    trend: .up,
                    color: .green
                )
                
                MetricCard(
                    title: "错误数量",
                    value: "\(statistics.errorCount)",
                    subtitle: "条",
                    trend: statistics.errorCount > 0 ? .down : .stable,
                    color: .red
                )
                
                MetricCard(
                    title: "查询响应",
                    value: String(format: "%.1f", statistics.averageQueryTime),
                    subtitle: "ms",
                    trend: statistics.averageQueryTime < 100 ? .stable : .up,
                    color: .purple
                )
                
                MetricCard(
                    title: "内存使用",
                    value: String(format: "%.1f", memoryUsage.estimatedMemoryMB),
                    subtitle: "MB",
                    trend: memoryUsage.isHealthy ? .stable : .up,
                    color: .orange
                )
                
                MetricCard(
                    title: "缓存条目",
                    value: "\(memoryUsage.cacheSize)",
                    subtitle: "条",
                    trend: .stable,
                    color: .cyan
                )
            }
        }
    }
    
    // MARK: - Performance Charts Section
    
    @ViewBuilder
    private var performanceChartsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("性能趋势")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            if !performanceHistory.isEmpty {
                VStack(spacing: 16) {
                    // 查询响应时间图表
                    PerformanceChart(
                        title: "查询响应时间 (ms)",
                        dataPoints: performanceHistory,
                        valueKeyPath: \.queryTime,
                        color: .blue,
                        threshold: warningThresholds.queryTimeWarning
                    )
                    .frame(height: 120)
                    
                    // 内存使用图表
                    PerformanceChart(
                        title: "内存使用 (MB)",
                        dataPoints: performanceHistory,
                        valueKeyPath: \.memoryUsage,
                        color: .orange,
                        threshold: warningThresholds.memoryWarning
                    )
                    .frame(height: 120)
                }
            } else {
                HStack {
                    Spacer()
                    VStack {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("正在收集性能数据...")
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .frame(height: 100)
            }
        }
    }
    
    // MARK: - Detailed Metrics Section
    
    @ViewBuilder
    private var detailedMetricsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("详细指标")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            if let health = systemHealth, let storageStats = health.storageStats {
                VStack(spacing: 12) {
                    DetailedMetricRow(label: "数据库大小", value: formatBytes(storageStats.storageSize))
                    DetailedMetricRow(label: "最早日志", value: formatDate(storageStats.oldestEntry))
                    DetailedMetricRow(label: "最新日志", value: formatDate(storageStats.newestEntry))
                    DetailedMetricRow(label: "平均查询时间", value: String(format: "%.2f ms", storageStats.averageQueryTime))
                    
                    if let lastOptimized = storageStats.lastOptimized {
                        DetailedMetricRow(label: "最后优化", value: formatRelativeTime(lastOptimized))
                    }
                    
                    Divider()
                    
                    Text("日志级别分布")
                        .font(.subheadline)
                        .bold()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    ForEach(LogLevel.allCases, id: \.self) { level in
                        let count = storageStats.levelCounts[level] ?? 0
                        HStack {
                            HStack {
                                Image(systemName: level.systemImageName)
                                    .foregroundColor(level.displayColor)
                                Text(level.name)
                            }
                            .frame(width: 100, alignment: .leading)
                            
                            Spacer()
                            
                            Text("\(count)")
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                }
                .padding()
                .background(Color.secondary.opacity(0.1))
                .cornerRadius(12)
            }
        }
    }
    
    // MARK: - Controls Section
    
    @ViewBuilder
    private var controlsSection: some View {
        VStack(spacing: 16) {
            HStack {
                Text("监控设置")
                    .font(.headline)
                
                Spacer()
                
                Button(showingDetailedMetrics ? "隐藏详情" : "显示详情") {
                    withAnimation(.spring()) {
                        showingDetailedMetrics.toggle()
                    }
                }
                .buttonStyle(.bordered)
            }
            
            VStack(spacing: 12) {
                HStack {
                    Toggle("自动刷新", isOn: $autoRefreshEnabled)
                        .onChange(of: autoRefreshEnabled) { enabled in
                            if enabled {
                                startAutoRefresh()
                            } else {
                                stopAutoRefresh()
                            }
                        }
                    
                    Spacer()
                }
                
                if autoRefreshEnabled {
                    HStack {
                        Text("刷新间隔")
                        Spacer()
                        Slider(value: $refreshInterval, in: 1...30, step: 1) {
                            Text("刷新间隔")
                        } minimumValueLabel: {
                            Text("1s")
                        } maximumValueLabel: {
                            Text("30s")
                        }
                        .frame(maxWidth: 200)
                        
                        Text("\(Int(refreshInterval))s")
                            .frame(width: 30)
                    }
                    .onChange(of: refreshInterval) { _ in
                        restartAutoRefresh()
                    }
                }
                
                HStack {
                    Button("立即刷新") {
                        Task {
                            await refreshData()
                        }
                    }
                    .buttonStyle(.bordered)
                    
                    Button("清除历史") {
                        performanceHistory.removeAll()
                    }
                    .buttonStyle(.bordered)
                    
                    Spacer()
                    
                    Button("导出数据") {
                        exportPerformanceData()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(12)
    }
    
    // MARK: - Toolbar Content
    
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                Task {
                    await refreshData()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            
            Button {
                showingDetailedMetrics.toggle()
            } label: {
                Image(systemName: "info.circle")
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func startMonitoring() {
        Task {
            await refreshData()
        }
        
        if autoRefreshEnabled {
            startAutoRefresh()
        }
    }
    
    private func stopMonitoring() {
        stopAutoRefresh()
    }
    
    private func startAutoRefresh() {
        stopAutoRefresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { _ in
            Task {
                await refreshData()
            }
        }
    }
    
    private func stopAutoRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }
    
    private func restartAutoRefresh() {
        if autoRefreshEnabled {
            startAutoRefresh()
        }
    }
    
    @MainActor
    private func refreshData() async {
        // 获取系统健康状况
        systemHealth = await coordinator.getHealthStatus()
        
        // 更新统计数据
        statistics = coordinator.streamManager.currentStatistics
        
        // 更新内存使用数据
        memoryUsage = coordinator.streamManager.getMemoryUsage()
        
        // 添加历史数据点
        let newDataPoint = PerformanceDataPoint(
            timestamp: Date(),
            queryTime: statistics.averageQueryTime,
            memoryUsage: memoryUsage.estimatedMemoryMB,
            entryCount: statistics.totalCount,
            errorCount: statistics.errorCount
        )
        
        performanceHistory.append(newDataPoint)
        
        // 限制历史数据量（保留最近100个点）
        if performanceHistory.count > 100 {
            performanceHistory.removeFirst()
        }
    }
    
    private func exportPerformanceData() {
        // 导出性能数据为CSV格式
        let csvContent = generatePerformanceCSV()
        
        #if canImport(AppKit)
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.commaSeparatedText]
        savePanel.nameFieldStringValue = "performance_data.csv"
        
        if savePanel.runModal() == .OK, let url = savePanel.url {
            try? csvContent.write(to: url, atomically: true, encoding: .utf8)
        }
        #endif
    }
    
    private func generatePerformanceCSV() -> String {
        var csv = "Timestamp,Query Time (ms),Memory Usage (MB),Entry Count,Error Count\n"
        
        for point in performanceHistory {
            let timestamp = ISO8601DateFormatter().string(from: point.timestamp)
            csv += "\(timestamp),\(point.queryTime),\(point.memoryUsage),\(point.entryCount),\(point.errorCount)\n"
        }
        
        return csv
    }
    
    // MARK: - Helper Methods
    
    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
    
    private func formatDate(_ date: Date?) -> String {
        guard let date = date else { return "未知" }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func formatRelativeTime(_ date: Date) -> String {
        let interval = Date().timeIntervalSince(date)
        if interval < 3600 {
            return "\(Int(interval / 60))分钟前"
        } else if interval < 86400 {
            return "\(Int(interval / 3600))小时前"
        } else {
            return "\(Int(interval / 86400))天前"
        }
    }
}

// MARK: - Supporting Types

/// 性能数据点
private struct PerformanceDataPoint {
    let timestamp: Date
    let queryTime: Double
    let memoryUsage: Double
    let entryCount: Int
    let errorCount: Int
}

/// UI性能阈值配置
private struct UIPerformanceThresholds {
    let queryTimeWarning: Double = 100.0      // 查询时间警告阈值（ms）
    let memoryWarning: Double = 50.0          // 内存使用警告阈值（MB）
    let errorRateWarning: Double = 0.01       // 错误率警告阈值（1%）
}

/// UI趋势方向
private enum UITrendDirection {
    case up, down, stable
    
    var systemImage: String {
        switch self {
        case .up: return "arrow.up.right"
        case .down: return "arrow.down.right"
        case .stable: return "minus"
        }
    }
    
    var color: Color {
        switch self {
        case .up: return .red
        case .down: return .green
        case .stable: return .secondary
        }
    }
}

// MARK: - Supporting Views

/// 状态卡片
@available(macOS 11.0, iOS 14.0, *)
private struct StatusCard: View {
    let title: String
    let value: String
    let color: Color
    let icon: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            
            Text(value)
                .font(.headline)
                .foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

/// 指标卡片
@available(macOS 11.0, iOS 14.0, *)
private struct MetricCard: View {
    let title: String
    let value: String
    let subtitle: String
    let trend: UITrendDirection
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Image(systemName: trend.systemImage)
                    .font(.caption)
                    .foregroundColor(trend.color)
            }
            
            HStack(alignment: .lastTextBaseline) {
                Text(value)
                    .font(.title2)
                    .bold()
                    .foregroundColor(color)
                
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.05))
        .cornerRadius(8)
    }
}

/// 详细指标行
private struct DetailedMetricRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(.body, design: .monospaced))
        }
    }
}

/// 性能图表
private struct PerformanceChart: View {
    let title: String
    let dataPoints: [PerformanceDataPoint]
    let valueKeyPath: KeyPath<PerformanceDataPoint, Double>
    let color: Color
    let threshold: Double
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .bold()
                
                Spacer()
                
                if let latest = dataPoints.last {
                    Text(String(format: "%.1f", latest[keyPath: valueKeyPath]))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(color)
                }
            }
            
            GeometryReader { geometry in
                Path { path in
                    guard !dataPoints.isEmpty else { return }
                    
                    let values = dataPoints.map { $0[keyPath: valueKeyPath] }
                    let maxValue = max(values.max() ?? 0, threshold)
                    let minValue = values.min() ?? 0
                    let range = maxValue - minValue
                    
                    guard range > 0 else { return }
                    
                    let stepX = geometry.size.width / CGFloat(dataPoints.count - 1)
                    
                    for (index, value) in values.enumerated() {
                        let x = CGFloat(index) * stepX
                        let y = geometry.size.height - ((value - minValue) / range) * geometry.size.height
                        
                        if index == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(color, lineWidth: 2)
                
                // 阈值线
                if threshold > 0 {
                    let values = dataPoints.map { $0[keyPath: valueKeyPath] }
                    let maxValue = max(values.max() ?? 0, threshold)
                    let minValue = values.min() ?? 0
                    let range = maxValue - minValue
                    
                    if range > 0 {
                        let thresholdY = geometry.size.height - ((threshold - minValue) / range) * geometry.size.height
                        
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: thresholdY))
                            path.addLine(to: CGPoint(x: geometry.size.width, y: thresholdY))
                        }
                        .stroke(Color.red.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [5]))
                    }
                }
            }
        }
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
        case .critical: return "xmark.circle.fill"
        case .fault: return "exclamationmark.octagon.fill"
        }
    }
    
    var displayColor: Color {
        switch self {
        case .verbose: return .secondary
        case .debug: return .blue
        case .info: return .primary
        case .warning: return .orange
        case .error: return .red
        case .critical: return .red
        case .fault: return .red
        }
    }
}

// MARK: - Preview

@available(iOS 15.0, macOS 12.0, *)
#Preview {
    NavigationView {
        MonitoringView()
    }
}
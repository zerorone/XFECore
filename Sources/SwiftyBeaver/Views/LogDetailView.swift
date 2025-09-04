//
//  LogDetailView.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import SwiftUI

/// 日志详情视图，显示单个日志条目的完整信息
/// 
/// 遵循单一职责原则：专注于日志条目的详细展示
/// 支持多种格式显示和导出功能
/// 提供丰富的交互功能和可访问性支持
@available(iOS 15.0, macOS 12.0, *)
public struct LogDetailView: View {
    
    // MARK: - Properties
    
    /// 日志条目
    let entry: LogEntry
    
    /// 视图模型引用
    let viewModel: LogViewerViewModel
    
    /// 显示模式
    @State private var displayMode: DetailDisplayMode = .formatted
    
    /// 是否显示原始数据
    @State private var showingRawData: Bool = false
    
    /// 分享表单显示状态
    @State private var showingShareSheet: Bool = false
    
    /// 复制确认状态
    @State private var showingCopyConfirmation: Bool = false
    
    /// 搜索文本（用于高亮显示）
    @State private var searchText: String = ""
    
    /// 关闭动作
    @Environment(\.dismiss) private var dismiss
    
    // MARK: - Body
    
    public var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 头部信息栏
                headerSection
                    .padding()
                    .background(Color.secondary.opacity(0.1))
                
                // 主内容区
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch displayMode {
                        case .formatted:
                            formattedContent
                        case .raw:
                            rawContent
                        case .json:
                            jsonContent
                        case .table:
                            tableContent
                        }
                    }
                    .padding()
                }
#if os(iOS)
                .background(Color(UIColor.systemBackground))
#else
                .background(Color(NSColor.controlBackgroundColor))
#endif
            }
            .navigationTitle("日志详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                toolbarContent
            }
        }
        .searchable(text: $searchText, prompt: "搜索内容")
        .sheet(isPresented: $showingShareSheet) {
            ShareSheet(items: [getShareContent()])
        }
        .alert("已复制到剪贴板", isPresented: $showingCopyConfirmation) {
            Button("确定") { }
        }
    }
    
    // MARK: - Header Section
    
    @ViewBuilder
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 级别和时间
            HStack {
                levelBadge
                
                Spacer()
                
                VStack(alignment: .trailing) {
                    Text(entry.formattedTimestamp)
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.primary)
                    
                    Text("ID: \(entry.id.prefix(8))...")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
            
            // 位置信息
            HStack {
                Image(systemName: "location")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Text("\(entry.fileName):\(entry.line) in \(entry.functionName)")
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            
            // 线程和进程信息
            HStack {
                threadProcessInfo
                
                Spacer()
                
                if let appVersion = entry.appVersion {
                    Text("v\(appVersion)")
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.2))
                        .cornerRadius(4)
                }
            }
        }
    }
    
    @ViewBuilder
    private var levelBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: entry.level.systemImageName)
                .font(.title3)
                .foregroundColor(.white)
            
            Text(entry.level.name.uppercased())
                .font(.headline)
                .foregroundColor(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(entry.level.displayColor)
        .cornerRadius(8)
    }
    
    @ViewBuilder
    private var threadProcessInfo: some View {
        HStack(spacing: 12) {
            Label(entry.threadId, systemImage: "circle.grid.2x1")
                .font(.caption)
                .foregroundColor(.secondary)
            
            Label("PID: \(entry.processId)", systemImage: "gear")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - Content Sections
    
    @ViewBuilder
    private var formattedContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 消息内容
            messageSection
            
            // 上下文信息
            if let context = entry.context {
                contextInfoSection(context)
            }
            
            // 设备信息
            if let deviceInfo = entry.deviceInfo {
                deviceInfoSection(deviceInfo)
            }
            
            // 错误详情
            if let error = entry.context?.error {
                errorDetailSection(error)
            }
        }
    }
    
    @ViewBuilder
    private var messageSection: some View {
        GroupBox("消息内容") {
            if #available(iOS 15.0, macOS 12.0, *) {
                let richTextFormatter = RichTextFormatter()
                let formattedText = richTextFormatter.formatAttributed(entry)
                
                Text(formattedText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.primary.opacity(0.05))
                    .cornerRadius(8)
            } else {
                Text(entry.message)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.primary.opacity(0.05))
                    .cornerRadius(8)
            }
        }
    }
    
    @ViewBuilder
    private func contextInfoSection(_ context: LogContext) -> some View {
        GroupBox("上下文信息") {
            VStack(spacing: 12) {
                if let userId = context.userId {
                    DetailInfoRow(icon: "person", label: "用户ID", value: userId)
                }
                
                if let sessionId = context.sessionId {
                    DetailInfoRow(icon: "clock", label: "会话ID", value: sessionId)
                }
                
                if let requestId = context.requestId {
                    DetailInfoRow(icon: "network", label: "请求ID", value: requestId)
                }
                
                if !context.customAttributes.isEmpty {
                    Divider()
                    
                    Text("自定义属性")
                        .font(.subheadline)
                        .bold()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    ForEach(Array(context.customAttributes.keys.sorted()), id: \.self) { key in
                        DetailInfoRow(icon: "tag", label: key, value: context.customAttributes[key] ?? "")
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func deviceInfoSection(_ deviceInfo: DeviceInfo) -> some View {
        GroupBox("设备信息") {
            VStack(spacing: 12) {
                DetailInfoRow(icon: "iphone", label: "设备名称", value: deviceInfo.deviceName)
                DetailInfoRow(icon: "cpu", label: "设备型号", value: deviceInfo.model)
                DetailInfoRow(icon: "gear", label: "系统版本", value: "\(deviceInfo.systemName) \(deviceInfo.systemVersion)")
                
                if let memoryInfo = deviceInfo.memoryInfo {
                    Divider()
                    
                    Text("内存信息")
                        .font(.subheadline)
                        .bold()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    memoryInfoSection(memoryInfo)
                }
            }
        }
    }
    
    @ViewBuilder
    private func memoryInfoSection(_ memoryInfo: MemoryInfo) -> some View {
        VStack(spacing: 8) {
            MemoryUsageBar(
                current: memoryInfo.currentMemoryUsage,
                peak: memoryInfo.peakMemoryUsage,
                total: memoryInfo.totalPhysicalMemory
            )
            
            HStack {
                VStack(alignment: .leading) {
                    Text("当前使用")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(formatBytes(memoryInfo.currentMemoryUsage))
                        .font(.headline)
                }
                
                Spacer()
                
                VStack(alignment: .center) {
                    Text("峰值")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(formatBytes(memoryInfo.peakMemoryUsage))
                        .font(.headline)
                }
                
                Spacer()
                
                VStack(alignment: .trailing) {
                    Text("总内存")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(formatBytes(memoryInfo.totalPhysicalMemory))
                        .font(.headline)
                }
            }
        }
    }
    
    @ViewBuilder
    private func errorDetailSection(_ error: LogError) -> some View {
        GroupBox("错误信息") {
            VStack(spacing: 12) {
                DetailInfoRow(icon: "exclamationmark.triangle", label: "错误描述", value: error.description)
                
                if let domain = error.domain {
                    DetailInfoRow(icon: "tag.square", label: "错误域", value: domain)
                }
                
                if let code = error.code {
                    DetailInfoRow(icon: "number.square", label: "错误代码", value: "\(code)")
                }
                
                if !error.userInfo.isEmpty {
                    Divider()
                    
                    Text("错误详情")
                        .font(.subheadline)
                        .bold()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    ForEach(Array(error.userInfo.keys.sorted()), id: \.self) { key in
                        DetailInfoRow(icon: "info.square", label: key, value: error.userInfo[key] ?? "")
                    }
                }
                
                if let stackTrace = error.stackTrace, !stackTrace.isEmpty {
                    Divider()
                    
                    DisclosureGroup("堆栈跟踪") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(stackTrace.indices, id: \.self) { index in
                                    HStack {
                                        Text("\(index + 1).")
                                            .font(.system(.caption2, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .frame(width: 30, alignment: .trailing)
                                        
                                        Text(stackTrace[index])
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundColor(.primary)
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 200)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.05))
                        .cornerRadius(8)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var rawContent: some View {
        GroupBox("原始数据") {
            ScrollView {
                Text(entry.formatted())
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.primary.opacity(0.05))
                    .cornerRadius(8)
            }
        }
    }
    
    @ViewBuilder
    private var jsonContent: some View {
        GroupBox("JSON格式") {
            ScrollView {
                Text(entry.toJSONString(prettyPrinted: true) ?? "JSON序列化失败")
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.primary.opacity(0.05))
                    .cornerRadius(8)
            }
        }
    }
    
    @ViewBuilder
    private var tableContent: some View {
        let tableFormatter = TableFormatter(config: .compact)
        let tableString = tableFormatter.formatTable([entry])
        
        GroupBox("表格格式") {
            ScrollView([.horizontal, .vertical]) {
                Text(tableString)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.primary.opacity(0.05))
                    .cornerRadius(8)
            }
        }
    }
    
    // MARK: - Toolbar Content
    
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            // 显示模式选择器
            Menu {
                ForEach(DetailDisplayMode.allCases, id: \.self) { mode in
                    Button {
                        displayMode = mode
                    } label: {
                        Label(mode.displayName, systemImage: mode.systemImage)
                    }
                }
            } label: {
                Image(systemName: "eye")
            }
            
            // 复制按钮
            Button {
                copyContent()
            } label: {
                Image(systemName: "doc.on.clipboard")
            }
            
            // 分享按钮
            Button {
                showingShareSheet = true
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            
            // 关闭按钮
            Button("完成") {
                dismiss()
            }
        }
    }
    
    // MARK: - Helper Methods
    
    private func copyContent() {
        let content = getShareContent()
        
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = content
        #endif
        
        showingCopyConfirmation = true
    }
    
    private func getShareContent() -> String {
        switch displayMode {
        case .formatted:
            return entry.formatted()
        case .raw:
            return entry.formatted()
        case .json:
            return entry.toJSONString(prettyPrinted: true) ?? entry.formatted()
        case .table:
            let formatter = TableFormatter(config: .compact)
            return formatter.formatTable([entry])
        }
    }
    
    private func formatBytes(_ bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .memory
        return formatter.string(fromByteCount: Int64(bytes))
    }
}

// MARK: - Supporting Types

/// 详情显示模式
public enum DetailDisplayMode: String, CaseIterable, Sendable {
    case formatted = "格式化"
    case raw = "原始"
    case json = "JSON"
    case table = "表格"
    
    var displayName: String {
        return self.rawValue
    }
    
    var systemImage: String {
        switch self {
        case .formatted: return "doc.richtext"
        case .raw: return "doc.plaintext"
        case .json: return "curlybraces"
        case .table: return "tablecells"
        }
    }
}

// MARK: - Supporting Views

/// 详情信息行
@available(iOS 15.0, macOS 12.0, *)
private struct DetailInfoRow: View {
    let icon: String
    let label: String
    let value: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundColor(.accentColor)
                .frame(width: 20)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Text(value)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// 内存使用条
@available(iOS 15.0, macOS 12.0, *)
private struct MemoryUsageBar: View {
    let current: UInt64
    let peak: UInt64
    let total: UInt64
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // 背景
                Rectangle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(height: 8)
                    .cornerRadius(4)
                
                // 当前使用量
                Rectangle()
                    .fill(Color.blue)
                    .frame(width: currentWidth(geometry.size.width), height: 8)
                    .cornerRadius(4)
                
                // 峰值标记
                Rectangle()
                    .fill(Color.orange)
                    .frame(width: 2, height: 8)
                    .offset(x: peakOffset(geometry.size.width))
            }
        }
        .frame(height: 8)
    }
    
    private func currentWidth(_ totalWidth: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        return totalWidth * CGFloat(current) / CGFloat(total)
    }
    
    private func peakOffset(_ totalWidth: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        return totalWidth * CGFloat(peak) / CGFloat(total) - 1
    }
}

/// 分享表单（iOS专用）
#if canImport(UIKit)
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#else
@available(iOS 15.0, macOS 12.0, *)
private struct ShareSheet: View {
    let items: [Any]
    
    var body: some View {
        Text("分享功能在macOS上不可用")
    }
}
#endif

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
        case .fault: return "exclamationmark.triangle.fill"
        }
    }
    
    var displayColor: Color {
        switch self {
        case .verbose: return .secondary
        case .debug: return .blue
        case .info: return .cyan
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
    let sampleEntry = LogEntry.create(
        level: .error,
        message: "网络请求失败：无法连接到服务器。这是一个详细的错误消息，包含了多种信息用于调试。",
        context: LogContext(
            userId: "user123",
            sessionId: "session456", 
            requestId: "req789",
            customAttributes: ["endpoint": "/api/users", "method": "GET"],
            error: NSError(domain: "NetworkError", code: 404, userInfo: [
                NSLocalizedDescriptionKey: "Resource not found"
            ])
        )
    )
    
    let viewModel = LogViewerViewModel(
        streamManager: LogStreamManager(storage: SQLiteStorageActor.shared)
    )
    
    return LogDetailView(entry: sampleEntry, viewModel: viewModel)
}
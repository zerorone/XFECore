//
//  LogEntryRow.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import SwiftUI

/// 日志条目行视图组件
/// 
/// 遵循单一职责原则：专注于单个日志条目的显示
/// 支持富文本格式和交互功能
/// 优化渲染性能，适用于大量条目显示
@available(iOS 15.0, macOS 12.0, *)
public struct LogEntryRow: View {
    
    // MARK: - Properties
    
    /// 日志条目数据
    let entry: LogEntry
    
    /// 视图模型引用
    let viewModel: LogViewerViewModel
    
    /// 是否选中状态
    @State private var isSelected: Bool = false
    
    /// 是否悬停状态（macOS）
    @State private var isHovered: Bool = false
    
    /// 展开状态（长消息折叠）
    @State private var isExpanded: Bool = false
    
    /// 最大消息行数（折叠状态）
    private let maxCollapsedLines: Int = 3
    
    // MARK: - Body
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 主要内容行
            mainContentRow
            
            // 展开的详细信息（可选）
            if isExpanded {
                expandedContent
                    .transition(.opacity.combined(with: .slide))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(backgroundColor)
        .overlay(
            Rectangle()
                .frame(height: 0.5)
                .foregroundColor(.secondary.opacity(0.3)),
            alignment: .bottom
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.1)) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                isSelected.toggle()
            }
        }
    }
    
    // MARK: - Main Content Row
    
    @ViewBuilder
    private var mainContentRow: some View {
        HStack(alignment: .top, spacing: 12) {
            // 级别指示器
            levelIndicator
            
            // 时间戳
            timestampSection
            
            // 主要内容
            VStack(alignment: .leading, spacing: 4) {
                // 消息内容
                messageSection
                
                // 位置信息
                locationSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            // 操作按钮
            actionButtons
        }
    }
    
    // MARK: - Level Indicator
    
    @ViewBuilder
    private var levelIndicator: some View {
        ZStack {
            Circle()
                .fill(entry.level.displayColor.opacity(0.2))
                .frame(width: 24, height: 24)
            
            Image(systemName: entry.level.systemImageName)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(entry.level.displayColor)
        }
    }
    
    // MARK: - Timestamp Section
    
    @ViewBuilder
    private var timestampSection: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(timeDisplayText)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
            
            if entry.threadId != "main" {
                Text(entry.threadId)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(3)
            }
        }
        .frame(width: 80)
    }
    
    // MARK: - Message Section
    
    @ViewBuilder
    private var messageSection: some View {
        if #available(iOS 15.0, macOS 12.0, *) {
            // 使用富文本格式
            let richTextFormatter = RichTextFormatter()
            let formattedText = richTextFormatter.formatAttributed(entry)
            
            Text(formattedText)
                .textSelection(.enabled)
                .lineLimit(isExpanded ? nil : maxCollapsedLines)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // 降级到普通文本
            Text(entry.message)
                .font(.body)
                .foregroundColor(.primary)
                .textSelection(.enabled)
                .lineLimit(isExpanded ? nil : maxCollapsedLines)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        
        // 展开/折叠按钮
        if shouldShowExpandButton {
            Button(isExpanded ? "收起" : "展开") {
                withAnimation(.spring()) {
                    isExpanded.toggle()
                }
            }
            .font(.caption)
            .foregroundColor(.accentColor)
        }
    }
    
    // MARK: - Location Section
    
    @ViewBuilder
    private var locationSection: some View {
        HStack(spacing: 8) {
            Text(entry.fileName)
                .font(.caption)
                .foregroundColor(.secondary)
            
            Text(":")
                .font(.caption)
                .foregroundColor(.secondary)
            
            Text("\(entry.line)")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
            
            Text(entry.functionName)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
    
    // MARK: - Action Buttons
    
    @ViewBuilder
    private var actionButtons: some View {
        if isHovered || isSelected {
            HStack(spacing: 4) {
                Button {
                    viewModel.copyEntry(entry)
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                
                Button {
                    viewModel.selectEntry(entry)
                } label: {
                    Image(systemName: "info.circle")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
            }
            .transition(.opacity.combined(with: .move(edge: .trailing)))
        }
    }
    
    // MARK: - Expanded Content
    
    @ViewBuilder
    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            
            // 上下文信息
            if let context = entry.context {
                contextSection(context)
            }
            
            // 设备信息
            if let deviceInfo = entry.deviceInfo {
                deviceInfoSection(deviceInfo)
            }
            
            // 错误信息
            if let error = entry.context?.error {
                errorSection(error)
            }
        }
        .padding(.top, 8)
    }
    
    @ViewBuilder
    private func contextSection(_ context: LogContext) -> some View {
        GroupBox("上下文信息") {
            VStack(alignment: .leading, spacing: 4) {
                if let userId = context.userId {
                    InfoRow(label: "用户ID", value: userId)
                }
                
                if let sessionId = context.sessionId {
                    InfoRow(label: "会话ID", value: sessionId)
                }
                
                if let requestId = context.requestId {
                    InfoRow(label: "请求ID", value: requestId)
                }
                
                if !context.customAttributes.isEmpty {
                    ForEach(Array(context.customAttributes.keys.sorted()), id: \.self) { key in
                        InfoRow(label: key, value: context.customAttributes[key] ?? "")
                    }
                }
            }
        }
        .groupBoxStyle(.automatic)
    }
    
    @ViewBuilder
    private func deviceInfoSection(_ deviceInfo: DeviceInfo) -> some View {
        GroupBox("设备信息") {
            VStack(alignment: .leading, spacing: 4) {
                InfoRow(label: "设备", value: deviceInfo.deviceName)
                InfoRow(label: "型号", value: deviceInfo.model)
                InfoRow(label: "系统", value: "\(deviceInfo.systemName) \(deviceInfo.systemVersion)")
                
                if let memoryInfo = deviceInfo.memoryInfo {
                    InfoRow(label: "内存", value: formatMemoryInfo(memoryInfo))
                }
            }
        }
        .groupBoxStyle(.automatic)
    }
    
    @ViewBuilder
    private func errorSection(_ error: LogError) -> some View {
        GroupBox("错误详情") {
            VStack(alignment: .leading, spacing: 4) {
                InfoRow(label: "描述", value: error.description)
                
                if let domain = error.domain {
                    InfoRow(label: "域", value: domain)
                }
                
                if let code = error.code {
                    InfoRow(label: "代码", value: "\(code)")
                }
                
                if !error.userInfo.isEmpty {
                    ForEach(Array(error.userInfo.keys.sorted()), id: \.self) { key in
                        InfoRow(label: key, value: error.userInfo[key] ?? "")
                    }
                }
                
                if let stackTrace = error.stackTrace {
                    DisclosureGroup("堆栈跟踪") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(stackTrace.indices, id: \.self) { index in
                                    Text(stackTrace[index])
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .frame(maxHeight: 150)
                    }
                }
            }
        }
        .groupBoxStyle(.automatic)
    }
    
    // MARK: - Computed Properties
    
    private var backgroundColor: Color {
        if isSelected {
            return .accentColor.opacity(0.1)
        } else if isHovered {
            return .primary.opacity(0.03)
        } else {
            return .clear
        }
    }
    
    private var timeDisplayText: String {
        let now = Date()
        let interval = now.timeIntervalSince(entry.timestamp)
        
        if interval < 60 {
            return "刚刚"
        } else if interval < 3600 {
            return "\(Int(interval / 60))分钟前"
        } else if interval < 86400 {
            return "\(Int(interval / 3600))小时前"
        } else {
            return entry.shortTimestamp
        }
    }
    
    private var shouldShowExpandButton: Bool {
        // 如果消息超过预估的行数，显示展开按钮
        let estimatedLines = entry.message.count / 80 + 1
        return estimatedLines > maxCollapsedLines
    }
    
    // MARK: - Helper Methods
    
    private func formatMemoryInfo(_ memoryInfo: MemoryInfo) -> String {
        let currentMB = Double(memoryInfo.currentMemoryUsage) / (1024 * 1024)
        let totalMB = Double(memoryInfo.totalPhysicalMemory) / (1024 * 1024)
        return String(format: "%.1f/%.0f MB", currentMB, totalMB)
    }
}

// MARK: - Supporting Views

/// 信息行视图
@available(iOS 15.0, macOS 12.0, *)
private struct InfoRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label + ":")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 80, alignment: .leading)
            
            Text(value)
                .font(.caption)
                .foregroundColor(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Table Row Variant

/// 表格行变体（用于表格显示模式）
@available(iOS 15.0, macOS 12.0, *)
public struct LogEntryTableRow: View {
    let entry: LogEntry
    let viewModel: LogViewerViewModel
    
    public var body: some View {
        HStack(spacing: 1) {
            // 时间列
            Text(entry.formattedTimestamp)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 150, alignment: .leading)
                .padding(.horizontal, 8)
            
            Divider()
            
            // 级别列
            HStack {
                Image(systemName: entry.level.systemImageName)
                    .foregroundColor(entry.level.displayColor)
                Text(entry.level.name)
                    .font(.caption)
            }
            .frame(width: 80, alignment: .leading)
            .padding(.horizontal, 8)
            
            Divider()
            
            // 消息列
            Text(entry.message)
                .font(.body)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
            
            Divider()
            
            // 位置列
            Text("\(entry.fileName):\(entry.line)")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 200, alignment: .leading)
                .padding(.horizontal, 8)
        }
        .frame(height: 32)
        .background(Color.primary.opacity(0.02))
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
    let sampleEntry = LogEntry.create(
        level: .warning,
        message: "这是一个示例警告消息，用于测试日志条目行的显示效果。消息可能会比较长，需要测试文本换行和展开功能。",
        context: LogContext(
            userId: "user123",
            sessionId: "session456",
            requestId: "req789"
        )
    )
    
    let viewModel = LogViewerViewModel(
        streamManager: LogStreamManager(storage: SQLiteStorageActor.shared)
    )
    
    return VStack {
        LogEntryRow(entry: sampleEntry, viewModel: viewModel)
        Divider()
        LogEntryTableRow(entry: sampleEntry, viewModel: viewModel)
    }
    .padding()
}
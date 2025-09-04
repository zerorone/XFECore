//
//  VirtualScrollView.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import SwiftUI

/// 虚拟滚动视图，优化大数据集显示性能
/// 
/// 遵循单一职责原则：专注于高性能滚动显示
/// 支持百万级数据项的流畅滚动
/// 实现视口管理和条目复用机制
@available(iOS 15.0, macOS 12.0, *)
public struct VirtualScrollView<Data, Content>: View where Data: RandomAccessCollection, Data.Element: Identifiable, Content: View {
    
    // MARK: - Properties
    
    /// 数据源
    private let items: Data
    
    /// 内容构建器
    private let content: (Data.Element) -> Content
    
    /// 预估条目高度
    private let estimatedItemHeight: CGFloat
    
    /// 可见区域缓冲大小
    private let bufferSize: Int
    
    /// 滚动位置状态
    @State private var scrollOffset: CGFloat = 0
    
    /// 容器高度
    @State private var containerHeight: CGFloat = 0
    
    /// 可见范围
    @State private var visibleRange: Range<Int> = 0..<0
    
    /// 滚动代理（内部状态）
    @State private var scrollProxy: ScrollViewProxy?
    
    // MARK: - Initialization
    
    /// 初始化虚拟滚动视图
    /// - Parameters:
    ///   - items: 数据项集合
    ///   - estimatedItemHeight: 预估条目高度
    ///   - bufferSize: 缓冲区大小（可见区域外额外渲染的条目数）
    ///   - content: 内容构建闭包
    public init(
        items: Data,
        estimatedItemHeight: CGFloat = 44,
        bufferSize: Int = 10,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.items = items
        self.estimatedItemHeight = estimatedItemHeight
        self.bufferSize = bufferSize
        self.content = content
    }
    
    // MARK: - Body
    
    public var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { reader in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 0) {
                        // 顶部占位空间
                        if visibleRange.lowerBound > 0 {
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: CGFloat(visibleRange.lowerBound) * estimatedItemHeight)
                                .id("top-spacer")
                        }
                        
                        // 可见条目
                        ForEach(visibleItems, id: \.id) { item in
                            content(item)
                                .id(item.id)
                        }
                        
                        // 底部占位空间
                        if visibleRange.upperBound < items.count {
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: CGFloat(items.count - visibleRange.upperBound) * estimatedItemHeight)
                                .id("bottom-spacer")
                        }
                    }
                    .background(
                        GeometryReader { scrollGeometry in
                            Color.clear
                                .preference(key: ScrollOffsetPreferenceKey.self, value: scrollGeometry.frame(in: .named("scroll")).origin.y)
                        }
                    )
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { offset in
                    handleScrollOffsetChange(offset, containerHeight: geometry.size.height)
                }
                .onAppear {
                    scrollProxy = reader
                    containerHeight = geometry.size.height
                    updateVisibleRange()
                }
                .onChange(of: geometry.size) { newSize in
                    containerHeight = newSize.height
                    updateVisibleRange()
                }
                .onChange(of: items.count) { _ in
                    updateVisibleRange()
                }
            }
        }
    }
    
    // MARK: - Computed Properties
    
    /// 当前可见的条目
    private var visibleItems: Data.SubSequence {
        guard !items.isEmpty && visibleRange.lowerBound < items.count else {
            return items[items.startIndex..<items.startIndex]
        }
        
        let startIndex = items.index(items.startIndex, offsetBy: visibleRange.lowerBound, limitedBy: items.endIndex) ?? items.startIndex
        let endIndex = items.index(items.startIndex, offsetBy: min(visibleRange.upperBound, items.count), limitedBy: items.endIndex) ?? items.endIndex
        
        return items[startIndex..<endIndex]
    }
    
    // MARK: - Private Methods
    
    /// 处理滚动偏移变化
    /// - Parameters:
    ///   - offset: 新的滚动偏移
    ///   - containerHeight: 容器高度
    private func handleScrollOffsetChange(_ offset: CGFloat, containerHeight: CGFloat) {
        scrollOffset = -offset // 转换为正值
        updateVisibleRange()
    }
    
    /// 更新可见范围
    private func updateVisibleRange() {
        guard containerHeight > 0 && estimatedItemHeight > 0 else { return }
        
        // 计算可见区域的起始和结束索引
        let visibleStartFloat = max(0, scrollOffset / estimatedItemHeight)
        let visibleEndFloat = (scrollOffset + containerHeight) / estimatedItemHeight
        
        let visibleStart = Int(floor(visibleStartFloat))
        let visibleEnd = Int(ceil(visibleEndFloat))
        
        // 添加缓冲区
        let bufferedStart = max(0, visibleStart - bufferSize)
        let bufferedEnd = min(items.count, visibleEnd + bufferSize)
        
        let newRange = bufferedStart..<bufferedEnd
        
        // 只有范围真正变化时才更新
        if newRange != visibleRange {
            visibleRange = newRange
        }
    }
    
    // MARK: - Public Methods
    
    /// 滚动到指定项目
    /// - Parameters:
    ///   - item: 目标项目
    ///   - anchor: 对齐方式
    public func scrollTo<ID>(_ id: ID, anchor: UnitPoint = .top) where ID : Hashable {
        scrollProxy?.scrollTo(id, anchor: anchor)
    }
    
    /// 滚动到指定索引
    /// - Parameters:
    ///   - index: 目标索引
    ///   - anchor: 对齐方式
    public func scrollToIndex(_ index: Int, anchor: UnitPoint = .top) {
        guard index >= 0 && index < items.count else { return }
        
        let targetItem = items[items.index(items.startIndex, offsetBy: index)]
        scrollProxy?.scrollTo(targetItem.id, anchor: anchor)
    }
}

// MARK: - Preference Key

/// 滚动偏移首选项键
private struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Enhanced Virtual Scroll View

/// 增强的虚拟滚动视图，支持动态高度估算
@available(iOS 15.0, macOS 12.0, *)
public struct EnhancedVirtualScrollView<Data, Content>: View where Data: RandomAccessCollection, Data.Element: Identifiable, Content: View {
    
    // MARK: - Properties
    
    private let items: Data
    private let content: (Data.Element) -> Content
    private let estimateHeight: (Data.Element) -> CGFloat
    private let bufferSize: Int
    
    @State private var scrollOffset: CGFloat = 0
    @State private var containerHeight: CGFloat = 0
    @State private var visibleRange: Range<Int> = 0..<0
    @State private var measuredHeights: [AnyHashable: CGFloat] = [:]
    @State private var scrollProxy: ScrollViewProxy?
    
    // MARK: - Initialization
    
    public init(
        items: Data,
        bufferSize: Int = 10,
        estimateHeight: @escaping (Data.Element) -> CGFloat,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.items = items
        self.bufferSize = bufferSize
        self.estimateHeight = estimateHeight
        self.content = content
    }
    
    // MARK: - Body
    
    public var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { reader in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 0) {
                        // 顶部占位
                        if visibleRange.lowerBound > 0 {
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: topSpacerHeight)
                                .id("top-spacer")
                        }
                        
                        // 可见内容
                        ForEach(visibleItems, id: \.id) { item in
                            content(item)
                                .background(
                                    GeometryReader { contentGeometry in
                                        Color.clear
                                            .onAppear {
                                                measuredHeights[item.id] = contentGeometry.size.height
                                            }
                                    }
                                )
                                .id(item.id)
                        }
                        
                        // 底部占位
                        if visibleRange.upperBound < items.count {
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: bottomSpacerHeight)
                                .id("bottom-spacer")
                        }
                    }
                    .background(
                        GeometryReader { scrollGeometry in
                            Color.clear
                                .preference(key: ScrollOffsetPreferenceKey.self, value: scrollGeometry.frame(in: .named("scroll")).origin.y)
                        }
                    )
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { offset in
                    handleScrollOffsetChange(offset, containerHeight: geometry.size.height)
                }
                .onAppear {
                    scrollProxy = reader
                    containerHeight = geometry.size.height
                    updateVisibleRange()
                }
                .onChange(of: geometry.size) { newSize in
                    containerHeight = newSize.height
                    updateVisibleRange()
                }
                .onChange(of: items.count) { _ in
                    updateVisibleRange()
                }
            }
        }
    }
    
    // MARK: - Computed Properties
    
    private var visibleItems: ArraySlice<Data.Element> {
        guard !items.isEmpty && visibleRange.lowerBound < items.count else {
            return ArraySlice<Data.Element>()
        }
        
        let startIndex = items.index(items.startIndex, offsetBy: visibleRange.lowerBound, limitedBy: items.endIndex) ?? items.startIndex
        let endIndex = items.index(items.startIndex, offsetBy: min(visibleRange.upperBound, items.count), limitedBy: items.endIndex) ?? items.endIndex
        
        return ArraySlice(items[startIndex..<endIndex])
    }
    
    private var topSpacerHeight: CGFloat {
        var height: CGFloat = 0
        let startIndex = items.startIndex
        let endIndex = items.index(startIndex, offsetBy: visibleRange.lowerBound, limitedBy: items.endIndex) ?? items.endIndex
        
        for i in items[startIndex..<endIndex] {
            height += measuredHeights[i.id] ?? estimateHeight(i)
        }
        
        return height
    }
    
    private var bottomSpacerHeight: CGFloat {
        var height: CGFloat = 0
        let startIndex = items.index(items.startIndex, offsetBy: visibleRange.upperBound, limitedBy: items.endIndex) ?? items.endIndex
        
        for i in items[startIndex..<items.endIndex] {
            height += measuredHeights[i.id] ?? estimateHeight(i)
        }
        
        return height
    }
    
    // MARK: - Private Methods
    
    private func handleScrollOffsetChange(_ offset: CGFloat, containerHeight: CGFloat) {
        scrollOffset = -offset
        updateVisibleRange()
    }
    
    private func updateVisibleRange() {
        guard containerHeight > 0 else { return }
        
        // 使用累计高度计算可见范围
        var accumulatedHeight: CGFloat = 0
        var startIndex = 0
        var endIndex = items.count
        
        // 找到起始索引
        for (index, item) in items.enumerated() {
            let itemHeight = measuredHeights[item.id] ?? estimateHeight(item)
            if accumulatedHeight + itemHeight > scrollOffset {
                startIndex = index
                break
            }
            accumulatedHeight += itemHeight
        }
        
        // 找到结束索引
        accumulatedHeight = 0
        for (index, item) in items.enumerated() {
            if index < startIndex { continue }
            
            let itemHeight = measuredHeights[item.id] ?? estimateHeight(item)
            accumulatedHeight += itemHeight
            
            if accumulatedHeight > containerHeight + scrollOffset {
                endIndex = index + 1
                break
            }
        }
        
        // 添加缓冲区
        let bufferedStart = max(0, startIndex - bufferSize)
        let bufferedEnd = min(items.count, endIndex + bufferSize)
        
        let newRange = bufferedStart..<bufferedEnd
        
        if newRange != visibleRange {
            visibleRange = newRange
        }
    }
}

// MARK: - Performance Metrics

/// 虚拟滚动性能指标
public struct VirtualScrollMetrics {
    /// 当前可见条目数
    public let visibleItemCount: Int
    
    /// 总条目数
    public let totalItemCount: Int
    
    /// 内存中渲染的条目数（包含缓冲区）
    public let renderedItemCount: Int
    
    /// 滚动位置（0-1之间）
    public let scrollPosition: Double
    
    /// 估计的内存使用率
    public var memoryEfficiency: Double {
        guard totalItemCount > 0 else { return 1.0 }
        return 1.0 - Double(renderedItemCount) / Double(totalItemCount)
    }
}

// MARK: - Preview

@available(iOS 15.0, macOS 12.0, *)
#Preview {
    struct SampleItem: Identifiable {
        let id = UUID()
        let text: String
    }
    
    let sampleItems = (0..<10000).map { SampleItem(text: "Item \($0)") }
    
    return VirtualScrollView(items: sampleItems) { item in
        Text(item.text)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.gray.opacity(0.1))
    }
}
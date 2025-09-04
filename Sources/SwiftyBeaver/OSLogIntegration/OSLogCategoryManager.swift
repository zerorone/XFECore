//
//  OSLogCategoryManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 27.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// OSLog智能分类管理器，负责动态生成和管理日志分类
/// 
/// 设计理念：
/// - 单一职责原则：专门负责分类生成、缓存和管理
/// - 开闭原则：支持自定义分类规则扩展
/// - 里氏替换原则：实现了OSLogCategoryManagerProtocol协议
/// - 接口隔离原则：只包含分类管理相关的方法
/// - 依赖倒置原则：依赖协议抽象而非具体实现
/// 
/// 功能特性：
/// - 基于文件路径、函数名、上下文的智能分类
/// - LRU缓存机制，提高分类生成性能
/// - 自定义分类规则注册和匹配
/// - 内存管理和清理机制
/// - Console.app友好的分类命名
@available(iOS 14.0, macOS 11.0, tvOS 14.0, watchOS 7.0, *)
public actor OSLogCategoryManager: @preconcurrency OSLogCategoryManagerProtocol {
    
    // MARK: - Configuration Properties
    
    /// 最大分类数量（防止内存无限增长）
    private let maxCategories: Int
    
    /// 默认分类名称
    private let defaultCategory: String = "General"
    
    // MARK: - Internal State
    
    /// 分类缓存：[上下文哈希: 分类名称]
    /// 使用LRU策略管理缓存，提高重复访问性能
    private var categoryCache: CategoryLRUCache<Int, String>
    
    /// 自定义分类规则：[规则优先级: (分类名, 匹配模式)]
    /// 优先级高的规则优先匹配，支持用户自定义分类逻辑
    private var customRules: [(priority: Int, category: String, pattern: CategoryPattern)] = []
    
    /// 活跃分类集合，用于统计和管理
    private var activeCategories: Set<String> = []
    
    /// 分类使用统计：[分类名: 使用次数]
    /// 用于清理未使用分类和性能分析
    private var categoryUsageStats: [String: Int] = [:]
    
    /// 最后清理时间，用于定期清理策略
    private var lastCleanupTime: Date = Date()
    
    /// 清理间隔（秒）
    private let cleanupInterval: TimeInterval = 300 // 5分钟
    
    // MARK: - Initialization
    
    /// 初始化分类管理器
    /// - Parameters:
    ///   - maxCategories: 最大分类数量，默认50
    ///   - cacheSize: 缓存大小，默认为最大分类数的2倍
    public init(maxCategories: Int = 50, cacheSize: Int? = nil) {
        self.maxCategories = maxCategories
        self.categoryCache = CategoryLRUCache<Int, String>(capacity: cacheSize ?? maxCategories * 2)
        
        // 注册默认分类规则（异步执行）
        Task { [weak self] in
            await self?.registerDefaultRules()
        }
    }
    
    // MARK: - Core Category Management
    
    /// 快速获取分类（同步版本，用于协议兼容）
    /// 提供基本的分类逻辑，不使用缓存或统计，适用于需要同步调用的场景
    /// - Parameters:
    ///   - context: 日志上下文（文件路径、函数名等）
    ///   - entry: 日志条目，用于更细粒度的分类判断
    /// - Returns: 分类名称
    nonisolated public func getCategorySync(for context: LoggingContext, entry: LogEntry) -> String {
        // 基于日志级别的快速分类
        if entry.level.isError {
            return "Errors"
        }
        
        // 基于文件路径的简单匹配
        let filePath = context.filePath.lowercased()
        let functionName = context.functionName.lowercased()
        
        // 网络相关
        if filePath.contains("network") || filePath.contains("http") || functionName.contains("network") {
            return "Network"
        }
        
        // UI相关
        if filePath.contains("view") || filePath.contains("ui") || functionName.contains("view") {
            return "UI"
        }
        
        // 数据库相关
        if filePath.contains("database") || filePath.contains("sql") || functionName.contains("sql") {
            return "Database"
        }
        
        // 存储相关
        if filePath.contains("storage") || filePath.contains("cache") || filePath.contains("file") {
            return "Storage"
        }
        
        // 配置相关
        if filePath.contains("config") || filePath.contains("settings") {
            return "Configuration"
        }
        
        // 测试相关
        if filePath.contains("test") || functionName.hasPrefix("test") {
            return "Testing"
        }
        
        // 性能监控相关
        if filePath.contains("performance") || filePath.contains("monitor") {
            return "Performance"
        }
        
        // 根据模块名生成分类
        if !context.moduleName.isEmpty {
            return context.moduleName
        }
        
        // 默认分类
        return defaultCategory
    }
    
    /// 为指定上下文和日志条目获取分类（完整版本，支持缓存和统计）
    /// - Parameters:
    ///   - context: 日志上下文（文件路径、函数名等）
    ///   - entry: 日志条目，用于更细粒度的分类判断
    /// - Returns: 分类名称
    public func getCategory(for context: LoggingContext, entry: LogEntry) -> String {
        let contextHash = context.hashValue
        
        // 首先检查缓存
        if let cachedCategory = categoryCache.get(contextHash) {
            updateCategoryStats(cachedCategory)
            return cachedCategory
        }
        
        // 生成新的分类
        let category = generateCategory(for: context, entry: entry)
        
        // 缓存结果
        categoryCache.set(contextHash, value: category)
        
        // 更新统计和活跃分类
        activeCategories.insert(category)
        updateCategoryStats(category)
        
        // 检查是否需要清理
        checkAndPerformCleanup()
        
        return category
    }
    
    /// 注册自定义分类规则
    /// - Parameters:
    ///   - category: 分类名称
    ///   - pattern: 匹配模式
    public func registerCategory(_ category: String, for pattern: CategoryPattern) {
        registerCategory(category, for: pattern, priority: 100)
    }
    
    /// 注册自定义分类规则（内部方法，支持优先级）
    /// - Parameters:
    ///   - category: 分类名称
    ///   - pattern: 匹配模式
    ///   - priority: 规则优先级，数值越高优先级越高
    internal func registerCategory(_ category: String, for pattern: CategoryPattern, priority: Int) {
        let newRule = (priority: priority, category: category, pattern: pattern)
        
        // 找到插入位置（降序排列，高优先级在前）
        let insertIndex = customRules.firstIndex { $0.priority < priority } ?? customRules.count
        customRules.insert(newRule, at: insertIndex)
        
        // 清空相关缓存，因为规则改变了
        categoryCache.removeAll()
    }
    
    /// 清理未使用的分类缓存
    /// 移除长时间未使用的分类，释放内存
    public func cleanupUnusedCategories() {
        let now = Date()
        lastCleanupTime = now
        
        // 清理使用频率低的分类
        let threshold = calculateUsageThreshold()
        let categoriesToRemove = categoryUsageStats.compactMap { (category, count) in
            count < threshold ? category : nil
        }
        
        for category in categoriesToRemove {
            activeCategories.remove(category)
            categoryUsageStats.removeValue(forKey: category)
        }
        
        // 清理缓存中的无效条目
        categoryCache.removeIf { _, value in
            categoriesToRemove.contains(value)
        }
        
        // 如果分类数量仍然超出限制，强制清理最少使用的分类
        if activeCategories.count > maxCategories {
            performForcefulCleanup()
        }
    }
    
    /// 获取所有活跃分类
    /// - Returns: 当前所有活跃分类的集合
    public func getActiveCategories() -> Set<String> {
        return activeCategories
    }
    
    // MARK: - Private Helper Methods
    
    /// 注册默认分类规则
    /// 这些规则提供了基础的智能分类逻辑
    private func registerDefaultRules() {
        // 网络相关
        registerCategory("Network", for: .filePathContains("Network"), priority: 200)
        registerCategory("Network", for: .filePathContains("HTTP"), priority: 200)
        registerCategory("Network", for: .functionPrefix("network"), priority: 180)
        registerCategory("Network", for: .functionPrefix("fetch"), priority: 180)
        registerCategory("Network", for: .functionPrefix("upload"), priority: 180)
        registerCategory("Network", for: .functionPrefix("download"), priority: 180)
        
        // 数据库相关
        registerCategory("Database", for: .filePathContains("Database"), priority: 200)
        registerCategory("Database", for: .filePathContains("CoreData"), priority: 200)
        registerCategory("Database", for: .filePathContains("SQLite"), priority: 200)
        registerCategory("Database", for: .functionPrefix("save"), priority: 160)
        registerCategory("Database", for: .functionPrefix("load"), priority: 160)
        registerCategory("Database", for: .functionPrefix("query"), priority: 160)
        
        // UI相关
        registerCategory("UI", for: .filePathContains("View"), priority: 190)
        registerCategory("UI", for: .filePathContains("Controller"), priority: 190)
        registerCategory("UI", for: .className("UIViewController"), priority: 180)
        registerCategory("UI", for: .functionPrefix("viewDidLoad"), priority: 170)
        registerCategory("UI", for: .functionPrefix("viewWillAppear"), priority: 170)
        
        // 身份验证和安全
        registerCategory("Authentication", for: .filePathContains("Auth"), priority: 200)
        registerCategory("Authentication", for: .functionPrefix("login"), priority: 180)
        registerCategory("Authentication", for: .functionPrefix("logout"), priority: 180)
        registerCategory("Security", for: .filePathContains("Security"), priority: 200)
        registerCategory("Security", for: .functionPrefix("encrypt"), priority: 180)
        registerCategory("Security", for: .functionPrefix("decrypt"), priority: 180)
        
        // 存储和缓存
        registerCategory("Storage", for: .filePathContains("Storage"), priority: 190)
        registerCategory("Cache", for: .filePathContains("Cache"), priority: 190)
        registerCategory("FileManager", for: .filePathContains("File"), priority: 180)
        
        // 错误和异常处理
        registerCategory("Error", for: .custom { context in
            context.functionName.lowercased().contains("error") ||
            context.functionName.lowercased().contains("exception") ||
            context.functionName.lowercased().contains("fail")
        }, priority: 170)
        
        // 性能和监控
        registerCategory("Performance", for: .filePathContains("Performance"), priority: 190)
        registerCategory("Analytics", for: .filePathContains("Analytics"), priority: 190)
        registerCategory("Monitoring", for: .filePathContains("Monitor"), priority: 190)
        
        // 测试相关
        registerCategory("Testing", for: .filePathContains("Test"), priority: 150)
        registerCategory("Testing", for: .functionPrefix("test"), priority: 150)
        
        // 配置和设置
        registerCategory("Configuration", for: .filePathContains("Config"), priority: 180)
        registerCategory("Settings", for: .filePathContains("Settings"), priority: 180)
        
        // 通用工具
        registerCategory("Utility", for: .filePathContains("Util"), priority: 160)
        registerCategory("Helper", for: .filePathContains("Helper"), priority: 160)
    }
    
    /// 为上下文和日志条目生成分类
    /// - Parameters:
    ///   - context: 日志上下文
    ///   - entry: 日志条目
    /// - Returns: 生成的分类名称
    private func generateCategory(for context: LoggingContext, entry: LogEntry) -> String {
        // 首先检查自定义规则（按优先级顺序）
        for rule in customRules {
            if rule.pattern.matches(context) {
                return rule.category
            }
        }
        
        // 基于日志级别的特殊分类
        if entry.level.isError {
            return "Errors"
        }
        
        if entry.level == .debug || entry.level == .verbose {
            return "Debug"
        }
        
        // 基于上下文的智能分类
        
        // 1. 尝试从模块名生成分类
        let moduleName = context.moduleName
        if !moduleName.isEmpty && moduleName != "main" {
            // 清理模块名，使其适合作为分类
            let cleanModuleName = cleanCategoryName(moduleName)
            if isValidCategoryName(cleanModuleName) {
                return cleanModuleName
            }
        }
        
        // 2. 尝试从类名生成分类
        if let className = context.className {
            let cleanClassName = cleanCategoryName(className)
            if isValidCategoryName(cleanClassName) {
                return cleanClassName
            }
        }
        
        // 3. 基于文件路径的启发式分类
        let pathComponents = context.filePath.components(separatedBy: "/")
        for component in pathComponents.reversed() {
            if component != context.moduleName && !component.isEmpty {
                let cleanComponent = cleanCategoryName(component)
                if isValidCategoryName(cleanComponent) && cleanComponent.count > 2 {
                    return cleanComponent
                }
            }
        }
        
        // 4. 回退到默认分类
        return defaultCategory
    }
    
    /// 清理分类名称，使其符合Console.app的最佳实践
    /// - Parameter rawName: 原始名称
    /// - Returns: 清理后的分类名称
    private func cleanCategoryName(_ rawName: String) -> String {
        // 移除文件扩展名
        var cleaned = (rawName as NSString).deletingPathExtension
        
        // 移除常见的前缀和后缀
        let prefixesToRemove = ["sb", "swiftybeaver", "app", "my", "the"]
        let suffixesToRemove = ["view", "controller", "manager", "service", "helper", "util"]
        
        for prefix in prefixesToRemove {
            if cleaned.lowercased().hasPrefix(prefix) {
                cleaned = String(cleaned.dropFirst(prefix.count))
            }
        }
        
        for suffix in suffixesToRemove {
            if cleaned.lowercased().hasSuffix(suffix) {
                cleaned = String(cleaned.dropLast(suffix.count))
            }
        }
        
        // 首字母大写，其余字母保持原状
        if !cleaned.isEmpty {
            cleaned = cleaned.prefix(1).uppercased() + cleaned.dropFirst()
        }
        
        // 限制长度，Console.app中过长的分类名不易阅读
        if cleaned.count > 20 {
            cleaned = String(cleaned.prefix(20))
        }
        
        return cleaned.isEmpty ? defaultCategory : cleaned
    }
    
    /// 验证分类名称是否有效
    /// - Parameter name: 分类名称
    /// - Returns: 如果有效返回true
    private func isValidCategoryName(_ name: String) -> Bool {
        // 检查长度
        guard name.count >= 2 && name.count <= 30 else { return false }
        
        // 检查字符集（字母、数字、下划线、连字符）
        let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let nameCharacterSet = CharacterSet(charactersIn: name)
        guard allowedCharacters.isSuperset(of: nameCharacterSet) else { return false }
        
        // 不能全是数字
        guard !CharacterSet.decimalDigits.isSuperset(of: nameCharacterSet) else { return false }
        
        // 不能是保留关键字
        let reservedNames = ["default", "general", "main", "app", "system", "os", "log", "none", "nil", "null"]
        guard !reservedNames.contains(name.lowercased()) else { return false }
        
        return true
    }
    
    /// 更新分类使用统计
    /// - Parameter category: 分类名称
    private func updateCategoryStats(_ category: String) {
        categoryUsageStats[category] = (categoryUsageStats[category] ?? 0) + 1
    }
    
    /// 计算使用频率阈值，用于清理决策
    /// - Returns: 使用次数阈值
    private func calculateUsageThreshold() -> Int {
        guard !categoryUsageStats.isEmpty else { return 0 }
        
        let totalUsage = categoryUsageStats.values.reduce(0, +)
        let averageUsage = totalUsage / categoryUsageStats.count
        
        // 阈值设为平均使用次数的10%
        return max(1, averageUsage / 10)
    }
    
    /// 检查并执行定期清理
    private func checkAndPerformCleanup() {
        let now = Date()
        if now.timeIntervalSince(lastCleanupTime) > cleanupInterval {
            Task {
                await cleanupUnusedCategories()
            }
        }
    }
    
    /// 强制清理，移除最少使用的分类
    private func performForcefulCleanup() {
        let sortedCategories = categoryUsageStats.sorted { $0.value < $1.value }
        let categoriesToRemove = sortedCategories.prefix(activeCategories.count - maxCategories + 5) // 多清理5个作为缓冲
        
        for (category, _) in categoriesToRemove {
            if category != defaultCategory { // 保护默认分类
                activeCategories.remove(category)
                categoryUsageStats.removeValue(forKey: category)
            }
        }
        
        // 清理相关的缓存条目
        categoryCache.removeIf { _, value in
            categoriesToRemove.contains { $0.key == value }
        }
    }
}

// MARK: - LRU Cache Implementation

/// LRU (最近最少使用) 缓存实现
/// 专门为分类缓存优化的轻量级LRU实现
private class CategoryLRUCache<Key: Hashable, Value> {
    
    private final class Node {
        let key: Key
        var value: Value
        var prev: Node?
        var next: Node?
        
        init(key: Key, value: Value) {
            self.key = key
            self.value = value
        }
    }
    
    private let capacity: Int
    private var cache: [Key: Node] = [:]
    private let head = Node(key: "" as! Key, value: "" as! Value) // 哨兵节点
    private let tail = Node(key: "" as! Key, value: "" as! Value) // 哨兵节点
    
    init(capacity: Int) {
        self.capacity = max(1, capacity)
        head.next = tail
        tail.prev = head
    }
    
    func get(_ key: Key) -> Value? {
        guard let node = cache[key] else { return nil }
        
        // 移到头部（最近使用）
        moveToHead(node)
        return node.value
    }
    
    func set(_ key: Key, value: Value) {
        if let existingNode = cache[key] {
            // 更新现有节点
            existingNode.value = value
            moveToHead(existingNode)
        } else {
            // 添加新节点
            let newNode = Node(key: key, value: value)
            cache[key] = newNode
            addToHead(newNode)
            
            // 检查容量
            if cache.count > capacity {
                if let removedNode = removeTail() {
                    cache.removeValue(forKey: removedNode.key)
                }
            }
        }
    }
    
    func removeAll() {
        cache.removeAll()
        head.next = tail
        tail.prev = head
    }
    
    func removeIf(_ predicate: (Key, Value) -> Bool) {
        let keysToRemove = cache.compactMap { (key, node) in
            predicate(key, node.value) ? key : nil
        }
        
        for key in keysToRemove {
            if let node = cache.removeValue(forKey: key) {
                removeNode(node)
            }
        }
    }
    
    private func addToHead(_ node: Node) {
        node.prev = head
        node.next = head.next
        head.next?.prev = node
        head.next = node
    }
    
    private func removeNode(_ node: Node) {
        node.prev?.next = node.next
        node.next?.prev = node.prev
    }
    
    private func moveToHead(_ node: Node) {
        removeNode(node)
        addToHead(node)
    }
    
    private func removeTail() -> Node? {
        guard let lastNode = tail.prev, lastNode !== head else { return nil }
        removeNode(lastNode)
        return lastNode
    }
}
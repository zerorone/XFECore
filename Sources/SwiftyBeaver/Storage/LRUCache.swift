//
//  LRUCache.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// LRU (Least Recently Used) 缓存实现
/// 
/// 遵循单一职责原则：专门负责LRU缓存逻辑
/// 使用双向链表 + 哈希表实现O(1)时间复杂度的插入、删除、查找操作
/// 线程安全设计，支持并发访问
final class LRUCache<Key: Hashable, Value>: @unchecked Sendable {
    
    // MARK: - Node Definition
    
    /// 双向链表节点
    private class Node {
        let key: Key
        var value: Value
        var prev: Node?
        var next: Node?
        var timestamp: Date = Date()
        var accessCount: Int = 1
        
        init(key: Key, value: Value) {
            self.key = key
            self.value = value
        }
    }
    
    // MARK: - Properties
    
    /// 最大缓存容量
    public var maxSize: Int {
        didSet {
            if oldValue != maxSize {
                Task {
                    await trimToMaxSize()
                }
            }
        }
    }
    
    /// 当前缓存项数量
    public var count: Int {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cache.count
    }
    
    /// 缓存是否为空
    public var isEmpty: Bool {
        return count == 0
    }
    
    /// 所有键值
    public var keys: [Key] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return Array(cache.keys)
    }
    
    // MARK: - Private Properties
    
    /// 哈希表：提供O(1)查找
    private var cache: [Key: Node] = [:]
    
    /// 虚拟头节点
    private let head: Node
    
    /// 虚拟尾节点  
    private let tail: Node
    
    /// 缓存锁，确保线程安全
    private let cacheLock = NSLock()
    
    /// 过期时间（可选）
    private let ttl: TimeInterval?
    
    /// 统计信息
    private var statistics: CacheStatistics = CacheStatistics()
    
    // MARK: - Initialization
    
    /// 初始化LRU缓存
    /// - Parameters:
    ///   - maxSize: 最大缓存容量
    ///   - ttl: 可选的生存时间（秒），nil表示不过期
    init(maxSize: Int, ttl: TimeInterval? = nil) {
        self.maxSize = maxSize
        self.ttl = ttl
        
        // 创建虚拟头尾节点以简化链表操作
        self.head = Node(key: "" as! Key, value: "" as! Value) // 虚拟节点，类型转换仅用于初始化
        self.tail = Node(key: "" as! Key, value: "" as! Value)
        
        head.next = tail
        tail.prev = head
    }
    
    // MARK: - Public Methods
    
    /// 初始化缓存
    /// - Throws: 初始化失败时抛出错误
    func initialize() throws {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        
        // 验证配置
        guard maxSize > 0 else {
            throw CacheError.invalidConfiguration("缓存最大容量必须大于0")
        }
        
        statistics.initializationTime = Date()
    }
    
    /// 获取缓存项
    /// - Parameter key: 键值
    /// - Returns: 对应的值，不存在或已过期则返回nil
    func get(_ key: Key) -> Value? {
        cacheLock.lock()
        defer { 
            cacheLock.unlock()
            statistics.totalGets += 1
        }
        
        guard let node = cache[key] else {
            statistics.misses += 1
            return nil
        }
        
        // 检查是否过期
        if isExpired(node: node) {
            removeNode(node)
            cache.removeValue(forKey: key)
            statistics.misses += 1
            statistics.expiredRemovals += 1
            return nil
        }
        
        // 更新访问信息
        node.timestamp = Date()
        node.accessCount += 1
        
        // 移动到链表头部（最近使用）
        moveToHead(node)
        
        statistics.hits += 1
        return node.value
    }
    
    /// 设置缓存项
    /// - Parameters:
    ///   - key: 键值
    ///   - value: 要缓存的值
    func set(_ key: Key, value: Value) {
        cacheLock.lock()
        defer { 
            cacheLock.unlock()
            statistics.totalSets += 1
        }
        
        if let existingNode = cache[key] {
            // 更新已存在的键
            existingNode.value = value
            existingNode.timestamp = Date()
            existingNode.accessCount += 1
            moveToHead(existingNode)
            statistics.updates += 1
        } else {
            // 添加新键
            let newNode = Node(key: key, value: value)
            
            // 检查是否需要淘汰
            if cache.count >= maxSize {
                // 移除最久未使用的项
                if let tail = removeLRU() {
                    cache.removeValue(forKey: tail.key)
                    statistics.evictions += 1
                }
            }
            
            cache[key] = newNode
            addToHead(newNode)
            statistics.insertions += 1
        }
    }
    
    /// 移除缓存项
    /// - Parameter key: 要移除的键值
    /// - Returns: 移除的值，键不存在则返回nil
    @discardableResult
    func remove(_ key: Key) -> Value? {
        cacheLock.lock()
        defer { 
            cacheLock.unlock()
            statistics.totalRemovals += 1
        }
        
        guard let node = cache[key] else {
            return nil
        }
        
        cache.removeValue(forKey: key)
        removeNode(node)
        statistics.manualRemovals += 1
        
        return node.value
    }
    
    /// 清空所有缓存项
    func clear() {
        cacheLock.lock()
        defer { 
            cacheLock.unlock()
            statistics.totalClears += 1
        }
        
        cache.removeAll()
        head.next = tail
        tail.prev = head
        statistics.lastClearTime = Date()
    }
    
    /// 检查键是否存在
    /// - Parameter key: 要检查的键值
    /// - Returns: 键是否存在且未过期
    func contains(_ key: Key) -> Bool {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        
        guard let node = cache[key] else { return false }
        
        // 检查过期
        if isExpired(node: node) {
            removeNode(node)
            cache.removeValue(forKey: key)
            statistics.expiredRemovals += 1
            return false
        }
        
        return true
    }
    
    /// 获取最久未使用的键
    /// - Returns: 最久未使用的键，缓存为空则返回nil
    func getOldestKey() -> Key? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        
        // 尾部节点的前一个就是最久未使用的
        guard let oldestNode = tail.prev, oldestNode !== head else {
            return nil
        }
        
        return oldestNode.key
    }
    
    /// 获取最近使用的键
    /// - Returns: 最近使用的键，缓存为空则返回nil
    func getNewestKey() -> Key? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        
        // 头部节点的下一个就是最近使用的
        guard let newestNode = head.next, newestNode !== tail else {
            return nil
        }
        
        return newestNode.key
    }
    
    /// 移除过期的缓存项
    /// - Returns: 移除的项数量
    @discardableResult
    func removeExpiredEntries() async -> Int {
        guard ttl != nil else { return 0 }
        
        var expiredKeys: [Key] = []
        
        cacheLock.lock()
        for (key, node) in cache {
            if isExpired(node: node) {
                expiredKeys.append(key)
            }
        }
        cacheLock.unlock()
        
        // 移除过期项
        for key in expiredKeys {
            remove(key)
        }
        
        return expiredKeys.count
    }
    
    /// 移除访问频率低的缓存项
    /// - Parameter threshold: 访问频率阈值（0.0-1.0）
    /// - Returns: 移除的项数量
    @discardableResult
    func removeLowAccessEntries(threshold: Double = 0.1) async -> Int {
        guard threshold > 0 && threshold < 1 else { return 0 }
        
        var allNodes: [(key: Key, accessCount: Int)] = []
        
        for (key, node) in cache {
            allNodes.append((key: key, accessCount: node.accessCount))
        }
        
        // 按访问次数排序
        allNodes.sort { $0.accessCount < $1.accessCount }
        
        // 计算要移除的数量
        let removeCount = Int(Double(allNodes.count) * threshold)
        let keysToRemove = Array(allNodes.prefix(removeCount)).map { $0.key }
        
        // 移除低频访问项
        for key in keysToRemove {
            remove(key)
        }
        
        return keysToRemove.count
    }
    
    /// 裁剪到指定大小
    /// - Parameter targetSize: 目标大小
    func trimToSize(_ targetSize: Int) async {
        guard targetSize >= 0 else { return }
        
        while count > targetSize {
            if let oldestKey = getOldestKey() {
                remove(oldestKey)
            } else {
                break
            }
        }
    }
    
    /// 获取缓存统计信息
    /// - Returns: 当前统计信息
    func getStatistics() -> CacheStatistics {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        
        var stats = statistics
        stats.currentSize = cache.count
        stats.hitRate = stats.totalGets > 0 ? Double(stats.hits) / Double(stats.totalGets) : 0.0
        stats.utilizationRate = maxSize > 0 ? Double(cache.count) / Double(maxSize) : 0.0
        
        return stats
    }
    
    // MARK: - Private Methods
    
    /// 检查节点是否过期
    /// - Parameter node: 要检查的节点
    /// - Returns: 是否过期
    private func isExpired(node: Node) -> Bool {
        guard let ttl = ttl else { return false }
        return Date().timeIntervalSince(node.timestamp) > ttl
    }
    
    /// 裁剪到最大容量
    private func trimToMaxSize() async {
        while count > maxSize {
            if let oldestKey = getOldestKey() {
                remove(oldestKey)
            } else {
                break
            }
        }
    }
    
    /// 移除最久未使用的节点
    /// - Returns: 被移除的节点
    private func removeLRU() -> Node? {
        guard let lru = tail.prev, lru !== head else {
            return nil
        }
        
        removeNode(lru)
        return lru
    }
    
    /// 将节点移动到链表头部
    /// - Parameter node: 要移动的节点
    private func moveToHead(_ node: Node) {
        removeNode(node)
        addToHead(node)
    }
    
    /// 从链表中移除节点
    /// - Parameter node: 要移除的节点
    private func removeNode(_ node: Node) {
        node.prev?.next = node.next
        node.next?.prev = node.prev
    }
    
    /// 将节点添加到链表头部
    /// - Parameter node: 要添加的节点
    private func addToHead(_ node: Node) {
        node.prev = head
        node.next = head.next
        head.next?.prev = node
        head.next = node
    }
}

// MARK: - Supporting Types

/// 缓存统计信息
struct CacheStatistics {
    var totalGets: Int = 0
    var totalSets: Int = 0
    var totalRemovals: Int = 0
    var hits: Int = 0
    var misses: Int = 0
    var insertions: Int = 0
    var updates: Int = 0
    var evictions: Int = 0
    var manualRemovals: Int = 0
    var expiredRemovals: Int = 0
    var totalClears: Int = 0
    var currentSize: Int = 0
    var hitRate: Double = 0.0
    var utilizationRate: Double = 0.0
    var initializationTime: Date?
    var lastClearTime: Date?
}

/// 缓存错误
enum CacheError: LocalizedError {
    case invalidConfiguration(String)
    case operationFailed(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message):
            return "缓存配置无效: \(message)"
        case .operationFailed(let message):
            return "缓存操作失败: \(message)"
        }
    }
}

// MARK: - Collection Protocol Conformance

extension LRUCache: Sequence {
    func makeIterator() -> AnyIterator<(Key, Value)> {
        cacheLock.lock()
        let items = cache.map { (key: $0.key, value: $0.value.value) }
        cacheLock.unlock()
        
        var index = 0
        return AnyIterator {
            guard index < items.count else { return nil }
            let item = items[index]
            index += 1
            return item
        }
    }
}

// MARK: - Debug Description

extension LRUCache: CustomDebugStringConvertible {
    var debugDescription: String {
        let stats = getStatistics()
        return """
        LRUCache(
            maxSize: \(maxSize),
            currentSize: \(stats.currentSize),
            hitRate: \(String(format: "%.2f%%", stats.hitRate * 100)),
            utilizationRate: \(String(format: "%.2f%%", stats.utilizationRate * 100))
        )
        """
    }
}
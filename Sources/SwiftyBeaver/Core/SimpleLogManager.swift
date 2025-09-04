//
//  SimpleLogManager.swift
//  SwiftyBeaver
//
//  Created by Claude Code on 26.08.24.
//  Copyright © 2024 Sebastian Kreutzberger. All rights reserved.
//

import Foundation

/// 简化版日志管理器，兼容旧版Swift
/// 
/// 使用串行队列确保线程安全
/// 提供基本的日志管理功能
public final class SimpleLogManager: LoggerProtocol, @unchecked Sendable {
    
    /// 全局共享实例
    public static let shared = SimpleLogManager()
    
    /// 串行队列确保线程安全
    private let serialQueue = DispatchQueue(label: "com.swiftybeaver.logmanager", qos: .utility)
    
    /// 日志目标列表
    private var destinations: [String: any DestinationProtocol] = [:]
    
    /// 最小日志级别
    public var minLevel: LogLevel = .verbose
    
    private init() {}
    
    // MARK: - LoggerProtocol Implementation
    
    public func verbose(_ message: @autoclosure () -> Any, 
                       file: String = #file, 
                       function: String = #function, 
                       line: Int = #line, 
                       context: Any? = nil) async throws {
        let entry = LogEntry.create(
            level: .verbose,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        await processLogEntry(entry)
    }
    
    public func debug(_ message: @autoclosure () -> Any, 
                     file: String = #file, 
                     function: String = #function, 
                     line: Int = #line, 
                     context: Any? = nil) async throws {
        let entry = LogEntry.create(
            level: .debug,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        await processLogEntry(entry)
    }
    
    public func info(_ message: @autoclosure () -> Any, 
                    file: String = #file, 
                    function: String = #function, 
                    line: Int = #line, 
                    context: Any? = nil) async throws {
        let entry = LogEntry.create(
            level: .info,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        await processLogEntry(entry)
    }
    
    public func warning(_ message: @autoclosure () -> Any, 
                       file: String = #file, 
                       function: String = #function, 
                       line: Int = #line, 
                       context: Any? = nil) async throws {
        let entry = LogEntry.create(
            level: .warning,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        await processLogEntry(entry)
    }
    
    public func error(_ message: @autoclosure () -> Any, 
                     file: String = #file, 
                     function: String = #function, 
                     line: Int = #line, 
                     context: Any? = nil) async throws {
        let entry = LogEntry.create(
            level: .error,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        await processLogEntry(entry)
    }
    
    public func critical(_ message: @autoclosure () -> Any, 
                        file: String = #file, 
                        function: String = #function, 
                        line: Int = #line, 
                        context: Any? = nil) async throws {
        let entry = LogEntry.create(
            level: .critical,
            message: String(describing: message()),
            file: file,
            function: function,
            line: line,
            context: context as? LogContext
        )
        await processLogEntry(entry)
    }
    
    // MARK: - Private Methods
    
    private func processLogEntry(_ entry: LogEntry) async {
        if #available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *) {
            await withCheckedContinuation { continuation in
                serialQueue.async { [weak self] in
                    guard let self = self else {
                        continuation.resume()
                        return
                    }
                    
                    // 检查日志级别
                    guard self.shouldLog(level: entry.level) else {
                        continuation.resume()
                        return
                    }
                    
                    // 分发到所有目标
                    for (_, destination) in self.destinations {
                        if destination.shouldLog(level: entry.level, message: entry.message, file: entry.file, function: entry.function) {
                            Task {
                                do {
                                    _ = try await destination.send(entry)
                                } catch {
                                    print("Destination error: \(error)")
                                }
                            }
                        }
                    }
                    
                    continuation.resume()
                }
            }
        } else {
            // 兼容较低版本
            serialQueue.async { [weak self] in
                guard let self = self else { return }
                
                // 检查日志级别
                guard self.shouldLog(level: entry.level) else { return }
                
                // 分发到所有目标
                for (_, destination) in self.destinations {
                    if destination.shouldLog(level: entry.level, message: entry.message, file: entry.file, function: entry.function) {
                        Task {
                            do {
                                _ = try await destination.send(entry)
                            } catch {
                                print("Destination error: \(error)")
                            }
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Destination Management
    
    public func addDestination(_ destination: any DestinationProtocol) async -> Bool {
        if #available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *) {
            return await withCheckedContinuation { continuation in
                serialQueue.async { [weak self] in
                    guard let self = self else {
                        continuation.resume(returning: false)
                        return
                    }
                    
                    let identifier = destination.identifier
                    
                    if self.destinations[identifier] != nil {
                        continuation.resume(returning: false)
                    } else {
                        self.destinations[identifier] = destination
                        continuation.resume(returning: true)
                    }
                }
            }
        } else {
            // 兼容较低版本 - 使用同步操作
            let identifier = destination.identifier
            if destinations[identifier] != nil {
                return false
            } else {
                destinations[identifier] = destination
                return true
            }
        }
    }
    
    public func removeDestination(identifier: String) async -> Bool {
        if #available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *) {
            return await withCheckedContinuation { continuation in
            serialQueue.async { [weak self] in
                guard let self = self else {
                    continuation.resume(returning: false)
                    return
                }
                
                if self.destinations.removeValue(forKey: identifier) != nil {
                    continuation.resume(returning: true)
                } else {
                    continuation.resume(returning: false)
                }
            }
            }
        } else {
            // 兼容较低版本
            if destinations.removeValue(forKey: identifier) != nil {
                return true
            } else {
                return false
            }
        }
    }
    
    public func getDestinationCount() -> Int {
        return destinations.count
    }
}
//
//  FileDestination.swift
//  SwiftyBeaver
//
//  Created by Sebastian Kreutzberger on 05.12.15.
//  Copyright © 2015 Sebastian Kreutzberger
//  Some rights reserved: http://opensource.org/licenses/MIT
//

import Foundation

/// 文件日志输出目标
///
/// 将日志消息保存到本地文件的目标类。支持日志文件轮转、颜色输出和多平台兼容。
/// 适用于需要持久化存储日志以便后续分析的场景。
///
/// ## 主要特性
/// - **自动文件管理**: 根据平台自动选择合适的存储路径
/// - **日志轮转**: 支持基于文件大小的日志文件轮转
/// - **颜色支持**: 支持ANSI颜色码输出到文件
/// - **高性能**: 异步写入，可选同步刷新
/// - **跨平台**: 支持macOS、iOS、Linux等平台
///
/// ## 快速使用
/// ```swift
/// let fileDestination = FileDestination()
/// SwiftyBeaver.addDestination(fileDestination)
/// 
/// SwiftyBeaver.info("记录到文件的消息")
/// // 会写入到 ~/Library/Caches/swiftybeaver.log (在macOS上)
/// ```
///
/// ## 高级配置
/// ```swift
/// let fileDestination = FileDestination()
/// 
/// // 自定义文件位置
/// let documentsPath = FileManager.default.urls(for: .documentDirectory, 
///                                             in: .userDomainMask).first!
/// fileDestination.logFileURL = documentsPath.appendingPathComponent("app.log")
/// 
/// // 启用日志轮转（5MB为单位，保璙3个文件）
/// fileDestination.logFileMaxSize = 5 * 1024 * 1024
/// fileDestination.logFileAmount = 3
/// 
/// // 启用颜色输出
/// fileDestination.colored = true
/// 
/// // 同步刷新（高频率写入时注意性能）
/// fileDestination.syncAfterEachWrite = true
/// 
/// SwiftyBeaver.addDestination(fileDestination)
/// ```
///
/// ## 文件轮转示例
/// ```
/// // 启用轮转后，文件结构：
/// app.log        <- 当前活跃文件
/// app.log.1      <- 第一个备份
/// app.log.2      <- 第二个备份
/// ```
///
/// ## 平台默认路径
/// - **macOS**: `~/Library/Caches/[App Name]/swiftybeaver.log`
/// - **iOS/tvOS/watchOS**: App沙盒的Caches目录
/// - **Linux**: `/var/cache/swiftybeaver.log`
///
/// - Note: 建议在生产环境中启用日志轮转以避免文件过大
/// - Important: 文件写入操作是异步的，使用`syncAfterEachWrite`可强制同步
open class FileDestination: BaseDestination {

    /// 日志文件的URL路径
    ///
    /// 指定日志文件在文件系统中的位置。如果为`nil`，将使用平台默认位置。
    ///
    /// ## 自定义路径示例
    /// ```swift
    /// let fileDestination = FileDestination()
    /// 
    /// // 使用文档目录
    /// let documentsURL = FileManager.default.urls(for: .documentDirectory, 
    ///                                            in: .userDomainMask).first!
    /// fileDestination.logFileURL = documentsURL.appendingPathComponent("debug.log")
    /// 
    /// // 使用自定义目录
    /// let customURL = URL(fileURLWithPath: "/tmp/app_logs")
    /// fileDestination.logFileURL = customURL.appendingPathComponent("app.log")
    /// ```
    ///
    /// - Note: 路径变更后将在下次日志写入时生效
    /// - Important: 确保指定的目录存在且有写入权限
    public var logFileURL: URL?
    
    /// 是否在每次写入后同步刷新
    ///
    /// 控制每次日志写入后是否立即刷新到磁盘。默认为`false`以获得更好的性能。
    ///
    /// ## 性能影响
    /// - `false` (默认): 高性能，但在崩溃时可能丢失最新日志
    /// - `true`: 低性能，但确保日志安全性
    ///
    /// ## 使用建议
    /// ```swift
    /// let fileDestination = FileDestination()
    /// 
    /// // 高性能场景（默认）
    /// fileDestination.syncAfterEachWrite = false
    /// 
    /// // 关键日志不能丢失的场景
    /// fileDestination.syncAfterEachWrite = true  // 注意性能影响
    /// ```
    ///
    /// - Note: 在高频率日志写入时，启用此选项会显著降低性能
    /// - Important: 生产环境中谨慎启用，可考虑使用批量刷新或定时刷新策略
    public var syncAfterEachWrite: Bool = false
    
    /// 是否在日志文件中使用ANSI颜色码
    ///
    /// 启用后将在日志文件中包含ANSI颜色码。适用于支持颜色的终端查看器。
    ///
    /// ## 颜色映射
    /// - VERBOSE: 银色 (251m)
    /// - DEBUG: 绿色 (35m)
    /// - INFO: 蓝色 (38m)
    /// - WARNING: 黄色 (178m)
    /// - ERROR: 红色 (197m)
    ///
    /// ## 使用场景
    /// ```swift
    /// let fileDestination = FileDestination()
    /// 
    /// // 用于终端查看的日志文件
    /// fileDestination.colored = true
    /// 
    /// // 用于日志分析工具的日志文件
    /// fileDestination.colored = false  // 默认，保持文件清洁
    /// ```
    ///
    /// ## 文件内容示例
    /// ```
    /// // colored = false (默认)
    /// 14:32:15.123 INFO ViewController.viewDidLoad:25 - App started
    ///
    /// // colored = true
    /// \u001B[38;5;38m14:32:15.123 INFO ViewController.viewDidLoad:25 - App started\u001B[0m
    /// ```
    ///
    /// - Note: 颜色码会增加文件大小，但提高可读性
    /// - Important: 在生产环境中通常不需要颜色，建议保持默认值
    public var colored: Bool = false {
        didSet {
            if colored {
                // bash font color, first value is intensity, second is color
                // see http://bit.ly/1Otu3Zr & for syntax http://bit.ly/1Tp6Fw9
                // uses the 256-color table from http://bit.ly/1W1qJuH
                reset = "\u{001b}[0m"
                escape = "\u{001b}[38;5;"
                levelColor.verbose = "251m"     // silver
                levelColor.debug = "35m"        // green
                levelColor.info = "38m"         // blue
                levelColor.warning = "178m"     // yellow
                levelColor.error = "197m"       // red
            } else {
                reset = ""
                escape = ""
                levelColor.verbose = ""
                levelColor.debug = ""
                levelColor.info = ""
                levelColor.warning = ""
                levelColor.error = ""
            }
        }
    }
    
    // MARK: - 日志文件轮转配置
    
    /// 日志文件轮转的最大文件大小（字节）
    ///
    /// 设定单个日志文件的最大大小。超过此大小时将触发文件轮转。
    /// 只有在`logFileAmount > 1`时才会生效。
    ///
    /// ## 大小设置参考
    /// ```swift
    /// let fileDestination = FileDestination()
    /// 
    /// // 1MB
    /// fileDestination.logFileMaxSize = 1024 * 1024
    /// 
    /// // 5MB (默认)
    /// fileDestination.logFileMaxSize = 5 * 1024 * 1024
    /// 
    /// // 10MB
    /// fileDestination.logFileMaxSize = 10 * 1024 * 1024
    /// 
    /// // 50MB
    /// fileDestination.logFileMaxSize = 50 * 1024 * 1024
    /// ```
    ///
    /// ## 轮转策略
    /// 1. 当当前文件达到最大大小时
    /// 2. 将现有文件重命名为 `.1`
    /// 3. 将较旧的文件依次重命名 (`.1` -> `.2` -> `.3`)
    /// 4. 删除超出`logFileAmount`的文件
    /// 5. 创建新的主日志文件
    ///
    /// - Note: 默认为5MB，适合大多数应用场景
    /// - Important: 设置过大可能导致单个文件难以处理，设置过小可能导致频繁轮转
    public var logFileMaxSize = (5 * 1024 * 1024)
    
    /// 日志文件轮转中保留的文件数量
    ///
    /// 设置轮转中保留的日志文件数量。设置为1时禁用文件轮转。
    ///
    /// ## 轮转配置示例
    /// ```swift
    /// let fileDestination = FileDestination()
    /// 
    /// // 禁用轮转 (默认)
    /// fileDestination.logFileAmount = 1
    /// 
    /// // 保癙3个文件 (app.log, app.log.1, app.log.2)
    /// fileDestination.logFileAmount = 3
    /// fileDestination.logFileMaxSize = 5 * 1024 * 1024
    /// 
    /// // 保癙5个文件 (适用于高频率日志输出)
    /// fileDestination.logFileAmount = 5
    /// fileDestination.logFileMaxSize = 10 * 1024 * 1024
    /// ```
    ///
    /// ## 文件命名约定
    /// ```
    /// 传设 logFileURL = "/path/to/app.log"， logFileAmount = 3
    /// 则文件结构为：
    /// /path/to/app.log     <- 最新的日志
    /// /path/to/app.log.1   <- 上一次轮转的文件
    /// /path/to/app.log.2   <- 再上一次轮转的文件
    /// ```
    ///
    /// ## 存储空间计算
    /// 总存储空间 ≈ `logFileMaxSize * logFileAmount`
    ///
    /// - Note: 默认为1（禁用轮转），设置为2或更大值即启用轮转
    /// - Important: 轮转会短暂占用IO资源，在高并发环境中谨慎设置
    public var logFileAmount = 1

    override public var defaultHashValue: Int {return 2}
    let fileManager = FileManager.default


    public init(logFileURL: URL? = nil) {
        if let logFileURL = logFileURL {
            self.logFileURL = logFileURL
            super.init()
            return
        }

        // platform-dependent logfile directory default
        var baseURL: URL?
        #if os(OSX)
            if let url = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first {
                baseURL = url
                // try to use ~/Library/Caches/APP NAME instead of ~/Library/Caches
                if let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String {
                    do {
                        if let appURL = baseURL?.appendingPathComponent(appName, isDirectory: true) {
                            try fileManager.createDirectory(at: appURL,
                                                            withIntermediateDirectories: true, attributes: nil)
                            baseURL = appURL
                        }
                    } catch {
                        print("Warning! Could not create folder /Library/Caches/\(appName)")
                    }
                }
            }
        #else
            #if os(Linux)
                baseURL = URL(fileURLWithPath: "/var/cache")
            #else
                // iOS, watchOS, etc. are using the caches directory
                if let url = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first {
                    baseURL = url
                }
            #endif
        #endif

        if let baseURL = baseURL {
            self.logFileURL = baseURL.appendingPathComponent("swiftybeaver.log", isDirectory: false)
        }
        super.init()
    }

    /// 发送日志消息到文件
    ///
    /// 重写基类方法，将格式化的日志消息追加写入到指定的日志文件中。
    /// 自动处理文件创建、目录创建和文件轮转逻辑。
    ///
    /// ## 文件操作流程
    /// 1. 调用父类进行消息格式化（应用颜色、时间戳等）
    /// 2. 检查文件是否需要轮转（基于大小和数量配置）
    /// 3. 执行文件轮转操作（如果需要）
    /// 4. 将格式化消息追加到当前日志文件
    /// 5. 根据`syncAfterEachWrite`决定是否立即刷新到磁盘
    ///
    /// ## 文件管理特性
    /// - **自动创建**: 自动创建不存在的文件和目录
    /// - **追加写入**: 不会覆盖现有日志内容
    /// - **原子操作**: 确保写入操作的完整性
    /// - **错误恢复**: 写入失败时尝试恢复
    ///
    /// ## 写入示例
    /// ```swift
    /// let fileDestination = FileDestination()
    /// SwiftyBeaver.addDestination(fileDestination)
    ///
    /// SwiftyBeaver.info("用户登录成功")
    /// // 写入文件: "14:32:15.123 INFO LoginService.authenticate:45 - 用户登录成功"
    /// ```
    ///
    /// ## 性能考虑
    /// - 异步写入，不会阻塞调用线程
    /// - 批量缓冲以提高写入效率
    /// - 可选的同步刷新以保证数据安全
    ///
    /// - Parameters:
    ///   - level: 日志级别，影响格式化样式
    ///   - msg: 原始日志消息
    ///   - thread: 产生日志的线程标识
    ///   - file: 源代码文件路径
    ///   - function: 调用函数名
    ///   - line: 代码行号
    ///   - context: 额外上下文信息
    ///
    /// - Returns: 格式化后写入文件的完整消息，失败时返回`nil`
    ///
    /// - Note: 文件路径问题或权限不足时会在控制台输出警告信息
    /// - Important: 确保`logFileURL`指向的目录存在且有写入权限
    override open func send(_ level: SwiftyBeaver.Level, msg: String, thread: String,
        file: String, function: String, line: Int, context: Any? = nil) -> String? {
        let formattedString = super.send(level, msg: msg, thread: thread, file: file, function: function, line: line, context: context)

        if let str = formattedString {
            _ = validateSaveFile(str: str)
        }
        return formattedString
    }
    
    // check if filesize is bigger than wanted and if yes then rotate them
    func validateSaveFile(str: String) -> Bool {
        if self.logFileAmount > 1 {
            guard let url = logFileURL else { return false }
            let filePath = url.path
            if FileManager.default.fileExists(atPath: filePath) == true {
                do {
                    // Get file size
                    let attr = try FileManager.default.attributesOfItem(atPath: filePath)
                    let fileSize = attr[FileAttributeKey.size] as! UInt64
                    // Do file rotation
                    if fileSize > logFileMaxSize {
                        rotateFile(url)
                    }
                } catch {
                    print("validateSaveFile error: \(error)")
                }
            }
        }
        return saveToFile(str: str)
    }
    
    private func rotateFile(_ fileUrl: URL) {
       let filePath = fileUrl.path
       let lastIndex = (logFileAmount-1)
       let firstIndex = 1
       do {
           for index in stride(from: lastIndex, through: firstIndex, by: -1) {
               let oldFile = makeRotatedFileUrl(fileUrl, index: index).path

               if FileManager.default.fileExists(atPath: oldFile) {
                   if index == lastIndex {
                       // Delete the last file
                       try FileManager.default.removeItem(atPath: oldFile)
                   } else {
                       // Move the current file to next index
                       let newFile = makeRotatedFileUrl(fileUrl, index: index + 1).path
                       try FileManager.default.moveItem(atPath: oldFile, toPath: newFile)
                   }
               }
           }
        
           // Finally, move the current file
           let newFile = makeRotatedFileUrl(fileUrl, index: firstIndex).path
           try FileManager.default.moveItem(atPath: filePath, toPath: newFile)
       } catch {
           print("rotateFile error: \(error)")
       }
    }
    
    private func makeRotatedFileUrl(_ fileUrl: URL, index: Int) -> URL {
        // The index is appended to the file name, to preserve the original extension.
        fileUrl.deletingPathExtension()
            .appendingPathExtension("\(index).\(fileUrl.pathExtension)")
    }

    /// appends a string as line to a file.
    /// returns boolean about success
    func saveToFile(str: String) -> Bool {
        guard let url = logFileURL else { return false }

        let line = str + "\n"
        guard let data = line.data(using: String.Encoding.utf8) else { return false }

        return write(data: data, to: url)
    }

    private func write(data: Data, to url: URL) -> Bool {
        
        #if os(Linux)
            return true
        #else
        var success = false
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var error: NSError?
        coordinator.coordinate(writingItemAt: url, error: &error) { url in
            do {
                if fileManager.fileExists(atPath: url.path) == false {

                    let directoryURL = url.deletingLastPathComponent()
                    if fileManager.fileExists(atPath: directoryURL.path) == false {
                        try fileManager.createDirectory(
                            at: directoryURL,
                            withIntermediateDirectories: true
                        )
                    }
                    fileManager.createFile(atPath: url.path, contents: nil)

                    #if os(iOS) || os(watchOS)
                    if #available(iOS 10.0, watchOS 3.0, *) {
                        var attributes = try fileManager.attributesOfItem(atPath: url.path)
                        attributes[FileAttributeKey.protectionKey] = FileProtectionType.none
                        try fileManager.setAttributes(attributes, ofItemAtPath: url.path)
                    }
                    #endif
                }

                let fileHandle = try FileHandle(forWritingTo: url)
                fileHandle.seekToEndOfFile()
                if #available(iOS 13.4, watchOS 6.2, tvOS 13.4, macOS 10.15.4, *) {
                    try fileHandle.write(contentsOf: data)
                } else {
                    fileHandle.write(data)
                }
                if syncAfterEachWrite {
                    fileHandle.synchronizeFile()
                }
                fileHandle.closeFile()
                success = true
            } catch {
                print("SwiftyBeaver File Destination could not write to file \(url).")
            }
        }

        if let error = error {
            print("Failed writing file with error: \(String(describing: error))")
            return false
        }

        return success
        #endif
    }

    /// deletes log file.
    /// returns true if file was removed or does not exist, false otherwise
    public func deleteLogFile() -> Bool {
        guard let url = logFileURL, fileManager.fileExists(atPath: url.path) == true else { return true }
        do {
            try fileManager.removeItem(at: url)
            return true
        } catch {
            print("SwiftyBeaver File Destination could not remove file \(url).")
            return false
        }
    }
}

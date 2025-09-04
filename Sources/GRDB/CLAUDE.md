[根目录](../../CLAUDE.md) > [Sources](../CLAUDE.md) > **GRDB**

# GRDB - Swift SQLite 工具包

## 变更记录 (Changelog)

### 2025-09-04 15:50:17 - 面包屑导航更新
- 更新面包屑导航链接到 Sources/CLAUDE.md
- 保持现有的深度技术分析内容

### 2025-09-04 15:28:36 - 模块文档初始化
- 分析 GRDB 框架结构与核心组件
- 识别数据库操作 API 和 ORM 功能
- 整理迁移和事务管理模式

---

## 模块职责

GRDB 是一个现代的 Swift SQLite 工具包，提供类型安全的数据库操作接口。在 XFECore 项目中，它承担数据持久化层的核心职责。

### 核心功能
- **类型安全**: Swift 类型与 SQLite 类型自动映射
- **ORM 支持**: Record 协议提供对象关系映射
- **SQL 构建器**: 类型安全的 SQL 查询构建
- **数据库迁移**: 版本化的数据库结构管理
- **事务管理**: ACID 事务与并发控制
- **观察者模式**: 数据变更通知与响应式支持

## 入口与启动

### 主入口与配置
- **核心模块**: `Core/` 目录包含所有基础功能
- **版本**: GRDB 7.0+ (基于 Fixits.swift 提示)
- **Fixits**: 提供版本迁移兼容性处理

### 基础使用
```swift
import GRDB

// 数据库连接
let dbQueue = try DatabaseQueue(path: "database.sqlite")

// 定义 Record 模型
struct Player: Codable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String
    var score: Int
    
    mutating func didInsert(with rowID: Int64, for column: String?) {
        id = rowID
    }
}

// 数据库迁移
var migrator = DatabaseMigrator()
migrator.registerMigration("v1.0") { db in
    try db.create(table: "player") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text).notNull()
        t.column("score", .integer).notNull()
    }
}
```

## 对外接口

### 数据库连接管理
- **`DatabaseQueue`**: 单线程数据库访问队列
- **`DatabasePool`**: 多线程数据库连接池
- **`DatabaseSnapshot`**: 不可变数据库快照

### Record 协议系统
```swift
// 基础 Record 协议
protocol FetchableRecord {
    init(row: Row) throws
}

protocol MutablePersistableRecord: TableRecord {
    func encode(to container: inout PersistenceContainer) throws
    mutating func didInsert(with rowID: Int64, for column: String?)
}

protocol TableRecord {
    static var databaseTableName: String { get }
}
```

### 查询构建器
```swift
// 类型安全的查询构建
let request = Player
    .filter(Column("score") > 1000)
    .order(Column("name"))
    .limit(10)

let players = try dbQueue.read { db in
    try request.fetchAll(db)
}
```

## 关键依赖与配置

### 系统依赖
- **SQLite3**: 底层数据库引擎
- **Foundation**: Swift 基础框架
- **Dispatch**: 并发队列管理

### 配置选项
```swift
// 数据库配置
var config = Configuration()
config.readonly = false
config.foreignKeysEnabled = true
config.trace = { print("SQL: \($0)") }

let dbQueue = try DatabaseQueue(path: path, configuration: config)
```

### 并发控制
```swift
// 写操作
try dbQueue.write { db in
    try player.insert(db)
}

// 读操作
let players = try dbQueue.read { db in
    try Player.fetchAll(db)
}

// 事务控制
try dbQueue.writeInTransaction { db in
    try player1.insert(db)
    try player2.insert(db)
    return .commit
}
```

## 数据模型

### 数据库值类型
```swift
public struct DatabaseValue {
    public static let null: DatabaseValue
    
    // 类型转换
    public var isNull: Bool
    public func losslessConvert<T>() -> T?
}
```

### Row 数据访问
```swift
public struct Row {
    // 按列名访问
    public subscript<T: DatabaseValueConvertible>(_ columnName: String) -> T?
    
    // 按索引访问  
    public subscript<T: DatabaseValueConvertible>(_ index: Int) -> T?
}
```

### 迁移管理
```swift
public struct DatabaseMigrator {
    public mutating func registerMigration(_ identifier: String, 
                                          migrate: @escaping (Database) throws -> Void)
    
    public func migrate(_ writer: DatabaseWriter) throws
}
```

## 测试与质量

### 测试策略
- **内存数据库**: `:memory:` 用于单元测试
- **事务回滚**: 测试后自动回滚数据
- **Mock 数据**: 使用 Factory 模式生成测试数据

### 性能优化
```swift
// WAL 模式启用
try dbQueue.writeWithoutTransaction { db in
    try db.execute(sql: "PRAGMA journal_mode = WAL")
}

// 批量操作优化
try dbQueue.write { db in
    for player in players {
        try player.insert(db)
    }
}
```

## 常见问题 (FAQ)

### Q: 如何处理数据库迁移？
A: 使用 DatabaseMigrator 管理版本升级：
```swift
migrator.registerMigration("v2.0") { db in
    try db.alter(table: "player") { t in
        t.add(column: "email", .text)
    }
}
```

### Q: 如何实现数据观察？
A: 使用 ValueObservation：
```swift
let observation = ValueObservation.tracking { db in
    try Player.fetchAll(db)
}

let cancellable = observation.start(in: dbQueue) { players in
    print("Players updated: \(players)")
}
```

### Q: 如何优化查询性能？
A: 创建合适的索引并使用 EXPLAIN QUERY PLAN：
```swift
try db.create(index: "playerScore", on: "player", columns: ["score"])
```

## 相关文件清单

### 核心模块
- `Core/Database.swift` - 数据库连接核心
- `Core/DatabaseQueue.swift` - 单线程访问队列
- `Core/DatabasePool.swift` - 多线程连接池
- `Core/Statement.swift` - SQL 语句封装
- `Core/Row.swift` - 行数据访问

### ORM 系统
- `Record/FetchableRecord.swift` - 可获取记录协议
- `Record/PersistableRecord.swift` - 可持久化记录协议
- `Record/TableRecord.swift` - 表记录协议

### 查询接口
- `QueryInterface/` - 类型安全查询构建器
- `QueryInterface/SQL/SQLExpression.swift` - SQL 表达式
- `QueryInterface/Request/` - 请求类型定义

### 支持功能
- `Migration/DatabaseMigrator.swift` - 数据库迁移
- `Core/TransactionObserver.swift` - 事务观察
- `Core/DatabaseValue.swift` - 数据库值类型

---

## 📚 GRDB 官方最佳实践集成

### 🚀 官方推荐的4步快速开始

```swift
import GRDB

// 1. 打开数据库连接
let dbQueue = try DatabaseQueue(path: "/path/to/database.sqlite")

// 2. 定义数据库模式
try dbQueue.write { db in
    try db.create(table: "player") { t in
        t.primaryKey("id", .text)
        t.column("name", .text).notNull()
        t.column("score", .integer).notNull()
    }
}

// 3. 定义Record类型
struct Player: Codable, FetchableRecord, PersistableRecord {
    var id: String
    var name: String
    var score: Int
}

// 4. 读写数据库
try dbQueue.write { db in
    try Player(id: "1", name: "Arthur", score: 100).insert(db)
    try Player(id: "2", name: "Barbara", score: 1000).insert(db)
}

let players: [Player] = try dbQueue.read { db in
    try Player.fetchAll(db)
}
```

### 🔧 核心协议系统详解

#### Record协议层次结构
- **`EncodableRecord`**: 编码到数据库
- **`FetchableRecord`**: 从数据库获取
- **`MutablePersistableRecord`**: 可变持久化记录
- **`TableRecord`**: 表记录协议

#### 查询构建器高级用法
```swift
// 复杂查询构建
let request = Player
    .select(Column("name"), Column("score"))
    .filter(Column("score") > 500)
    .order(Column("name").asc, Column("score").desc)
    .limit(10, offset: 20)

// JSON列支持
let jsonColumn = JSONColumn("metadata")
let nameInJSON = jsonColumn["name"]
```

### 🔄 并发与性能优化

#### DatabaseQueue vs DatabasePool选择
```swift
// 简单应用 - 单线程队列
let dbQueue = try DatabaseQueue(path: "simple.sqlite")

// 高并发应用 - 多线程连接池
let dbPool = try DatabasePool(path: "concurrent.sqlite")

// WAL模式性能优化
var config = Configuration()
config.prepareDatabase { db in
    try db.execute(sql: "PRAGMA journal_mode=WAL")
    try db.execute(sql: "PRAGMA synchronous=NORMAL") 
}
```

### 📊 数据观察与响应式编程

#### ValueObservation详细用法
```swift
// 基础数据观察
let playersObservation = ValueObservation.tracking { db in
    try Player.fetchAll(db)
}

// 启动观察
let cancellable = playersObservation
    .removeDuplicates()
    .start(in: dbQueue) { players in
        print("Players updated: \(players.count)")
    }
```

---

*GRDB 为 XFECore 项目提供了强大的数据持久化能力，其类型安全的设计理念和现代 Swift 特性集成值得深入研究。通过集成官方DocC文档的最佳实践，开发者可以更高效地使用GRDB的高级功能。*
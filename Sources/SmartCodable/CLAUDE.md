# SmartCodable - 智能 JSON 解析框架

## 变更记录 (Changelog)

### 2025-09-04 16:06:33
- **架构分析初始化**：完成 SmartCodable 框架的深度架构分析
- **核心模块识别**：识别并分析了 8 个核心子模块
- **文档体系建立**：建立完整的框架文档结构和导航系统
- **覆盖率统计**：29.4% 的文件扫描覆盖率，重点关注核心组件

## 项目愿景

SmartCodable 是一个面向 Swift 的智能 JSON 解析框架，致力于提供：

- **智能容错**：自动处理类型不匹配、空值、缺失字段等常见 JSON 解析问题
- **灵活转换**：支持自定义类型转换和键值映射策略
- **开发效率**：通过属性包装器和宏系统简化模型定义
- **调试友好**：内置日志监控系统，快速定位解析问题
- **高性能**：优化的编解码器实现，支持大规模数据处理

## 架构总览

SmartCodable 采用**协议导向编程**和**模块化设计**，核心架构基于以下设计模式：

- **Protocol-Oriented Programming**：通过 `SmartCodable`、`SmartDecodable`、`SmartEncodable` 协议定义标准接口
- **Property Wrapper Pattern**：利用 `@SmartAny`、`@SmartIgnored`、`@SmartDate` 等属性包装器简化复杂场景
- **Transformer Pattern**：通过 `ValueTransformable` 协议实现可插拔的数据转换
- **Sentinel Pattern**：`SmartSentinel` 提供全局日志监控和错误追踪
- **Macro System**：`@SmartSubclass` 宏自动生成继承类的 Codable 实现

## 模块结构图

```mermaid
graph TD
    A["SmartCodable (根)"] --> B["SmartCodable (核心框架)"];
    A --> C["SmartCodableMacros (宏插件)"];
    
    B --> D["Core"];
    D --> E["SmartCodable (协议定义)"];
    D --> F["PropertyWrapper (属性包装器)"];
    D --> G["Transformer (数据转换)"];
    D --> H["JSONDecoder (解码器)"];
    D --> I["JSONEncoder (编码器)"];
    D --> J["Sentinel (日志监控)"];
    D --> K["JSONValue (值类型)"];
    
    B --> L["MacroSupport (宏支持)"];
    
    C --> M["SmartSubclassMacro"];
    C --> N["Plugin"];

    click E "./SmartCodable/Core/SmartCodable/CLAUDE.md" "查看协议定义模块文档"
    click F "./SmartCodable/Core/PropertyWrapper/CLAUDE.md" "查看属性包装器模块文档"
    click G "./SmartCodable/Core/Transformer/CLAUDE.md" "查看数据转换模块文档"
    click H "./SmartCodable/Core/JSONDecoder/CLAUDE.md" "查看解码器模块文档"
    click I "./SmartCodable/Core/JSONEncoder/CLAUDE.md" "查看编码器模块文档"
    click J "./SmartCodable/Core/Sentinel/CLAUDE.md" "查看日志监控模块文档"
    click K "./SmartCodable/Core/JSONValue/CLAUDE.md" "查看值类型模块文档"
    click C "./SmartCodableMacros/CLAUDE.md" "查看宏插件模块文档"
```

## 模块索引

| 模块名称 | 路径 | 职责描述 | 核心组件 |
|---------|------|----------|---------|
| [协议定义](./SmartCodable/Core/SmartCodable/CLAUDE.md) | `Core/SmartCodable` | 定义框架核心协议和API接口 | SmartCodable, SmartDecodable, SmartEncodable |
| [属性包装器](./SmartCodable/Core/PropertyWrapper/CLAUDE.md) | `Core/PropertyWrapper` | 提供声明式的属性行为控制 | @SmartAny, @SmartIgnored, @SmartDate |
| [数据转换器](./SmartCodable/Core/Transformer/CLAUDE.md) | `Core/Transformer` | 实现自定义类型转换逻辑 | ValueTransformable, FastTransformer |
| [JSON解码器](./SmartCodable/Core/JSONDecoder/CLAUDE.md) | `Core/JSONDecoder` | 智能容错的JSON解码实现 | SmartJSONDecoder, Patcher, KeysMapper |
| [JSON编码器](./SmartCodable/Core/JSONEncoder/CLAUDE.md) | `Core/JSONEncoder` | 高性能的JSON编码实现 | SmartJSONEncoder, EncodingCache |
| [日志监控](./SmartCodable/Core/Sentinel/CLAUDE.md) | `Core/Sentinel` | 调试日志和错误监控系统 | SmartSentinel, LogCache |
| [JSON值类型](./SmartCodable/Core/JSONValue/CLAUDE.md) | `Core/JSONValue` | 类型安全的JSON值表示 | JSONValue, JSONExtractor |
| [宏插件](./SmartCodableMacros/CLAUDE.md) | `SmartCodableMacros` | Swift宏编译时代码生成 | @SmartSubclass |

## 核心功能特性

### 1. 智能类型转换

```swift
// 自动处理类型不匹配
struct User: SmartCodable {
    var age: Int        // JSON: "25" (字符串) → 25 (整数)
    var score: Double   // JSON: 95 (整数) → 95.0 (浮点)
    var isVIP: Bool     // JSON: 1 (数字) → true (布尔)
}
```

### 2. 容错解析机制

```swift
// 自动提供默认值，避免解析失败
struct Product: SmartCodable {
    var name: String = ""           // 缺失时使用空字符串
    var price: Double = 0.0         // null时使用0.0
    var tags: [String] = []         // 类型错误时使用空数组
}
```

### 3. 灵活键值映射

```swift
struct APIResponse: SmartCodable {
    var userName: String
    var userAge: Int
    
    static func mappingForKey() -> [SmartKeyTransformer]? {
        [
            CodingKeys.userName <--- ["user_name", "username", "name"],
            CodingKeys.userAge <--- ["user_age", "age"]
        ]
    }
}
```

### 4. 属性包装器增强

```swift
struct FlexibleModel: SmartCodable {
    @SmartAny var metadata: [String: Any] = [:]    // 支持任意类型
    @SmartIgnored var computedValue: String = ""   // 跳过编解码
    @SmartDate("yyyy-MM-dd") var createdAt: Date?  // 自定义日期格式
    @SmartHexColor var themeColor: UIColor?        // 十六进制颜色转换
}
```

### 5. 宏系统支持

```swift
@SmartSubclass
class ChildModel: ParentModel {
    var childProperty: String = ""
    // 自动生成 init(from:)、encode(to:)、CodingKeys
}
```

## 运行与开发

### 基本使用

```swift
// 1. 定义模型
struct User: SmartCodable {
    var name: String = ""
    var age: Int = 0
    var email: String?
}

// 2. 解析JSON
let json = """
{
    "name": "张三",
    "age": "25",
    "email": null
}
"""

if let user = User.deserialize(from: json) {
    print("解析成功: \(user)")
}

// 3. 序列化对象
let user = User(name: "李四", age: 30, email: "li@example.com")
if let jsonString = user.toJSONString() {
    print("序列化结果: \(jsonString)")
}
```

### 高级配置

```swift
// 配置全局数值转换策略
SmartCodableOptions.numberStrategy = .rounded

// 启用调试日志
SmartSentinel.debugMode = .verbose

// 设置日志回调
SmartSentinel.onLogGenerated { logMessage in
    print("SmartCodable Log: \(logMessage)")
}
```

## 测试策略

### 单元测试覆盖

- **协议测试**：验证 SmartCodable 协议的正确实现
- **类型转换测试**：测试各种数据类型的智能转换
- **容错测试**：验证异常情况下的兜底机制
- **性能测试**：大数据量下的编解码性能基准测试

### 集成测试

- **真实API测试**：使用实际API响应数据进行解析测试
- **兼容性测试**：不同Swift版本和平台的兼容性验证
- **属性包装器测试**：各种属性包装器组合使用场景测试

## 编码规范

### Swift代码风格

- 遵循 Swift API Design Guidelines
- 使用明确的命名约定，避免缩写
- 优先使用协议和泛型实现代码复用
- 合理使用属性包装器简化重复代码

### 架构原则

- **单一职责**：每个模块专注于特定功能领域
- **开放封闭**：通过协议和泛型支持扩展，核心实现稳定
- **依赖倒置**：依赖抽象协议而非具体实现
- **接口隔离**：提供最小化的专用接口

## AI 使用指引

### 代码分析提示

当分析 SmartCodable 代码时，重点关注：

1. **协议设计**：理解 SmartCodable 如何扩展标准 Codable
2. **容错机制**：分析 Patcher 系统如何处理解析失败
3. **性能优化**：研究缓存策略和编解码器优化
4. **扩展点**：识别框架的可扩展接口和自定义点

### 功能开发建议

- 新增属性包装器时，参考 `PropertyWrapperable` 协议
- 自定义转换器应实现 `ValueTransformable` 协议
- 添加新的解码选项时，扩展 `SmartDecodingOption` 枚举
- 日志相关功能统一通过 `SmartSentinel` 管理

### 调试技巧

```swift
// 启用详细日志
SmartSentinel.debugMode = .verbose

// 添加解析上下文
let options: Set<SmartDecodingOption> = [
    .logContext(header: "用户信息解析", footer: "解析完成")
]
let user = User.deserialize(from: json, options: options)
```

---

**最后更新**: 2025-09-04 16:06:33  
**文档版本**: 1.0.0  
**覆盖率**: 29.4% (15/51 files)
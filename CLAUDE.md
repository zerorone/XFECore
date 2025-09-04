# XFECore - 统一核心层框架

## 变更记录 (Changelog)

### 2025-09-04 15:28:36 - 项目架构分析与文档初始化
- 完成项目结构全面扫描
- 生成模块化架构文档
- 识别 6 个主要模块及其职责
- 创建 Mermaid 模块关系图
- 建立增量更新索引系统

---

## 项目愿景

XFECore 是一个专为 Swift 开发者设计的统一核心层框架，通过整合业界主流的第三方框架源码（Alamofire、Moya、GRDB、Kingfisher、SwiftyBeaver、DynamicColor 等），提供一套统一、高效、易用的 API 接口。

### 核心价值
- **统一接口**: 为多个第三方框架提供一致性 API 设计
- **源码整合**: 直接集成框架源码，避免外部依赖冲突
- **命名空间**: 使用 XFE 前缀防止命名冲突
- **学习平台**: 作为 Swift 框架学习和架构演进的实践项目

## 架构总览

XFECore 采用模块化分层架构，将功能按领域划分为独立模块：

```
XFECore
├── 应用层 - XFECore iOS App (SwiftUI)
├── 网络层 - Alamofire + Moya
├── 数据层 - GRDB SQLite 
├── 图片层 - Kingfisher
├── 日志层 - SwiftyBeaver
└── 工具层 - DynamicColor + 其他
```

## 模块结构图

```mermaid
graph TD
    A["XFECore (根)"] --> B["XFECore App"];
    A --> C["Sources"];
    
    C --> D["Alamofire<br/>网络请求框架"];
    C --> E["GRDB<br/>SQLite 数据库"];
    C --> F["Kingfisher<br/>图片缓存"];
    C --> G["Moya<br/>网络抽象层"];
    C --> H["SwiftyBeaver<br/>日志框架"];
    C --> I["DynamicColor<br/>颜色工具"];
    
    B --> J["Documentation<br/>项目文档"];

    click D "./Sources/Alamofire/CLAUDE.md" "查看 Alamofire 模块文档"
    click E "./Sources/GRDB/CLAUDE.md" "查看 GRDB 模块文档"  
    click F "./Sources/Kingfisher/CLAUDE.md" "查看 Kingfisher 模块文档"
    click G "./Sources/Moya/CLAUDE.md" "查看 Moya 模块文档"
    click H "./Sources/SwiftyBeaver/CLAUDE.md" "查看 SwiftyBeaver 模块文档"
    click I "./Sources/DynamicColor/CLAUDE.md" "查看 DynamicColor 模块文档"
```

## 模块索引

| 模块 | 路径 | 职责 | 语言 | 状态 |
|------|------|------|------|------|
| **XFECore App** | `XFECore/` | SwiftUI 主应用入口 | Swift | ✅ 活跃 |
| **Alamofire** | `Sources/Alamofire/` | HTTP 网络请求框架 | Swift | ✅ 完整 |
| **GRDB** | `Sources/GRDB/` | SQLite 数据库 ORM | Swift | ✅ 完整 |
| **Kingfisher** | `Sources/Kingfisher/` | 图片下载与缓存 | Swift | ✅ 完整 |
| **Moya** | `Sources/Moya/` | 网络抽象层，基于 Alamofire | Swift | ✅ 完整 |
| **SwiftyBeaver** | `Sources/SwiftyBeaver/` | 多目标日志框架 | Swift | ✅ 完整 |
| **DynamicColor** | `Sources/DynamicColor/` | 颜色处理工具库 | Swift | ✅ 完整 |
| **Documentation** | `Documentation/` | 项目文档与学习计划 | Markdown | ✅ 完整 |

## 运行与开发

### 环境要求
- **Xcode**: 15.0+
- **iOS**: 17.0+
- **Swift**: 5.9+
- **平台**: iOS, macOS, tvOS, watchOS

### 快速开始
1. 克隆项目: `git clone <repository-url>`
2. 打开项目: `open XFECore.xcodeproj`
3. 选择目标设备运行项目
4. 主应用显示 "Hello, world!" 基础界面

### 项目结构
- **XFECore.xcodeproj**: Xcode 项目配置文件
- **XFECore/**: 主应用模块 (SwiftUI)
- **Sources/**: 第三方框架源码集合
- **Documentation/**: 项目文档与学习资料

## 测试策略

### 当前状态
- **单元测试**: 未发现专门的测试目录
- **集成测试**: 依赖各框架自带的测试套件
- **UI 测试**: 主应用为基础模板，暂无复杂界面测试需求

### 测试建议
1. **模块测试**: 为每个 Sources 模块添加对应测试目录
2. **集成测试**: 验证模块间交互和统一 API 正确性  
3. **性能测试**: 针对网络、数据库、图片缓存进行性能基准测试

## 编码规范

### Swift 代码规范
- 遵循 Swift API Design Guidelines
- 使用 4 空格缩进
- 类型名使用 PascalCase，变量/方法名使用 camelCase
- 文件头部保留原始框架的版权声明

### 命名约定
- **模块前缀**: 使用 `XFE` 前缀避免命名冲突
- **文件组织**: 按功能领域分组，保持清晰的目录结构
- **注释风格**: 中文注释，解释业务逻辑和设计决策

### 架构原则
- **单一职责**: 每个模块专注特定领域功能
- **依赖注入**: 通过协议抽象降低模块耦合
- **配置驱动**: 支持不同环境的灵活配置

## AI 使用指引

### 开发协助场景
1. **代码重构**: 统一 API 设计，优化模块接口
2. **架构演进**: MVC → MVVM → MVVM-C → Repository 模式迁移
3. **性能优化**: 网络请求、数据库查询、图片缓存性能调优
4. **文档编写**: API 文档、架构设计文档、学习教程

### 学习辅助场景
1. **框架源码分析**: 深入理解第三方框架实现原理
2. **最佳实践**: Swift 语言特性和设计模式应用
3. **项目规划**: 12 周学习计划执行与进度跟踪

### 注意事项
- 保持第三方框架源码的完整性，避免破坏性修改
- 优先理解现有架构再提出改进建议
- 兼顾学习目标和实用性，平衡代码复杂度

## 技术栈概览

### 核心框架
- **Alamofire**: Swift HTTP 网络请求库
- **Moya**: 网络抽象层，提供类型安全的 API 调用
- **GRDB**: 现代 Swift SQLite 工具包
- **Kingfisher**: 轻量级图片下载和缓存库
- **SwiftyBeaver**: 灵活的日志框架
- **DynamicColor**: 颜色操作工具库

### Swift 特性应用
- **SwiftUI**: 声明式 UI 框架
- **Combine**: 响应式编程框架
- **async/await**: 现代并发编程
- **Actor**: 线程安全的数据隔离
- **Property Wrapper**: 属性包装器

### 架构模式
- **MVVM**: Model-View-ViewModel 分离
- **Repository**: 数据访问抽象
- **Coordinator**: 导航流程管理
- **Dependency Injection**: 依赖注入
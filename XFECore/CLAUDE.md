[根目录](../CLAUDE.md) > **XFECore App**

# XFECore App - SwiftUI 主应用

## 变更记录 (Changelog)

### 2025-09-04 15:28:36 - 模块文档初始化
- 分析主应用结构和入口配置
- 识别 SwiftUI 应用架构和资源配置
- 整理应用生命周期和界面组件

---

## 模块职责

XFECore App 是基于 SwiftUI 的主应用模块，作为整个 XFECore 框架的演示和测试平台。它展示了如何集成和使用各个第三方框架。

### 核心功能
- **应用入口**: SwiftUI App 生命周期管理
- **界面展示**: 基础 SwiftUI 界面演示
- **框架集成**: 演示各第三方框架的使用
- **资源管理**: 应用图标、颜色等资源配置

## 入口与启动

### 应用入口文件
- **`XFECoreApp.swift`**: SwiftUI App 协议实现，应用主入口
- **`ContentView.swift`**: 主界面视图，当前显示 "Hello, world!"

### 应用结构
```swift
@main
struct XFECoreApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

### 基础界面
```swift
struct ContentView: View {
    var body: some View {
        VStack {
            Image(systemName: "globe")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Hello, world!")
        }
        .padding()
    }
}
```

## 对外接口

### SwiftUI 组件
- **`XFECoreApp`**: 主应用入口，遵循 SwiftUI App 协议
- **`ContentView`**: 主内容视图，可扩展为复杂界面
- **`#Preview`**: SwiftUI 预览支持，便于开发调试

### 生命周期管理
- **启动阶段**: 应用启动和初始化
- **前后台切换**: 支持应用状态管理
- **窗口管理**: WindowGroup 窗口组管理

## 关键依赖与配置

### 项目配置
- **Target**: XFECore iOS 应用
- **Platform**: iOS 17.0+
- **Framework**: SwiftUI
- **Language**: Swift 5.9+

### 资源配置
```
Assets.xcassets/
├── AccentColor.colorset/     # 主题强调色
├── AppIcon.appiconset/       # 应用图标集
└── Contents.json             # 资源清单配置
```

### Xcode 项目配置
- **Bundle Identifier**: 待配置
- **Deployment Target**: iOS 17.0
- **Swift Language Version**: Swift 5
- **Interface Orientation**: Portrait

## 数据模型

### 当前状态
- **静态界面**: 基础的 "Hello, world!" 展示
- **系统图标**: 使用 SF Symbols 的地球图标
- **主题色彩**: 使用系统 tint 颜色

### 扩展潜力
```swift
// 示例：集成网络请求
struct ContentView: View {
    @State private var users: [User] = []
    
    var body: some View {
        NavigationView {
            List(users) { user in
                UserRow(user: user)
            }
            .onAppear {
                loadUsers() // 使用 Alamofire + Moya
            }
        }
    }
}
```

## 测试与质量

### SwiftUI 预览
- **实时预览**: Xcode Canvas 实时预览支持
- **多设备预览**: 支持不同设备尺寸预览
- **暗黑模式**: 自动适配 Light/Dark 主题

### UI 测试建议
- **快照测试**: 使用 SwiftUI 快照测试验证界面
- **交互测试**: 测试用户交互和导航流程
- **可访问性测试**: VoiceOver 和无障碍功能测试

## 常见问题 (FAQ)

### Q: 如何添加新的界面页面？
A: 创建新的 SwiftUI View，在 ContentView 中使用 NavigationView 进行导航。

### Q: 如何集成第三方框架功能？
A: 在 ContentView 或子视图中导入并使用 Sources 中的框架。

### Q: 支持哪些 iOS 版本？
A: 当前配置支持 iOS 17.0+，可根据需要调整最低版本。

### Q: 如何自定义应用图标？
A: 在 `Assets.xcassets/AppIcon.appiconset` 中添加不同尺寸的图标文件。

## 相关文件清单

### 应用核心
- `XFECoreApp.swift` - SwiftUI App 入口，应用生命周期管理
- `ContentView.swift` - 主内容视图，当前为基础演示界面

### 资源配置 (Assets.xcassets)
- `AccentColor.colorset/Contents.json` - 主题强调色配置
- `AppIcon.appiconset/Contents.json` - 应用图标配置
- `Contents.json` - 资源目录配置清单

### Xcode 配置
- 项目配置文件包含在 `XFECore.xcodeproj` 中
- 支持多种设备和 iOS 版本
- 集成 SwiftUI 和相关开发工具

### 扩展方向
1. **网络界面**: 集成 Alamofire + Moya 显示网络数据
2. **数据库界面**: 使用 GRDB 展示本地数据管理
3. **图片画廊**: 利用 Kingfisher 实现图片浏览功能
4. **日志查看**: 集成 SwiftyBeaver 的日志查看器
5. **颜色工具**: 展示 DynamicColor 的颜色处理能力

### 架构演进计划
- **MVVM**: 引入 ViewModel 分离业务逻辑
- **Coordinator**: 实现导航流程管理
- **Repository**: 抽象数据访问层
- **Dependency Injection**: 依赖注入容器
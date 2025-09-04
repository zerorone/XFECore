# DocC代码片段模板 - Xcode快速设置指南

## 🚀 快速安装步骤

### 方法1：直接在Xcode中创建（推荐）

1. 复制下面任意一个代码片段模板
2. 粘贴到Xcode编辑器中
3. 选中粘贴的代码
4. 右键 → "Create Code Snippet"
5. 在弹出的窗口中设置：
   - **Title**: 片段名称（见下表）
   - **Summary**: 片段描述
   - **Platform**: All
   - **Language**: Swift
   - **Completion Shortcut**: 触发词（见下表）
   - **Availability**: All Scopes
6. 点击"Done"保存

### 方法2：使用快捷键创建

1. 复制代码模板到Xcode
2. 选中代码
3. 按 `Shift + Command + L` 打开Library
4. 点击右下角 "+" → "Create Code Snippet"

## 📋 代码片段快速参考表

| 触发词 | 用途 | 适用场景 |
|--------|------|----------|
| `docclass` | 类/结构体文档 | 类、结构体定义前 |
| `docfunc` | 函数详细文档 | 函数定义前 |
| `docprop` | 属性文档 | 属性定义前 |
| `docenum` | 枚举文档 | 枚举定义前 |
| `docmark` | 标记文档组 | 代码分组 |
| `doctodo` | TODO/FIXME格式 | 待办事项标记 |
| `docprotocol` | 协议文档 | 协议定义前 |
| `docextension` | 扩展文档 | Extension定义前 |
| `docerror` | 错误类型文档 | Error枚举定义前 |
| `docinit` | 初始化方法文档 | init方法前 |

---

## 📝 完整代码片段模板

### 1. 类/结构体文档 (docclass)

```swift
/// <#Brief description#>
///
/// <#Detailed description#>
///
/// - Note: <#Note if needed#>
/// - Important: <#Important information#>
///
/// ## Usage Example:
/// ```swift
/// <#Example code#>
/// ```
```

**配置参数：**
- Title: `DocC Class Documentation`
- Completion Shortcut: `docclass`

---

### 2. 函数详细文档 (docfunc)

```swift
/// <#Brief description#>
///
/// <#Detailed description if needed#>
///
/// - Parameters:
///   - <#param1#>: <#Description#>
///   - <#param2#>: <#Description#>
/// - Returns: <#Return description#>
/// - Throws: <#Error description#>
/// - Complexity: O(<#complexity#>)
/// - Note: <#Additional notes#>
```

**配置参数：**
- Title: `DocC Function Documentation`
- Completion Shortcut: `docfunc`

---

### 3. 属性文档 (docprop)

```swift
/// <#Brief description#>
///
/// - Note: <#Additional information#>
/// - SeeAlso: `<#Related property or method#>`
```

**配置参数：**
- Title: `DocC Property Documentation`
- Completion Shortcut: `docprop`

---

### 4. 枚举文档 (docenum)

```swift
/// <#Brief description#>
///
/// <#Detailed description#>
///
/// ## Cases:
/// - `<#case1#>`: <#Description#>
/// - `<#case2#>`: <#Description#>
```

**配置参数：**
- Title: `DocC Enum Documentation`
- Completion Shortcut: `docenum`

---

### 5. 标记文档组 (docmark)

```swift
// MARK: - <#Section Name#>

/// <#Description#>
```

**配置参数：**
- Title: `DocC Section Mark`
- Completion Shortcut: `docmark`

---

### 6. TODO/FIXME带格式 (doctodo)

```swift
// TODO: - <#Task description#>
/// - Author: <#Your name#>
/// - Date: <#Date#>
```

**配置参数：**
- Title: `DocC TODO with Format`
- Completion Shortcut: `doctodo`

---

### 7. 协议文档 (docprotocol)

```swift
/// <#Brief description#>
///
/// <#Detailed description#>
///
/// ## Conforming Types
/// Types that conform to this protocol must:
/// - <#Requirement 1#>
/// - <#Requirement 2#>
///
/// - Note: <#Additional notes#>
```

**配置参数：**
- Title: `DocC Protocol Documentation`
- Completion Shortcut: `docprotocol`

---

### 8. 扩展文档 (docextension)

```swift
/// <#Brief description of what this extension adds#>
///
/// ## Features:
/// - <#Feature 1#>
/// - <#Feature 2#>
///
/// - Note: <#Additional notes#>
```

**配置参数：**
- Title: `DocC Extension Documentation`
- Completion Shortcut: `docextension`

---

### 9. 错误类型文档 (docerror)

```swift
/// <#Error type description#>
///
/// ## Error Cases:
/// - `<#case1#>`: <#When this error occurs#>
/// - `<#case2#>`: <#When this error occurs#>
///
/// ## Recovery Suggestions:
/// <#How to handle these errors#>
```

**配置参数：**
- Title: `DocC Error Documentation`
- Completion Shortcut: `docerror`

---

### 10. 初始化方法文档 (docinit)

```swift
/// <#Initializer description#>
///
/// - Parameters:
///   - <#param1#>: <#Description#>
///   - <#param2#>: <#Description#>
/// - Throws: <#Error description if applicable#>
/// - Precondition: <#Preconditions if any#>
```

**配置参数：**
- Title: `DocC Initializer Documentation`
- Completion Shortcut: `docinit`

---

## 💡 使用技巧

### 快速使用流程：
1. 输入触发词（如 `docfunc`）
2. 按 `Tab` 键展开模板
3. 填写第一个占位符
4. 按 `Tab` 跳转到下一个占位符
5. 继续填写直到完成

### 占位符说明：
- `<#text#>` 格式是Xcode的占位符
- 按 `Tab` 键在占位符间跳转
- 输入内容会自动替换占位符

### 查看效果：
- 编写完成后，按住 `Option` 点击已文档化的代码
- 在 Quick Help 面板查看渲染效果

---

## 📦 批量导入所有片段

如果你想要批量导入所有片段，可以：

1. 将每个模板按上述步骤逐个创建
2. 或者访问：`~/Library/Developer/Xcode/UserData/CodeSnippets/`
3. 直接放入 `.codesnippet` 文件

---

## 🎯 最常用组合

日常开发最常用的三个：
1. `docfunc` - 函数文档（最频繁）
2. `docclass` - 类/结构体文档
3. `docmark` - 代码分组标记

记住快捷键 `⌥⌘/` 可以自动生成基础文档模板！

---

## 📌 注意事项

- 所有模板都支持Markdown语法
- 可以在模板中使用表情符号增强可读性
- 建议团队统一使用相同的模板确保文档一致性
- 定期导出备份你的代码片段（在 CodeSnippets 文件夹）
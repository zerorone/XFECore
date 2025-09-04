[根目录](../../CLAUDE.md) > [Sources](../CLAUDE.md) > **DynamicColor**

# DynamicColor 框架深度技术分析

## 变更记录 (Changelog)

### 2025-09-04 15:50:17 - 面包屑导航更新
- 添加面包屑导航链接到 Sources/CLAUDE.md
- 保持现有的深度技术分析内容

---

## 框架概述

DynamicColor 是一个跨平台的 Swift 颜色处理工具库，专注于为 iOS、macOS、tvOS、watchOS 提供统一的颜色操作 API。通过协议扩展的方式，将原生颜色类型（UIColor/NSColor）扩展为功能丰富的颜色处理工具。

### 核心价值
- **跨平台统一性**: 通过 `typealias` 抽象平台差异
- **链式操作**: 流畅的函数式 API 设计
- **颜色空间支持**: 支持 RGB、HSL、HSB 等多种颜色空间
- **无缝集成**: 与原生颜色系统完全兼容

## 核心架构分析

### 1. 平台抽象设计

```swift
#if os(iOS) || os(tvOS) || os(watchOS)
  import UIKit
  public typealias DynamicColor = UIColor
#elseif os(macOS)
  import Cocoa
  public typealias DynamicColor = NSColor
#endif
```

**设计亮点**:
- 通过条件编译统一跨平台颜色类型
- 零运行时开销的类型别名
- 保持与系统原生 API 的完全兼容性

### 2. 协议扩展的功能增强

```swift
public extension DynamicColor {
    // HSL 颜色空间支持
    convenience init(hue: CGFloat, saturation: CGFloat, lightness: CGFloat, alpha: CGFloat = 1.0) {
        let hsl = HSL(hue: hue, saturation: saturation, lightness: lightness)
        let rgb = hsl.toRGB()
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
    }
    
    // 链式操作支持
    func lighter(amount: CGFloat = 0.2) -> DynamicColor {
        return adjustLightness(amount: amount)
    }
    
    func darker(amount: CGFloat = 0.2) -> DynamicColor {
        return adjustLightness(amount: -amount)
    }
    
    func saturated(amount: CGFloat = 0.2) -> DynamicColor {
        return adjustSaturation(amount: amount)
    }
    
    func desaturated(amount: CGFloat = 0.2) -> DynamicColor {
        return adjustSaturation(amount: -amount)
    }
}
```

### 3. 颜色空间数学模型

```swift
public struct HSL {
    public let hue: CGFloat        // 0.0 - 360.0
    public let saturation: CGFloat // 0.0 - 1.0
    public let lightness: CGFloat  // 0.0 - 1.0
    
    public init(hue: CGFloat, saturation: CGFloat, lightness: CGFloat) {
        self.hue = max(0, min(360, hue))
        self.saturation = max(0, min(1, saturation))
        self.lightness = max(0, min(1, lightness))
    }
    
    public func toRGB() -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let c = (1.0 - abs(2.0 * lightness - 1.0)) * saturation
        let x = c * (1.0 - abs((hue / 60.0).truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = lightness - c / 2.0
        
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        
        switch hue {
        case 0..<60:   (r, g, b) = (c, x, 0)
        case 60..<120: (r, g, b) = (x, c, 0)
        case 120..<180:(r, g, b) = (0, c, x)
        case 180..<240:(r, g, b) = (0, x, c)
        case 240..<300:(r, g, b) = (x, 0, c)
        case 300..<360:(r, g, b) = (c, 0, x)
        default:       (r, g, b) = (0, 0, 0)
        }
        
        return (r + m, g + m, b + m)
    }
}
```

## 高级颜色操作

### 1. 颜色混合算法

```swift
public extension DynamicColor {
    func mixed(withColor color: DynamicColor, weight: CGFloat = 0.5) -> DynamicColor {
        let normalizedWeight = max(0, min(1, weight))
        
        let c1 = self.toRGBAComponents()
        let c2 = color.toRGBAComponents()
        
        let red   = c1.red * (1 - normalizedWeight) + c2.red * normalizedWeight
        let green = c1.green * (1 - normalizedWeight) + c2.green * normalizedWeight
        let blue  = c1.blue * (1 - normalizedWeight) + c2.blue * normalizedWeight
        let alpha = c1.alpha * (1 - normalizedWeight) + c2.alpha * normalizedWeight
        
        return DynamicColor(red: red, green: green, blue: blue, alpha: alpha)
    }
    
    // 颜色渐变生成
    func gradient(toColor: DynamicColor, steps: Int) -> [DynamicColor] {
        guard steps > 1 else { return [self] }
        
        let stepWeight = 1.0 / CGFloat(steps - 1)
        return (0..<steps).map { step in
            let weight = CGFloat(step) * stepWeight
            return self.mixed(withColor: toColor, weight: weight)
        }
    }
}
```

### 2. 颜色对比度计算

```swift
public extension DynamicColor {
    // WCAG 对比度计算
    func contrastRatio(with color: DynamicColor) -> CGFloat {
        let luminance1 = self.relativeLuminance()
        let luminance2 = color.relativeLuminance()
        
        let lighter = max(luminance1, luminance2)
        let darker = min(luminance1, luminance2)
        
        return (lighter + 0.05) / (darker + 0.05)
    }
    
    private func relativeLuminance() -> CGFloat {
        let components = toRGBAComponents()
        
        func adjustGamma(_ component: CGFloat) -> CGFloat {
            return component <= 0.03928 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        
        let r = adjustGamma(components.red)
        let g = adjustGamma(components.green)
        let b = adjustGamma(components.blue)
        
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }
    
    // 智能文字颜色选择
    func bestContrastingColor() -> DynamicColor {
        let whiteContrast = self.contrastRatio(with: .white)
        let blackContrast = self.contrastRatio(with: .black)
        
        return whiteContrast > blackContrast ? .white : .black
    }
}
```

### 3. 颜色和谐理论

```swift
public extension DynamicColor {
    // 互补色
    var complementary: DynamicColor {
        let hsl = toHSLComponents()
        let complementaryHue = (hsl.hue + 180).truncatingRemainder(dividingBy: 360)
        return DynamicColor(hue: complementaryHue, saturation: hsl.saturation, lightness: hsl.lightness)
    }
    
    // 三元色组合
    var triadic: [DynamicColor] {
        let hsl = toHSLComponents()
        return [
            self,
            DynamicColor(hue: (hsl.hue + 120).truncatingRemainder(dividingBy: 360), 
                        saturation: hsl.saturation, lightness: hsl.lightness),
            DynamicColor(hue: (hsl.hue + 240).truncatingRemainder(dividingBy: 360), 
                        saturation: hsl.saturation, lightness: hsl.lightness)
        ]
    }
    
    // 相似色组合
    var analogous: [DynamicColor] {
        let hsl = toHSLComponents()
        return (-2...2).map { offset in
            let hue = (hsl.hue + CGFloat(offset) * 30).truncatingRemainder(dividingBy: 360)
            return DynamicColor(hue: hue, saturation: hsl.saturation, lightness: hsl.lightness)
        }
    }
}
```

## SwiftUI 集成

### 1. SwiftUI Color 扩展

```swift
#if canImport(SwiftUI)
import SwiftUI

@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public extension Color {
    init(dynamicColor: DynamicColor) {
        self.init(dynamicColor)
    }
    
    // 链式操作支持
    func lighter(amount: Double = 0.2) -> Color {
        return Color(DynamicColor(self).lighter(amount: CGFloat(amount)))
    }
    
    func darker(amount: Double = 0.2) -> Color {
        return Color(DynamicColor(self).darker(amount: CGFloat(amount)))
    }
    
    func mixed(with color: Color, weight: Double = 0.5) -> Color {
        let dynamicColor1 = DynamicColor(self)
        let dynamicColor2 = DynamicColor(color)
        return Color(dynamicColor1.mixed(withColor: dynamicColor2, weight: CGFloat(weight)))
    }
}

// SwiftUI 专用颜色生成器
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public struct DynamicGradient {
    private let colors: [Color]
    private let locations: [Double]?
    
    public init(colors: [Color], locations: [Double]? = nil) {
        self.colors = colors
        self.locations = locations
    }
    
    public func linearGradient(startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        if let locations = locations {
            let stops = zip(colors, locations).map { Gradient.Stop(color: $0.0, location: $0.1) }
            return LinearGradient(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
        } else {
            return LinearGradient(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
        }
    }
}
#endif
```

### 2. SwiftUI 主题系统集成

```swift
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public struct ColorScheme {
    public let primary: Color
    public let secondary: Color
    public let accent: Color
    public let background: Color
    public let surface: Color
    
    public init(primaryColor: DynamicColor) {
        let hsl = primaryColor.toHSLComponents()
        
        self.primary = Color(primaryColor)
        self.secondary = Color(primaryColor.adjustLightness(amount: 0.1))
        self.accent = Color(primaryColor.complementary)
        self.background = Color(DynamicColor(hue: hsl.hue, saturation: 0.1, lightness: 0.95))
        self.surface = Color(DynamicColor(hue: hsl.hue, saturation: 0.05, lightness: 0.98))
    }
    
    // 暗色模式适配
    public var dark: ColorScheme {
        return ColorScheme(
            primary: primary.darker(amount: 0.3),
            secondary: secondary.darker(amount: 0.2),
            accent: accent,
            background: Color(DynamicColor.black.mixed(withColor: DynamicColor(primary), weight: 0.1)),
            surface: Color(DynamicColor.black.mixed(withColor: DynamicColor(primary), weight: 0.05))
        )
    }
}
```

## 性能优化

### 1. 计算缓存

```swift
private var colorCache: NSCache<NSString, DynamicColor> = {
    let cache = NSCache<NSString, DynamicColor>()
    cache.totalCostLimit = 100 // 缓存100个颜色对象
    return cache
}()

public extension DynamicColor {
    static func cached(hex: String) -> DynamicColor {
        let cacheKey = NSString(string: hex)
        if let cachedColor = colorCache.object(forKey: cacheKey) {
            return cachedColor
        }
        
        let color = DynamicColor(hexString: hex)
        colorCache.setObject(color, forKey: cacheKey)
        return color
    }
}
```

### 2. 惰性计算

```swift
public extension DynamicColor {
    private struct LazyComponents {
        lazy var rgba: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) = {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            self.getRed(&r, green: &g, blue: &b, alpha: &a)
            return (r, g, b, a)
        }()
        
        lazy var hsla: (hue: CGFloat, saturation: CGFloat, lightness: CGFloat, alpha: CGFloat) = {
            // HSL 转换逻辑...
            return (0, 0, 0, 0) // 简化示例
        }()
    }
    
    private var lazyComponents: LazyComponents {
        return LazyComponents()
    }
}
```

## 工具函数和实用方法

### 1. 颜色解析器

```swift
public extension DynamicColor {
    // CSS 颜色名称支持
    convenience init?(cssColor: String) {
        let cssColors: [String: String] = [
            "red": "#FF0000",
            "green": "#008000",
            "blue": "#0000FF",
            "white": "#FFFFFF",
            "black": "#000000",
            "yellow": "#FFFF00",
            "cyan": "#00FFFF",
            "magenta": "#FF00FF",
            // ... 更多CSS颜色
        ]
        
        guard let hex = cssColors[cssColor.lowercased()] else { return nil }
        self.init(hexString: hex)
    }
    
    // 多种格式支持
    convenience init(colorString: String) {
        if colorString.hasPrefix("#") {
            self.init(hexString: colorString)
        } else if colorString.hasPrefix("rgb") {
            self.init(rgbString: colorString)
        } else if colorString.hasPrefix("hsl") {
            self.init(hslString: colorString)
        } else {
            self.init(cssColor: colorString) ?? DynamicColor.black
        }
    }
}
```

### 2. 颜色导出

```swift
public extension DynamicColor {
    // 导出为各种格式
    var hexString: String {
        let components = toRGBAComponents()
        return String(format: "#%02X%02X%02X",
                     Int(components.red * 255),
                     Int(components.green * 255),
                     Int(components.blue * 255))
    }
    
    var rgbString: String {
        let components = toRGBAComponents()
        return String(format: "rgb(%.0f, %.0f, %.0f)",
                     components.red * 255,
                     components.green * 255,
                     components.blue * 255)
    }
    
    var hslString: String {
        let hsl = toHSLComponents()
        return String(format: "hsl(%.0f, %.0f%%, %.0f%%)",
                     hsl.hue,
                     hsl.saturation * 100,
                     hsl.lightness * 100)
    }
    
    // SwiftUI 代码生成
    var swiftUICode: String {
        let components = toRGBAComponents()
        return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f, opacity: %.3f)",
                     components.red, components.green, components.blue, components.alpha)
    }
}
```

## 可访问性支持

### 1. WCAG 合规性检查

```swift
public extension DynamicColor {
    enum WCAGLevel {
        case AA      // 4.5:1 对比度
        case AAA     // 7:1 对比度
        
        var requiredRatio: CGFloat {
            switch self {
            case .AA: return 4.5
            case .AAA: return 7.0
            }
        }
    }
    
    func isWCAGCompliant(with backgroundColor: DynamicColor, level: WCAGLevel = .AA) -> Bool {
        return contrastRatio(with: backgroundColor) >= level.requiredRatio
    }
    
    // 自动调整以满足 WCAG 标准
    func adjustedForWCAG(on backgroundColor: DynamicColor, level: WCAGLevel = .AA) -> DynamicColor {
        var adjustedColor = self
        let requiredRatio = level.requiredRatio
        
        // 二分查找最佳亮度调整
        var low: CGFloat = 0
        var high: CGFloat = 1
        
        for _ in 0..<20 { // 最多20次迭代
            let mid = (low + high) / 2
            let testColor = adjustedColor.adjustLightness(amount: mid - 0.5)
            let ratio = testColor.contrastRatio(with: backgroundColor)
            
            if ratio >= requiredRatio {
                if abs(ratio - requiredRatio) < 0.1 { break }
                high = mid
            } else {
                low = mid
            }
            
            adjustedColor = testColor
        }
        
        return adjustedColor
    }
}
```

## Swift 高级特性应用

### 1. 计算属性的优雅使用

```swift
public extension DynamicColor {
    var isLight: Bool {
        return relativeLuminance() > 0.5
    }
    
    var isDark: Bool {
        return !isLight
    }
    
    var perceivedBrightness: CGFloat {
        let components = toRGBAComponents()
        return (0.299 * components.red + 0.587 * components.green + 0.114 * components.blue)
    }
}
```

### 2. 自定义运算符

```swift
public func + (left: DynamicColor, right: DynamicColor) -> DynamicColor {
    return left.mixed(withColor: right, weight: 0.5)
}

public func - (color: DynamicColor, amount: CGFloat) -> DynamicColor {
    return color.darker(amount: amount)
}

public func * (color: DynamicColor, saturation: CGFloat) -> DynamicColor {
    let hsl = color.toHSLComponents()
    return DynamicColor(hue: hsl.hue, 
                       saturation: min(1.0, hsl.saturation * saturation), 
                       lightness: hsl.lightness)
}
```

### 3. 函数式编程支持

```swift
public extension Array where Element == DynamicColor {
    func averageColor() -> DynamicColor? {
        guard !isEmpty else { return nil }
        
        let totalComponents = reduce((red: CGFloat(0), green: CGFloat(0), blue: CGFloat(0), alpha: CGFloat(0))) { result, color in
            let components = color.toRGBAComponents()
            return (
                red: result.red + components.red,
                green: result.green + components.green,
                blue: result.blue + components.blue,
                alpha: result.alpha + components.alpha
            )
        }
        
        let count = CGFloat(self.count)
        return DynamicColor(
            red: totalComponents.red / count,
            green: totalComponents.green / count,
            blue: totalComponents.blue / count,
            alpha: totalComponents.alpha / count
        )
    }
    
    func dominantColors(count: Int = 5) -> [DynamicColor] {
        // 使用 K-means 聚类算法找出主要颜色
        // 简化实现示例
        return Array(Set(self)).prefix(count).map { $0 }
    }
}
```

## 学习要点总结

### 核心设计原则
1. **平台抽象**: 通过 typealias 实现零开销的跨平台统一
2. **协议扩展**: 为既有类型添加功能而不破坏原有结构
3. **链式操作**: 流畅的 API 设计提升开发体验
4. **数学精确**: 严格的颜色空间转换算法确保颜色准确性
5. **性能优化**: 缓存和惰性计算减少重复计算开销

### Swift 语言特性
1. **条件编译**: 使用 #if 实现平台特定代码
2. **协议扩展**: 为既有类型添加新功能
3. **计算属性**: 提供简洁的只读属性接口
4. **自定义运算符**: 创建直观的颜色操作语法
5. **泛型约束**: 确保类型安全的同时保持灵活性

### 应用场景
1. **设计系统**: 自动生成配色方案和主题
2. **可访问性**: WCAG 合规性检查和自动调整
3. **数据可视化**: 基于数据动态生成颜色映射
4. **图像处理**: 颜色分析和调整算法
5. **UI 框架集成**: 与 SwiftUI 和 UIKit 的深度整合

---

*DynamicColor 展示了如何通过协议扩展和平台抽象设计出优雅、高效的工具库，其链式 API 和数学精确性为颜色处理提供了专业级解决方案。*
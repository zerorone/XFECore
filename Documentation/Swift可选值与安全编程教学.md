# Swift 可选值与安全编程教学

## 目录
1. [可选值基础概念](#1-可选值基础概念)
2. [if let 可选绑定](#2-if-let-可选绑定)
3. [guard let 提前退出](#3-guard-let-提前退出)
4. [if let vs guard let](#4-if-let-vs-guard-let)
5. [实际应用场景](#5-实际应用场景)
6. [最佳实践](#6-最佳实践)

---

## 1. 可选值基础概念

### 什么是可选值？

可选值（Optional）是 Swift 的核心特性，表示一个值可能存在，也可能不存在（nil）。

**核心要点：**
- 可选值让代码更安全，强制处理可能为 nil 的情况
- Swift 用 `?` 标记可选类型，如 `String?` 表示可选字符串
- 非可选类型永远不能为 nil，这在编译时就能保证

### 基本语法

```swift
// 声明可选值
var name: String? = "小明"  // 可选字符串，当前值为 "小明"
var age: Int? = nil         // 可选整数，当前值为 nil

// 非可选值
var mustHaveName: String = "小红"  // 必须有值，不能为 nil
// mustHaveName = nil  // ❌ 编译错误！
```

### 可选值的本质

```swift
// Optional 实际上是一个枚举
enum Optional<Wrapped> {
    case none       // 表示 nil
    case some(Wrapped)  // 表示有值
}

// 所以 String? 等价于 Optional<String>
```

### 创建可选值

```swift
// 1. 直接赋值
let optionalString: String? = "Hello"
let nilString: String? = nil

// 2. 类型推断
let name = "John"        // String（非可选）
let optionalName: String? = name  // String?（可选）

// 3. 可能失败的操作返回可选值
let number = Int("123")  // Int? 类型，可能转换失败
let url = URL(string: "https://example.com")  // URL? 类型
```

---

## 2. if let 可选绑定

### 基本语法

`if let` 用于安全地解包可选值，只在有值时执行代码块。

```swift
let userInput: String? = "123"

// 使用 if let 解包
if let value = userInput {
    // 在这个作用域内，value 是非可选的 String
    print("用户输入了：\(value)")
} else {
    print("用户没有输入")
}
```

### if let 的多种形式

#### 1. 单个可选值解包

```swift
func processName(name: String?) {
    if let name = name {
        print("Hello, \(name)")
    } else {
        print("姓名为空")
    }
}
```

#### 2. 多个可选值同时解包

```swift
// 所有可选值都必须有值才会进入 if 块
if let firstName = getFirstName(),
   let lastName = getLastName() {
    print("全名：\(firstName) \(lastName)")
}
```

#### 3. 解包并添加条件

```swift
if let age = getAge(), age >= 18 {
    print("成年人，年龄：\(age)")
}
```

#### 4. 混合解包和布尔条件

```swift
if let score = getScore(),
   score > 60,
   isValidStudent() {
    print("及格了！分数：\(score)")
}
```

### 使用同名变量（常见模式）

```swift
func processUserName(name: String?) {
    // 使用同名变量，这是 Swift 的常见做法
    if let name = name {
        // 这里的 name 是非可选的
        print("处理用户名：\(name)")
    }
}
```

### if let 的作用域

```swift
func demonstrateScope() {
    let optionalValue: Int? = 42
    
    if let value = optionalValue {
        print("值是：\(value)")
        // value 只在这个代码块内有效
    }
    
    // print(value)  // ❌ 编译错误，value 在这里不可用
}
```

---

## 3. guard let 提前退出

### 基本语法

`guard let` 用于提前处理失败情况，让主要逻辑保持在主代码路径中。

```swift
func processUser(id: String?) {
    // guard let 必须有 else 分支，且必须转移控制权
    guard let userId = id else {
        print("错误：用户 ID 为空")
        return  // 必须 return、throw、break 或 continue
    }
    
    // userId 在这里及之后都可用（非可选）
    print("处理用户 ID：\(userId)")
    // ... 更多代码
}
```

### guard let 的特点

**关键要点：**
- guard 解包的值在 guard 语句之后仍然有效
- guard 的 else 分支必须转移控制权（return/throw/break/continue）
- guard 让代码的"黄金路径"更清晰，避免嵌套

### guard 的多种使用方式

#### 1. 基本可选值解包

```swift
func validateUser(name: String?) -> Bool {
    guard let name = name else {
        print("姓名不能为空")
        return false
    }
    
    // name 在这里可用
    return name.count >= 2
}
```

#### 2. 多个条件组合

```swift
func validateAndProcess(data: [String: Any]) throws -> String {
    guard let name = data["name"] as? String else {
        throw ValidationError.missingName
    }
    
    guard let age = data["age"] as? Int,
          age >= 18,
          let email = data["email"] as? String,
          email.contains("@") else {
        throw ValidationError.invalidData
    }
    
    // 所有检查通过，name、age、email 都可用
    return "用户 \(name)，\(age) 岁，邮箱：\(email)"
}
```

#### 3. 布尔条件检查

```swift
func processRequest() {
    guard isNetworkAvailable() else {
        print("网络不可用")
        return
    }
    
    guard hasPermission() else {
        print("权限不足")
        return
    }
    
    // 继续处理请求
    performNetworkRequest()
}
```

### guard 的典型应用场景

#### 1. 函数参数验证

```swift
func updateUserProfile(name: String?, age: Int?, email: String?) {
    guard let name = name, !name.isEmpty else {
        print("姓名不能为空")
        return
    }
    
    guard let age = age, age > 0 else {
        print("年龄必须大于 0")
        return
    }
    
    guard let email = email, email.contains("@") else {
        print("邮箱格式错误")
        return
    }
    
    // 主要逻辑：所有参数都有效
    print("更新用户资料：\(name), \(age), \(email)")
}
```

#### 2. 初始化器中的使用

```swift
class User {
    let name: String
    let age: Int
    
    init?(dictionary: [String: Any]) {
        guard let name = dictionary["name"] as? String,
              let age = dictionary["age"] as? Int else {
            return nil  // 失败的初始化器
        }
        
        self.name = name
        self.age = age
    }
}
```

---

## 4. if let vs guard let

### 主要区别对比

| 特性 | if let | guard let |
|------|--------|-----------|
| **作用域** | 解包的值只在 if 块内有效 | 解包的值在 guard 之后都有效 |
| **代码流程** | 处理"有值"的情况 | 处理"无值"的情况，提前退出 |
| **嵌套** | 容易造成嵌套地狱 | 避免嵌套，代码更平坦 |
| **使用场景** | 局部处理可选值 | 函数开始的参数验证 |
| **控制流** | 可选，可以继续执行 | 必须转移控制权 |

### 代码对比示例

#### 使用 if let - 容易嵌套

```swift
func processDataIfLet(data: [String: Any]) {
    if let name = data["name"] as? String {
        if let age = data["age"] as? Int {
            if age >= 18 {
                if let email = data["email"] as? String {
                    // 嵌套很深，主要逻辑在这里
                    print("处理成年用户：\(name)")
                    // 更多处理逻辑...
                } else {
                    print("邮箱无效")
                }
            } else {
                print("未成年")
            }
        } else {
            print("年龄无效")
        }
    } else {
        print("姓名无效")
    }
}
```

#### 使用 guard let - 更清晰

```swift
func processDataGuard(data: [String: Any]) {
    guard let name = data["name"] as? String else {
        print("姓名无效")
        return
    }
    
    guard let age = data["age"] as? Int else {
        print("年龄无效")
        return
    }
    
    guard age >= 18 else {
        print("未成年")
        return
    }
    
    guard let email = data["email"] as? String else {
        print("邮箱无效")
        return
    }
    
    // 主要逻辑在主路径上，不嵌套
    print("处理成年用户：\(name)")
    // 更多处理逻辑...
}
```

### 选择建议

**使用 if let 的场景：**
- 只需要在有值时执行一小段代码
- 处理可选的附加功能
- 分支逻辑相对简单

**使用 guard let 的场景：**
- 函数开始时的参数验证
- 后续代码都依赖这个值
- 需要多个验证步骤
- 避免深层嵌套

---

## 5. 实际应用场景

### 1. 网络请求处理

```swift
func fetchUserProfile(userId: String) {
    AF.request("https://api.example.com/users/\(userId)")
        .responseDecodable(of: UserProfile.self) { response in
            // 使用 guard let 处理各种可能的失败
            guard let httpResponse = response.response else {
                print("网络连接失败")
                return
            }
            
            guard (200...299).contains(httpResponse.statusCode) else {
                print("服务器错误：\(httpResponse.statusCode)")
                return
            }
            
            guard let userProfile = response.value else {
                print("数据解析失败")
                return
            }
            
            // 成功路径：更新 UI
            updateUI(with: userProfile)
        }
}
```

### 2. 表单验证

```swift
struct LoginForm {
    var username: String?
    var password: String?
    var rememberMe: Bool = false
    
    func validate() -> (isValid: Bool, error: String?) {
        // 使用 guard 进行链式验证
        guard let username = username, !username.isEmpty else {
            return (false, "用户名不能为空")
        }
        
        guard username.count >= 3 else {
            return (false, "用户名至少 3 个字符")
        }
        
        guard let password = password, !password.isEmpty else {
            return (false, "密码不能为空")
        }
        
        guard password.count >= 6 else {
            return (false, "密码至少 6 个字符")
        }
        
        // 所有验证通过
        return (true, nil)
    }
}
```

### 3. JSON 数据解析

```swift
struct User {
    let id: Int
    let name: String
    let email: String
    var age: Int?
    var avatarURL: URL?
}

func parseUserFromJSON(_ json: [String: Any]) -> User? {
    // 必需字段使用 guard
    guard let id = json["id"] as? Int,
          let name = json["name"] as? String,
          let email = json["email"] as? String else {
        return nil
    }
    
    // 创建基础用户对象
    var user = User(id: id, name: name, email: email)
    
    // 可选字段使用 if let
    if let age = json["age"] as? Int {
        user.age = age
    }
    
    if let avatarURL = json["avatar"] as? String,
       let url = URL(string: avatarURL) {
        user.avatarURL = url
    }
    
    return user
}
```

### 4. 购物车应用

```swift
class ShoppingCart {
    var items: [CartItem] = []
    var coupon: Coupon?
    var shippingAddress: Address?
    
    func calculateTotal() -> Double {
        let subtotal = items.reduce(0) { $0 + $1.price * Double($1.quantity) }
        
        // 使用 if let 处理可选的优惠券
        var total = subtotal
        if let coupon = coupon, coupon.isValid {
            let discount = subtotal * coupon.discountPercentage
            total -= discount
        }
        
        return total
    }
    
    func canCheckout() -> (canProceed: Bool, reason: String?) {
        guard !items.isEmpty else {
            return (false, "购物车为空")
        }
        
        guard let address = shippingAddress else {
            return (false, "请填写收货地址")
        }
        
        guard address.isValid else {
            return (false, "收货地址不完整")
        }
        
        return (true, nil)
    }
}
```

### 5. 文件操作

```swift
func readConfigFile(at path: String) -> [String: Any]? {
    // 检查文件是否存在
    guard FileManager.default.fileExists(atPath: path) else {
        print("配置文件不存在：\(path)")
        return nil
    }
    
    // 读取文件数据
    guard let data = FileManager.default.contents(atPath: path) else {
        print("无法读取文件：\(path)")
        return nil
    }
    
    // 解析 JSON
    do {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            print("JSON 格式无效")
            return nil
        }
        
        return json
    } catch {
        print("JSON 解析失败：\(error)")
        return nil
    }
}
```

---

## 6. 最佳实践

### 1. 选择合适的解包方式

```swift
// ✅ 好的做法
func processOrder(order: Order?) {
    // 1. 使用 guard 进行早期验证
    guard let order = order else {
        print("订单为空")
        return
    }
    
    guard order.items.count > 0 else {
        print("订单无商品")
        return
    }
    
    // 2. 主要逻辑保持清晰
    let total = calculateTotal(for: order)
    
    // 3. 使用 if let 处理可选的附加功能
    if let couponCode = order.couponCode {
        applyCoupon(couponCode, to: order)
    }
    
    if let giftMessage = order.giftMessage {
        attachGiftCard(with: giftMessage)
    }
    
    // 4. 继续处理订单
    submitOrder(order)
}

// ❌ 避免的做法
func badProcessOrder(order: Order?) {
    if let order = order {
        if order.items.count > 0 {
            let total = calculateTotal(for: order)
            if let couponCode = order.couponCode {
                // 嵌套太深，难以阅读
                applyCoupon(couponCode, to: order)
                if let giftMessage = order.giftMessage {
                    // 更深的嵌套...
                    attachGiftCard(with: giftMessage)
                }
            }
        }
    }
}
```

### 2. 使用有意义的变量名

```swift
// ✅ 清晰的命名
if let userProfileData = response.data,
   let decodedProfile = try? JSONDecoder().decode(UserProfile.self, from: userProfileData) {
    updateUI(with: decodedProfile)
}

// ❌ 模糊的命名
if let data = response.data,
   let profile = try? JSONDecoder().decode(UserProfile.self, from: data) {
    updateUI(with: profile)
}
```

### 3. 合理使用可选链

```swift
// 可选链让代码更简洁
user.profile?.avatar?.downloadImage()

// 等价于嵌套的 if let
if let profile = user.profile {
    if let avatar = profile.avatar {
        avatar.downloadImage()
    }
}
```

### 4. 提供有用的错误信息

```swift
func validateUser(data: [String: Any]) -> ValidationResult {
    guard let name = data["name"] as? String else {
        return .failure("缺少用户姓名")
    }
    
    guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
        return .failure("用户姓名不能为空")
    }
    
    guard let age = data["age"] as? Int else {
        return .failure("年龄必须是数字")
    }
    
    guard age >= 0 && age <= 150 else {
        return .failure("年龄必须在 0-150 之间")
    }
    
    return .success(User(name: name, age: age))
}
```

### 5. 使用扩展简化可选值处理

```swift
extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool {
        return self?.isEmpty ?? true
    }
}

// 使用扩展
guard !username.isNilOrEmpty else {
    print("用户名不能为空")
    return
}
```

---

## 总结

### 核心原则

1. **guard let** 用于"守门"，确保必要条件满足
2. **if let** 用于"尝试"，处理可选的额外功能
3. 合理组合使用，让代码更清晰易读
4. 优先使用 `guard` 来避免嵌套，保持代码的"正常路径"清晰

### 记住这些要点

- 可选值是 Swift 安全性的核心特性
- 总是处理可选值，永远不要强制解包（除非确定安全）
- `guard` 让错误处理提前，主逻辑保持清晰
- `if let` 适合局部的可选值处理
- 使用可选链 `?.` 来简化嵌套的可选值访问

通过掌握这些技巧，你将能够编写更安全、更清晰的 Swift 代码！
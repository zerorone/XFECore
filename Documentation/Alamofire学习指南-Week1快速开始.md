# Alamofire Week 1 快速开始指南
> 第1周：核心概念与基础请求

## 🚀 环境准备

### 1. 创建新项目

```bash
# 创建项目目录
mkdir PhotoLog && cd PhotoLog

# 初始化Swift包
swift package init --type executable

# 使用Xcode打开
open Package.swift
```

### 2. 添加依赖

编辑 `Package.swift`：

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PhotoLog",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    dependencies: [
        .package(url: "https://github.com/Alamofire/Alamofire.git", from: "5.9.0"),
        .package(url: "https://github.com/Moya/Moya.git", from: "15.0.0"),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.24.0"),
        .package(url: "https://github.com/onevcat/Kingfisher.git", from: "7.10.0")
    ],
    targets: [
        .executableTarget(
            name: "PhotoLog",
            dependencies: [
                "Alamofire",
                "Moya",
                .product(name: "GRDB", package: "GRDB.swift"),
                "Kingfisher"
            ]
        ),
        .testTarget(
            name: "PhotoLogTests",
            dependencies: ["PhotoLog"]
        )
    ]
)
```

## 📚 Day 1-2：理论学习与基础实践

### HTTP基础知识速查

```swift
// HTTP方法
enum HTTPMethod {
    case GET    // 获取资源
    case POST   // 创建资源
    case PUT    // 更新资源（完整）
    case PATCH  // 更新资源（部分）
    case DELETE // 删除资源
}

// 常见状态码
enum StatusCode {
    // 2xx 成功
    case ok = 200              // 请求成功
    case created = 201         // 创建成功
    case noContent = 204       // 无内容
    
    // 3xx 重定向
    case movedPermanently = 301
    case notModified = 304
    
    // 4xx 客户端错误
    case badRequest = 400      // 请求错误
    case unauthorized = 401    // 未授权
    case forbidden = 403       // 禁止访问
    case notFound = 404        // 未找到
    
    // 5xx 服务器错误
    case internalServerError = 500
    case badGateway = 502
    case serviceUnavailable = 503
}
```

### 实践任务1：第一个Alamofire请求

创建文件 `BasicNetworking.swift`：

```swift
import Foundation
import Alamofire

// 数据模型
struct Post: Codable {
    let id: Int
    let userId: Int
    let title: String
    let body: String
}

// 基础网络管理器
class BasicNetworkManager {
    static let shared = BasicNetworkManager()
    private let baseURL = "https://jsonplaceholder.typicode.com"
    
    private init() {}
    
    // 1. 最简单的GET请求
    func simpleGetRequest() {
        AF.request("\(baseURL)/posts/1")
            .response { response in
                debugPrint(response)
            }
    }
    
    // 2. 解析JSON响应
    func fetchPost(id: Int) {
        AF.request("\(baseURL)/posts/\(id)")
            .responseDecodable(of: Post.self) { response in
                switch response.result {
                case .success(let post):
                    print("✅ 获取成功:")
                    print("标题: \(post.title)")
                    print("内容: \(post.body)")
                case .failure(let error):
                    print("❌ 请求失败: \(error)")
                }
            }
    }
    
    // 3. 带参数的请求
    func fetchPosts(userId: Int? = nil) {
        var parameters: [String: Any] = [:]
        if let userId = userId {
            parameters["userId"] = userId
        }
        
        AF.request("\(baseURL)/posts", parameters: parameters)
            .validate() // 验证状态码 200-299
            .responseDecodable(of: [Post].self) { response in
                switch response.result {
                case .success(let posts):
                    print("✅ 获取 \(posts.count) 篇文章")
                    posts.prefix(3).forEach { post in
                        print("- \(post.title)")
                    }
                case .failure(let error):
                    print("❌ 请求失败: \(error)")
                }
            }
    }
    
    // 4. 使用async/await（推荐）
    func fetchPostAsync(id: Int) async throws -> Post {
        let response = await AF.request("\(baseURL)/posts/\(id)")
            .validate()
            .serializingDecodable(Post.self)
            .response
        
        switch response.result {
        case .success(let post):
            return post
        case .failure(let error):
            throw error
        }
    }
}

// 使用示例
class Day1Practice {
    static func run() async {
        let manager = BasicNetworkManager.shared
        
        print("📱 Day 1 练习开始")
        print("=" * 50)
        
        // 练习1：简单请求
        print("\n练习1: 简单GET请求")
        manager.simpleGetRequest()
        
        // 等待请求完成
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        
        // 练习2：获取单个文章
        print("\n练习2: 获取单篇文章")
        manager.fetchPost(id: 1)
        
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        
        // 练习3：获取文章列表
        print("\n练习3: 获取文章列表")
        manager.fetchPosts(userId: 1)
        
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        
        // 练习4：async/await方式
        print("\n练习4: async/await方式")
        do {
            let post = try await manager.fetchPostAsync(id: 5)
            print("✅ Async获取成功: \(post.title)")
        } catch {
            print("❌ Async请求失败: \(error)")
        }
    }
}
```

### 实践任务2：深入理解Response

创建文件 `ResponseHandling.swift`：

```swift
import Alamofire

class ResponseHandling {
    
    // 探索不同的响应处理方式
    func exploreResponseTypes() {
        let url = "https://jsonplaceholder.typicode.com/posts/1"
        
        // 1. response - 原始响应
        AF.request(url).response { response in
            print("\n📦 原始响应:")
            print("- Request: \(response.request?.url?.absoluteString ?? "nil")")
            print("- Response: \(response.response?.statusCode ?? 0)")
            print("- Data: \(response.data?.count ?? 0) bytes")
            print("- Error: \(response.error?.localizedDescription ?? "none")")
        }
        
        // 2. responseData - Data响应
        AF.request(url).responseData { response in
            print("\n📊 Data响应:")
            switch response.result {
            case .success(let data):
                print("接收到 \(data.count) 字节数据")
            case .failure(let error):
                print("错误: \(error)")
            }
        }
        
        // 3. responseString - 字符串响应
        AF.request(url).responseString { response in
            print("\n📝 String响应:")
            if let string = response.value {
                print(string.prefix(100) + "...")
            }
        }
        
        // 4. responseJSON - JSON响应（已废弃，建议用Decodable）
        AF.request(url).responseDecodable(of: Post.self) { response in
            print("\n🎯 Decodable响应:")
            if let post = response.value {
                print("解析成功: \(post.title)")
            }
        }
    }
    
    // 响应验证
    func responseValidation() {
        let url = "https://jsonplaceholder.typicode.com/posts/1"
        
        AF.request(url)
            .validate(statusCode: 200..<300) // 验证状态码
            .validate(contentType: ["application/json"]) // 验证内容类型
            .responseDecodable(of: Post.self) { response in
                switch response.result {
                case .success(let post):
                    print("✅ 验证通过: \(post.title)")
                case .failure(let error):
                    if let afError = error as? AFError {
                        switch afError {
                        case .responseValidationFailed(let reason):
                            print("❌ 验证失败: \(reason)")
                        default:
                            print("❌ 其他错误: \(afError)")
                        }
                    }
                }
            }
    }
}
```

## 📚 Day 3-4：POST请求与参数编码

### 实践任务3：创建资源

创建文件 `PostRequests.swift`：

```swift
import Alamofire

struct CreatePostRequest: Encodable {
    let title: String
    let body: String
    let userId: Int
}

class PostRequestManager {
    private let baseURL = "https://jsonplaceholder.typicode.com"
    
    // 1. POST请求 - JSONEncoding
    func createPost(title: String, body: String) {
        let parameters: [String: Any] = [
            "title": title,
            "body": body,
            "userId": 1
        ]
        
        AF.request("\(baseURL)/posts",
                   method: .post,
                   parameters: parameters,
                   encoding: JSONEncoding.default)
            .validate()
            .responseDecodable(of: Post.self) { response in
                switch response.result {
                case .success(let post):
                    print("✅ 创建成功:")
                    print("ID: \(post.id)")
                    print("标题: \(post.title)")
                case .failure(let error):
                    print("❌ 创建失败: \(error)")
                }
            }
    }
    
    // 2. 使用Encodable模型
    func createPostWithModel() async throws -> Post {
        let newPost = CreatePostRequest(
            title: "学习Alamofire",
            body: "这是我的第一个POST请求",
            userId: 1
        )
        
        let response = await AF.request("\(baseURL)/posts",
                                        method: .post,
                                        parameters: newPost,
                                        encoder: JSONParameterEncoder.default)
            .validate()
            .serializingDecodable(Post.self)
            .response
        
        switch response.result {
        case .success(let post):
            return post
        case .failure(let error):
            throw error
        }
    }
    
    // 3. PUT请求 - 更新资源
    func updatePost(id: Int, title: String, body: String) async throws {
        let parameters: [String: Any] = [
            "id": id,
            "title": title,
            "body": body,
            "userId": 1
        ]
        
        let response = await AF.request("\(baseURL)/posts/\(id)",
                                        method: .put,
                                        parameters: parameters,
                                        encoding: JSONEncoding.default)
            .validate()
            .serializingData()
            .response
        
        if let error = response.error {
            throw error
        }
        
        print("✅ 更新成功")
    }
    
    // 4. DELETE请求
    func deletePost(id: Int) async throws {
        let response = await AF.request("\(baseURL)/posts/\(id)",
                                        method: .delete)
            .validate()
            .serializingData()
            .response
        
        if let error = response.error {
            throw error
        }
        
        print("✅ 删除成功")
    }
}
```

### 实践任务4：参数编码深入理解

创建文件 `ParameterEncoding.swift`：

```swift
import Alamofire

class ParameterEncodingExamples {
    
    // 1. URLEncoding - 适用于GET请求
    func urlEncodingExample() {
        let parameters: [String: Any] = [
            "page": 1,
            "limit": 20,
            "sort": "created_at"
        ]
        
        // GET请求，参数编码到URL
        AF.request("https://api.example.com/posts",
                   parameters: parameters,
                   encoding: URLEncoding.default)
            .response { response in
                // URL: https://api.example.com/posts?page=1&limit=20&sort=created_at
                print("URL: \(response.request?.url?.absoluteString ?? "")")
            }
        
        // URLEncoding的不同选项
        let encodings = [
            URLEncoding.default,           // 根据HTTP方法自动选择
            URLEncoding.queryString,        // 编码到URL查询字符串
            URLEncoding.httpBody,          // 编码到HTTP body
            URLEncoding(arrayEncoding: .brackets), // 数组编码方式
            URLEncoding(boolEncoding: .literal)    // 布尔值编码方式
        ]
    }
    
    // 2. JSONEncoding - 适用于POST/PUT请求
    func jsonEncodingExample() {
        let parameters: [String: Any] = [
            "title": "新文章",
            "tags": ["swift", "ios", "alamofire"],
            "published": true,
            "metadata": [
                "author": "张三",
                "version": 1.0
            ]
        ]
        
        AF.request("https://api.example.com/posts",
                   method: .post,
                   parameters: parameters,
                   encoding: JSONEncoding.default)
            .response { response in
                // Body: {"title":"新文章","tags":["swift","ios","alamofire"],...}
                if let data = response.request?.httpBody,
                   let json = String(data: data, encoding: .utf8) {
                    print("JSON Body: \(json)")
                }
            }
        
        // JSONEncoding选项
        let encodings = [
            JSONEncoding.default,           // 标准JSON
            JSONEncoding.prettyPrinted,     // 格式化的JSON
            JSONEncoding(options: .sortedKeys) // 按键排序
        ]
    }
    
    // 3. 自定义参数编码
    struct CustomEncoding: ParameterEncoding {
        func encode(_ urlRequest: URLRequestConvertible, with parameters: Parameters?) throws -> URLRequest {
            var request = try urlRequest.asURLRequest()
            
            // 自定义编码逻辑
            if let parameters = parameters {
                // 例如：将参数编码为XML
                let xmlString = convertToXML(parameters)
                request.httpBody = xmlString.data(using: .utf8)
                request.setValue("application/xml", forHTTPHeaderField: "Content-Type")
            }
            
            return request
        }
        
        private func convertToXML(_ parameters: Parameters) -> String {
            // 简化的XML转换
            var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root>\n"
            for (key, value) in parameters {
                xml += "  <\(key)>\(value)</\(key)>\n"
            }
            xml += "</root>"
            return xml
        }
    }
}
```

## 📚 Day 5：进阶功能

### 实践任务5：Headers与Authentication

创建文件 `HeadersAndAuth.swift`：

```swift
import Alamofire

class HeadersAndAuth {
    
    // 1. 添加自定义Headers
    func requestWithHeaders() {
        let headers: HTTPHeaders = [
            "Authorization": "Bearer your-token-here",
            "Accept": "application/json",
            "X-Custom-Header": "CustomValue",
            .userAgent("PhotoLog/1.0"),
            .acceptLanguage("zh-CN")
        ]
        
        AF.request("https://api.example.com/protected",
                   headers: headers)
            .response { response in
                print("Headers sent: \(response.request?.allHTTPHeaderFields ?? [:])")
            }
    }
    
    // 2. 基础认证
    func basicAuthentication() {
        let user = "username"
        let password = "password"
        
        AF.request("https://api.example.com/basic-auth")
            .authenticate(username: user, password: password)
            .response { response in
                print("Basic Auth response: \(response.response?.statusCode ?? 0)")
            }
    }
    
    // 3. Bearer Token认证
    func bearerTokenAuth() {
        let token = "your-jwt-token"
        let headers: HTTPHeaders = [
            .authorization(bearerToken: token)
        ]
        
        AF.request("https://api.example.com/user/profile",
                   headers: headers)
            .validate()
            .response { response in
                if response.error == nil {
                    print("✅ 认证成功")
                } else {
                    print("❌ 认证失败")
                }
            }
    }
    
    // 4. 动态Headers
    class APIClient {
        private var authToken: String?
        
        var defaultHeaders: HTTPHeaders {
            var headers = HTTPHeaders()
            headers.add(.acceptLanguage("zh-CN"))
            headers.add(.userAgent("PhotoLog/1.0"))
            
            if let token = authToken {
                headers.add(.authorization(bearerToken: token))
            }
            
            return headers
        }
        
        func makeRequest(to endpoint: String) {
            AF.request(endpoint, headers: defaultHeaders)
                .validate()
                .response { response in
                    // 处理响应
                }
        }
    }
}
```

### 实践任务6：下载进度监控

创建文件 `ProgressTracking.swift`：

```swift
import Alamofire

class ProgressTracking {
    
    // 1. 下载进度
    func downloadWithProgress() {
        let destination: DownloadRequest.Destination = { _, _ in
            let documentsURL = FileManager.default.urls(for: .documentDirectory,
                                                       in: .userDomainMask)[0]
            let fileURL = documentsURL.appendingPathComponent("image.jpg")
            return (fileURL, [.removePreviousFile, .createIntermediateDirectories])
        }
        
        AF.download("https://via.placeholder.com/1000x1000",
                   to: destination)
            .downloadProgress { progress in
                let percentage = Int(progress.fractionCompleted * 100)
                print("下载进度: \(percentage)%")
                print("已下载: \(progress.completedUnitCount) / \(progress.totalUnitCount) bytes")
            }
            .response { response in
                if response.error == nil {
                    print("✅ 下载完成")
                    print("文件保存在: \(response.fileURL?.path ?? "")")
                }
            }
    }
    
    // 2. 上传进度
    func uploadWithProgress() {
        let data = Data("Hello, World!".utf8)
        
        AF.upload(data, to: "https://httpbin.org/post")
            .uploadProgress { progress in
                let percentage = Int(progress.fractionCompleted * 100)
                print("上传进度: \(percentage)%")
            }
            .responseDecodable(of: HTTPBinResponse.self) { response in
                switch response.result {
                case .success(let result):
                    print("✅ 上传成功: \(result.data ?? "")")
                case .failure(let error):
                    print("❌ 上传失败: \(error)")
                }
            }
    }
}

struct HTTPBinResponse: Decodable {
    let data: String?
    let files: [String: String]?
    let form: [String: String]?
}
```

## 🎯 Weekend 复习任务

### 复习清单

- [ ] 阅读Alamofire源码：`Request.swift`
- [ ] 理解请求生命周期
- [ ] 完成所有练习代码
- [ ] 记录遇到的问题和解决方案

### 挑战任务：构建简单的API客户端

创建文件 `PhotoLogAPIClient.swift`：

```swift
import Alamofire

// 完整的API客户端示例
class PhotoLogAPIClient {
    static let shared = PhotoLogAPIClient()
    
    private let session: Session
    private let baseURL = "https://jsonplaceholder.typicode.com"
    
    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.waitsForConnectivity = true
        
        self.session = Session(configuration: configuration)
    }
    
    // 通用请求方法
    private func request<T: Decodable>(
        _ endpoint: String,
        method: HTTPMethod = .get,
        parameters: Parameters? = nil,
        encoding: ParameterEncoding = URLEncoding.default,
        headers: HTTPHeaders? = nil
    ) async throws -> T {
        let url = baseURL + endpoint
        
        let response = await session.request(
            url,
            method: method,
            parameters: parameters,
            encoding: encoding,
            headers: headers
        )
        .validate()
        .serializingDecodable(T.self)
        .response
        
        switch response.result {
        case .success(let value):
            return value
        case .failure(let error):
            throw error
        }
    }
    
    // API方法
    func getPosts(page: Int = 1, limit: Int = 10) async throws -> [Post] {
        let parameters: [String: Any] = [
            "_page": page,
            "_limit": limit
        ]
        return try await request("/posts", parameters: parameters)
    }
    
    func getPost(id: Int) async throws -> Post {
        return try await request("/posts/\(id)")
    }
    
    func createPost(_ post: CreatePostRequest) async throws -> Post {
        return try await request(
            "/posts",
            method: .post,
            parameters: try post.asDictionary(),
            encoding: JSONEncoding.default
        )
    }
    
    func updatePost(id: Int, post: CreatePostRequest) async throws -> Post {
        return try await request(
            "/posts/\(id)",
            method: .put,
            parameters: try post.asDictionary(),
            encoding: JSONEncoding.default
        )
    }
    
    func deletePost(id: Int) async throws {
        let _: Empty = try await request(
            "/posts/\(id)",
            method: .delete
        )
    }
}

// 辅助扩展
extension Encodable {
    func asDictionary() throws -> [String: Any] {
        let data = try JSONEncoder().encode(self)
        guard let dictionary = try JSONSerialization.jsonObject(with: data, options: .allowFragments) as? [String: Any] else {
            throw NSError()
        }
        return dictionary
    }
}

struct Empty: Decodable {}

// 使用示例
class APIClientDemo {
    static func run() async {
        let client = PhotoLogAPIClient.shared
        
        do {
            // 获取文章列表
            let posts = try await client.getPosts(page: 1, limit: 5)
            print("获取 \(posts.count) 篇文章")
            
            // 获取单篇文章
            let post = try await client.getPost(id: 1)
            print("文章标题: \(post.title)")
            
            // 创建新文章
            let newPost = CreatePostRequest(
                title: "Week 1 完成！",
                body: "我已经掌握了Alamofire基础",
                userId: 1
            )
            let created = try await client.createPost(newPost)
            print("创建成功，ID: \(created.id)")
            
        } catch {
            print("API调用失败: \(error)")
        }
    }
}
```

## 📊 学习检查清单

### 必须掌握的概念

- [ ] HTTP请求方法（GET、POST、PUT、DELETE）
- [ ] 状态码含义（2xx、3xx、4xx、5xx）
- [ ] Headers的作用和使用
- [ ] 参数编码方式（URL、JSON）
- [ ] 响应处理（Data、String、Decodable）
- [ ] 错误处理机制
- [ ] async/await使用

### 完成的代码练习

- [ ] 简单GET请求
- [ ] 带参数的请求
- [ ] POST创建资源
- [ ] PUT/DELETE操作
- [ ] Headers设置
- [ ] 认证处理
- [ ] 进度监控
- [ ] 完整API客户端

### 阅读的文档

- [ ] [Alamofire官方文档](https://github.com/Alamofire/Alamofire)
- [ ] [URLSession Programming Guide](https://developer.apple.com/documentation/foundation/url_loading_system)
- [ ] [HTTP协议详解](https://developer.mozilla.org/zh-CN/docs/Web/HTTP)

## 🤔 常见问题与解答

### Q1: 什么时候用URLEncoding，什么时候用JSONEncoding？

**答案**：
- GET请求：使用URLEncoding，参数编码到URL查询字符串
- POST/PUT请求：通常使用JSONEncoding，参数编码到请求体
- 特殊情况：根据API要求，有些POST也可能需要URLEncoding

### Q2: validate()方法有什么用？

**答案**：
validate()会验证响应的状态码和Content-Type：
- 默认验证状态码在200-299范围
- 可以自定义验证规则
- 验证失败会产生AFError.responseValidationFailed错误

### Q3: 如何处理Token过期？

**答案**：
使用RequestInterceptor（下周学习）：
1. 在adapt方法中添加Token
2. 在retry方法中处理401错误
3. 自动刷新Token并重试请求

### Q4: 网络请求应该在哪个线程执行？

**答案**：
- Alamofire自动在后台线程执行网络请求
- 响应回调默认在主线程
- 可以指定响应队列：`.response(queue: .global())`

## 📈 进度自评

完成第一周学习后，你应该能够：

1. **独立完成基础网络请求**（GET、POST、PUT、DELETE）
2. **正确处理响应和错误**
3. **理解参数编码的区别**
4. **使用async/await简化异步代码**
5. **构建简单的API客户端**

如果以上5点你都能做到，恭喜你已经掌握了Alamofire的基础！

## 🚀 下周预告

第2周我们将学习：
- 文件上传与下载
- 高级错误处理
- RequestInterceptor
- EventMonitor
- 网络状态监测

准备好进入Alamofire的进阶世界了吗？让我们继续前进！

---

> 💡 **学习建议**：每完成一个练习，就在Memos中记录你的理解和遇到的问题，这将成为你宝贵的学习资料。

```bash
# 快速保存学习笔记
cms "Alamofire Week1: 掌握了基础请求方法，理解了参数编码的区别 #alamofire #week1"
```
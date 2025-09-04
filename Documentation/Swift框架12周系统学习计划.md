# Swift框架12周系统学习计划 - 架构增强版

## 🎯 学习目标

通过12周的系统学习，掌握Swift主流框架和架构设计模式，构建一个完整的MovieExplorer应用，实现架构演进：
MVC → MVVM → MVVM-C → Repository → Plugin Architecture

### 核心框架
- **Alamofire**: 网络请求与响应处理
- **Moya**: 网络抽象层与API管理  
- **SmartCodable**: 强大的JSON解析库，基于Codable的容错增强
- **GRDB**: 本地数据库存储
- **Kingfisher**: 图片加载与缓存
- **HaishinKit**: 实时音视频流媒体（RTMP/SRT）

### 架构模式
- **MVVM**: 数据绑定与响应式编程
- **Coordinator**: 导航流程管理
- **Repository**: 数据层抽象
- **Plugin Architecture**: 模块化与可扩展设计
- **Clean Architecture**: 分层架构
- **TCA/VIPER**: 现代架构探索

### Swift高级特性
- async/await并发编程
- Actor模型与线程安全
- Combine响应式框架
- Property Wrapper属性包装器
- Result Builder结果构建器

## 🛠️ 开发环境与版本要求

### 环境配置
- **Xcode**: 15.0+ (推荐15.2)
- **Swift**: 5.9+ (支持宏和并发特性)
- **iOS部署目标**: 15.0+
- **macOS**: 13.0+ (开发环境)

### 核心框架版本矩阵
| 框架 | 版本 | 兼容性说明 |
|------|------|------------|
| Alamofire | 5.8.1 | iOS 13.0+ |
| Moya | 15.0.3 | 依赖Alamofire 5.x |
| SmartCodable | 4.2.2 | iOS 11.0+, Swift 5.0+ |
| GRDB | 6.24.2 | iOS 11.0+ |
| Kingfisher | 7.10.2 | iOS 12.0+ |
| HaishinKit | 1.6.0 | iOS 12.0+ |
| Combine | System | iOS 13.0+ |

### 项目配置建议
- 使用 `.xcconfig` 管理环境变量
- API密钥通过CI/CD注入，禁止硬编码
- 开启 Swift Concurrency 严格检查
- 配置SwiftLint确保代码规范

### 开发工具推荐
- **调试工具**: Instruments, Reveal
- **网络调试**: Charles, Proxyman
- **版本管理**: Git + Git Flow
- **依赖管理**: Swift Package Manager (推荐)

## 📱 项目介绍：MovieExplorer

一个电影探索应用，通过渐进式重构展示不同架构模式的应用：

### 功能模块
1. **电影浏览**: 热门/即将上映/分类浏览
2. **搜索功能**: 实时搜索与历史记录
3. **详情页面**: 电影信息/演员/评论
4. **个人中心**: 收藏/观看记录/设置
5. **视频预告**: 预告片播放器
6. **直播功能**: 影评直播/实时互动（HaishinKit）
7. **离线功能**: 数据缓存与同步

### 技术特性
- 响应式UI更新
- 网络请求管理
- 本地数据持久化
- 图片缓存优化
- 模块化插件系统
- 性能监控与优化

## 📅 Week 0: Swift高级特性准备周

### 学习目标
掌握Swift高级语言特性，为框架学习打下基础

### 核心内容

#### 1. 现代并发编程
```swift
// Actor模型实现线程安全
actor DataManager {
    private var cache: [String: Data] = [:]
    
    func store(_ data: Data, for key: String) {
        cache[key] = data
    }
    
    func retrieve(for key: String) -> Data? {
        cache[key]
    }
}

// async/await使用
class NetworkService {
    func fetchMovies() async throws -> [Movie] {
        let (data, _) = try await URLSession.shared.data(from: url)
        return try decoder.decode([Movie].self, from: data)
    }
}

// 并发任务组
func loadMovieDetails(ids: [Int]) async throws -> [MovieDetail] {
    try await withThrowingTaskGroup(of: MovieDetail.self) { group in
        for id in ids {
            group.addTask {
                try await self.fetchMovieDetail(id: id)
            }
        }
        
        var details: [MovieDetail] = []
        for try await detail in group {
            details.append(detail)
        }
        return details
    }
}
```

#### 2. 线程安全与锁机制
```swift
// 使用defer确保解锁
class ThreadSafeCache<Key: Hashable, Value> {
    private var storage: [Key: Value] = [:]
    private let lock = NSLock()
    
    func set(_ value: Value, for key: Key) {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = value
    }
    
    func get(_ key: Key) -> Value? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }
}

// os_unfair_lock高性能锁
class HighPerformanceCache {
    private var lock = os_unfair_lock()
    private var data: [String: Any] = [:]
    
    func access<T>(_ block: () -> T) -> T {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return block()
    }
}
```

#### 3. Property Wrapper深入
```swift
// 线程安全的属性包装器
@propertyWrapper
struct Atomic<Value> {
    private var value: Value
    private let lock = NSLock()
    
    init(wrappedValue value: Value) {
        self.value = value
    }
    
    var wrappedValue: Value {
        get {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            value = newValue
        }
    }
}

// 使用示例
class Counter {
    @Atomic var count = 0
    
    func increment() {
        count += 1
    }
}
```

#### 4. Combine框架基础
```swift
import Combine
import Foundation

// Publisher与Subscriber
class MovieViewModel {
    @Published var movies: [Movie] = []
    @Published var isLoading = false
    @Published var error: Error?
    
    private var cancellables = Set<AnyCancellable>()
    
    func bindSearch(_ searchPublisher: AnyPublisher<String, Never>) {
        searchPublisher
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] searchText in
                self?.searchMovies(query: searchText)
            }
            .store(in: &cancellables)
    }
}
```

### 实践任务
1. 实现一个线程安全的缓存管理器
2. 使用async/await改写回调式网络请求
3. 创建自定义Property Wrapper
4. 构建Combine数据流管道

## 📅 Week 1-2: Alamofire网络基础与MVC架构

### 学习目标
- 掌握Alamofire基本使用
- 理解MVC架构模式
- 实现基础网络层

### 配置管理（统一API配置）
```swift
// 配置管理器
import Foundation

enum ConfigError: Error {
    case missingAPIKey
    case invalidBaseURL
}

struct APIConfig {
    static let baseURL = URL(string: ProcessInfo.processInfo.environment["API_BASE_URL"] 
                            ?? "https://api.themoviedb.org/3")!
    
    static let apiKey = ProcessInfo.processInfo.environment["API_KEY"] ?? ""
    
    static func validate() throws {
        guard !apiKey.isEmpty else {
            throw ConfigError.missingAPIKey
        }
    }
}

// 使用示例（在AppDelegate或App初始化时调用）
do {
    try APIConfig.validate()
} catch {
    fatalError("请设置API_KEY环境变量：\(error)")
}
```

### 架构重点
```swift
// 完整的模型定义（可直接运行）
import Foundation
import Alamofire

// 响应模型
struct MovieResponse: Codable {
    let page: Int
    let results: [Movie]
    let totalPages: Int
    let totalResults: Int
    
    enum CodingKeys: String, CodingKey {
        case page, results
        case totalPages = "total_pages"
        case totalResults = "total_results"
    }
}

// MVC结构
// Model
struct Movie: Codable {
    let id: Int
    let title: String
    let overview: String
    let posterPath: String?
    let releaseDate: String
    let voteAverage: Double
    
    enum CodingKeys: String, CodingKey {
        case id, title, overview
        case posterPath = "poster_path"
        case releaseDate = "release_date"
        case voteAverage = "vote_average"
    }
}

// Controller
class MovieListViewController: UIViewController {
    @IBOutlet weak var tableView: UITableView!
    
    private var movies: [Movie] = []
    private let baseURL = "https://api.themoviedb.org/3"
    
    override func viewDidLoad() {
        super.viewDidLoad()
        loadMovies()
    }
    
    private func loadMovies() {
        AF.request("\(baseURL)/movie/popular")
            .validate()
            .responseDecodable(of: MovieResponse.self) { [weak self] response in
                switch response.result {
                case .success(let movieResponse):
                    self?.movies = movieResponse.results
                    self?.tableView.reloadData()
                case .failure(let error):
                    self?.showError(error)
                }
            }
    }
}
```

### Alamofire进阶
```swift
// 请求配置
let configuration = URLSessionConfiguration.default
configuration.timeoutIntervalForRequest = 30
configuration.headers = .default

let session = Session(configuration: configuration)

// 请求拦截器
struct AuthInterceptor: RequestInterceptor {
    func adapt(_ urlRequest: URLRequest, 
               for session: Session, 
               completion: @escaping (Result<URLRequest, Error>) -> Void) {
        var request = urlRequest
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        completion(.success(request))
    }
    
    func retry(_ request: Request,
               for session: Session,
               dueTo error: Error,
               completion: @escaping (RetryResult) -> Void) {
        guard request.retryCount < 3 else {
            completion(.doNotRetry)
            return
        }
        completion(.retry)
    }
}
```

### 完整的网络服务示例（async/await版本）
```swift
// 使用async/await的现代网络服务
import Foundation
import Alamofire

final class NetworkService {
    static let shared = NetworkService()
    
    private init() {
        // 配置验证
        do {
            try APIConfig.validate()
        } catch {
            fatalError("API配置错误: \(error)")
        }
    }
    
    // 获取热门电影列表
    func fetchPopularMovies(page: Int = 1) async throws -> [Movie] {
        let parameters: [String: Any] = [
            "page": page,
            "api_key": APIConfig.apiKey
        ]
        
        return try await withCheckedThrowingContinuation { continuation in
            AF.request(
                APIConfig.baseURL.appendingPathComponent("movie/popular"),
                parameters: parameters
            )
            .validate()
            .responseDecodable(of: MovieResponse.self) { response in
                switch response.result {
                case .success(let movieResponse):
                    continuation.resume(returning: movieResponse.results)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    // 搜索电影
    func searchMovies(query: String) async throws -> [Movie] {
        let parameters: [String: Any] = [
            "query": query,
            "api_key": APIConfig.apiKey
        ]
        
        return try await withCheckedThrowingContinuation { continuation in
            AF.request(
                APIConfig.baseURL.appendingPathComponent("search/movie"),
                parameters: parameters
            )
            .validate()
            .responseDecodable(of: MovieResponse.self) { response in
                switch response.result {
                case .success(let movieResponse):
                    continuation.resume(returning: movieResponse.results)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

// 使用示例
class ModernMovieViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        
        Task {
            do {
                let movies = try await NetworkService.shared.fetchPopularMovies()
                print("获取到 \(movies.count) 部电影")
                // 更新UI需要在主线程
                await MainActor.run {
                    self.updateUI(with: movies)
                }
            } catch {
                print("网络请求失败: \(error)")
            }
        }
    }
    
    func updateUI(with movies: [Movie]) {
        // 更新UI逻辑
    }
}
```

### SmartCodable：更强大的JSON解析方案

在实际开发中，后端返回的JSON数据往往不够规范，可能存在以下问题：
- 字段类型不一致（如数字以字符串形式返回）
- 字段缺失或为null
- 键名不统一
- 嵌套的JSON字符串

SmartCodable 正是为解决这些问题而生。

#### SmartCodable 集成

```swift
// 1. 添加依赖（Package.swift）
dependencies: [
    .package(url: "https://github.com/intsig171/SmartCodable.git", from: "4.2.2")
]

// 2. 使用SmartCodable替代Codable
import SmartCodable

// 原Codable模型
struct Movie: Codable {
    let id: Int
    let title: String
    let voteAverage: Double
}

// SmartCodable模型 - 更强大的容错能力
struct SmartMovie: SmartCodable {
    var id: Int = 0  // 提供默认值
    var title: String = ""
    var voteAverage: Double = 0.0
    var posterPath: String?  // 可选值自动处理null
    
    // 自定义键映射
    static func mappingForKey() -> [SmartKeyTransformer]? {
        [
            CodingKeys.voteAverage <--- ["vote_average", "rating", "score"]
        ]
    }
}
```

#### SmartCodable 高级特性

```swift
// 1. 类型自动转换
struct FlexibleMovie: SmartCodable {
    var id: Int = 0  // 即使JSON中是"123"字符串也能解析
    var price: Double = 0  // "19.99"字符串自动转换
    var isPopular: Bool = false  // "true"/"1"/"yes"都能识别
}

// 2. 嵌套JSON字符串自动解析
struct Response: SmartCodable {
    var code: Int = 0
    var data: MovieData?  // 即使data是JSON字符串也能自动解析
}

// 3. 日期处理
struct Event: SmartCodable {
    var name: String = ""
    var startTime: Date?
    
    static func mappingForValue() -> [SmartValueTransformer]? {
        [
            CodingKeys.startTime <--- SmartDateTransformer()
        ]
    }
}

// 4. 自定义值转换
struct ColorfulMovie: SmartCodable {
    var title: String = ""
    @SmartHexColor
    var themeColor: UIColor?  // 自动解析 "#FF5733" 为UIColor
}
```

#### 在Alamofire中使用SmartCodable

```swift
// 扩展Alamofire支持SmartCodable
extension DataRequest {
    func responseSmartCodable<T: SmartCodable>(
        _ type: T.Type,
        queue: DispatchQueue = .main,
        completion: @escaping (Result<T, Error>) -> Void
    ) -> Self {
        response(queue: queue) { response in
            switch response.result {
            case .success(let data):
                if let data = data,
                   let decoded = T.deserialize(from: data) {
                    completion(.success(decoded))
                } else {
                    completion(.failure(AFError.responseSerializationFailed(
                        reason: .decodingFailed(error: SmartCodableError.deserializeFailed)
                    )))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
        
        return self
    }
}

// 使用示例
AF.request(url)
    .validate()
    .responseSmartCodable(SmartMovie.self) { response in
        switch response.result {
        case .success(let movie):
            // SmartCodable保证了解析不会失败
            print("电影：\(movie.title)")
        case .failure(let error):
            print("网络错误：\(error)")
        }
    }
```

#### SmartCodable vs Codable 对比

```swift
// 场景：后端返回不规范的JSON
let problematicJSON = """
{
    "id": "12345",  // 字符串形式的ID
    "title": "Inception",
    "vote_average": null,  // null值
    "release_date": "2010-07-16",
    "poster_path": "",  // 空字符串
    "extra_field": "ignored"  // 多余字段
}
"""

// 使用原生Codable - 会解析失败
do {
    let movie = try JSONDecoder().decode(Movie.self, from: problematicJSON.data(using: .utf8)!)
} catch {
    print("Codable解析失败：\(error)")  // 类型不匹配导致失败
}

// 使用SmartCodable - 成功解析
if let movie = SmartMovie.deserialize(from: problematicJSON) {
    print("SmartCodable解析成功：")
    print("ID: \(movie.id)")  // 12345 (自动转换为Int)
    print("评分: \(movie.voteAverage)")  // 0.0 (使用默认值)
}
```

### 实践任务

#### 任务1: 实现电影列表页面
**完成定义（DoD）**：
- [ ] 实现热门和即将上映两个Tab
- [ ] 列表使用UITableView/UICollectionView
- [ ] 单元格显示电影海报、标题、评分
- [ ] 滚动流畅，FPS≥55
- [ ] 内存占用稳定，无泄漏

#### 任务2: 下拉刷新和分页加载
**完成定义（DoD）**：
- [ ] 下拉刷新动画流畅自然
- [ ] 加载更多触发时机合理（距底部3个cell）
- [ ] 防止重复请求（加载中不再触发）
- [ ] 空数据和错误状态处理
- [ ] 加载指示器正确显示/隐藏

#### 任务3: 网络状态监测
**完成定义（DoD）**：
- [ ] 实时监测网络连接状态
- [ ] 断网时显示离线提示
- [ ] 网络恢复自动刷新数据
- [ ] 区分WiFi/蜂窝网络
- [ ] 状态切换无UI闪烁

#### 任务4: 请求重试机制
**完成定义（DoD）**：
- [ ] 实现指数退避算法（1s, 2s, 4s）
- [ ] 最多重试3次
- [ ] 区分可重试和不可重试错误
- [ ] 重试过程可取消
- [ ] 添加相关单元测试

## 📅 Week 3-4: MVVM架构与数据绑定

### 学习目标
- MVC到MVVM的重构
- 实现数据绑定机制
- 响应式编程入门

### MVVM架构实现
```swift
// ViewModel
class MovieListViewModel {
    // 数据绑定
    private(set) var movies: Observable<[Movie]> = Observable([])
    private(set) var isLoading: Observable<Bool> = Observable(false)
    private(set) var error: Observable<Error?> = Observable(nil)
    
    private let networkService: NetworkService
    
    init(networkService: NetworkService = NetworkService()) {
        self.networkService = networkService
    }
    
    func loadMovies() {
        isLoading.value = true
        
        Task {
            do {
                let fetchedMovies = try await networkService.fetchPopularMovies()
                movies.value = fetchedMovies
                error.value = nil
            } catch {
                self.error.value = error
            }
            isLoading.value = false
        }
    }
}

// 简单的Observable实现
class Observable<T> {
    typealias Observer = (T) -> Void
    private var observers: [Observer] = []
    
    var value: T {
        didSet {
            observers.forEach { $0(value) }
        }
    }
    
    init(_ value: T) {
        self.value = value
    }
    
    func observe(_ observer: @escaping Observer) {
        observers.append(observer)
        observer(value)
    }
}

// View
class MovieListViewController: UIViewController {
    private let viewModel = MovieListViewModel()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupBindings()
        viewModel.loadMovies()
    }
    
    private func setupBindings() {
        // 绑定数据
        viewModel.movies.observe { [weak self] movies in
            self?.updateUI(with: movies)
        }
        
        viewModel.isLoading.observe { [weak self] isLoading in
            self?.showLoadingIndicator(isLoading)
        }
        
        viewModel.error.observe { [weak self] error in
            if let error = error {
                self?.showError(error)
            }
        }
    }
}
```

### Combine集成
```swift
// 使用Combine优化数据绑定
class MovieListViewModel {
    @Published private(set) var movies: [Movie] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: Error?
    
    private let networkService: NetworkService
    private var cancellables = Set<AnyCancellable>()
    
    func setupSearch(_ searchText: AnyPublisher<String, Never>) {
        searchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .filter { !$0.isEmpty }
            .flatMap { [weak self] query -> AnyPublisher<[Movie], Never> in
                guard let self = self else {
                    return Just([]).eraseToAnyPublisher()
                }
                return self.searchMovies(query: query)
                    .catch { _ in Just([]) }
                    .eraseToAnyPublisher()
            }
            .assign(to: &$movies)
    }
}
```

### 实践任务
1. 重构MVC代码为MVVM
2. 实现自定义Observable类
3. 添加搜索功能with Combine
4. 实现ViewModel单元测试

## 📅 Week 5-6: Moya网络抽象与Coordinator模式

### 学习目标
- 使用Moya构建类型安全的API层
- 实现Coordinator导航模式
- 模块化应用结构

### Moya API层
```swift
// API定义
enum MovieAPI {
    case popular(page: Int)
    case nowPlaying(page: Int)
    case search(query: String)
    case details(movieId: Int)
    case credits(movieId: Int)
    case videos(movieId: Int)
}

extension MovieAPI: TargetType {
    var baseURL: URL {
        URL(string: "https://api.themoviedb.org/3")!
    }
    
    var path: String {
        switch self {
        case .popular:
            return "/movie/popular"
        case .nowPlaying:
            return "/movie/now_playing"
        case .search:
            return "/search/movie"
        case .details(let movieId):
            return "/movie/\(movieId)"
        case .credits(let movieId):
            return "/movie/\(movieId)/credits"
        case .videos(let movieId):
            return "/movie/\(movieId)/videos"
        }
    }
    
    var method: Moya.Method {
        switch self {
        case .popular, .nowPlaying, .search, .details, .credits, .videos:
            return .get
        }
    }
    
    var task: Task {
        switch self {
        case .popular(let page), .nowPlaying(let page):
            return .requestParameters(
                parameters: ["page": page], 
                encoding: URLEncoding.queryString
            )
        case .search(let query):
            return .requestParameters(
                parameters: ["query": query], 
                encoding: URLEncoding.queryString
            )
        case .details, .credits, .videos:
            return .requestPlain
        }
    }
    
    var headers: [String: String]? {
        ["Accept": "application/json"]
    }
}

// SmartCodable 与 Moya 集成
import SmartCodable
import Moya

// SmartCodable 插件
struct SmartCodablePlugin: PluginType {
    func process(_ result: Result<Response, MoyaError>, target: TargetType) -> Result<Response, MoyaError> {
        // TODO(human): 实现插件逻辑
        // 这里需要处理响应数据，检查是否可以使用SmartCodable解析
        // 可以考虑添加日志记录解析过程中的兼容性处理
        return result
    }
}

// 网络管理器
class NetworkManager {
    // 注意：认证信息只在AccessTokenPlugin中配置，避免在TargetType.headers中重复设置
    private let provider = MoyaProvider<MovieAPI>(
        plugins: [
            NetworkLoggerPlugin(configuration: .init(logOptions: .verbose)),
            AccessTokenPlugin { _ in APIConfig.apiKey },  // 统一的认证管理
            SmartCodablePlugin()  // SmartCodable解析插件
        ]
    )
    
    func request<T: Decodable>(_ target: MovieAPI, 
                               type: T.Type) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            provider.request(target) { result in
                switch result {
                case .success(let response):
                    do {
                        let decoded = try response.map(T.self)
                        continuation.resume(returning: decoded)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
```

### Coordinator模式实现
```swift
// Coordinator协议
protocol Coordinator: AnyObject {
    var childCoordinators: [Coordinator] { get set }
    var navigationController: UINavigationController { get set }
    
    func start()
}

// 应用主协调器
class AppCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController
    
    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }
    
    func start() {
        showMovieList()
    }
    
    private func showMovieList() {
        let movieListCoordinator = MovieListCoordinator(
            navigationController: navigationController
        )
        movieListCoordinator.delegate = self
        childCoordinators.append(movieListCoordinator)
        movieListCoordinator.start()
    }
}

// 电影列表协调器
class MovieListCoordinator: Coordinator {
    weak var delegate: MovieListCoordinatorDelegate?
    var childCoordinators: [Coordinator] = []
    var navigationController: UINavigationController
    
    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }
    
    func start() {
        let viewModel = MovieListViewModel()
        let viewController = MovieListViewController(viewModel: viewModel)
        viewController.coordinator = self
        navigationController.pushViewController(viewController, animated: false)
    }
    
    func showMovieDetail(_ movie: Movie) {
        let detailCoordinator = MovieDetailCoordinator(
            navigationController: navigationController,
            movie: movie
        )
        childCoordinators.append(detailCoordinator)
        detailCoordinator.start()
    }
}
```

### 实践任务
1. 使用Moya重构网络层
2. 实现完整的Coordinator导航流程
3. 添加深度链接支持
4. 实现模块间通信

## 📅 Week 7-8: GRDB数据持久化与Repository模式

### 学习目标
- 掌握GRDB数据库操作
- 实现Repository模式
- 构建离线优先架构

### GRDB数据模型
```swift
// 数据库模型
struct MovieRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "movies"
    
    let id: Int64
    let title: String
    let overview: String
    let posterPath: String?
    let releaseDate: Date
    let voteAverage: Double
    let isFavorite: Bool
    let lastUpdated: Date
}

// 模型映射扩展
extension MovieRecord {
    // 从网络Movie映射到数据库记录
    init(from movie: Movie) {
        self.id = Int64(movie.id)
        self.title = movie.title
        self.overview = movie.overview
        self.posterPath = movie.posterPath
        // 简化示例：根据后端日期格式调整
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        self.releaseDate = formatter.date(from: movie.releaseDate) ?? Date()
        self.voteAverage = movie.voteAverage
        self.isFavorite = false
        self.lastUpdated = Date()
    }
}

// 从数据库记录映射到领域模型
extension Movie {
    init(from record: MovieRecord) {
        self.id = Int(record.id)
        self.title = record.title
        self.overview = record.overview
        self.posterPath = record.posterPath
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        self.releaseDate = formatter.string(from: record.releaseDate)
        self.voteAverage = record.voteAverage
    }
}

// 数据库管理器
class DatabaseManager {
    private let dbQueue: DatabaseQueue
    
    init() throws {
        let databaseURL = try FileManager.default
            .url(for: .applicationSupportDirectory,
                 in: .userDomainMask,
                 appropriateFor: nil,
                 create: true)
            .appendingPathComponent("MovieExplorer.sqlite")
        
        dbQueue = try DatabaseQueue(path: databaseURL.path)
        try migrator.migrate(dbQueue)
    }
    
    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        
        migrator.registerMigration("v1") { db in
            try db.create(table: "movies") { t in
                t.column("id", .integer).primaryKey()
                t.column("title", .text).notNull()
                t.column("overview", .text).notNull()
                t.column("posterPath", .text)
                t.column("releaseDate", .date).notNull()
                t.column("voteAverage", .double).notNull()
                t.column("isFavorite", .boolean).notNull().defaults(to: false)
                t.column("lastUpdated", .date).notNull()
            }
            
            try db.create(table: "searchHistory") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("query", .text).notNull().unique()
                t.column("searchedAt", .date).notNull()
            }
        }
        
        return migrator
    }
}
```

### Repository模式实现
```swift
// 电影分类枚举
enum MovieCategory {
    case popular
    case nowPlaying
    case upcoming
    case topRated
}

// Repository协议
protocol MovieRepositoryProtocol {
    func fetchPopularMovies(page: Int) async throws -> [Movie]
    func searchMovies(query: String) async throws -> [Movie]
    func getMovieDetail(id: Int) async throws -> MovieDetail
    func getFavoriteMovies() async throws -> [Movie]
    func toggleFavorite(movieId: Int) async throws
}

// Repository实现
class MovieRepository: MovieRepositoryProtocol {
    private let networkManager: NetworkManager
    private let databaseManager: DatabaseManager
    private let cachePolicy: CachePolicy
    
    init(networkManager: NetworkManager,
         databaseManager: DatabaseManager,
         cachePolicy: CachePolicy = .networkFirst) {
        self.networkManager = networkManager
        self.databaseManager = databaseManager
        self.cachePolicy = cachePolicy
    }
    
    func fetchPopularMovies(page: Int) async throws -> [Movie] {
        // 缓存策略实现
        switch cachePolicy {
        case .networkFirst:
            do {
                let movies = try await networkManager.request(
                    .popular(page: page), 
                    type: MovieResponse.self
                ).results
                try await databaseManager.saveMovies(movies)
                return movies
            } catch {
                // 网络失败，返回缓存
                return try await databaseManager.getCachedMovies(category: .popular)
            }
            
        case .cacheFirst:
            let cachedMovies = try await databaseManager.getCachedMovies(category: .popular)
            if !cachedMovies.isEmpty {
                // 后台更新
                Task {
                    try? await updateCache(page: page)
                }
                return cachedMovies
            }
            return try await fetchFromNetwork(page: page)
            
        case .networkOnly:
            return try await fetchFromNetwork(page: page)
        }
    }
    
    private func updateCache(page: Int) async throws {
        let movies = try await networkManager.request(
            .popular(page: page), 
            type: MovieResponse.self
        ).results
        try await databaseManager.saveMovies(movies)
    }
}

// 缓存策略
enum CachePolicy {
    case networkFirst
    case cacheFirst
    case networkOnly
}
```

### 高级数据库操作
```swift
extension DatabaseManager {
    // 批量操作
    func saveMovies(_ movies: [Movie]) async throws {
        try await dbQueue.write { db in
            for movie in movies {
                let record = MovieRecord(from: movie)
                try record.save(db, onConflict: .replace)
            }
        }
    }
    
    // 读取缓存的电影列表
    func getCachedMovies(category: MovieCategory = .popular) async throws -> [Movie] {
        try await dbQueue.read { db in
            // 简化示例：按评分排序返回所有电影
            try MovieRecord
                .order(Column("voteAverage").desc)
                .limit(20)  // 限制返回数量
                .fetchAll(db)
                .map(Movie.init)  // 使用扩展中定义的init方法
        }
    }
    
    // 复杂查询
    func searchMovies(query: String) async throws -> [Movie] {
        try await dbQueue.read { db in
            let pattern = "%\(query)%"
            return try MovieRecord
                .filter(Column("title").like(pattern) || 
                       Column("overview").like(pattern))
                .order(Column("voteAverage").desc)
                .fetchAll(db)
                .map(Movie.init)
        }
    }
    
    // 事务处理
    func toggleFavorite(movieId: Int) async throws {
        try await dbQueue.write { db in
            if var movie = try MovieRecord.fetchOne(db, id: movieId) {
                movie.isFavorite.toggle()
                try movie.update(db)
            }
        }
    }
    
    // 观察数据变化
    func observeFavorites() -> AsyncStream<[Movie]> {
        AsyncStream { continuation in
            let observation = ValueObservation
                .tracking { db in
                    try MovieRecord
                        .filter(Column("isFavorite") == true)
                        .fetchAll(db)
                }
                .removeDuplicates()
            
            let cancellable = observation.start(
                in: dbQueue,
                onError: { _ in continuation.finish() },
                onChange: { records in
                    let movies = records.map(Movie.init)
                    continuation.yield(movies)
                }
            )
            
            continuation.onTermination = { _ in
                cancellable.cancel()
            }
        }
    }
}
```

### 实践任务
1. 实现完整的Repository层
2. 添加离线数据同步
3. 实现数据库迁移
4. 构建响应式数据观察

## 📅 Week 9: Kingfisher图片处理与性能优化

### 学习目标
- 掌握Kingfisher图片加载
- 实现自定义图片处理器
- 性能监控与优化

### Kingfisher集成
```swift
// 基础使用
imageView.kf.setImage(
    with: URL(string: movie.posterURL),
    placeholder: UIImage(named: "placeholder"),
    options: [
        .transition(.fade(0.2)),
        .processor(DownsamplingImageProcessor(size: imageView.bounds.size)),
        .scaleFactor(UIScreen.main.scale),
        .cacheOriginalImage
    ]
)

// 自定义图片处理器
struct BlurImageProcessor: ImageProcessor {
    let blurRadius: CGFloat
    
    var identifier: String {
        "blur(\(blurRadius))"
    }
    
    func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        switch item {
        case .image(let image):
            return image.kf.blurred(withRadius: blurRadius)
        case .data(let data):
            guard let image = KFCrossPlatformImage(data: data) else { return nil }
            return image.kf.blurred(withRadius: blurRadius)
        }
    }
}

// 图片管理器
class ImageManager {
    static let shared = ImageManager()
    
    private init() {
        setupCache()
    }
    
    private func setupCache() {
        // 内存缓存配置
        ImageCache.default.memoryStorage.config.totalCostLimit = 100 * 1024 * 1024 // 100MB
        ImageCache.default.memoryStorage.config.countLimit = 100
        
        // 磁盘缓存配置
        ImageCache.default.diskStorage.config.sizeLimit = 200 * 1024 * 1024 // 200MB
        ImageCache.default.diskStorage.config.expiration = .days(7)
    }
    
    func loadImage(url: String, 
                   size: CGSize,
                   completion: @escaping (Result<UIImage, Error>) -> Void) {
        guard let url = URL(string: url) else {
            completion(.failure(ImageError.invalidURL))
            return
        }
        
        let processor = DownsamplingImageProcessor(size: size) 
                        |> RoundCornerImageProcessor(cornerRadius: 8)
        
        KingfisherManager.shared.retrieveImage(
            with: url,
            options: [.processor(processor)],
            completionHandler: { result in
                switch result {
                case .success(let value):
                    completion(.success(value.image))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        )
    }
}
```

### 性能优化实战
```swift
// 列表性能优化
class OptimizedMovieCell: UITableViewCell {
    private var imageLoadTask: DownloadTask?
    
    override func prepareForReuse() {
        super.prepareForReuse()
        // 取消未完成的图片加载
        imageLoadTask?.cancel()
        posterImageView.image = nil
    }
    
    func configure(with movie: Movie) {
        // 预加载优化
        let url = URL(string: movie.posterURL)
        let targetSize = posterImageView.bounds.size
        
        imageLoadTask = posterImageView.kf.setImage(
            with: url,
            placeholder: UIImage(named: "placeholder"),
            options: [
                .processor(DownsamplingImageProcessor(size: targetSize)),
                .scaleFactor(UIScreen.main.scale),
                .transition(.fade(0.2)),
                .loadDiskFileSynchronously,
                .onlyLoadFirstFrame // GIF优化
            ]
        )
    }
}

// 预加载策略
class ImagePrefetcher {
    private let prefetcher = ImagePrefetcher()
    
    func prefetchImages(for movies: [Movie]) {
        let urls = movies.compactMap { URL(string: $0.posterURL) }
        prefetcher.start(with: urls)
    }
    
    func cancelPrefetch() {
        prefetcher.stop()
    }
}
```

### 实践任务
1. 实现图片渐进式加载
2. 添加图片滤镜处理
3. 优化列表滚动性能
4. 实现智能预加载策略

## 📅 Week 10-11: 插件架构设计与实现

### 学习目标
- 设计可扩展的插件系统
- 实现模块化架构
- 构建插件生命周期管理

### 插件架构设计
```swift
// 必要的类型定义
protocol PluginEvent {}  // 插件事件标记协议

protocol Cancellable {   // 可取消任务协议
    func cancel()
}

// 通用取消包装器
final class AnyCancellable: Cancellable {
    private let onCancel: () -> Void
    
    init(_ onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
    }
    
    func cancel() {
        onCancel()
    }
}

// 插件协议定义
protocol Plugin {
    var identifier: String { get }
    var version: String { get }
    var dependencies: [String] { get }
    
    func initialize(context: PluginContext) async throws
    func start() async throws
    func stop() async throws
}

// 插件上下文
class PluginContext {
    private let container: DependencyContainer
    private let eventBus: EventBus
    private let configManager: ConfigurationManager
    
    func register<T>(_ type: T.Type, factory: @escaping () -> T) {
        container.register(type, factory: factory)
    }
    
    func resolve<T>(_ type: T.Type) -> T? {
        container.resolve(type)
    }
    
    func publish(_ event: PluginEvent) {
        eventBus.publish(event)
    }
    
    func subscribe<E: PluginEvent>(_ eventType: E.Type, 
                                   handler: @escaping (E) -> Void) -> Cancellable {
        eventBus.subscribe(eventType, handler: handler)
    }
}

// 插件管理器
class PluginManager {
    private var plugins: [String: Plugin] = [:]
    private var loadedPlugins: Set<String> = []
    private let context: PluginContext
    
    func register(_ plugin: Plugin) {
        plugins[plugin.identifier] = plugin
    }
    
    func loadPlugin(_ identifier: String) async throws {
        guard let plugin = plugins[identifier] else {
            throw PluginError.notFound(identifier)
        }
        
        // 加载依赖
        for dependency in plugin.dependencies {
            if !loadedPlugins.contains(dependency) {
                try await loadPlugin(dependency)
            }
        }
        
        // 初始化插件
        try await plugin.initialize(context: context)
        try await plugin.start()
        
        loadedPlugins.insert(identifier)
    }
}
```

### 具体插件实现
```swift
// 网络监控插件
class NetworkMonitorPlugin: Plugin {
    let identifier = "com.movieexplorer.network-monitor"
    let version = "1.0.0"
    let dependencies: [String] = []
    
    private var monitor: NWPathMonitor?
    private var queue = DispatchQueue(label: "NetworkMonitor")
    
    func initialize(context: PluginContext) async throws {
        // 注册服务
        context.register(NetworkStatusProvider.self) { [weak self] in
            self ?? NetworkStatusProvider()
        }
    }
    
    func start() async throws {
        monitor = NWPathMonitor()
        monitor?.pathUpdateHandler = { [weak self] path in
            self?.handleNetworkChange(path)
        }
        monitor?.start(queue: queue)
    }
    
    func stop() async throws {
        monitor?.cancel()
        monitor = nil
    }
    
    private func handleNetworkChange(_ path: NWPath) {
        let event = NetworkStatusChangedEvent(
            isConnected: path.status == .satisfied,
            isExpensive: path.isExpensive,
            connectionType: getConnectionType(path)
        )
        context.publish(event)
    }
}

// 分析插件
class AnalyticsPlugin: Plugin {
    let identifier = "com.movieexplorer.analytics"
    let version = "1.0.0"
    let dependencies = ["com.movieexplorer.network-monitor"]
    
    private var eventQueue: [AnalyticsEvent] = []
    private let lock = NSLock()
    
    func initialize(context: PluginContext) async throws {
        // 订阅应用事件
        context.subscribe(UserActionEvent.self) { [weak self] event in
            self?.trackUserAction(event)
        }
        
        // 注册分析服务
        context.register(AnalyticsService.self) { [weak self] in
            self ?? AnalyticsService()
        }
    }
    
    func start() async throws {
        // 开始收集数据
        startBatchUpload()
    }
    
    private func trackUserAction(_ event: UserActionEvent) {
        lock.lock()
        defer { lock.unlock() }
        
        let analyticsEvent = AnalyticsEvent(
            name: event.action,
            parameters: event.parameters,
            timestamp: Date()
        )
        eventQueue.append(analyticsEvent)
    }
}
```

### 插件通信机制
```swift
// 事件总线
class EventBus {
    private var subscribers: [ObjectIdentifier: Any] = [:]
    private let lock = NSRecursiveLock()
    
    func subscribe<E: PluginEvent>(_ eventType: E.Type, 
                                   handler: @escaping (E) -> Void) -> Cancellable {
        lock.lock()
        defer { lock.unlock() }
        
        let key = ObjectIdentifier(eventType)
        var handlers = (subscribers[key] as? [UUID: (E) -> Void]) ?? [:]
        let id = UUID()
        handlers[id] = handler
        subscribers[key] = handlers
        
        return AnyCancellable { [weak self] in
            self?.unsubscribe(eventType, id: id)
        }
    }
    
    func publish<E: PluginEvent>(_ event: E) {
        lock.lock()
        let handlers = subscribers[ObjectIdentifier(type(of: event))] as? [UUID: (E) -> Void]
        lock.unlock()
        
        handlers?.values.forEach { handler in
            handler(event)
        }
    }
}

// 插件间依赖注入
class DependencyContainer {
    private var services: [ObjectIdentifier: Any] = [:]
    private var factories: [ObjectIdentifier: () -> Any] = [:]
    
    func register<T>(_ type: T.Type, instance: T) {
        services[ObjectIdentifier(type)] = instance
    }
    
    func register<T>(_ type: T.Type, factory: @escaping () -> T) {
        factories[ObjectIdentifier(type)] = factory
    }
    
    func resolve<T>(_ type: T.Type) -> T? {
        let key = ObjectIdentifier(type)
        
        if let service = services[key] as? T {
            return service
        }
        
        if let factory = factories[key] {
            let instance = factory() as! T
            services[key] = instance
            return instance
        }
        
        return nil
    }
}
```

### 实践任务
1. 设计插件系统架构
2. 实现核心插件（网络、缓存、分析）
3. 构建插件热加载机制
4. 实现插件市场UI

## 📅 Week 12: 音视频功能与架构总结

### 学习目标
- 实现视频播放功能
- 掌握HaishinKit实时流媒体
- 架构模式总结对比
- 性能优化最佳实践

### 视频播放器实现
```swift
// 视频播放插件
class VideoPlayerPlugin: Plugin {
    let identifier = "com.movieexplorer.video-player"
    let version = "1.0.0"
    let dependencies: [String] = []
    
    func initialize(context: PluginContext) async throws {
        context.register(VideoPlayerService.self) { 
            VideoPlayerService()
        }
    }
}

// 播放器服务
class VideoPlayerService {
    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var observers: [Any] = []
    
    func playVideo(url: URL) {
        playerItem = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: playerItem)
        
        setupObservers()
        player?.play()
    }
    
    private func setupObservers() {
        // 播放状态观察
        let statusObserver = playerItem?.observe(\.status) { [weak self] item, _ in
            switch item.status {
            case .readyToPlay:
                self?.handleReadyToPlay()
            case .failed:
                self?.handlePlaybackError(item.error)
            default:
                break
            }
        }
        
        if let observer = statusObserver {
            observers.append(observer)
        }
        
        // 播放进度观察
        let interval = CMTime(seconds: 0.1, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        let timeObserver = player?.addPeriodicTimeObserver(
            forInterval: interval,
            queue: .main
        ) { [weak self] time in
            self?.updatePlaybackProgress(time)
        }
        
        if let observer = timeObserver {
            observers.append(observer)
        }
    }
}

// 视频缓存策略
class VideoCacheManager {
    private let cache = URLCache(
        memoryCapacity: 100 * 1024 * 1024,  // 100MB
        diskCapacity: 1024 * 1024 * 1024,   // 1GB
        diskPath: "video_cache"
    )
    
    func cacheVideo(url: URL) async throws {
        let request = URLRequest(url: url)
        let (data, response) = try await URLSession.shared.data(for: request)
        
        let cachedResponse = CachedURLResponse(
            response: response,
            data: data,
            userInfo: nil,
            storagePolicy: .allowed
        )
        
        cache.storeCachedResponse(cachedResponse, for: request)
    }
}
```

### HaishinKit实时流媒体实现
```swift
// 实时流媒体插件
import HaishinKit
import AVFoundation

class LiveStreamPlugin: Plugin {
    let identifier = "com.movieexplorer.livestream"
    let version = "1.0.0"
    let dependencies = ["com.movieexplorer.network"]
    
    func initialize(context: PluginContext) async throws {
        context.register(LiveStreamService.self) {
            LiveStreamService()
        }
    }
}

// 直播服务
class LiveStreamService {
    private let rtmpConnection = RTMPConnection()
    private let rtmpStream: RTMPStream
    private var retryCount = 0
    private let maxRetryCount = 5
    
    init() {
        rtmpStream = RTMPStream(connection: rtmpConnection)
        setupStream()
    }
    
    private func setupStream() {
        // 视频设置
        rtmpStream.videoSettings = [
            .width: 1280,
            .height: 720,
            .bitrate: 160 * 1024, // 160 Kbps
            .profileLevel: kVTProfileLevel_H264_Baseline_3_1
        ]
        
        // 音频设置
        rtmpStream.audioSettings = [
            .sampleRate: 44100,
            .bitrate: 32 * 1024, // 32 Kbps
        ]
        
        // 添加事件监听
        rtmpConnection.addEventListener(.rtmpStatus, selector: #selector(rtmpStatusHandler), observer: self)
        rtmpConnection.addEventListener(.ioError, selector: #selector(rtmpErrorHandler), observer: self)
    }
    
    // 开始直播
    func startLiveStream(url: String, streamKey: String) async throws {
        // 设置摄像头和麦克风
        try await setupCameraAndMicrophone()
        
        // 连接RTMP服务器
        rtmpConnection.connect(url)
        
        // 等待连接成功后发布流
        try await waitForConnection()
        rtmpStream.publish(streamKey)
    }
    
    private func setupCameraAndMicrophone() async throws {
        // 请求权限
        guard await requestCameraPermission(),
              await requestMicrophonePermission() else {
            throw StreamError.permissionDenied
        }
        
        // 设置视频源
        let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        rtmpStream.attachCamera(camera)
        
        // 设置音频源
        let microphone = AVCaptureDevice.default(for: .audio)
        rtmpStream.attachAudio(microphone)
    }
    
    // 切换摄像头
    func switchCamera() {
        guard let camera = rtmpStream.videoCapture(for: 0)?.device else { return }
        
        let position: AVCaptureDevice.Position = camera.position == .back ? .front : .back
        if let newCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) {
            rtmpStream.attachCamera(newCamera)
        }
    }
    
    // 美颜滤镜
    func applyBeautyFilter(intensity: Float) {
        let filter = CIFilter(name: "CIColorControls")
        filter?.setValue(intensity, forKey: kCIInputBrightnessKey)
        filter?.setValue(1.0 + intensity * 0.2, forKey: kCIInputSaturationKey)
        
        rtmpStream.videoCapture(for: 0)?.imageOutput = { image in
            filter?.setValue(image, forKey: kCIInputImageKey)
            return filter?.outputImage ?? image
        }
    }
    
    // 网络自适应
    @objc private func rtmpStatusHandler(_ notification: Notification) {
        guard let data = notification.userInfo,
              let code = data["code"] as? String else { return }
        
        switch code {
        case RTMPConnection.Code.connectSuccess.rawValue:
            print("连接成功")
            retryCount = 0
            
        case RTMPConnection.Code.connectFailed.rawValue:
            print("连接失败")
            handleReconnect()
            
        case RTMPStream.Code.publishStart.rawValue:
            print("开始推流")
            startNetworkMonitoring()
            
        default:
            break
        }
    }
    
    private func startNetworkMonitoring() {
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            let stats = self.rtmpStream.info
            let currentBitrate = stats.currentBytesOutPerSecond * 8
            
            // 动态调整码率
            if currentBitrate < 100 * 1024 { // 网络差
                self.rtmpStream.videoSettings[.bitrate] = 80 * 1024
            } else if currentBitrate > 200 * 1024 { // 网络好
                self.rtmpStream.videoSettings[.bitrate] = 160 * 1024
            }
        }
    }
    
    // 停止直播
    func stopLiveStream() {
        rtmpStream.close()
        rtmpConnection.close()
    }
}

// SRT协议支持
extension LiveStreamService {
    func startSRTStream(url: String) async throws {
        let srtConnection = SRTConnection()
        let srtStream = SRTStream(connection: srtConnection)
        
        // SRT特有设置 - 低延迟
        srtStream.latency = 200 // 200ms延迟
        
        // 连接并推流
        srtConnection.connect(url)
        srtStream.publish()
    }
}
```

### 架构模式对比总结

#### MVC vs MVVM vs Plugin架构
```swift
// MVC - 简单直接，但容易臃肿
class MovieListVC_MVC: UIViewController {
    func loadData() {
        // 直接在Controller处理所有逻辑
        AF.request(url).response { response in
            self.tableView.reloadData()
        }
    }
}

// MVVM - 解耦UI和业务逻辑
class MovieListVC_MVVM: UIViewController {
    let viewModel: MovieListViewModel
    
    func setupBindings() {
        viewModel.$movies
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
            }
            .store(in: &cancellables)
    }
}

// Plugin Architecture - 高度模块化，易扩展
class MovieListVC_Plugin: UIViewController {
    let pluginContext: PluginContext
    
    func loadData() {
        // 通过插件系统获取服务
        let networkService = pluginContext.resolve(NetworkService.self)
        let cacheService = pluginContext.resolve(CacheService.self)
        
        // 发布事件，让插件响应
        pluginContext.publish(DataRequestEvent(type: .movies))
    }
}
```

### 性能优化总结
```swift
// 1. 内存优化
class MemoryOptimizer {
    // 使用弱引用避免循环引用
    weak var delegate: OptmizerDelegate?
    
    // 及时释放大对象
    func processLargeData() {
        autoreleasepool {
            let largeData = loadData()
            process(largeData)
        }
    }
}

// 2. 异步优化
class AsyncOptimizer {
    // 使用Actor保证线程安全
    actor DataProcessor {
        private var cache: [String: Data] = [:]
        
        func process(_ key: String) async -> Data? {
            if let cached = cache[key] {
                return cached
            }
            
            let processed = await heavyProcessing()
            cache[key] = processed
            return processed
        }
    }
}

// 3. 渲染优化
class RenderOptimizer {
    // 异步渲染
    func renderComplexView() {
        DispatchQueue.global().async {
            let renderedImage = self.renderOffscreen()
            DispatchQueue.main.async {
                self.imageView.image = renderedImage
            }
        }
    }
    
    // 预计算布局
    func precomputeLayouts() {
        layouts = items.map { item in
            LayoutCache(size: calculateSize(for: item))
        }
    }
}
```

### 架构选择建议

1. **小型应用**: MVC足够，保持简单
2. **中型应用**: MVVM + Coordinator，平衡复杂度
3. **大型应用**: Plugin Architecture，支持团队协作
4. **特定场景**:
   - 表单密集: MVVM + Combine
   - 实时更新: Actor + AsyncStream  
   - 离线优先: Repository + Cache Layer
   - 多团队: Plugin + Module Federation

### 实践任务
1. 实现视频播放器插件
2. 使用HaishinKit实现直播功能
3. 对比不同架构的性能表现
4. 完成MovieExplorer完整功能
5. 添加实时评论功能（直播+聊天）
6. 编写架构迁移指南

## 📖 学习资源与参考

### 官方文档
- [Swift官方文档](https://docs.swift.org)
- [Alamofire Documentation](https://github.com/Alamofire/Alamofire)
- [Moya Documentation](https://github.com/Moya/Moya)
- [GRDB Documentation](https://github.com/groue/GRDB.swift)
- [Kingfisher Documentation](https://github.com/onevcat/Kingfisher)
- [HaishinKit Documentation](https://github.com/shogo4405/HaishinKit.swift)

### 推荐书籍
- 《iOS网络编程实战》
- 《Swift设计模式》
- 《高性能iOS应用开发》

### 视频教程
- WWDC Sessions (网络、性能、并发相关)
- Ray Wenderlich网络编程系列
- Hacking with Swift高级教程

### 社区支持
- Swift论坛
- iOS开发者社区
- Stack Overflow

### 实践项目
- GitHub上的开源项目分析
- LeetCode数据结构练习
- 参与开源框架贡献

### 进阶主题
- TCA (The Composable Architecture)
- Clean Architecture实践
- 微服务架构在iOS中的应用
- SwiftUI与架构模式结合

## 🔄 复习机制

### 每日复习（15分钟）
- 回顾当天学习要点
- 整理代码片段
- 记录遇到的问题

### 每周复习（2小时）
- 完成周练习项目
- 阅读相关源码
- 编写学习总结

### 阶段复习（每3周）
- 整体知识梳理
- 项目代码审查
- 性能优化实践

### 最终复习（第12周）
- 完整项目演示
- 架构设计文档
- 面试题准备

## 💡 学习建议

### 高效学习方法
1. **理论先行**：先理解概念，再动手实践
2. **项目驱动**：所有知识点都在项目中应用
3. **源码阅读**：深入理解实现原理
4. **笔记整理**：使用思维导图整理知识体系
5. **社区交流**：参与技术社区讨论

### 常见陷阱避免
1. **避免过度设计**：先实现基础功能，再优化
2. **注意内存管理**：及时释放资源，避免循环引用
3. **合理使用缓存**：平衡性能与内存占用
4. **测试覆盖完整**：单元测试、集成测试并重
5. **文档及时更新**：代码变更同步更新文档

### 进阶方向
1. **Combine框架**：响应式编程深度应用
2. **SwiftUI集成**：现代UI框架结合
3. **GraphQL**：替代REST的API方案
4. **WebRTC**：实时音视频通信
5. **机器学习**：Core ML集成

## 📊 性能基准与质量标准

### 性能指标基准
| 场景 | 指标 | 目标值 | 测量工具 |
|-----|------|--------|----------|
| 列表滚动 | 帧率 | ≥55 FPS | Instruments - Core Animation |
| 图片加载 | 首屏时间 | <600ms (P75) | 自定义计时器 |
| API请求 | 响应时间 | <200ms (P50) | Network Profiler |
| 内存使用 | 增长率 | <10MB/1000条 | Memory Graph |
| 启动时间 | 冷启动 | <1.5s | MetricKit |
| CPU使用率 | 峰值 | <80% | Instruments - Time Profiler |

### 代码质量标准
| 维度 | 要求 | 工具 | 执行时机 |
|-----|------|------|----------|
| 测试覆盖率 | ≥60% (核心≥80%) | XCTest + Coverage | 每次提交 |
| 代码规范 | 0违规 | SwiftLint | Git pre-commit |
| 内存泄漏 | 0 | Instruments - Leaks | 每周检查 |
| 崩溃率 | <0.1% | Crashlytics/Firebase | 持续监控 |
| 编译警告 | 0 | Xcode Build | 每次构建 |
| 代码复杂度 | <10/方法 | SwiftLint Cyclomatic | 代码评审 |

### 网络层性能要求
```swift
// 性能监控示例
class NetworkPerformanceMonitor {
    static func measure<T>(_ operation: () async throws -> T) async throws -> (result: T, metrics: Metrics) {
        let startTime = CFAbsoluteTimeGetCurrent()
        let startMemory = getMemoryUsage()
        
        let result = try await operation()
        
        let endTime = CFAbsoluteTimeGetCurrent()
        let endMemory = getMemoryUsage()
        
        let metrics = Metrics(
            duration: endTime - startTime,
            memoryDelta: endMemory - startMemory
        )
        
        // 性能断言
        assert(metrics.duration < 1.0, "操作超时")
        assert(metrics.memoryDelta < 5_000_000, "内存使用过高")
        
        return (result, metrics)
    }
}
```

### UI性能监控
```swift
// 滚动性能监控
class ScrollPerformanceMonitor: UITableViewDelegate {
    private var displayLink: CADisplayLink?
    private var frameDrops = 0
    
    func startMonitoring() {
        displayLink = CADisplayLink(target: self, selector: #selector(tick))
        displayLink?.add(to: .main, forMode: .common)
    }
    
    @objc private func tick(_ displayLink: CADisplayLink) {
        let actualFrameTime = displayLink.targetTimestamp - displayLink.timestamp
        let expectedFrameTime = 1.0 / 60.0
        
        if actualFrameTime > expectedFrameTime * 1.2 {
            frameDrops += 1
            print("⚠️ 掉帧检测: \(frameDrops)")
        }
    }
}
```

### 持续集成质量门槛
- 单元测试必须全部通过
- 代码覆盖率不能低于上次提交
- SwiftLint检查必须通过
- 性能测试不能有显著退化
- 内存使用不能超过基线10%

## 📊 学习成果评估

### 技能验收标准（SMART原则）

#### Week 1-2: Alamofire网络基础
- [ ] **S**pecific: 实现包含认证、重试、超时的网络请求模块
- [ ] **M**easurable: 网络成功率≥99%，超时自动重试3次，单测覆盖率≥80%
- [ ] **A**chievable: 基于提供的标准模板实现
- [ ] **R**elevant: 对应真实API调用场景
- [ ] **T**ime-bound: 2周内完成并通过代码评审

#### Week 3-4: MVVM架构与数据绑定
- [ ] **S**: 重构MVC项目为MVVM，实现双向数据绑定
- [ ] **M**: UI响应时间<100ms，内存泄漏=0，绑定正确率100%
- [ ] **A**: 提供Observable实现参考
- [ ] **R**: 解决UI与逻辑耦合问题
- [ ] **T**: 2周内完成，包含单元测试

#### Week 5-6: Moya网络抽象与Coordinator
- [ ] **S**: 构建类型安全的API层，实现多页面导航管理
- [ ] **M**: API类型错误=0，导航栈管理正确，内存占用稳定
- [ ] **A**: 基于Moya最佳实践
- [ ] **R**: 支持复杂业务场景
- [ ] **T**: 2周内交付可扩展方案

#### Week 7-8: GRDB数据持久化
- [ ] **S**: 实现离线优先的数据管理系统
- [ ] **M**: 数据库操作<50ms，缓存命中率>70%，并发安全100%
- [ ] **A**: 提供迁移脚本模板
- [ ] **R**: 支持离线使用场景
- [ ] **T**: 2周内完成Repository层

#### Week 9-12: 高级特性与架构
- [ ] **S**: 图片优化、插件系统、音视频功能集成
- [ ] **M**: 图片加载<1s，插件热加载成功，直播延迟<500ms
- [ ] **A**: 分阶段实施，逐步验证
- [ ] **R**: 完整产品级功能
- [ ] **T**: 4周内完成并发布Demo

### 项目里程碑与验收标准

#### Week 2: 基础网络功能
**交付物**：
- 完整的网络层模块
- API请求/响应日志系统
- 错误处理机制

**验收标准（DoD）**：
- [ ] 所有网络请求通过单元测试
- [ ] 实现请求取消和超时处理
- [ ] 网络层代码覆盖率≥80%
- [ ] 通过1000次并发请求压力测试
- [ ] SwiftLint检查0警告

#### Week 4: MVVM架构实现
**交付物**：
- 重构后的MVVM项目结构
- 数据绑定机制
- ViewModel单元测试

**验收标准（DoD）**：
- [ ] View与ViewModel完全解耦
- [ ] 数据绑定响应时间<100ms
- [ ] 内存泄漏检测通过
- [ ] UI自动化测试覆盖主要流程
- [ ] 代码评审通过

#### Week 6: Coordinator导航
**交付物**：
- Coordinator导航系统
- Moya网络抽象层
- 深度链接支持

**验收标准（DoD）**：
- [ ] 导航逻辑与ViewController分离
- [ ] 支持多种导航模式（push/modal/tab）
- [ ] 内存管理正确，无循环引用
- [ ] API定义类型安全
- [ ] 集成测试通过

#### Week 8: 离线数据管理
**交付物**：
- GRDB数据层实现
- Repository模式
- 数据同步机制

**验收标准（DoD）**：
- [ ] 数据库迁移脚本测试通过
- [ ] CRUD操作响应<50ms
- [ ] 离线/在线模式无缝切换
- [ ] 数据一致性保证
- [ ] 并发测试无死锁

#### Week 10-12: 完整应用发布
**交付物**：
- 图片加载优化
- 插件系统架构
- 音视频功能（可选）
- 完整的MovieExplorer应用

**验收标准（DoD）**：
- [ ] 应用崩溃率<0.1%
- [ ] 列表滚动≥55fps
- [ ] 冷启动时间<1.5s
- [ ] 所有功能集成测试通过
- [ ] 发布到TestFlight

## 📊 学习进度跟踪

### 里程碑检查点
- [ ] Week 0: Swift高级特性掌握
- [ ] Week 2: Alamofire网络层完成
- [ ] Week 4: MVVM架构实现
- [ ] Week 6: Coordinator + Moya集成
- [ ] Week 8: Repository模式 + GRDB离线支持
- [ ] Week 9: Kingfisher图片优化完成
- [ ] Week 11: 插件系统运行
- [ ] Week 12: MovieExplorer项目发布

### 技能评估标准
| 技能领域 | 初级 | 中级 | 高级 | 专家 |
|---------|------|------|------|------|
| Swift高级特性 | async/await基础 | Actor模型 | Sendable协议 | 并发架构设计 |
| Alamofire | 基础请求 | 错误处理 | 拦截器 | 源码理解 |
| Moya | API定义 | 插件使用 | 自定义插件 | 架构设计 |
| GRDB | CRUD操作 | 关系查询 | 性能优化 | 迁移策略 |
| Kingfisher | 基础加载 | 缓存管理 | 图片处理 | 内存优化 |
| HaishinKit | 基础推流 | 多协议支持 | 网络自适应 | 自定义滤镜 |
| 架构模式 | MVC理解 | MVVM实现 | Clean架构 | 插件架构 |

## 🎯 最终目标

通过12周的系统学习，你将：

1. **掌握Swift高级特性**：Actor、async/await、Sendable等现代并发编程
2. **精通iOS网络栈**：从底层HTTP到高层抽象，包括Alamofire和Moya
3. **建立数据管理体系**：网络、缓存、持久化一体化解决方案
4. **掌握实时流媒体**：使用HaishinKit实现RTMP/SRT直播推流
5. **掌握架构演进**：从MVC到插件架构的完整演进路径
6. **具备架构设计能力**：能够根据项目需求选择和设计合适的架构
7. **拥有性能优化经验**：内存、网络、UI全方位优化技能
8. **形成最佳实践理念**：代码质量、测试、文档规范

---

> 💪 **坚持就是胜利！** 每天进步一点点，12周后你将成为iOS架构专家！

## 📝 更新日志

- 2025-09-01：评估方案全面升级
  - 新增环境配置与版本矩阵，明确开发环境要求
  - 将评估标准改造为SMART原则，提升可操作性
  - 补充完整可运行代码示例，解决依赖缺失问题
  - 为每周任务添加明确的DoD验收标准
  - 新增性能基准与质量标准章节，量化评估指标
  - 统一Moya认证配置，避免重复设置
  - 补充模型映射和类型定义，确保示例可运行
- 2024-01-29：架构增强版创建，整合架构演进路径和Swift高级特性
# Swift高级编程专题 - 优雅编码指南

## 🎯 概述

本指南深入探讨Swift高级编程技术，帮助你编写优雅、安全、高性能的代码。涵盖架构设计、并发编程、内存管理、类型安全等核心主题。

## 📋 目录

1. [架构设计模式](#架构设计模式)
2. [中心化状态管理](#中心化状态管理)
3. [多队列并发编程](#多队列并发编程)
4. [状态机生命周期管理](#状态机生命周期管理)
5. [let变量与不可变性设计](#let变量与不可变性设计)
6. [可选值优雅处理](#可选值优雅处理)
7. [闭包高级特性](#闭包高级特性)
8. [Codable协议深入](#codable协议深入)
9. [线程安全与锁机制](#线程安全与锁机制)
10. [Sendable协议与并发安全](#sendable协议与并发安全)
11. [Combine响应式编程](#combine响应式编程)

## 1. 架构设计模式

### 核心原则
- **单一职责**: 每个组件只负责一个功能
- **依赖倒置**: 依赖抽象而非具体实现
- **开闭原则**: 对扩展开放，对修改关闭

### 实战架构模式

#### Coordinator架构
```swift
// 协调器协议定义
protocol Coordinator: AnyObject {
    var navigationController: UINavigationController { get set }
    var childCoordinators: [Coordinator] { get set }
    
    func start()
    func coordinate(to coordinator: Coordinator)
    func didFinish(coordinator: Coordinator)
}

// 基础协调器实现
class BaseCoordinator: Coordinator {
    var navigationController: UINavigationController
    var childCoordinators: [Coordinator] = []
    
    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }
    
    func start() {
        fatalError("Start method must be implemented")
    }
    
    func coordinate(to coordinator: Coordinator) {
        childCoordinators.append(coordinator)
        coordinator.start()
    }
    
    func didFinish(coordinator: Coordinator) {
        childCoordinators.removeAll { $0 === coordinator }
    }
}

// 应用协调器示例
class AppCoordinator: BaseCoordinator {
    override func start() {
        showMainFlow()
    }
    
    private func showMainFlow() {
        let mainCoordinator = MainCoordinator(
            navigationController: navigationController
        )
        coordinate(to: mainCoordinator)
    }
}
```

#### Clean Architecture分层
```swift
// Domain层 - 业务实体
struct Movie {
    let id: String
    let title: String
    let rating: Double
}

// Domain层 - 用例协议
protocol FetchMoviesUseCase {
    func execute() async throws -> [Movie]
}

// Data层 - 仓库协议
protocol MovieRepository {
    func fetchMovies() async throws -> [Movie]
}

// Data层 - 仓库实现
class MovieRepositoryImpl: MovieRepository {
    private let remoteDataSource: RemoteDataSource
    private let localDataSource: LocalDataSource
    
    func fetchMovies() async throws -> [Movie] {
        do {
            let movies = try await remoteDataSource.fetchMovies()
            try await localDataSource.saveMovies(movies)
            return movies
        } catch {
            return try await localDataSource.getMovies()
        }
    }
}

// Presentation层 - ViewModel
@MainActor
class MovieListViewModel: ObservableObject {
    @Published private(set) var movies: [Movie] = []
    @Published private(set) var isLoading = false
    
    private let fetchMoviesUseCase: FetchMoviesUseCase
    
    init(fetchMoviesUseCase: FetchMoviesUseCase) {
        self.fetchMoviesUseCase = fetchMoviesUseCase
    }
    
    func loadMovies() async {
        isLoading = true
        do {
            movies = try await fetchMoviesUseCase.execute()
        } catch {
            // Handle error
        }
        isLoading = false
    }
}
```

## 2. 中心化状态管理

### Store模式实现
```swift
// 状态定义
struct AppState {
    var user: User?
    var movies: [Movie] = []
    var isLoading = false
    var error: Error?
}

// Action定义
enum AppAction {
    case login(User)
    case logout
    case setMovies([Movie])
    case setLoading(Bool)
    case setError(Error?)
}

// Reducer
func appReducer(state: inout AppState, action: AppAction) {
    switch action {
    case .login(let user):
        state.user = user
    case .logout:
        state.user = nil
    case .setMovies(let movies):
        state.movies = movies
    case .setLoading(let isLoading):
        state.isLoading = isLoading
    case .setError(let error):
        state.error = error
    }
}

// Store实现
@MainActor
class Store<State, Action>: ObservableObject {
    @Published private(set) var state: State
    
    private let reducer: (inout State, Action) -> Void
    
    init(initialState: State, 
         reducer: @escaping (inout State, Action) -> Void) {
        self.state = initialState
        self.reducer = reducer
    }
    
    func send(_ action: Action) {
        reducer(&state, action)
    }
}

// 使用示例
class MovieListView: UIView {
    private let store = Store(
        initialState: AppState(),
        reducer: appReducer
    )
    
    func loadMovies() {
        store.send(.setLoading(true))
        
        Task {
            do {
                let movies = try await movieService.fetchMovies()
                store.send(.setMovies(movies))
            } catch {
                store.send(.setError(error))
            }
            store.send(.setLoading(false))
        }
    }
}
```

### 依赖注入容器
```swift
// 服务容器
class ServiceContainer {
    static let shared = ServiceContainer()
    
    private var services: [String: Any] = [:]
    private let lock = NSLock()
    
    private init() {}
    
    // 注册服务
    func register<T>(_ type: T.Type, service: Any) {
        lock.lock()
        defer { lock.unlock() }
        
        let key = String(describing: type)
        services[key] = service
    }
    
    // 解析服务
    func resolve<T>(_ type: T.Type) -> T? {
        lock.lock()
        defer { lock.unlock() }
        
        let key = String(describing: type)
        return services[key] as? T
    }
}

// Property Wrapper方式注入
@propertyWrapper
struct Injected<T> {
    private let keyPath: WritableKeyPath<ServiceContainer, T?>
    
    init(_ keyPath: WritableKeyPath<ServiceContainer, T?>) {
        self.keyPath = keyPath
    }
    
    var wrappedValue: T {
        get { ServiceContainer.shared[keyPath: keyPath]! }
        set { ServiceContainer.shared[keyPath: keyPath] = newValue }
    }
}
```

## 3. 多队列并发编程

### GCD高级用法
```swift
// 自定义并发队列管理器
class QueueManager {
    // 不同优先级的队列
    static let userInteractive = DispatchQueue(
        label: "com.app.userInteractive",
        qos: .userInteractive,
        attributes: .concurrent
    )
    
    static let background = DispatchQueue(
        label: "com.app.background",
        qos: .background,
        attributes: .concurrent
    )
    
    static let serial = DispatchQueue(
        label: "com.app.serial"
    )
    
    // 队列组操作
    static func performGroupedTasks() {
        let group = DispatchGroup()
        
        group.enter()
        userInteractive.async {
            // 高优先级任务
            performUIRelatedTask()
            group.leave()
        }
        
        group.enter()
        background.async {
            // 低优先级任务
            performDataProcessing()
            group.leave()
        }
        
        group.notify(queue: .main) {
            // 所有任务完成
            updateUI()
        }
    }
    
    // 栅栏操作
    static func performBarrierOperation() {
        let queue = DispatchQueue(
            label: "com.app.barrier",
            attributes: .concurrent
        )
        
        // 并发读操作
        queue.async {
            readData()
        }
        
        // 栅栏写操作 - 独占队列
        queue.async(flags: .barrier) {
            writeData()
        }
    }
}
```

### OperationQueue高级特性
```swift
// 自定义Operation
class NetworkOperation: Operation {
    private let url: URL
    private var task: URLSessionTask?
    
    enum State: String {
        case ready, executing, finished
        
        fileprivate var keyPath: String {
            "is\(rawValue.capitalized)"
        }
    }
    
    private var state = State.ready {
        willSet {
            willChangeValue(forKey: state.keyPath)
            willChangeValue(forKey: newValue.keyPath)
        }
        didSet {
            didChangeValue(forKey: oldValue.keyPath)
            didChangeValue(forKey: state.keyPath)
        }
    }
    
    override var isExecuting: Bool {
        state == .executing
    }
    
    override var isFinished: Bool {
        state == .finished
    }
    
    override var isAsynchronous: Bool {
        true
    }
    
    override func start() {
        guard !isCancelled else {
            state = .finished
            return
        }
        
        state = .executing
        
        task = URLSession.shared.dataTask(with: url) { [weak self] _, _, _ in
            self?.finish()
        }
        task?.resume()
    }
    
    override func cancel() {
        super.cancel()
        task?.cancel()
        finish()
    }
    
    private func finish() {
        state = .finished
    }
}

// 依赖管理
class OperationManager {
    private let operationQueue = OperationQueue()
    
    func setupDependencies() {
        let downloadOp = NetworkOperation(url: imageURL)
        let processOp = ProcessImageOperation()
        let saveOp = SaveImageOperation()
        
        // 设置依赖关系
        processOp.addDependency(downloadOp)
        saveOp.addDependency(processOp)
        
        // 数据传递
        processOp.completionBlock = {
            saveOp.imageData = processOp.processedData
        }
        
        operationQueue.addOperations(
            [downloadOp, processOp, saveOp], 
            waitUntilFinished: false
        )
    }
}
```

## 4. 状态机生命周期管理

### 通用状态机实现
```swift
// 状态机协议
protocol StateMachine {
    associatedtype State
    associatedtype Event
    
    var currentState: State { get }
    func transition(with event: Event) -> State?
}

// 请求状态机示例
enum RequestState {
    case idle
    case loading
    case success(Data)
    case failure(Error)
}

enum RequestEvent {
    case startLoading
    case loadSuccess(Data)
    case loadFailure(Error)
    case reset
}

class RequestStateMachine: StateMachine {
    private(set) var currentState: RequestState = .idle
    
    func transition(with event: RequestEvent) -> RequestState? {
        let newState: RequestState?
        
        switch (currentState, event) {
        case (.idle, .startLoading):
            newState = .loading
            
        case (.loading, .loadSuccess(let data)):
            newState = .success(data)
            
        case (.loading, .loadFailure(let error)):
            newState = .failure(error)
            
        case (_, .reset):
            newState = .idle
            
        default:
            newState = nil
        }
        
        if let newState = newState {
            currentState = newState
        }
        
        return newState
    }
}

// 生命周期管理
class ViewControllerLifecycle {
    enum State {
        case notLoaded
        case loading
        case loaded
        case appearing
        case appeared
        case disappearing
        case disappeared
    }
    
    private(set) var state = State.notLoaded
    private let stateLock = NSLock()
    
    func transition(to newState: State) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        
        // 验证状态转换是否合法
        guard isValidTransition(from: state, to: newState) else {
            return false
        }
        
        state = newState
        handleStateChange(newState)
        return true
    }
    
    private func isValidTransition(from: State, to: State) -> Bool {
        switch (from, to) {
        case (.notLoaded, .loading),
             (.loading, .loaded),
             (.loaded, .appearing),
             (.appearing, .appeared),
             (.appeared, .disappearing),
             (.disappearing, .disappeared):
            return true
        default:
            return false
        }
    }
}
```

## 5. let变量与不可变性设计

### 值类型设计原则
```swift
// 不可变数据模型
struct ImmutableUser {
    let id: String
    let name: String
    let email: String
    let createdAt: Date
    
    // 创建修改后的副本
    func with(name: String? = nil, 
              email: String? = nil) -> ImmutableUser {
        ImmutableUser(
            id: self.id,
            name: name ?? self.name,
            email: email ?? self.email,
            createdAt: self.createdAt
        )
    }
}

// 使用Builder模式构建不可变对象
class UserBuilder {
    private var id: String?
    private var name: String?
    private var email: String?
    
    func setId(_ id: String) -> UserBuilder {
        self.id = id
        return self
    }
    
    func setName(_ name: String) -> UserBuilder {
        self.name = name
        return self
    }
    
    func setEmail(_ email: String) -> UserBuilder {
        self.email = email
        return self
    }
    
    func build() throws -> ImmutableUser {
        guard let id = id,
              let name = name,
              let email = email else {
            throw BuilderError.missingRequiredField
        }
        
        return ImmutableUser(
            id: id,
            name: name,
            email: email,
            createdAt: Date()
        )
    }
}
```

### Copy-on-Write优化
```swift
// 自定义COW容器
struct COWArray<Element> {
    private var storage: Storage<Element>
    
    private class Storage<Element> {
        var elements: [Element]
        
        init(elements: [Element]) {
            self.elements = elements
        }
    }
    
    init(elements: [Element] = []) {
        self.storage = Storage(elements: elements)
    }
    
    private var isUniquelyReferenced: Bool {
        isKnownUniquelyReferenced(&storage)
    }
    
    mutating func append(_ element: Element) {
        if !isUniquelyReferenced {
            storage = Storage(elements: storage.elements)
        }
        storage.elements.append(element)
    }
    
    var count: Int {
        storage.elements.count
    }
    
    subscript(index: Int) -> Element {
        get { storage.elements[index] }
        set {
            if !isUniquelyReferenced {
                storage = Storage(elements: storage.elements)
            }
            storage.elements[index] = newValue
        }
    }
}
```

## 6. 可选值优雅处理

### 高级解包技巧
```swift
// 自定义操作符
infix operator ???: NilCoalescingPrecedence

func ??? <T>(optional: T?, 
             error: @autoclosure () -> Error) throws -> T {
    guard let value = optional else {
        throw error()
    }
    return value
}

// 使用示例
func processUser() throws {
    let userId = try getUserId() ??? ValidationError.missingUserId
    let user = try fetchUser(id: userId) ??? DataError.userNotFound
}

// Optional扩展
extension Optional {
    // 条件执行
    func ifPresent(_ handler: (Wrapped) throws -> Void) rethrows {
        if case .some(let value) = self {
            try handler(value)
        }
    }
    
    // 条件映射
    func mapIf<T>(_ condition: (Wrapped) -> Bool,
                  transform: (Wrapped) -> T) -> T? {
        guard let value = self, condition(value) else {
            return nil
        }
        return transform(value)
    }
    
    // 链式解包
    func flatMapNil<T>(_ transform: (Wrapped?) -> T?) -> T? {
        transform(self)
    }
}

// Result类型转换
extension Optional {
    func toResult(error: Error) -> Result<Wrapped, Error> {
        map(Result.success) ?? .failure(error)
    }
}
```

### 可选链优化
```swift
// 安全导航
struct SafeNavigator<Root> {
    private let root: Root?
    
    init(_ root: Root?) {
        self.root = root
    }
    
    func navigate<Value>(_ keyPath: KeyPath<Root, Value?>) -> SafeNavigator<Value> {
        SafeNavigator<Value>(root?[keyPath: keyPath])
    }
    
    func value<T>(default defaultValue: T) -> T where Root == T? {
        root ?? defaultValue
    }
}

// 使用示例
let city = SafeNavigator(user)
    .navigate(\.address)
    .navigate(\.city)
    .value(default: "Unknown")
```

## 7. 闭包高级特性

### 闭包捕获与内存管理
```swift
// 捕获列表最佳实践
class NetworkManager {
    private var completionHandlers: [() -> Void] = []
    
    func fetchData(completion: @escaping (Result<Data, Error>) -> Void) {
        // 弱引用self避免循环引用
        let handler = { [weak self] in
            guard let self = self else { return }
            self.processResult(completion: completion)
        }
        
        completionHandlers.append(handler)
    }
    
    // unowned使用场景
    func setupTimer() {
        // 当确定self的生命周期长于timer时使用unowned
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [unowned self] _ in
            self.updateUI()
        }
    }
}

// 闭包作为属性
class ViewModel {
    // 使用typealias提高可读性
    typealias CompletionHandler = (Result<[String], Error>) -> Void
    
    // 避免循环引用的闭包属性
    lazy var dataLoader: () -> Void = { [weak self] in
        self?.loadData()
    }
    
    // 自定义setter闭包
    var onStateChange: ((State) -> Void)? {
        didSet {
            onStateChange?(currentState)
        }
    }
}
```

### 函数式编程与闭包
```swift
// 高阶函数组合
func compose<A, B, C>(
    _ f: @escaping (B) -> C,
    _ g: @escaping (A) -> B
) -> (A) -> C {
    { a in f(g(a)) }
}

// 柯里化
func curry<A, B, C>(
    _ f: @escaping (A, B) -> C
) -> (A) -> (B) -> C {
    { a in { b in f(a, b) } }
}

// 实际应用
let add = curry { (a: Int, b: Int) in a + b }
let add5 = add(5)
let result = add5(3) // 8

// 函数式错误处理
func flatMap<A, B>(
    _ transform: @escaping (A) throws -> B
) -> (Result<A, Error>) -> Result<B, Error> {
    { result in
        result.flatMap { a in
            Result { try transform(a) }
        }
    }
}
```

## 8. Codable协议深入

### 自定义编解码策略
```swift
// 自定义编码键
struct User: Codable {
    let id: Int
    let firstName: String
    let lastName: String
    let registrationDate: Date
    
    enum CodingKeys: String, CodingKey {
        case id = "user_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case registrationDate = "created_at"
    }
}

// 自定义编解码逻辑
struct FlexibleDate: Codable {
    let date: Date
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        // 尝试多种格式
        if let timestamp = try? container.decode(TimeInterval.self) {
            date = Date(timeIntervalSince1970: timestamp)
        } else if let dateString = try? container.decode(String.self) {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            
            guard let date = formatter.date(from: dateString) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid date format"
                )
            }
            self.date = date
        } else {
            throw DecodingError.typeMismatch(
                Date.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected TimeInterval or String"
                )
            )
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(date.timeIntervalSince1970)
    }
}

// 类型擦除
struct AnyDecodable: Decodable {
    let value: Any
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyDecodable].self) {
            value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyDecodable].self) {
            value = dict.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported type"
            )
        }
    }
}
```

### 性能优化
```swift
// 预编译的编解码器
class CodableCache<T: Codable> {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    
    init() {
        // 配置编码器
        encoder.dateEncodingStrategy = .iso8601
        encoder.keyEncodingStrategy = .convertToSnakeCase
        
        // 配置解码器
        decoder.dateDecodingStrategy = .iso8601
        decoder.keyDecodingStrategy = .convertFromSnakeCase
    }
    
    func encode(_ value: T) throws -> Data {
        try encoder.encode(value)
    }
    
    func decode(_ data: Data) throws -> T {
        try decoder.decode(T.self, from: data)
    }
}

// 增量解码
struct StreamDecoder<T: Codable> {
    private let decoder = JSONDecoder()
    private var buffer = Data()
    
    mutating func decode(chunk: Data) -> [T] {
        buffer.append(chunk)
        
        var results: [T] = []
        var startIndex = buffer.startIndex
        
        while startIndex < buffer.endIndex {
            // 查找JSON对象边界
            guard let endIndex = findJSONBoundary(
                in: buffer, 
                starting: startIndex
            ) else {
                break
            }
            
            let jsonData = buffer[startIndex..<endIndex]
            
            if let object = try? decoder.decode(T.self, from: jsonData) {
                results.append(object)
                startIndex = endIndex
            } else {
                break
            }
        }
        
        // 保留未解码的部分
        buffer = buffer[startIndex...]
        
        return results
    }
}
```

## 9. 线程安全与锁机制

### 各种锁的使用场景
```swift
// NSLock - 基础互斥锁
class ThreadSafeCounter {
    private var count = 0
    private let lock = NSLock()
    
    func increment() {
        lock.lock()
        defer { lock.unlock() }
        count += 1
    }
    
    func decrement() {
        lock.lock()
        defer { lock.unlock() }
        count -= 1
    }
    
    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

// NSRecursiveLock - 递归锁
class RecursiveCounter {
    private var count = 0
    private let lock = NSRecursiveLock()
    
    func performComplexOperation() {
        lock.lock()
        defer { lock.unlock() }
        
        count += 1
        if count < 10 {
            // 递归调用，不会死锁
            performComplexOperation()
        }
    }
}

// os_unfair_lock - 高性能自旋锁
class HighPerformanceCache<Key: Hashable, Value> {
    private var storage: [Key: Value] = [:]
    private var lock = os_unfair_lock()
    
    func get(_ key: Key) -> Value? {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return storage[key]
    }
    
    func set(_ value: Value, for key: Key) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        storage[key] = value
    }
}

// 读写锁 - 并发读，独占写
class ReadWriteCache<Key: Hashable, Value> {
    private var storage: [Key: Value] = [:]
    private let queue = DispatchQueue(
        label: "com.cache.queue",
        attributes: .concurrent
    )
    
    func get(_ key: Key) -> Value? {
        queue.sync {
            storage[key]
        }
    }
    
    func set(_ value: Value, for key: Key) {
        queue.async(flags: .barrier) {
            self.storage[key] = value
        }
    }
}

// 条件锁
class ThreadSafeQueue<T> {
    private var items: [T] = []
    private let lock = NSLock()
    private let condition = NSCondition()
    
    func enqueue(_ item: T) {
        condition.lock()
        defer { condition.unlock() }
        
        items.append(item)
        condition.signal() // 通知等待的线程
    }
    
    func dequeue() -> T {
        condition.lock()
        defer { condition.unlock() }
        
        while items.isEmpty {
            condition.wait() // 等待有元素
        }
        
        return items.removeFirst()
    }
}
```

### defer最佳实践
```swift
// 资源管理
func processFile(at path: String) throws {
    let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { file.closeFile() }
    
    // 处理文件
    let data = file.readDataToEndOfFile()
    // ...
}

// 状态恢复
class StatefulProcessor {
    private var isProcessing = false
    
    func process() {
        guard !isProcessing else { return }
        
        isProcessing = true
        defer { isProcessing = false }
        
        // 执行处理
        performProcessing()
    }
}

// 多重defer执行顺序
func demonstrateDefer() {
    print("Start")
    
    defer { print("Defer 1") }  // 最后执行
    defer { print("Defer 2") }  // 第二个执行
    defer { print("Defer 3") }  // 第一个执行
    
    print("End")
    // 输出: Start, End, Defer 3, Defer 2, Defer 1
}

// 错误处理中的defer
func riskyOperation() throws {
    let resource = acquireResource()
    var shouldCleanup = true
    
    defer {
        if shouldCleanup {
            cleanupResource(resource)
        }
    }
    
    try performOperation(with: resource)
    
    // 成功完成，不需要清理
    shouldCleanup = false
    return resource
}
```

## 10. Sendable协议与并发安全

### Sendable类型设计
```swift
// 值类型自动符合Sendable
struct User: Sendable {
    let id: String
    let name: String
}

// 类需要手动实现
final class ThreadSafeCache<Key: Hashable & Sendable, Value: Sendable>: Sendable {
    private let storage = OSAllocatedUnfairLock(initialState: [Key: Value]())
    
    func get(_ key: Key) -> Value? {
        storage.withLock { dict in
            dict[key]
        }
    }
    
    func set(_ value: Value, for key: Key) {
        storage.withLock { dict in
            dict[key] = value
        }
    }
}

// @unchecked Sendable for legacy types
class LegacyManager: @unchecked Sendable {
    private let queue = DispatchQueue(label: "legacy.queue")
    private var state: State = .idle
    
    func updateState(_ newState: State) {
        queue.sync {
            self.state = newState
        }
    }
}

// Sendable闭包
struct AsyncProcessor {
    func process(
        items: [String],
        using processor: @Sendable (String) async -> Result<String, Error>
    ) async -> [Result<String, Error>] {
        await withTaskGroup(of: Result<String, Error>.self) { group in
            for item in items {
                group.addTask {
                    await processor(item)
                }
            }
            
            var results: [Result<String, Error>] = []
            for await result in group {
                results.append(result)
            }
            return results
        }
    }
}
```

### Actor并发模型
```swift
// 基础Actor使用
actor BankAccount {
    private var balance: Double = 0
    
    func deposit(_ amount: Double) {
        balance += amount
    }
    
    func withdraw(_ amount: Double) throws -> Double {
        guard balance >= amount else {
            throw BankError.insufficientFunds
        }
        balance -= amount
        return amount
    }
    
    func getBalance() -> Double {
        balance
    }
}

// GlobalActor
@globalActor
actor DataManagerActor {
    static let shared = DataManagerActor()
}

@DataManagerActor
class DataManager {
    private var cache: [String: Data] = [:]
    
    func store(_ data: Data, key: String) {
        cache[key] = data
    }
    
    func retrieve(_ key: String) -> Data? {
        cache[key]
    }
}

// Actor隔离
actor ImageProcessor {
    private let cache = ImageCache()
    
    nonisolated func publicAPI() -> String {
        // 不访问actor状态的方法可以nonisolated
        return "ImageProcessor v1.0"
    }
    
    func processImage(_ image: UIImage) async -> UIImage? {
        // 检查缓存
        if let cached = await cache.get(for: image.hashValue) {
            return cached
        }
        
        // 处理图像
        let processed = await applyFilters(to: image)
        
        // 存入缓存
        await cache.store(processed, for: image.hashValue)
        
        return processed
    }
}
```

## 11. Combine响应式编程

### Publisher与Subscriber
```swift
// 自定义Publisher
struct TimerPublisher: Publisher {
    typealias Output = Date
    typealias Failure = Never
    
    let interval: TimeInterval
    
    func receive<S>(subscriber: S) where S: Subscriber,
                                        S.Input == Output,
                                        S.Failure == Failure {
        let subscription = TimerSubscription(
            subscriber: subscriber,
            interval: interval
        )
        subscriber.receive(subscription: subscription)
    }
}

class TimerSubscription<S: Subscriber>: Subscription 
where S.Input == Date, S.Failure == Never {
    private var subscriber: S?
    private var timer: Timer?
    private let interval: TimeInterval
    
    init(subscriber: S, interval: TimeInterval) {
        self.subscriber = subscriber
        self.interval = interval
    }
    
    func request(_ demand: Subscribers.Demand) {
        guard demand > .none else { return }
        
        timer = Timer.scheduledTimer(
            withTimeInterval: interval,
            repeats: true
        ) { [weak self] _ in
            _ = self?.subscriber?.receive(Date())
        }
    }
    
    func cancel() {
        timer?.invalidate()
        timer = nil
        subscriber = nil
    }
}
```

### 高级操作符
```swift
// 自定义操作符
extension Publisher {
    // 重试with延迟
    func retryWithDelay<S: Scheduler>(
        retries: Int,
        delay: S.SchedulerTimeType.Stride,
        scheduler: S
    ) -> AnyPublisher<Output, Failure> {
        self.catch { error -> AnyPublisher<Output, Failure> in
            Just(Void())
                .delay(for: delay, scheduler: scheduler)
                .flatMap { _ -> AnyPublisher<Output, Failure> in
                    self.retry(retries - 1)
                        .eraseToAnyPublisher()
                }
                .eraseToAnyPublisher()
        }
        .eraseToAnyPublisher()
    }
    
    // 缓存最新值
    func shareReplay(_ count: Int = 1) -> AnyPublisher<Output, Failure> {
        return multicast { PassthroughSubject<Output, Failure>() }
            .autoconnect()
            .eraseToAnyPublisher()
    }
}

// 组合多个Publisher
class CombineViewModel {
    @Published var searchText = ""
    @Published var filterType: FilterType = .all
    @Published var sortOrder: SortOrder = .dateDesc
    
    private var cancellables = Set<AnyCancellable>()
    
    var filteredItems: AnyPublisher<[Item], Never> {
        Publishers.CombineLatest3($searchText, $filterType, $sortOrder)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .map { searchText, filter, sort in
                self.items
                    .filter { self.matchesSearch($0, text: searchText) }
                    .filter { self.matchesFilter($0, type: filter) }
                    .sorted { self.compare($0, $1, order: sort) }
            }
            .eraseToAnyPublisher()
    }
}
```

### 错误处理与转换
```swift
// 错误处理链
extension Publisher {
    func mapError<E: Error>(to errorType: E.Type) -> Publishers.MapError<Self, E> {
        mapError { _ in
            // 转换为特定错误类型
            E.self as! E
        }
    }
    
    func ignoreErrors() -> AnyPublisher<Output, Never> {
        self.catch { _ in Empty() }
            .eraseToAnyPublisher()
    }
    
    func retryOnError<P: Publisher>(
        using fallback: P
    ) -> AnyPublisher<Output, Never> 
    where P.Output == Output, P.Failure == Never {
        self.catch { _ in fallback }
            .eraseToAnyPublisher()
    }
}

// 背压处理
class BackpressureHandler {
    func handleStream() {
        let subject = PassthroughSubject<Int, Never>()
        
        subject
            .buffer(size: 10, prefetch: .byRequest, whenFull: .dropOldest)
            .throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
            .sink { value in
                print("Received: \(value)")
            }
            .store(in: &cancellables)
    }
}
```

## 🎯 最佳实践总结

### 架构设计原则
1. **保持简单**: 不要过度设计，从简单开始逐步演进
2. **关注点分离**: 每个组件只负责一个职责
3. **依赖注入**: 通过协议和依赖注入提高可测试性
4. **组合优于继承**: 优先使用协议和组合

### 并发编程准则
1. **优先使用async/await**: 比GCD更安全、更易读
2. **Actor隔离状态**: 使用Actor保护可变状态
3. **避免数据竞争**: 正确使用Sendable协议
4. **合理选择队列**: 根据任务特性选择合适的QoS

### 内存管理要点
1. **注意循环引用**: 合理使用weak和unowned
2. **及时释放资源**: 使用defer确保资源释放
3. **避免内存泄露**: 定期profile检查内存使用
4. **值类型优先**: 优先使用struct减少引用计数开销

### 性能优化技巧
1. **延迟加载**: 使用lazy属性延迟初始化
2. **缓存计算结果**: 避免重复计算
3. **批量操作**: 减少频繁的小操作
4. **异步处理**: 将耗时操作移到后台

---

通过掌握这些Swift高级特性，你将能够编写出更加优雅、安全、高性能的代码。记住，优秀的代码不仅要实现功能，更要易于理解和维护。持续学习，不断实践，你的Swift技能将不断精进！🚀
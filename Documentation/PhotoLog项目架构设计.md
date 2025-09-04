# PhotoLog项目架构设计文档

## 项目概述

PhotoLog是一个轻量级图片社交应用，作为学习Alamofire、Moya、GRDB、Kingfisher四大框架的实战项目。通过渐进式开发，逐步完善功能，最终形成一个完整的iOS应用。

## 技术栈

### 核心框架
- **网络层**：Alamofire 5.9+ / Moya 15.0+
- **数据持久化**：GRDB 6.0+
- **图片处理**：Kingfisher 7.0+
- **UI框架**：UIKit + Combine
- **并发处理**：Swift Concurrency (async/await)

### 辅助工具
- **依赖管理**：Swift Package Manager
- **代码规范**：SwiftLint
- **测试框架**：XCTest + Quick/Nimble
- **持续集成**：GitHub Actions

## 架构设计

### 整体架构：Clean Architecture + MVVM

```
┌─────────────────────────────────────────────────┐
│                  Presentation Layer              │
│          (Views, ViewControllers, ViewModels)    │
├─────────────────────────────────────────────────┤
│                   Domain Layer                   │
│           (Use Cases, Domain Models)             │
├─────────────────────────────────────────────────┤
│                    Data Layer                    │
│    (Repositories, Network, Database, Cache)      │
└─────────────────────────────────────────────────┘
```

## 项目结构

```
PhotoLog/
├── App/
│   ├── AppDelegate.swift
│   ├── SceneDelegate.swift
│   └── Configuration/
│       ├── Info.plist
│       └── Environment.swift
│
├── Core/
│   ├── Network/
│   │   ├── API/
│   │   │   ├── PhotoLogAPI.swift         # Moya TargetType定义
│   │   │   ├── AuthAPI.swift
│   │   │   └── UserAPI.swift
│   │   ├── Services/
│   │   │   ├── NetworkService.swift      # MoyaProvider封装
│   │   │   ├── AuthService.swift
│   │   │   └── UploadService.swift
│   │   ├── Interceptors/
│   │   │   ├── AuthInterceptor.swift     # Token管理
│   │   │   └── LoggingInterceptor.swift
│   │   └── Models/
│   │       ├── NetworkResponse.swift
│   │       └── ErrorResponse.swift
│   │
│   ├── Database/
│   │   ├── Manager/
│   │   │   └── DatabaseManager.swift     # GRDB管理
│   │   ├── Models/
│   │   │   ├── PostRecord.swift
│   │   │   ├── UserRecord.swift
│   │   │   └── CommentRecord.swift
│   │   ├── Migrations/
│   │   │   └── DatabaseMigrations.swift
│   │   └── Queries/
│   │       └── PostQueries.swift
│   │
│   ├── Cache/
│   │   ├── ImageCacheManager.swift       # Kingfisher配置
│   │   ├── DataCacheManager.swift
│   │   └── CachePolicy.swift
│   │
│   └── Utilities/
│       ├── Constants.swift
│       ├── Extensions/
│       ├── Helpers/
│       └── Logger.swift
│
├── Domain/
│   ├── Models/
│   │   ├── Post.swift
│   │   ├── User.swift
│   │   ├── Comment.swift
│   │   └── Media.swift
│   ├── UseCases/
│   │   ├── FetchPostsUseCase.swift
│   │   ├── CreatePostUseCase.swift
│   │   ├── LikePostUseCase.swift
│   │   └── SyncDataUseCase.swift
│   └── Repositories/
│       ├── PostRepositoryProtocol.swift
│       ├── UserRepositoryProtocol.swift
│       └── MediaRepositoryProtocol.swift
│
├── Data/
│   ├── Repositories/
│   │   ├── PostRepository.swift
│   │   ├── UserRepository.swift
│   │   └── MediaRepository.swift
│   ├── DataSources/
│   │   ├── Remote/
│   │   │   └── RemoteDataSource.swift
│   │   └── Local/
│   │       └── LocalDataSource.swift
│   └── Mappers/
│       ├── PostMapper.swift
│       └── UserMapper.swift
│
├── Presentation/
│   ├── Scenes/
│   │   ├── Feed/
│   │   │   ├── FeedViewController.swift
│   │   │   ├── FeedViewModel.swift
│   │   │   ├── Cells/
│   │   │   │   └── PostCell.swift
│   │   │   └── FeedCoordinator.swift
│   │   ├── PostDetail/
│   │   │   ├── PostDetailViewController.swift
│   │   │   ├── PostDetailViewModel.swift
│   │   │   └── PostDetailCoordinator.swift
│   │   ├── CreatePost/
│   │   │   ├── CreatePostViewController.swift
│   │   │   ├── CreatePostViewModel.swift
│   │   │   └── CreatePostCoordinator.swift
│   │   ├── Profile/
│   │   │   ├── ProfileViewController.swift
│   │   │   ├── ProfileViewModel.swift
│   │   │   └── ProfileCoordinator.swift
│   │   └── Auth/
│   │       ├── LoginViewController.swift
│   │       ├── LoginViewModel.swift
│   │       └── AuthCoordinator.swift
│   │
│   ├── Common/
│   │   ├── Views/
│   │   │   ├── LoadingView.swift
│   │   │   ├── EmptyStateView.swift
│   │   │   └── ErrorView.swift
│   │   ├── ViewModels/
│   │   │   └── BaseViewModel.swift
│   │   └── Coordinators/
│   │       └── AppCoordinator.swift
│   │
│   └── Resources/
│       ├── Assets.xcassets
│       ├── Localizable.strings
│       └── Storyboards/
│
└── Tests/
    ├── UnitTests/
    │   ├── NetworkTests/
    │   ├── DatabaseTests/
    │   └── ViewModelTests/
    ├── IntegrationTests/
    └── UITests/
```

## 核心模块设计

### 1. 网络模块（Alamofire + Moya）

```swift
// PhotoLogAPI.swift - API定义
enum PhotoLogAPI {
    case login(email: String, password: String)
    case refreshToken(token: String)
    case fetchPosts(page: Int, limit: Int)
    case fetchPostDetail(id: String)
    case createPost(title: String, image: Data, tags: [String])
    case updatePost(id: String, changes: PostUpdate)
    case deletePost(id: String)
    case likePost(id: String)
    case unlikePost(id: String)
    case fetchComments(postId: String, page: Int)
    case createComment(postId: String, content: String)
    case fetchUserProfile(userId: String)
    case updateProfile(changes: ProfileUpdate)
    case uploadAvatar(image: Data)
}

extension PhotoLogAPI: TargetType {
    var baseURL: URL {
        return Environment.current.apiBaseURL
    }
    
    var path: String {
        switch self {
        case .login:
            return "/auth/login"
        case .refreshToken:
            return "/auth/refresh"
        case .fetchPosts:
            return "/posts"
        case .fetchPostDetail(let id),
             .updatePost(let id, _),
             .deletePost(let id):
            return "/posts/\(id)"
        case .createPost:
            return "/posts"
        case .likePost(let id):
            return "/posts/\(id)/like"
        case .unlikePost(let id):
            return "/posts/\(id)/unlike"
        case .fetchComments(let postId, _):
            return "/posts/\(postId)/comments"
        case .createComment(let postId, _):
            return "/posts/\(postId)/comments"
        case .fetchUserProfile(let userId):
            return "/users/\(userId)"
        case .updateProfile:
            return "/users/profile"
        case .uploadAvatar:
            return "/users/avatar"
        }
    }
    
    var method: Moya.Method {
        switch self {
        case .fetchPosts, .fetchPostDetail, .fetchComments, .fetchUserProfile:
            return .get
        case .login, .refreshToken, .createPost, .likePost, .createComment, .uploadAvatar:
            return .post
        case .updatePost, .updateProfile:
            return .put
        case .deletePost, .unlikePost:
            return .delete
        }
    }
    
    var task: Task {
        switch self {
        case .login(let email, let password):
            return .requestParameters(
                parameters: ["email": email, "password": password],
                encoding: JSONEncoding.default
            )
            
        case .fetchPosts(let page, let limit):
            return .requestParameters(
                parameters: ["page": page, "limit": limit],
                encoding: URLEncoding.queryString
            )
            
        case .createPost(let title, let image, let tags):
            var formData = [MultipartFormData]()
            formData.append(
                MultipartFormData(
                    provider: .data(title.data(using: .utf8)!),
                    name: "title"
                )
            )
            formData.append(
                MultipartFormData(
                    provider: .data(image),
                    name: "image",
                    fileName: "photo.jpg",
                    mimeType: "image/jpeg"
                )
            )
            let tagsData = try! JSONEncoder().encode(tags)
            formData.append(
                MultipartFormData(
                    provider: .data(tagsData),
                    name: "tags"
                )
            )
            return .uploadMultipart(formData)
            
        default:
            return .requestPlain
        }
    }
    
    var headers: [String: String]? {
        var headers = ["Content-Type": "application/json"]
        
        if let token = TokenManager.shared.accessToken {
            headers["Authorization"] = "Bearer \(token)"
        }
        
        return headers
    }
}
```

### 2. 数据持久化模块（GRDB）

```swift
// DatabaseManager.swift
final class DatabaseManager {
    static let shared = DatabaseManager()
    private let dbQueue: DatabaseQueue
    
    private init() {
        do {
            let fileManager = FileManager.default
            let dbURL = try fileManager
                .url(for: .applicationSupportDirectory,
                     in: .userDomainMask,
                     appropriateFor: nil,
                     create: true)
                .appendingPathComponent("PhotoLog.sqlite")
            
            dbQueue = try DatabaseQueue(path: dbURL.path)
            try migrator.migrate(dbQueue)
        } catch {
            fatalError("Database initialization failed: \(error)")
        }
    }
    
    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        
        // Version 1: Initial tables
        migrator.registerMigration("v1") { db in
            // Users table
            try db.create(table: "users") { t in
                t.column("id", .text).primaryKey()
                t.column("username", .text).notNull()
                t.column("email", .text).notNull().unique()
                t.column("avatarURL", .text)
                t.column("bio", .text)
                t.column("followersCount", .integer).notNull().defaults(to: 0)
                t.column("followingCount", .integer).notNull().defaults(to: 0)
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
            }
            
            // Posts table
            try db.create(table: "posts") { t in
                t.column("id", .text).primaryKey()
                t.column("userId", .text).notNull()
                    .references("users", onDelete: .cascade)
                t.column("title", .text).notNull()
                t.column("imageURL", .text).notNull()
                t.column("thumbnailURL", .text)
                t.column("tags", .text) // JSON array
                t.column("likeCount", .integer).notNull().defaults(to: 0)
                t.column("commentCount", .integer).notNull().defaults(to: 0)
                t.column("isLiked", .boolean).notNull().defaults(to: false)
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
                t.column("syncStatus", .text).notNull().defaults(to: "synced")
            }
            
            // Comments table
            try db.create(table: "comments") { t in
                t.column("id", .text).primaryKey()
                t.column("postId", .text).notNull()
                    .references("posts", onDelete: .cascade)
                t.column("userId", .text).notNull()
                    .references("users", onDelete: .cascade)
                t.column("content", .text).notNull()
                t.column("createdAt", .datetime).notNull()
            }
            
            // Create indexes
            try db.create(index: "posts_userId", on: "posts", columns: ["userId"])
            try db.create(index: "posts_createdAt", on: "posts", columns: ["createdAt"])
            try db.create(index: "comments_postId", on: "comments", columns: ["postId"])
        }
        
        // Version 2: Add offline sync support
        migrator.registerMigration("v2") { db in
            try db.create(table: "syncQueue") { t in
                t.column("id", .integer).primaryKey(autoincrement: true)
                t.column("action", .text).notNull() // create, update, delete
                t.column("entityType", .text).notNull() // post, comment, like
                t.column("entityId", .text).notNull()
                t.column("payload", .text) // JSON data
                t.column("retryCount", .integer).notNull().defaults(to: 0)
                t.column("createdAt", .datetime).notNull()
            }
        }
        
        // Version 3: Add full-text search
        migrator.registerMigration("v3") { db in
            try db.create(virtualTable: "postsSearch", using: FTS5()) { t in
                t.content = "posts"
                t.tokenizer = .porter(wrapping: .unicode61())
                t.column("title")
                t.column("tags")
            }
        }
        
        return migrator
    }
}

// PostRecord.swift
struct PostRecord: Codable {
    var id: String
    var userId: String
    var title: String
    var imageURL: String
    var thumbnailURL: String?
    var tags: [String]
    var likeCount: Int
    var commentCount: Int
    var isLiked: Bool
    var createdAt: Date
    var updatedAt: Date
    var syncStatus: SyncStatus
    
    enum SyncStatus: String, Codable {
        case synced
        case pending
        case failed
    }
}

extension PostRecord: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "posts"
    
    enum Columns: String, ColumnExpression {
        case id, userId, title, imageURL, thumbnailURL
        case tags, likeCount, commentCount, isLiked
        case createdAt, updatedAt, syncStatus
    }
    
    static let author = belongsTo(UserRecord.self)
    static let comments = hasMany(CommentRecord.self)
}

// PostQueries.swift
extension PostRecord {
    static func timeline(page: Int, pageSize: Int = 20) -> QueryInterfaceRequest<PostRecord> {
        return PostRecord
            .including(required: PostRecord.author)
            .order(Columns.createdAt.desc)
            .limit(pageSize, offset: (page - 1) * pageSize)
    }
    
    static func userPosts(userId: String) -> QueryInterfaceRequest<PostRecord> {
        return PostRecord
            .filter(Columns.userId == userId)
            .including(required: PostRecord.author)
            .order(Columns.createdAt.desc)
    }
    
    static func search(query: String) -> QueryInterfaceRequest<PostRecord> {
        return PostRecord
            .matching(FTS5Pattern(matchingAllTokensIn: query))
            .including(required: PostRecord.author)
    }
    
    static func pendingSync() -> QueryInterfaceRequest<PostRecord> {
        return PostRecord
            .filter(Columns.syncStatus == SyncStatus.pending.rawValue)
    }
}
```

### 3. 图片缓存模块（Kingfisher）

```swift
// ImageCacheManager.swift
final class ImageCacheManager {
    static let shared = ImageCacheManager()
    
    private init() {
        configureCache()
        configureDownloader()
    }
    
    private func configureCache() {
        // 内存缓存配置
        ImageCache.default.memoryStorage.config.totalCostLimit = 300 * 1024 * 1024 // 300MB
        ImageCache.default.memoryStorage.config.countLimit = 150
        
        // 磁盘缓存配置
        ImageCache.default.diskStorage.config.sizeLimit = 1000 * 1024 * 1024 // 1GB
        ImageCache.default.diskStorage.config.expiration = .days(7)
        
        // 清理过期缓存
        ImageCache.default.cleanExpiredDiskCache()
    }
    
    private func configureDownloader() {
        // 下载器配置
        ImageDownloader.default.downloadTimeout = 30.0
        ImageDownloader.default.trustedHosts = Set(["api.photolog.com"])
        
        // 并发下载数
        ImageDownloader.default.sessionConfiguration.httpMaximumConnectionsPerHost = 5
    }
    
    // 预加载图片
    func prefetchImages(urls: [URL]) {
        let prefetcher = ImagePrefetcher(urls: urls)
        prefetcher.start()
    }
    
    // 清理缓存
    func clearCache(completion: @escaping () -> Void) {
        ImageCache.default.clearMemoryCache()
        ImageCache.default.clearDiskCache {
            completion()
        }
    }
    
    // 计算缓存大小
    func calculateCacheSize(completion: @escaping (Int) -> Void) {
        ImageCache.default.calculateDiskStorageSize { result in
            switch result {
            case .success(let size):
                completion(Int(size))
            case .failure:
                completion(0)
            }
        }
    }
}

// 自定义图片处理器
struct BlurProcessor: ImageProcessor {
    let identifier = "com.photolog.blur"
    let blurRadius: CGFloat
    
    func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        switch item {
        case .image(let image):
            return image.applyBlur(radius: blurRadius)
        case .data(let data):
            guard let image = UIImage(data: data) else { return nil }
            return image.applyBlur(radius: blurRadius)
        }
    }
}

// UIImageView扩展
extension UIImageView {
    func setImage(with url: URL?,
                  placeholder: UIImage? = nil,
                  size: CGSize? = nil,
                  completion: ((Result<RetrieveImageResult, KingfisherError>) -> Void)? = nil) {
        
        var options: KingfisherOptionsInfo = [
            .transition(.fade(0.3)),
            .cacheOriginalImage
        ]
        
        if let size = size {
            options.append(.processor(DownsamplingImageProcessor(size: size)))
        }
        
        options.append(.scaleFactor(UIScreen.main.scale))
        
        self.kf.indicatorType = .activity
        self.kf.setImage(
            with: url,
            placeholder: placeholder,
            options: options,
            completionHandler: completion
        )
    }
}
```

### 4. Repository模式实现

```swift
// PostRepository.swift
protocol PostRepositoryProtocol {
    func fetchPosts(page: Int, forceRefresh: Bool) async throws -> [Post]
    func fetchPostDetail(id: String) async throws -> Post
    func createPost(_ post: Post, image: UIImage) async throws -> Post
    func updatePost(_ post: Post) async throws -> Post
    func deletePost(id: String) async throws
    func likePost(id: String) async throws
    func unlikePost(id: String) async throws
    func syncPendingChanges() async throws
}

final class PostRepository: PostRepositoryProtocol {
    private let networkService: NetworkService
    private let databaseManager: DatabaseManager
    private let imageCacheManager: ImageCacheManager
    
    init(networkService: NetworkService = .shared,
         databaseManager: DatabaseManager = .shared,
         imageCacheManager: ImageCacheManager = .shared) {
        self.networkService = networkService
        self.databaseManager = databaseManager
        self.imageCacheManager = imageCacheManager
    }
    
    func fetchPosts(page: Int, forceRefresh: Bool) async throws -> [Post] {
        // 1. 如果不强制刷新，先从数据库获取
        if !forceRefresh {
            let cachedPosts = try await databaseManager.dbQueue.read { db in
                try PostRecord.timeline(page: page).fetchAll(db)
            }
            
            if !cachedPosts.isEmpty {
                return cachedPosts.map { Post(from: $0) }
            }
        }
        
        // 2. 从网络获取
        let response = try await networkService.request(
            .fetchPosts(page: page, limit: 20),
            type: PostsResponse.self
        )
        
        // 3. 保存到数据库
        try await databaseManager.dbQueue.write { db in
            for postData in response.posts {
                let record = PostRecord(from: postData)
                try record.save(db)
            }
        }
        
        // 4. 预加载图片
        let imageURLs = response.posts.compactMap { URL(string: $0.imageURL) }
        imageCacheManager.prefetchImages(urls: imageURLs)
        
        return response.posts.map { Post(from: $0) }
    }
    
    func createPost(_ post: Post, image: UIImage) async throws -> Post {
        // 1. 压缩图片
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw PhotoLogError.imageProcessingFailed
        }
        
        // 2. 先保存到本地数据库（乐观更新）
        var localPost = post
        localPost.id = UUID().uuidString
        localPost.syncStatus = .pending
        
        try await databaseManager.dbQueue.write { db in
            let record = PostRecord(from: localPost)
            try record.save(db)
        }
        
        // 3. 上传到服务器
        do {
            let response = try await networkService.request(
                .createPost(title: post.title, image: imageData, tags: post.tags),
                type: PostResponse.self
            )
            
            // 4. 更新本地记录
            try await databaseManager.dbQueue.write { db in
                var record = try PostRecord.fetchOne(db, key: localPost.id)
                record?.id = response.post.id
                record?.syncStatus = .synced
                try record?.update(db)
            }
            
            return Post(from: response.post)
            
        } catch {
            // 5. 如果上传失败，保留在本地等待后续同步
            throw error
        }
    }
    
    func syncPendingChanges() async throws {
        let pendingPosts = try await databaseManager.dbQueue.read { db in
            try PostRecord.pendingSync().fetchAll(db)
        }
        
        for post in pendingPosts {
            do {
                // 重试上传
                let response = try await networkService.request(
                    .createPost(title: post.title, image: Data(), tags: post.tags),
                    type: PostResponse.self
                )
                
                // 更新同步状态
                try await databaseManager.dbQueue.write { db in
                    var record = post
                    record.syncStatus = .synced
                    try record.update(db)
                }
            } catch {
                // 记录错误，等待下次重试
                print("Sync failed for post \(post.id): \(error)")
            }
        }
    }
}
```

## 数据流设计

### 单向数据流（Unidirectional Data Flow）

```
User Action → ViewModel → UseCase → Repository → DataSource
     ↑                                                 ↓
     └──────────── UI Update ←─── State Change ←──────┘
```

### 状态管理

```swift
// ViewState.swift
enum ViewState<T> {
    case idle
    case loading
    case loaded(T)
    case error(Error)
    case empty
}

// BaseViewModel.swift
class BaseViewModel: ObservableObject {
    @Published var state: ViewState<Any> = .idle
    @Published var isRefreshing = false
    
    func handleError(_ error: Error) {
        if case .loading = state {
            state = .error(error)
        }
        // 显示错误提示
        showErrorAlert(error)
    }
}

// FeedViewModel.swift
final class FeedViewModel: BaseViewModel {
    @Published var posts: [Post] = []
    private var currentPage = 1
    private var hasMorePages = true
    
    private let fetchPostsUseCase: FetchPostsUseCase
    private let likePostUseCase: LikePostUseCase
    
    func loadPosts(refresh: Bool = false) {
        Task { @MainActor in
            if refresh {
                currentPage = 1
                hasMorePages = true
                isRefreshing = true
            } else if !hasMorePages {
                return
            }
            
            state = .loading
            
            do {
                let newPosts = try await fetchPostsUseCase.execute(
                    page: currentPage,
                    forceRefresh: refresh
                )
                
                if refresh {
                    posts = newPosts
                } else {
                    posts.append(contentsOf: newPosts)
                }
                
                currentPage += 1
                hasMorePages = newPosts.count >= 20
                
                state = posts.isEmpty ? .empty : .loaded(posts)
                isRefreshing = false
                
            } catch {
                handleError(error)
                isRefreshing = false
            }
        }
    }
    
    func likePost(_ post: Post) {
        Task { @MainActor in
            // 乐观更新UI
            if let index = posts.firstIndex(where: { $0.id == post.id }) {
                posts[index].isLiked.toggle()
                posts[index].likeCount += posts[index].isLiked ? 1 : -1
            }
            
            do {
                if post.isLiked {
                    try await likePostUseCase.unlike(postId: post.id)
                } else {
                    try await likePostUseCase.like(postId: post.id)
                }
            } catch {
                // 回滚UI更新
                if let index = posts.firstIndex(where: { $0.id == post.id }) {
                    posts[index].isLiked.toggle()
                    posts[index].likeCount += posts[index].isLiked ? 1 : -1
                }
                handleError(error)
            }
        }
    }
}
```

## 错误处理策略

```swift
// PhotoLogError.swift
enum PhotoLogError: LocalizedError {
    case networkError(Error)
    case databaseError(Error)
    case authenticationRequired
    case invalidToken
    case serverError(Int, String)
    case imageProcessingFailed
    case uploadFailed
    case syncFailed
    case unknown
    
    var errorDescription: String? {
        switch self {
        case .networkError:
            return "网络连接失败，请检查网络设置"
        case .databaseError:
            return "数据存储错误"
        case .authenticationRequired:
            return "请先登录"
        case .invalidToken:
            return "登录已过期，请重新登录"
        case .serverError(let code, let message):
            return "服务器错误 (\(code)): \(message)"
        case .imageProcessingFailed:
            return "图片处理失败"
        case .uploadFailed:
            return "上传失败，请重试"
        case .syncFailed:
            return "数据同步失败"
        case .unknown:
            return "未知错误"
        }
    }
}

// ErrorHandler.swift
final class ErrorHandler {
    static func handle(_ error: Error, retry: (() -> Void)? = nil) {
        if let photoLogError = error as? PhotoLogError {
            switch photoLogError {
            case .authenticationRequired, .invalidToken:
                // 跳转到登录页面
                NotificationCenter.default.post(name: .userSessionExpired, object: nil)
                
            case .networkError:
                // 显示网络错误提示，提供重试选项
                showRetryAlert(message: photoLogError.localizedDescription, retry: retry)
                
            default:
                // 显示一般错误提示
                showErrorAlert(message: photoLogError.localizedDescription)
            }
        } else {
            // 处理其他错误
            showErrorAlert(message: error.localizedDescription)
        }
    }
}
```

## 性能优化策略

### 1. 图片优化
- 使用Kingfisher的降采样处理大图
- 实现渐进式图片加载
- 预加载即将显示的图片
- 及时清理内存缓存

### 2. 数据库优化
- 合理设计索引提升查询速度
- 使用批量操作减少事务开销
- 实现分页加载避免一次加载过多数据
- 定期清理过期数据

### 3. 网络优化
- 实现请求去重避免重复请求
- 使用HTTP缓存减少网络请求
- 压缩上传图片减少流量消耗
- 实现断点续传提升大文件上传成功率

### 4. UI优化
- 使用异步加载避免阻塞主线程
- 实现列表虚拟化减少内存占用
- 预计算布局提升滚动性能
- 使用骨架屏提升感知性能

## 测试策略

### 单元测试覆盖
- Network层：API定义、请求参数、响应解析
- Database层：CRUD操作、迁移、查询
- Repository层：数据流转、缓存逻辑、同步机制
- ViewModel层：业务逻辑、状态管理、错误处理

### 集成测试
- 网络与数据库协同
- 离线模式切换
- 数据同步流程
- 错误恢复机制

### UI测试
- 核心用户流程
- 错误场景处理
- 性能指标监控

## 部署与发布

### 环境配置
- Development：本地Mock服务器
- Staging：测试服务器
- Production：生产服务器

### 版本管理
- 语义化版本号：MAJOR.MINOR.PATCH
- Git Flow工作流
- 自动化构建与部署

### 监控与分析
- Crashlytics：崩溃监控
- Analytics：用户行为分析
- Performance：性能监控
- A/B Testing：功能实验

## 项目里程碑

### Phase 1：基础功能（Week 1-3）
- [x] 项目搭建与配置
- [x] 网络层基础实现
- [ ] 用户认证功能
- [ ] 信息流展示

### Phase 2：核心功能（Week 4-6）
- [ ] 发布功能
- [ ] 本地数据存储
- [ ] 离线浏览支持
- [ ] 数据同步机制

### Phase 3：社交功能（Week 7-9）
- [ ] 点赞功能
- [ ] 评论系统
- [ ] 用户关注
- [ ] 消息通知

### Phase 4：优化完善（Week 10-12）
- [ ] 性能优化
- [ ] UI优化
- [ ] 测试完善
- [ ] 发布准备

## 总结

PhotoLog项目通过渐进式开发方式，将四大框架的学习融入实际开发中。从基础的网络请求开始，逐步构建完整的应用架构，最终形成一个功能完善、性能优良的图片社交应用。

通过这个项目，你将掌握：
1. 使用Alamofire/Moya构建健壮的网络层
2. 使用GRDB实现高效的本地数据管理
3. 使用Kingfisher优化图片加载性能
4. 实现离线支持与数据同步
5. 构建可扩展的应用架构
6. 掌握iOS应用开发最佳实践

---

*持续更新中...*
# MovieExplorer 项目模板结构

## 🎬 项目概述

MovieExplorer 是一个渐进式架构演进的示例项目，展示如何从 MVC 逐步演进到插件架构。本文档提供完整的项目结构模板和实现指南。

## 📁 项目目录结构

```
MovieExplorer/
├── App/
│   ├── AppDelegate.swift
│   ├── SceneDelegate.swift
│   ├── AppCoordinator.swift
│   └── AppContainer.swift
├── Core/
│   ├── Network/
│   │   ├── NetworkManager.swift
│   │   ├── APIEndpoint.swift
│   │   └── NetworkError.swift
│   ├── Database/
│   │   ├── DatabaseManager.swift
│   │   ├── Migrations/
│   │   └── Models/
│   ├── Cache/
│   │   ├── ImageCacheManager.swift
│   │   └── DataCache.swift
│   └── Extensions/
│       ├── UIView+Extensions.swift
│       └── Date+Extensions.swift
├── Domain/
│   ├── Entities/
│   │   ├── Movie.swift
│   │   ├── Actor.swift
│   │   └── Genre.swift
│   ├── UseCases/
│   │   ├── FetchMoviesUseCase.swift
│   │   ├── SearchMoviesUseCase.swift
│   │   └── FavoriteMovieUseCase.swift
│   └── Repositories/
│       └── MovieRepositoryProtocol.swift
├── Data/
│   ├── Repositories/
│   │   └── MovieRepository.swift
│   ├── DataSources/
│   │   ├── Remote/
│   │   │   ├── MovieAPI.swift
│   │   │   └── DTOs/
│   │   └── Local/
│   │       ├── MovieDAO.swift
│   │       └── Records/
│   └── Mappers/
│       └── MovieMapper.swift
├── Presentation/
│   ├── Scenes/
│   │   ├── MovieList/
│   │   │   ├── MovieListViewController.swift
│   │   │   ├── MovieListViewModel.swift
│   │   │   ├── MovieListCoordinator.swift
│   │   │   └── Views/
│   │   │       └── MovieCell.swift
│   │   ├── MovieDetail/
│   │   │   ├── MovieDetailViewController.swift
│   │   │   ├── MovieDetailViewModel.swift
│   │   │   └── MovieDetailCoordinator.swift
│   │   ├── Search/
│   │   └── Profile/
│   ├── Common/
│   │   ├── BaseViewController.swift
│   │   ├── LoadingView.swift
│   │   └── ErrorView.swift
│   └── Resources/
│       ├── Assets.xcassets
│       ├── LaunchScreen.storyboard
│       └── Localizable.strings
├── Plugins/
│   ├── Core/
│   │   ├── PluginProtocol.swift
│   │   ├── PluginManager.swift
│   │   └── PluginContext.swift
│   ├── NetworkPlugin/
│   ├── CachePlugin/
│   ├── AnalyticsPlugin/
│   └── VideoPlayerPlugin/
├── Tests/
│   ├── UnitTests/
│   ├── IntegrationTests/
│   └── UITests/
└── Configuration/
    ├── Config.swift
    ├── Environment.swift
    └── Info.plist
```

## 🏗️ 架构层次详解

### 1. App层 - 应用启动与配置

```swift
// AppDelegate.swift
import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // 初始化配置
        setupConfiguration()
        
        // 初始化插件系统
        #if PLUGIN_ARCHITECTURE
        setupPlugins()
        #endif
        
        return true
    }
    
    private func setupConfiguration() {
        // 配置网络
        NetworkConfiguration.shared.setup()
        
        // 配置数据库
        DatabaseConfiguration.shared.setup()
        
        // 配置日志
        LogConfiguration.shared.setup()
    }
    
    private func setupPlugins() {
        PluginManager.shared.register(NetworkPlugin.self)
        PluginManager.shared.register(CachePlugin.self)
        PluginManager.shared.register(AnalyticsPlugin.self)
        
        Task {
            try await PluginManager.shared.loadAll()
        }
    }
}

// AppCoordinator.swift
import UIKit

class AppCoordinator: Coordinator {
    var navigationController: UINavigationController
    var childCoordinators: [Coordinator] = []
    
    private let container: AppContainer
    
    init(
        navigationController: UINavigationController,
        container: AppContainer
    ) {
        self.navigationController = navigationController
        self.container = container
    }
    
    func start() {
        showMovieList()
    }
    
    private func showMovieList() {
        let coordinator = MovieListCoordinator(
            navigationController: navigationController,
            container: container
        )
        
        coordinator.delegate = self
        childCoordinators.append(coordinator)
        coordinator.start()
    }
}

// AppContainer.swift - 依赖注入容器
class AppContainer {
    // Network
    lazy var networkManager = NetworkManager()
    lazy var movieAPI = MovieAPI(networkManager: networkManager)
    
    // Database
    lazy var databaseManager = try! DatabaseManager()
    lazy var movieDAO = MovieDAO(database: databaseManager)
    
    // Cache
    lazy var imageCacheManager = ImageCacheManager()
    
    // Repositories
    lazy var movieRepository: MovieRepositoryProtocol = MovieRepository(
        remoteDataSource: movieAPI,
        localDataSource: movieDAO,
        cacheManager: imageCacheManager
    )
    
    // Use Cases
    lazy var fetchMoviesUseCase = FetchMoviesUseCase(
        repository: movieRepository
    )
    
    lazy var searchMoviesUseCase = SearchMoviesUseCase(
        repository: movieRepository
    )
    
    // ViewModels
    func makeMovieListViewModel() -> MovieListViewModel {
        MovieListViewModel(
            fetchMoviesUseCase: fetchMoviesUseCase,
            searchMoviesUseCase: searchMoviesUseCase
        )
    }
}
```

### 2. Core层 - 核心基础设施

```swift
// NetworkManager.swift
import Alamofire
import Moya

class NetworkManager {
    static let shared = NetworkManager()
    
    private let session: Session
    
    init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.headers = .default
        
        let interceptor = NetworkInterceptor()
        
        session = Session(
            configuration: configuration,
            interceptor: interceptor
        )
    }
    
    func request<T: Decodable>(
        _ endpoint: APIEndpoint,
        type: T.Type
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            session.request(endpoint)
                .validate()
                .responseDecodable(of: T.self) { response in
                    switch response.result {
                    case .success(let value):
                        continuation.resume(returning: value)
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
        }
    }
}

// DatabaseManager.swift
import GRDB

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
        
        migrator.registerMigration("createMovies") { db in
            try db.create(table: "movies") { t in
                t.column("id", .integer).primaryKey()
                t.column("title", .text).notNull()
                t.column("overview", .text)
                t.column("posterPath", .text)
                t.column("releaseDate", .date)
                t.column("rating", .double)
                t.column("isFavorite", .boolean).defaults(to: false)
                t.column("updatedAt", .datetime).notNull()
            }
            
            try db.create(index: "movies_on_title", on: "movies", columns: ["title"])
        }
        
        return migrator
    }
}

// ImageCacheManager.swift
import Kingfisher

class ImageCacheManager {
    static let shared = ImageCacheManager()
    
    private let cache = ImageCache.default
    private let downloader = ImageDownloader.default
    
    init() {
        setupCache()
    }
    
    private func setupCache() {
        // 内存缓存配置
        cache.memoryStorage.config.totalCostLimit = 50 * 1024 * 1024 // 50MB
        
        // 磁盘缓存配置  
        cache.diskStorage.config.sizeLimit = 200 * 1024 * 1024 // 200MB
        cache.diskStorage.config.expiration = .days(7)
        
        // 下载配置
        downloader.downloadTimeout = 30
    }
    
    func loadImage(
        url: String,
        placeholder: UIImage? = nil,
        completion: @escaping (Result<UIImage, Error>) -> Void
    ) {
        guard let imageURL = URL(string: url) else {
            completion(.failure(ImageError.invalidURL))
            return
        }
        
        KingfisherManager.shared.retrieveImage(with: imageURL) { result in
            switch result {
            case .success(let value):
                completion(.success(value.image))
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}
```

### 3. Domain层 - 业务逻辑

```swift
// Movie.swift
struct Movie: Equatable, Identifiable {
    let id: Int
    let title: String
    let overview: String
    let posterPath: String?
    let backdropPath: String?
    let releaseDate: Date
    let rating: Double
    let voteCount: Int
    let genres: [Genre]
    
    var posterURL: String? {
        guard let posterPath = posterPath else { return nil }
        return "https://image.tmdb.org/t/p/w500\(posterPath)"
    }
    
    var backdropURL: String? {
        guard let backdropPath = backdropPath else { return nil }
        return "https://image.tmdb.org/t/p/original\(backdropPath)"
    }
}

// FetchMoviesUseCase.swift
struct FetchMoviesUseCase {
    let repository: MovieRepositoryProtocol
    
    enum Category {
        case popular
        case nowPlaying
        case upcoming
        case topRated
    }
    
    func execute(
        category: Category,
        page: Int = 1
    ) async throws -> [Movie] {
        switch category {
        case .popular:
            return try await repository.fetchPopularMovies(page: page)
        case .nowPlaying:
            return try await repository.fetchNowPlayingMovies(page: page)
        case .upcoming:
            return try await repository.fetchUpcomingMovies(page: page)
        case .topRated:
            return try await repository.fetchTopRatedMovies(page: page)
        }
    }
}

// MovieRepositoryProtocol.swift
protocol MovieRepositoryProtocol {
    func fetchPopularMovies(page: Int) async throws -> [Movie]
    func fetchNowPlayingMovies(page: Int) async throws -> [Movie]
    func fetchUpcomingMovies(page: Int) async throws -> [Movie]
    func fetchTopRatedMovies(page: Int) async throws -> [Movie]
    func searchMovies(query: String, page: Int) async throws -> [Movie]
    func getMovieDetail(id: Int) async throws -> Movie
    func getFavoriteMovies() async throws -> [Movie]
    func toggleFavorite(movieId: Int) async throws
}
```

### 4. Data层 - 数据实现

```swift
// MovieRepository.swift
class MovieRepository: MovieRepositoryProtocol {
    private let remoteDataSource: MovieAPI
    private let localDataSource: MovieDAO
    private let cacheManager: ImageCacheManager
    
    init(
        remoteDataSource: MovieAPI,
        localDataSource: MovieDAO,
        cacheManager: ImageCacheManager
    ) {
        self.remoteDataSource = remoteDataSource
        self.localDataSource = localDataSource
        self.cacheManager = cacheManager
    }
    
    func fetchPopularMovies(page: Int) async throws -> [Movie] {
        // 尝试从网络获取
        do {
            let movies = try await remoteDataSource.fetchPopular(page: page)
            
            // 缓存到本地
            try await localDataSource.saveMovies(movies, category: .popular)
            
            // 预加载图片
            preloadImages(for: movies)
            
            return movies
        } catch {
            // 网络失败，返回缓存
            return try await localDataSource.getMovies(category: .popular)
        }
    }
    
    private func preloadImages(for movies: [Movie]) {
        let urls = movies.compactMap { $0.posterURL }
        
        urls.forEach { url in
            cacheManager.loadImage(url: url) { _ in
                // 预加载，不需要处理结果
            }
        }
    }
}

// MovieAPI.swift
import Moya

enum MovieAPI {
    case popular(page: Int)
    case nowPlaying(page: Int)
    case search(query: String, page: Int)
    case detail(movieId: Int)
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
        case .detail(let movieId):
            return "/movie/\(movieId)"
        }
    }
    
    var method: Moya.Method {
        .get
    }
    
    var task: Task {
        switch self {
        case .popular(let page), .nowPlaying(let page):
            return .requestParameters(
                parameters: ["page": page],
                encoding: URLEncoding.queryString
            )
        case .search(let query, let page):
            return .requestParameters(
                parameters: ["query": query, "page": page],
                encoding: URLEncoding.queryString
            )
        case .detail:
            return .requestPlain
        }
    }
    
    var headers: [String: String]? {
        ["Authorization": "Bearer \(APIConfig.apiKey)"]
    }
}

// MovieDAO.swift
import GRDB

class MovieDAO {
    private let database: DatabaseManager
    
    init(database: DatabaseManager) {
        self.database = database
    }
    
    func saveMovies(_ movies: [Movie], category: Category) async throws {
        try await database.dbQueue.write { db in
            // 清除旧数据
            try MovieRecord.filter(Column("category") == category.rawValue).deleteAll(db)
            
            // 保存新数据
            for (index, movie) in movies.enumerated() {
                var record = MovieRecord(movie: movie)
                record.category = category.rawValue
                record.sortOrder = index
                try record.save(db)
            }
        }
    }
    
    func getMovies(category: Category) async throws -> [Movie] {
        try await database.dbQueue.read { db in
            let records = try MovieRecord
                .filter(Column("category") == category.rawValue)
                .order(Column("sortOrder"))
                .fetchAll(db)
            
            return records.map { $0.toMovie() }
        }
    }
}
```

### 5. Presentation层 - UI展示

```swift
// MovieListViewController.swift
import UIKit
import Combine

class MovieListViewController: UIViewController {
    // MARK: - Properties
    private let viewModel: MovieListViewModel
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - UI Components
    private lazy var collectionView: UICollectionView = {
        let layout = createLayout()
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.delegate = self
        collectionView.register(MovieCell.self, forCellWithReuseIdentifier: MovieCell.identifier)
        return collectionView
    }()
    
    private lazy var searchController: UISearchController = {
        let controller = UISearchController(searchResultsController: nil)
        controller.searchResultsUpdater = self
        controller.obscuresBackgroundDuringPresentation = false
        controller.searchBar.placeholder = "搜索电影..."
        return controller
    }()
    
    // MARK: - DataSource
    private lazy var dataSource = makeDataSource()
    
    // MARK: - Init
    init(viewModel: MovieListViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupBindings()
        viewModel.loadMovies()
    }
    
    // MARK: - Setup
    private func setupUI() {
        title = "电影探索"
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        
        view.addSubview(collectionView)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
    private func setupBindings() {
        // 电影数据绑定
        viewModel.$movies
            .receive(on: DispatchQueue.main)
            .sink { [weak self] movies in
                self?.updateSnapshot(with: movies)
            }
            .store(in: &cancellables)
        
        // 加载状态绑定
        viewModel.$isLoading
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading in
                self?.updateLoadingState(isLoading)
            }
            .store(in: &cancellables)
        
        // 错误处理绑定
        viewModel.$error
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] error in
                self?.showError(error)
            }
            .store(in: &cancellables)
    }
    
    // MARK: - CollectionView Layout
    private func createLayout() -> UICollectionViewLayout {
        let itemSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(0.5),
            heightDimension: .estimated(300)
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        item.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        
        let groupSize = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1.0),
            heightDimension: .estimated(300)
        )
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: [item])
        
        let section = NSCollectionLayoutSection(group: group)
        
        return UICollectionViewCompositionalLayout(section: section)
    }
}

// MovieListViewModel.swift
import Combine
import Foundation

@MainActor
class MovieListViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published private(set) var movies: [Movie] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: Error?
    @Published var searchText = ""
    @Published var selectedCategory: FetchMoviesUseCase.Category = .popular
    
    // MARK: - Private Properties
    private let fetchMoviesUseCase: FetchMoviesUseCase
    private let searchMoviesUseCase: SearchMoviesUseCase
    private var cancellables = Set<AnyCancellable>()
    private var currentPage = 1
    private var canLoadMore = true
    
    // MARK: - Init
    init(
        fetchMoviesUseCase: FetchMoviesUseCase,
        searchMoviesUseCase: SearchMoviesUseCase
    ) {
        self.fetchMoviesUseCase = fetchMoviesUseCase
        self.searchMoviesUseCase = searchMoviesUseCase
        setupBindings()
    }
    
    // MARK: - Setup
    private func setupBindings() {
        // 搜索去抖动
        $searchText
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] searchText in
                if searchText.isEmpty {
                    self?.loadMovies()
                } else {
                    self?.searchMovies(query: searchText)
                }
            }
            .store(in: &cancellables)
        
        // 分类变化
        $selectedCategory
            .dropFirst()
            .sink { [weak self] _ in
                self?.resetAndLoad()
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public Methods
    func loadMovies() {
        guard !isLoading && canLoadMore else { return }
        
        isLoading = true
        error = nil
        
        Task {
            do {
                let fetchedMovies = try await fetchMoviesUseCase.execute(
                    category: selectedCategory,
                    page: currentPage
                )
                
                if currentPage == 1 {
                    movies = fetchedMovies
                } else {
                    movies.append(contentsOf: fetchedMovies)
                }
                
                currentPage += 1
                canLoadMore = !fetchedMovies.isEmpty
                
            } catch {
                self.error = error
            }
            
            isLoading = false
        }
    }
    
    func loadMoreIfNeeded(currentMovie: Movie) {
        guard let index = movies.firstIndex(where: { $0.id == currentMovie.id }),
              index >= movies.count - 5 else {
            return
        }
        
        loadMovies()
    }
    
    private func searchMovies(query: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                movies = try await searchMoviesUseCase.execute(query: query)
            } catch {
                self.error = error
            }
            
            isLoading = false
        }
    }
    
    private func resetAndLoad() {
        currentPage = 1
        canLoadMore = true
        movies = []
        loadMovies()
    }
}
```

### 6. 插件系统实现

```swift
// PluginProtocol.swift
protocol Plugin: AnyObject {
    static var identifier: String { get }
    static var version: String { get }
    static var dependencies: [String] { get }
    
    init(context: PluginContext)
    func initialize() async throws
    func start() async throws
    func stop() async throws
}

// PluginManager.swift
actor PluginManager {
    static let shared = PluginManager()
    
    private var registeredPlugins: [String: Plugin.Type] = [:]
    private var loadedPlugins: [String: Plugin] = [:]
    private let context = DefaultPluginContext()
    
    func register(_ pluginType: Plugin.Type) {
        registeredPlugins[pluginType.identifier] = pluginType
    }
    
    func load(_ identifier: String) async throws {
        guard let pluginType = registeredPlugins[identifier] else {
            throw PluginError.notRegistered(identifier)
        }
        
        // 加载依赖
        for dependency in pluginType.dependencies {
            if loadedPlugins[dependency] == nil {
                try await load(dependency)
            }
        }
        
        // 创建并初始化插件
        let plugin = pluginType.init(context: context)
        try await plugin.initialize()
        try await plugin.start()
        
        loadedPlugins[identifier] = plugin
    }
    
    func loadAll() async throws {
        for identifier in registeredPlugins.keys {
            try await load(identifier)
        }
    }
}

// NetworkPlugin.swift
class NetworkPlugin: Plugin {
    static let identifier = "com.movieexplorer.network"
    static let version = "1.0.0"
    static let dependencies: [String] = []
    
    private let context: PluginContext
    
    required init(context: PluginContext) {
        self.context = context
    }
    
    func initialize() async throws {
        // 注册网络服务
        let networkManager = NetworkManager.shared
        context.register(NetworkManager.self, instance: networkManager)
        
        // 监听网络状态
        startNetworkMonitoring()
    }
    
    func start() async throws {
        // 启动网络监控
    }
    
    func stop() async throws {
        // 停止网络监控
    }
}

// AnalyticsPlugin.swift
class AnalyticsPlugin: Plugin {
    static let identifier = "com.movieexplorer.analytics"
    static let version = "1.0.0"  
    static let dependencies = ["com.movieexplorer.network"]
    
    private let context: PluginContext
    private var eventQueue: [AnalyticsEvent] = []
    
    required init(context: PluginContext) {
        self.context = context
    }
    
    func initialize() async throws {
        // 订阅事件
        context.subscribe(UserActionEvent.self) { [weak self] event in
            self?.track(event)
        }
        
        context.subscribe(ScreenViewEvent.self) { [weak self] event in
            self?.track(event)
        }
    }
    
    private func track(_ event: Event) {
        let analyticsEvent = AnalyticsEvent(
            name: String(describing: type(of: event)),
            parameters: event.parameters,
            timestamp: Date()
        )
        
        eventQueue.append(analyticsEvent)
        
        if eventQueue.count >= 10 {
            flushEvents()
        }
    }
}
```

## 🚀 快速开始指南

### 1. 创建新项目
```bash
# 1. 创建Xcode项目
# 选择iOS App模板
# 产品名称: MovieExplorer
# 接口: UIKit
# 生命周期: UIKit App Delegate

# 2. 安装依赖
pod init
```

### 2. Podfile配置
```ruby
platform :ios, '15.0'

target 'MovieExplorer' do
  use_frameworks!
  
  # 网络
  pod 'Alamofire', '~> 5.9'
  pod 'Moya', '~> 15.0'
  
  # 数据库
  pod 'GRDB.swift', '~> 6.0'
  
  # 图片加载
  pod 'Kingfisher', '~> 7.0'
  
  # 响应式
  pod 'Combine'
  pod 'CombineCocoa' # UI绑定
  
  # 测试
  target 'MovieExplorerTests' do
    inherit! :search_paths
    pod 'Quick'
    pod 'Nimble'
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
    end
  end
end
```

### 3. 初始化脚本
```bash
#!/bin/bash
# setup.sh

echo "🚀 Setting up MovieExplorer project..."

# 安装依赖
pod install

# 创建目录结构
mkdir -p MovieExplorer/{App,Core/{Network,Database,Cache,Extensions},Domain/{Entities,UseCases,Repositories},Data/{Repositories,DataSources/{Remote,Local},Mappers},Presentation/{Scenes,Common,Resources},Plugins/{Core},Tests/{UnitTests,IntegrationTests,UITests},Configuration}

# 创建基础文件
touch MovieExplorer/App/{AppDelegate.swift,SceneDelegate.swift,AppCoordinator.swift,AppContainer.swift}
touch MovieExplorer/Configuration/{Config.swift,Environment.swift}

echo "✅ Project setup complete!"
echo "📱 Open MovieExplorer.xcworkspace to start developing"
```

## 🔧 配置文件

### Config.swift
```swift
import Foundation

enum Config {
    static let apiKey = Environment.value(for: "API_KEY")
    static let baseURL = "https://api.themoviedb.org/3"
    static let imageBaseURL = "https://image.tmdb.org/t/p/"
    
    enum ImageSize: String {
        case small = "w185"
        case medium = "w500" 
        case large = "w780"
        case original = "original"
    }
}

enum Environment {
    static func value(for key: String) -> String {
        guard let value = Bundle.main.infoDictionary?[key] as? String else {
            fatalError("Missing required configuration key: \(key)")
        }
        return value
    }
}
```

### Info.plist配置
```xml
<key>API_KEY</key>
<string>$(API_KEY)</string>
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsArbitraryLoads</key>
    <false/>
</dict>
```

## 📱 运行项目

1. **获取API密钥**
   - 访问 [TMDB](https://www.themoviedb.org/settings/api)
   - 注册并获取API密钥

2. **配置环境变量**
   ```bash
   # 在项目根目录创建.env文件
   echo "API_KEY=your_api_key_here" > .env
   ```

3. **运行项目**
   ```bash
   # 打开工作空间
   open MovieExplorer.xcworkspace
   
   # 选择模拟器并运行
   ```

## 🧪 测试策略

### 单元测试示例
```swift
import XCTest
@testable import MovieExplorer

class MovieListViewModelTests: XCTestCase {
    var viewModel: MovieListViewModel!
    var mockUseCase: MockFetchMoviesUseCase!
    
    override func setUp() {
        super.setUp()
        mockUseCase = MockFetchMoviesUseCase()
        viewModel = MovieListViewModel(
            fetchMoviesUseCase: mockUseCase,
            searchMoviesUseCase: MockSearchMoviesUseCase()
        )
    }
    
    func testLoadMoviesSuccess() async {
        // Given
        let expectedMovies = [Movie.stub()]
        mockUseCase.result = .success(expectedMovies)
        
        // When
        await viewModel.loadMovies()
        
        // Then
        XCTAssertEqual(viewModel.movies, expectedMovies)
        XCTAssertFalse(viewModel.isLoading)
        XCTAssertNil(viewModel.error)
    }
}
```

## 🎯 架构演进路径

1. **Week 1-2**: MVC基础实现
2. **Week 3-4**: 重构为MVVM
3. **Week 5-6**: 添加Coordinator
4. **Week 7-8**: 引入Repository模式
5. **Week 9**: 性能优化
6. **Week 10-11**: 插件架构实现
7. **Week 12**: 完整功能实现

---

通过这个模板，你可以快速启动MovieExplorer项目，并按照12周学习计划逐步演进架构。记住，每个阶段都要保持代码的可运行状态，确保渐进式重构的成功。祝你学习愉快！🎬
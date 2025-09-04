[1 tool called]

看到你TMDB注册遇到困难，我来为你推荐几个优秀的替代方案！

## 🎬 推荐的免费电影API替代方案

### 1. **OMDb API** ⭐⭐⭐⭐⭐ （强烈推荐）

**优点**：
- 注册简单，几乎立即通过
- 完全免费，每日10万次请求
- 数据质量高，包含IMDb评分
- API简单易用

**获取方式**：
- 访问：[http://www.omdbapi.com/](http://www.omdbapi.com/)
- 点击"API Key"获取免费密钥
- 邮箱验证即可使用

**API示例**：
```
# 搜索电影
http://www.omdbapi.com/?s=batman&apikey=YOUR_KEY

# 获取详情
http://www.omdbapi.com/?i=tt0372784&apikey=YOUR_KEY

# 按年份搜索
http://www.omdbapi.com/?t=batman&y=2008&apikey=YOUR_KEY
```

### 2. **JSONPlaceholder** ⭐⭐⭐⭐ （学习首选）

**优点**：
- 无需注册，立即可用
- 专为学习和测试设计
- 虽然不是电影数据，但结构完美适合练习

**使用方式**：
```
# 直接使用，无需API密钥
https://jsonplaceholder.typicode.com/posts
https://jsonplaceholder.typicode.com/users
https://jsonplaceholder.typicode.com/photos
```

### 3. **Studio Ghibli API** ⭐⭐⭐⭐

**优点**：
- 完全免费，无需注册
- 宫崎骏电影数据
- 结构清晰，适合学习

**使用方式**：
```
# 直接访问
https://ghibliapi.herokuapp.com/films
https://ghibliapi.herokuapp.com/people
```

### 4. **国内替代方案**

**豆瓣API**（有限制但可用）：
```
# 搜索电影
https://movie.douban.com/j/subject_suggest?q=KEYWORD
```

## 🛠️ 学习计划调整建议

### 方案1：使用OMDb API（推荐）

修改你的学习计划中的API配置：

```swift
enum APIConfig {
    static let apiKey = "your_omdb_key"
    static let baseURL = "http://www.omdbapi.com/"
}

// API调用示例
enum MovieAPI {
    case search(query: String, page: Int)
    case detail(imdbID: String)
    case poster(imdbID: String)
}
```

### 方案2：使用JSONPlaceholder（最简单）

如果你主要想练习网络框架技能：

```swift
enum APIConfig {
    static let baseURL = "https://jsonplaceholder.typicode.com"
}

// 可以练习相同的技能
enum PostAPI {
    case fetchPosts(page: Int)
    case fetchPost(id: Int)
    case createPost
    case updatePost(id: Int)
}
```

### 方案3：本地Mock数据

创建本地JSON文件进行练习：

```swift
// 在Bundle中放置movie_mock.json
struct MockMovieAPI {
    static func fetchMovies() -> [Movie] {
        // 从本地JSON加载数据
    }
}
```

## 🎯 立即行动建议

1. **优先尝试OMDb API**
   - 访问 [omdbapi.com](http://www.omdbapi.com/)
   - 申请免费API密钥
   - 立即可以开始练习

2. **备选JSONPlaceholder**
   - 无需注册，立即可用
   - 专注学习网络框架技能
   - 后续可替换为电影API

3. **修改学习计划**
   - 保持相同的学习目标
   - 仅调整API端点和数据结构
   - 核心技能学习不受影响

## 💡 实用建议

- **OMDb API** 最接近你原计划的学习体验
- **JSONPlaceholder** 最适合纯技术技能练习
- 无论选择哪个，Alamofire、Moya、GRDB等框架的学习都不会受影响
- 重要的是掌握技能，数据源是次要的

你想先尝试哪个API？我可以帮你快速开始第一个网络请求练习！
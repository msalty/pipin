import SwiftUI
import PipCore

enum SectionID: String, CaseIterable, Identifiable {
    case discover = "Discover", installed = "Installed", updates = "Updates", favorites = "Favorites", activity = "Activity"
    case data = "Data Science", web = "Web Development", ai = "Machine Learning", tools = "Developer Tools", automation = "Automation"
    case directory = "Browse PyPI"
    case essentials = "Python essentials", popular = "Popular packages"
    var id: Self { self }
    static let library: [Self] = [.discover, .installed, .updates, .favorites, .activity]
    static let categories: [Self] = [.data, .web, .ai, .tools, .automation]
    var symbol: String {
        switch self {
        case .directory: "books.vertical"
        case .discover: "safari"
        case .installed: "shippingbox"
        case .updates: "arrow.triangle.2.circlepath"
        case .favorites: "star"
        case .activity: "clock.arrow.circlepath"
        case .data: "chart.bar.xaxis"
        case .web: "globe"
        case .ai: "brain"
        case .tools: "chevron.left.forwardslash.chevron.right"
        case .automation: "bolt"
        case .essentials: "sparkles"
        case .popular: "flame"
        }
    }
    var tint: Color {
        switch self {
        case .data: .blue
        case .web: .teal
        case .ai: .purple
        case .tools: .orange
        case .automation: .pink
        default: .secondary
        }
    }
}

struct Item: Identifiable, Hashable {
    let id, name, summary: String
    let category: SectionID?
    let logo: String?
    init(_ id: String, _ name: String, _ summary: String, _ category: SectionID? = nil, _ logo: String? = nil) {
        self.id = Project.key(id)
        self.name = name
        self.summary = summary
        self.category = category
        self.logo = logo
    }
    static let catalog: [Self] = [
        Item("numpy","NumPy","Fast multidimensional arrays and numerical computing.",.data,"numpy"),
        Item("pandas","pandas","Tools for data analysis and manipulation in Python.",.data,"pandas"),
        Item("fastapi","FastAPI","Build fast web APIs with Python type hints.",.web,"fastapi"),
        Item("matplotlib","Matplotlib","Create static, animated, and interactive plots.",.data,"matplotlib"),
        Item("torch","PyTorch","Build and train deep learning models with tensors.",.ai,"pytorch"),
        Item("flask","Flask","A lightweight framework for building web applications.",.web,"flask"),
        Item("pytest","pytest","Write readable tests for simple and complex Python projects.",.tools,"pytest"),
        Item("ruff","Ruff","A high-speed Python linter and code formatter.",.tools),
        Item("poetry","Poetry","Manage dependencies and publish Python packages.",.tools,"poetry"),
        Item("requests","Requests","Send HTTP requests with a straightforward Python API.",.web),
        Item("scikit-learn","scikit-learn","Machine learning for classification, regression, and clustering.",.ai,"scikitlearn"),
        Item("selenium","Selenium","Automate browser interactions and web tests.",.automation,"selenium"),
        Item("jupyter","Jupyter","Explore code and data in interactive notebooks.",.data,"jupyter"),
        Item("plotly","Plotly","Design interactive graphs and dashboards.",.data,"plotly"),
        Item("scipy","SciPy","Algorithms for scientific computing.",.data),
        Item("polars","Polars","Query and transform data with fast DataFrames.",.data),
        Item("django","Django","A full-featured web framework with a built-in admin.",.web),
        Item("sqlalchemy","SQLAlchemy","Work with databases using SQL and Python objects.",.web,"sqlalchemy"),
        Item("streamlit","Streamlit","Turn data scripts into interactive web apps.",.web,"streamlit"),
        Item("httpx","HTTPX","An HTTP client with synchronous and async support.",.web),
        Item("pydantic","Pydantic","Validate data using Python type annotations.",.web),
        Item("tensorflow","TensorFlow","Create, train, and deploy machine learning models.",.ai,"tensorflow"),
        Item("opencv-python","OpenCV","Process images and video with computer vision tools.",.ai,"opencv"),
        Item("transformers","Transformers","Use pretrained models for text, vision, and audio.",.ai),
        Item("keras","Keras","An approachable API for deep learning.",.ai),
        Item("black","Black","Format Python source code consistently.",.tools),
        Item("rich","Rich","Render colorful text, tables, and progress bars in a terminal.",.tools),
        Item("ipython","IPython","An interactive Python shell for exploring code.",.tools),
        Item("mypy","mypy","Check static types in Python code.",.tools),
        Item("python-dotenv","python-dotenv","Read environment variables from a .env file.",.tools),
        Item("playwright","Playwright","Automate Chromium, Firefox, and WebKit.",.automation,"playwright"),
        Item("beautifulsoup4","Beautiful Soup","Parse HTML and XML documents.",.automation),
        Item("pillow","Pillow","Open, edit, and convert image files.",.automation),
        Item("openpyxl","openpyxl","Read and write Excel spreadsheets.",.automation),
        Item("click","Click","Create composable command-line interfaces.",.automation),
        Item("schedule","schedule","Run Python jobs at specified intervals.",.automation),
        Item("pip","pip","The package installer for Python.",nil,"pypi")
    ] + additional
    static let lookup = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
    static func items(_ section: SectionID) -> [Self] {
        switch section {
        case .popular: return Array(catalog.prefix(36))
        case .essentials: return ["requests","numpy","pandas","pillow","pytest","rich","python-dotenv","pydantic","click","ruff"].compactMap { lookup[$0] }
        default: return catalog.filter { $0.category == section }
        }
    }
    static func named(_ name: String, summary: String = "") -> Item {
        lookup[Project.key(name)] ?? Item(name, name, summary)
    }
}

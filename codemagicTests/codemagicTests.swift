import XCTest
@testable import codemagic

final class codemagicTests: XCTestCase {
    // MARK: - Fixtures

    private var temporaryDirectory: TestTemporaryDirectory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        temporaryDirectory = try TestTemporaryDirectory()
    }

    override func tearDownWithError() throws {
        temporaryDirectory?.remove()
        temporaryDirectory = nil
        try super.tearDownWithError()
    }

    private var storeFileURL: URL {
        temporaryDirectory.fileURL(named: "items.json")
    }

    private func makeStore() -> JSONItemStore {
        JSONItemStore(fileURL: storeFileURL)
    }

    // MARK: - ViewModel

    @MainActor
    func testAddItemAppendsToList() {
        let viewModel = ContentViewModel(store: makeStore())
        XCTAssertTrue(viewModel.items.isEmpty)

        viewModel.addItem(title: "初始化工程", subtitle: "")

        XCTAssertEqual(viewModel.items.count, 1)
        XCTAssertEqual(viewModel.items.first?.subtitle, "第 1 条记录")
    }

    /// 固定标题池已移除；验证重复标题按输入顺序保存、且首尾一致。
    @MainActor
    func testAddItemPreservesRepeatedTitlesInOrder() {
        let viewModel = ContentViewModel(store: makeStore())
        for _ in 0..<6 {
            viewModel.addItem(title: "初始化工程", subtitle: "")
        }

        XCTAssertEqual(viewModel.items.count, 6)
        XCTAssertEqual(viewModel.items[0].title, viewModel.items[5].title)
    }

    @MainActor
    func testRemoveItem() {
        let viewModel = ContentViewModel(store: makeStore())
        viewModel.addItem(title: "初始化工程", subtitle: "")
        viewModel.addItem(title: "配置依赖", subtitle: "")
        viewModel.addItem(title: "编写业务逻辑", subtitle: "")

        viewModel.removeItem(at: IndexSet(integer: 1))

        XCTAssertEqual(viewModel.items.count, 2)
    }

    @MainActor
    func testClearRemovesAll() {
        let viewModel = ContentViewModel(store: makeStore())
        viewModel.addItem(title: "初始化工程", subtitle: "")
        viewModel.addItem(title: "配置依赖", subtitle: "")

        viewModel.clear()

        XCTAssertTrue(viewModel.items.isEmpty)
    }

    func testItemEqualityById() {
        let id = UUID()
        let timestamp = Date(timeIntervalSince1970: 0)
        let a = Item(id: id, title: "A", subtitle: "a", timestamp: timestamp)
        let b = Item(id: id, title: "B", subtitle: "b", timestamp: timestamp)
        XCTAssertNotEqual(a, b)

        let c = Item(id: id, title: "A", subtitle: "a", timestamp: timestamp)
        XCTAssertEqual(a, c)
    }

    // MARK: - Persistence

    func testStoreRoundTripPreservesItems() throws {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let items = [
            Item(title: "A", subtitle: "a", timestamp: timestamp),
            Item(title: "B", subtitle: "b", timestamp: timestamp),
        ]
        let store = makeStore()

        try store.save(items)

        XCTAssertEqual(try store.load(), items)
    }

    func testStoreLoadsEmptyListWhenFileDoesNotExist() throws {
        XCTAssertEqual(try makeStore().load(), [])
    }

    func testStoreArchivesCorruptedFileAndReportsBackup() throws {
        try Data("not json".utf8).write(to: storeFileURL)
        let store = makeStore()

        XCTAssertThrowsError(try store.load()) { error in
            guard case ItemStoreError.corrupted(let backupURL) = error else {
                XCTFail("期望 corrupted 错误，实际为 \(error)")
                return
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: storeFileURL.path))
    }

    @MainActor
    func testRemoveItemPersistsToStore() throws {
        let viewModel = ContentViewModel(store: makeStore())
        viewModel.addItem(title: "A", subtitle: "")
        viewModel.addItem(title: "B", subtitle: "")

        viewModel.removeItem(at: IndexSet(integer: 0))

        XCTAssertEqual(viewModel.items.count, 1)
        let reloadedItems = try makeStore().load()
        XCTAssertEqual(reloadedItems.count, 1)
        XCTAssertEqual(reloadedItems.first?.title, "B")
    }

    @MainActor
    func testViewModelDegradesToEmptyListWhenFileIsCorrupted() throws {
        try Data("not json".utf8).write(to: storeFileURL)

        let viewModel = ContentViewModel(store: makeStore())

        XCTAssertTrue(viewModel.items.isEmpty)
    }
}

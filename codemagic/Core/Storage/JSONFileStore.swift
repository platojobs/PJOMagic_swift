import Foundation

/// 通用 JSON 文件存储：原子写入 + 损坏文件备份。
///
/// 规则、设置、收藏与条目都复用这套策略，避免各模块重复实现。
final class JSONFileStore<Value: Codable> {
    let fileURL: URL

    private let fileManager: FileManager

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
    }

    func load() throws -> Value? {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        do {
            let data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            let backupURL = try archiveCorruptedFile()
            throw ItemStoreError.corrupted(backupURL: backupURL)
        }
    }

    func save(_ value: Value) throws {
        let directory = fileURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(value)
        try data.write(to: fileURL, options: .atomic)
    }

    private func archiveCorruptedFile() throws -> URL {
        let timestamp = Int(Date().timeIntervalSince1970)
        let baseName = fileURL.deletingPathExtension().lastPathComponent
        let backupURL = fileURL
            .deletingLastPathComponent()
            .appendingPathComponent("\(baseName)-corrupt-\(timestamp).json")

        if fileManager.fileExists(atPath: backupURL.path) {
            try fileManager.removeItem(at: backupURL)
        }
        try fileManager.moveItem(at: fileURL, to: backupURL)
        return backupURL
    }
}

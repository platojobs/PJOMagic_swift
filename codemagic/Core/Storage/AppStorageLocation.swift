import Foundation

/// 本地数据目录约定：所有模块的 JSON 文件都放在 Application Support 下的同一目录。
enum AppStorageLocation {
    static let directoryName = "com.platojobs.codemagic"

    static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    static func fileURL(named fileName: String, fileManager: FileManager = .default) -> URL {
        defaultDirectory(fileManager: fileManager).appendingPathComponent(fileName)
    }
}

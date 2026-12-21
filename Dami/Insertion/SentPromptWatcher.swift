import Foundation
import DamiCore
import os

/// Compares dictations with the prompts sent in Claude Code (v1.2 M3, step 1), once the window to send has closed. Reads
/// `~/.claude/projects/*/*.jsonl` only while the setting is on; keeps only the dictation's own part of a prompt, as a fix in History.
@MainActor
final class SentPromptWatcher {
    static let shared = SentPromptWatcher()

    /// How often to look for dictations whose window has closed.
    static let interval: Duration = .seconds(5 * 60)

    private let log = Logger(subsystem: "io.github.giojung97.dami", category: "sent")
    private var loop: Task<Void, Never>?
    private var running = false

    static var projectsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects", isDirectory: true)
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            // Let launch finish first.
            try? await Task.sleep(for: .seconds(30))
            // Fixes saved before this version, or while the app was closed.
            Store.shared.learnFromFixes()
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    /// Right after the setting is turned on.
    func checkSoon() {
        Task { await check() }
    }

    func check() async {
        guard AppSettings.shared.learnFromClaudeCode, AppSettings.shared.retentionDays >= 0, !running else { return }
        let store = Store.shared
        let pending = store.dictationsToCompareWithSent(closedBefore: Date().addingTimeInterval(-SentPrompt.window))
        guard let oldest = pending.first?.createdAt else { return }
        running = true
        defer { running = false }

        let started = Date()
        let directory = Self.projectsDirectory
        let cache = self.cache
        let (results, updated) = await Task.detached(priority: .utility) {
            var cache = cache
            let prompts = Self.prompts(in: directory, since: oldest, cache: &cache)
            let results = pending.map { item in
                (item, SentPrompt.bestMatch(dictation: item.text, at: item.createdAt, prompts: prompts))
            }
            return (results, cache)
        }.value
        self.cache = updated

        // The setting may have been turned off meanwhile.
        guard AppSettings.shared.learnFromClaudeCode else { return }
        var found = 0, edited = 0
        for (item, match) in results {
            if match != nil { found += 1 }
            if match?.changed == true { edited += 1 }
            store.recordSent(
                dictationId: item.id, comparedText: item.text,
                sentText: match?.changed == true ? match?.sentText : nil, found: match != nil
            )
        }
        if edited > 0 { store.learnFromFixes() }
        log.notice("compared \(results.count, privacy: .public): found \(found, privacy: .public), edited \(edited, privacy: .public), \(Int(Date().timeIntervalSince(started) * 1000), privacy: .public) ms")
    }

    /// Prompts read so far from each session file, and how far into it. The files only grow, so a later check reads what was added.
    struct PromptCache: Sendable {
        var files: [String: (offset: UInt64, prompts: [SentPrompt.Prompt])] = [:]
    }
    private var cache = PromptCache()

    /// Prompts sent since `date`, from session files changed since then. Unreadable files are skipped.
    nonisolated static func prompts(in directory: URL, since date: Date, cache: inout PromptCache) -> [SentPrompt.Prompt] {
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey]
        guard let projects = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return [] }
        var prompts: [SentPrompt.Prompt] = []
        for project in projects {
            guard let files = try? manager.contentsOfDirectory(at: project, includingPropertiesForKeys: keys) else { continue }
            for file in files where file.pathExtension == "jsonl" {
                guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true,
                      let modified = values.contentModificationDate, modified >= date else { continue }
                var entry = cache.files[file.path] ?? (offset: 0, prompts: [])
                // Smaller than before: rewritten, so read again from the start.
                if let size = values.fileSize, UInt64(size) < entry.offset { entry = (0, []) }
                if let (added, newOffset) = readPrompts(file, from: entry.offset) {
                    entry.prompts += added
                    entry.offset = newOffset
                    cache.files[file.path] = entry
                }
                prompts += entry.prompts.filter { $0.date >= date }
            }
        }
        return prompts
    }

    /// Prompts in whole lines from `offset` on, and where the last whole line ends.
    nonisolated private static func readPrompts(_ file: URL, from offset: UInt64) -> ([SentPrompt.Prompt], UInt64)? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: offset)) != nil, let data = try? handle.readToEnd(), !data.isEmpty else {
            return ([], offset)
        }
        guard let lastNewline = data.lastIndex(of: 0x0A) else { return ([], offset) }
        let userMarker = Data(#""type":"user""#.utf8)
        let toolMarker = Data(#""tool_use_id":""#.utf8)
        var prompts: [SentPrompt.Prompt] = []
        var lineStart = data.startIndex
        while lineStart <= lastNewline, let lineEnd = data[lineStart...lastNewline].firstIndex(of: 0x0A) {
            let line = data[lineStart..<lineEnd]
            lineStart = lineEnd + 1
            // Tool output is most of the file and never a typed prompt: skip it before decoding.
            guard line.range(of: userMarker) != nil, line.range(of: toolMarker) == nil else { continue }
            if let prompt = SentPrompt.prompt(fromLine: Substring(String(decoding: line, as: UTF8.self))) { prompts.append(prompt) }
        }
        return (prompts, offset + UInt64(lastNewline - data.startIndex + 1))
    }
}

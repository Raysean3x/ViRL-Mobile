import Foundation

private let questionWords: Set<String> = ["what", "where", "when", "why", "who", "how", "which"]
private let contractedQuestionWords: Set<String> = ["whats", "wheres", "whens", "whos", "hows"]
private let questionVerbs: Set<String> = [
    "is", "are", "was", "were", "do", "does", "did", "can", "could", "will", "would", "should", "much",
    "many",
    "long", "far", "old", "kind", "time",
]

enum ChatAttention {
    case mention
    case question
}

func findChatAttention(
    text: String,
    user: String?,
    names: [String],
    mentions: Bool,
    questions: Bool
) -> ChatAttention? {
    let names = Set(names.map(normalizeChatName).filter { !$0.isEmpty })
    if let user, names.contains(normalizeChatName(user)) {
        return nil
    }
    guard !text.hasPrefix("!") else {
        return nil
    }
    let words = text.split(whereSeparator: \.isWhitespace).map { normalizeChatName(String($0)) }
    if mentions, words.contains(where: names.contains) {
        return .mention
    }
    if questions, isQuestion(text: text, words: words) {
        return .question
    }
    return nil
}

private func normalizeChatName(_ name: String) -> String {
    name.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" }
}

private func isQuestion(text: String, words: [String]) -> Bool {
    guard !text.contains("://") else {
        return false
    }
    let words = words.filter { $0.contains(where: \.isLetter) && !$0.hasPrefix("http") }
    if text.contains("?") {
        return words.count >= 2
    }
    guard words.count >= 3 else {
        return false
    }
    return contractedQuestionWords.contains(words[0])
        || questionWords.contains(words[0]) && questionVerbs.contains(words[1])
}

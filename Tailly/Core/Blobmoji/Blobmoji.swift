import Foundation

struct BlobmojiDefinition: Identifiable, Hashable {
    let id: String
    let shortcode: String
    let label: String
    let aliases: [String]

    var imageName: String {
        "blobmoji_\(id)"
    }
}

enum BlobmojiSegment: Equatable {
    case text(String)
    case emoji(BlobmojiDefinition)
}

enum Blobmoji {
    static let definitions: [BlobmojiDefinition] = [
        BlobmojiDefinition(id: "grin", shortcode: ":gr:", label: "Широкая улыбка", aliases: [":grin:"]),
        BlobmojiDefinition(id: "joy", shortcode: ":jo:", label: "Смеюсь до слез", aliases: [":joy:"]),
        BlobmojiDefinition(id: "rofl", shortcode: ":lol:", label: "Катаюсь от смеха", aliases: [":rofl:"]),
        BlobmojiDefinition(id: "blush", shortcode: ":sm:", label: "Милая улыбка", aliases: [":blush:"]),
        BlobmojiDefinition(id: "heart_eyes", shortcode: ":he:", label: "Глаза-сердечки", aliases: [":heart:", ":heart_eyes:"]),
        BlobmojiDefinition(id: "kissing_heart", shortcode: ":ki:", label: "Поцелуй", aliases: [":kiss:", ":kissing_heart:"]),
        BlobmojiDefinition(id: "thinking", shortcode: ":hm:", label: "Задумчиво", aliases: [":thinking:"]),
        BlobmojiDefinition(id: "neutral_face", shortcode: ":me:", label: "Без эмоций", aliases: [":meh:", ":neutral_face:"]),
        BlobmojiDefinition(id: "rolling_eyes", shortcode: ":ey:", label: "Закатил глаза", aliases: [":eyes:", ":rolling_eyes:"]),
        BlobmojiDefinition(id: "pleading_face", shortcode: ":pl:", label: "Пожалуйста", aliases: [":please:", ":pleading_face:"]),
        BlobmojiDefinition(id: "crying", shortcode: ":cr:", label: "Плачу", aliases: [":cry:", ":crying:"]),
        BlobmojiDefinition(id: "sob", shortcode: ":sb:", label: "Рыдаю", aliases: [":sob:"]),
        BlobmojiDefinition(id: "angry", shortcode: ":an:", label: "Сердито", aliases: [":angry:"]),
        BlobmojiDefinition(id: "rage", shortcode: ":rg:", label: "Очень зол", aliases: [":rage:"]),
        BlobmojiDefinition(id: "screaming", shortcode: ":wo:", label: "Шок", aliases: [":screaming:"]),
        BlobmojiDefinition(id: "party_face", shortcode: ":pa:", label: "Праздник", aliases: [":party:", ":party_face:"]),
        BlobmojiDefinition(id: "thumbs_up", shortcode: ":up:", label: "Лайк", aliases: [":thumbs_up:"]),
        BlobmojiDefinition(id: "thumbs_down", shortcode: ":dn:", label: "Дизлайк", aliases: [":down:", ":thumbs_down:"]),
        BlobmojiDefinition(id: "clap", shortcode: ":cl:", label: "Аплодисменты", aliases: [":clap:"]),
        BlobmojiDefinition(id: "raised_hands", shortcode: ":ya:", label: "Ура", aliases: [":yay:", ":raised_hands:"]),
        BlobmojiDefinition(id: "ok_hand", shortcode: ":ok:", label: "Окей", aliases: [":ok_hand:"]),
        BlobmojiDefinition(id: "victory_hand", shortcode: ":vi:", label: "Победа", aliases: [":win:", ":victory_hand:"]),
        BlobmojiDefinition(id: "crossed_fingers", shortcode: ":lu:", label: "Скрестил пальцы", aliases: [":luck:", ":crossed_fingers:"]),
        BlobmojiDefinition(id: "love_you", shortcode: ":lv:", label: "Люблю тебя", aliases: [":love:", ":love_you:"]),
        BlobmojiDefinition(id: "heart_hands", shortcode: ":hh:", label: "Сердце руками", aliases: [":hearts:", ":heart_hands:"])
    ]

    static let byShortcode: [String: BlobmojiDefinition] = {
        var result: [String: BlobmojiDefinition] = [:]
        for definition in definitions {
            result[definition.shortcode] = definition
            for alias in definition.aliases {
                result[alias] = definition
            }
        }
        return result
    }()

    private static let shortcodeRegex = try! NSRegularExpression(pattern: ":[a-z_]+:")

    static func segments(in text: String) -> [BlobmojiSegment] {
        if text.isEmpty { return [.text("")] }

        let nsText = text as NSString
        let matches = shortcodeRegex.matches(
            in: text,
            range: NSRange(location: 0, length: nsText.length)
        )
        var result: [BlobmojiSegment] = []
        var cursor = 0

        for match in matches {
            let range = match.range
            if range.location > cursor {
                result.append(.text(nsText.substring(
                    with: NSRange(location: cursor, length: range.location - cursor)
                )))
            }
            let shortcode = nsText.substring(with: range)
            if let definition = byShortcode[shortcode] {
                result.append(.emoji(definition))
            } else {
                result.append(.text(shortcode))
            }
            cursor = range.location + range.length
        }

        if cursor < nsText.length {
            result.append(.text(nsText.substring(from: cursor)))
        }
        return result
    }

    static func appending(_ shortcode: String, to text: String) -> String {
        let trimmed = text.replacingOccurrences(
            of: "\\s+$",
            with: "",
            options: .regularExpression
        )
        return trimmed.isEmpty ? shortcode : "\(trimmed) \(shortcode)"
    }
}

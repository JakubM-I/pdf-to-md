/// Odmiana rzeczowników po liczebnikach.
enum Plural {
    static func pages(_ count: Int) -> String {
        "\(count) \(form(count, "strona", "strony", "stron"))"
    }

    static func files(_ count: Int) -> String {
        "\(count) \(form(count, "plik", "pliki", "plików"))"
    }

    private static func form(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
        if count == 1 { return one }
        return (2...4).contains(count % 10) && !(12...14).contains(count % 100) ? few : many
    }
}

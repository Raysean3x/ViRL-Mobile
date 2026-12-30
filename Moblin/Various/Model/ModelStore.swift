let plainIcon = Icon(name: "Plain", id: "AppIcon", price: "")

struct Icon: Identifiable {
    var name: String
    var id: String
    var price: String

    func imageNoBackground() -> String {
        "\(id)NoBackground"
    }

    func image() -> String {
        id
    }
}

import SwiftUI

struct ToolkitPerson: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let live: Bool
    let on: Bool
    let main: Bool
    let guest: Bool
    let link: String?
    let page: Bool
}

struct ToolkitPeople: Codable, Equatable {
    let people: [ToolkitPerson]
    let corner: String
    let size: Int
}

struct ToolkitPeopleRequest: Encodable {
    let action: String
    var id: String?
    var name: String?
    var hours: String?
    var corner: String?
    var size: Int?

    enum CodingKeys: String, CodingKey {
        case action = "do"
        case id
        case name
        case hours
        case corner
        case size
    }
}

extension Model {
    private func setPeople(data: Data) throws {
        let people = try JSONDecoder().decode(ToolkitPeople.self, from: data)
        if toolkit.people != people {
            toolkit.people = people
        }
        toolkit.peopleError = nil
    }

    func updateToolkitPeople() async {
        guard !toolkit.sendingPeople else {
            return
        }
        do {
            let data = try await toolkitCall(path: "/people", timeout: 6)
            if !toolkit.sendingPeople {
                try setPeople(data: data)
            }
        } catch let error as ToolkitError where error.status == 404 {
            toolkit.peopleError = String(localized: "Update ViRL Toolkit on your PC to use this.")
        } catch {
            toolkit.peopleError = String(localized: "Can't reach your PC. Is ViRL Toolkit open?")
            refreshToolkit()
        }
    }

    func sendToolkitPeople(_ request: ToolkitPeopleRequest) async {
        guard let body = try? JSONEncoder().encode(request) else {
            return
        }
        toolkit.sendingPeople = true
        do {
            try await setPeople(data: toolkitCall(path: "/people", timeout: 12, body: body))
        } catch {
            makeErrorToast(title: String(localized: "That didn't work"), subTitle: error.localizedDescription)
        }
        toolkit.sendingPeople = false
    }

    func toolkitPersonPicture(id: String) async -> UIImage? {
        guard let id = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let data = try? await toolkitCall(path: "/people/thumb?id=\(id)", timeout: 5)
        else {
            return nil
        }
        return UIImage(data: data)
    }
}

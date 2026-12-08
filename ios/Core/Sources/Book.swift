import Foundation

let currencies = ["USD","ZAR","EUR","GBP","CAD","AUD"]
let themes = ["Drafting Paper","Carbon Slate","Blueprint Indigo","High-Sun Field"]
func fixed(_ n: Int) -> String { "\(n / 100)." + String(format: "%02d", n % 100) }
func cents(_ s: String) -> Int? {
    guard s.range(of: #"^\d{1,8}(?:\.\d{1,2})?$"#, options: .regularExpression) != nil else { return nil }
    let a = s.split(separator: ".")
    guard let whole = Int(a[0]) else { return nil }
    return whole * 100 + (a.count == 2 ? Int((String(a[1]) + "0").prefix(2)) ?? 0 : 0)
}
enum Day {
    static func formatter() -> DateFormatter {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"; f.isLenient = false; return f
    }
    static func format(_ date: Date = Date()) -> String { formatter().string(from: date) }
    static func plus(_ days: Int, _ date: Date = Date()) -> String { format(Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: date) ?? date) }
    static func valid(_ s: String) -> Bool { let f = formatter(); return f.date(from: s).map { f.string(from: $0) == s } == true }
}
enum Fault: String, LocalizedError {
    case archive = "Invalid or unsupported InVoice backup."
    case invoice = "Review the client, dates, item descriptions, quantities and rates."
    case storage = "Cannot access the local ledger. Check the app group and storage space."
    var errorDescription: String? { rawValue }
}
struct Profile: Codable, Equatable {
    var business = "", trade = "", contact = "", currency = "USD", taxBps = 0, payment = "", mark = "IV"
    var valid: Bool { business.count <= 100 && trade.count <= 100 && contact.count <= 240 && payment.count <= 500 && mark.count <= 8 && currencies.contains(currency) && (0...10000).contains(taxBps) }
}
struct Line: Codable, Equatable {
    var label = "", qty100 = 100, unitCents = 0
    var total: Int { (qty100 * unitCents + 50) / 100 }
    var valid: Bool { !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && label.count <= 160 && (1...1000000).contains(qty100) && (0...100000000).contains(unitCents) }
}
struct Bill: Codable, Identifiable, Equatable {
    var id = UUID().uuidString.lowercased(), client = "", issued = Day.format(), due = Day.plus(7)
    var issuer = Profile(), taxBps = 0, lines = [Line()], paid = false
    var number: String { "IV-" + id.prefix(8).uppercased() }
    var subtotal: Int { lines.reduce(0) { $0 + $1.total } }
    var tax: Int { subtotal / 10000 * taxBps + (subtotal % 10000 * taxBps + 5000) / 10000 }
    var total: Int { subtotal + tax }
    var valid: Bool {
        UUID(uuidString: id)?.uuidString.lowercased() == id && !client.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && client.count <= 120 && Day.valid(issued) && Day.valid(due) && due >= issued && (0...10000).contains(taxBps) && issuer.valid && (1...100).contains(lines.count) && lines.allSatisfy(\.valid)
    }
}
struct Book: Codable, Equatable {
    var version = 1, profile = Profile(), clients = [String](), taxPresets = [Int](), invoices = [Bill](), theme = themes[0], sounds = true
    mutating func put(_ b: Bill) {
        invoices.removeAll { $0.id == b.id }; invoices.insert(b, at: 0); invoices.sort { $0.issued > $1.issued }
        if !clients.contains(b.client) { clients.append(b.client) }
        if !taxPresets.contains(b.taxBps) { taxPresets.append(b.taxBps) }
    }
    func merged(_ other: Book) -> Book {
        var result = other, ids = Set(invoices.map(\.id))
        result.invoices = (invoices + other.invoices.filter { ids.insert($0.id).inserted }).sorted { $0.issued > $1.issued }
        result.clients = Array(Set(clients + other.clients)).sorted()
        result.taxPresets = Array(Set(taxPresets + other.taxPresets)).sorted(); return result
    }
    func checked() throws -> Book {
        guard version == 1, profile.valid, themes.contains(theme), invoices.count <= 10000, clients.count <= 20000,
              clients.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 120 }), taxPresets.allSatisfy({ (0...10000).contains($0) }),
              Set(invoices.map(\.id)).count == invoices.count, invoices.allSatisfy(\.valid) else { throw Fault.archive }
        return self
    }
    func data() throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try e.encode(checked()); guard data.count <= 8*1024*1024 else { throw Fault.archive }; return data
    }
    static func decode(_ data: Data) throws -> Book {
        guard data.count <= 8*1024*1024 else { throw Fault.archive }
        return try JSONDecoder().decode(Book.self, from: data).checked()
    }
}

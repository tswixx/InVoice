import Foundation

enum Dictation {
    static let names: [String:Int] = {
        var table = [String:Int]()
        for (n,w) in "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".components(separatedBy: " ").enumerated() { table[w]=n }
        for (n,w) in ["twenty","thirty","forty","fifty","sixty","seventy","eighty","ninety"].enumerated() {table[w]=20+n*10}
        return table
    }()
    static func rx(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) }
    static func groups(_ pattern: String, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = rx(pattern).firstMatch(in: s, range: NSRange(location: 0,length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
    static func numbers(_ raw: String) -> String {
        let w = "(?:"+(Array(names.keys)+["hundred","thousand"]).joined(separator:"|")+")"
        let re = rx(#"\b"# + w + "(?:(?:[ -]+(?:and )?)"+w+#")*\b"#)
        let text = NSMutableString(string: raw)
        for match in re.matches(in: raw,range: NSRange(location: 0,length: text.length)).reversed() {
            var group=0,sum=0
            for token in text.substring(with: match.range).lowercased().split(whereSeparator: { $0 == " " || $0 == "-" }) {
                switch token {case "hundred": group=min(999999999,max(1,group)*100)
                case "thousand": sum=min(999999999,sum+max(1,group)*1000);group=0
                default: group=min(999999999,group+(names[String(token)] ?? 0))}
            }
            text.replaceCharacters(in: match.range, with: String(sum+group))
        }; return text as String
    }
    static func parse(_ raw: String, _ p: Profile, today: Date = Date()) -> Bill {
        let trim = CharacterSet(charactersIn: " \n\r.,;")
        var s = numbers(String(raw.prefix(6000))).trimmingCharacters(in: trim)
        let duePattern = #"\b(?:due\s+(?:in\s+)?|net\s+)(\d{1,3})\s*(?:days?)?\b"#
        let taxPattern = #"(?:\b(?:tax|vat)\s+(?:at\s+)?(\d+(?:\.\d+)?)\s*(?:percent|%)?|(\d+(?:\.\d+)?)\s*(?:percent|%)\s*(?:tax|vat))"#
        let days=Int(groups(duePattern,s)?[1] ?? "") ?? 7
        let rate=groups(taxPattern,s)?.dropFirst().first(where:{!$0.isEmpty}).flatMap(cents) ?? p.taxBps
        for pattern in [duePattern,taxPattern] { s=s.replacingOccurrences(of:"(?i)"+pattern,with:"",options:.regularExpression) }
        s=s.trimmingCharacters(in:trim).replacingOccurrences(of:#"(?i)\s+(plus|and|with)$"#,with:"",options:.regularExpression)
        let who=groups(#"^(?:invoice|bill)\s+(?:for\s+)?(.+?)(?=\s*[,;]|\s+for\s+|\s+[$£€]?\d|$)"#,s)
        if let who {s=String(s.dropFirst(who[0].count)).trimmingCharacters(in:trim).replacingOccurrences(of:#"(?i)^for\s+"#,with:"",options:.regularExpression)}
        let parts=s.replacingOccurrences(of:#"(?i)\s+(?:plus|and(?=\s+[$£€]?\d))\s+|[;\n]|,\s*(?=[$£€]?\d)"#,with:"\n",options:.regularExpression).components(separatedBy:"\n").map{$0.trimmingCharacters(in:trim)}.filter{!$0.isEmpty}
        let amount = #"[$£€]?\s*(\d+(?:\.\d{1,2})?)\s*(?:dollars?|rands?|pounds?|euros?|USD|ZAR|GBP|EUR)?"#
        let lines=parts.prefix(100).map { item -> Line in
            if let m=groups(#"^(\d+(?:\.\d{1,2})?)\s+(.+?)\s+(?:at|@)\s*"# + amount + #"(?:\s+(?:each|per\s+\w+))?$"#,item) {return Line(label:m[2],qty100:cents(m[1]) ?? 100,unitCents:cents(m[3]) ?? 0)}
            if let m=groups("^"+amount+#"\s+(?:for\s+)?(.+)$"#,item){return Line(label:m[2],unitCents:cents(m[1]) ?? 0)}
            if let m=groups(#"^(.+?)\s+(?:for|at|@)\s*"# + amount+"$",item){return Line(label:m[1],unitCents:cents(m[2]) ?? 0)}
            return Line(label:item)
        }
        return Bill(client:who?[1].trimmingCharacters(in:.whitespaces) ?? "",issued:Day.format(today),due:Day.plus(days,today),issuer:p,taxBps:(0...10000).contains(rate) ? rate : p.taxBps,lines:lines.isEmpty ? [Line()] : lines)
    }
}

import Foundation

extension Writer {
    private static let label = try! NSRegularExpression(pattern: #"(?<!=)"[^"\n]*"|\$[^$\n]+\$|[一-鿿]"#)
    /// 画图代码里会写出来的：引号里的标注、公式、汉字
    private static func labels(_ row: String) -> String {
        let c = row.firstIndex(of: mark).map { String(row[$0...]) } ?? "", s = c as NSString
        return label.matches(in: c, range: NSRange(location: 0, length: s.length)).map { s.substring(with: $0.range).trimmingCharacters(in: ["\""]) }.joined(separator: " ")
    }
    /// 一篇文稿要用到哪些字，按出现的先后排，公式里的命令换成对应的符号。只读文字，不排版，所以很快
    static func used(_ text: String) -> [String] {
        var o: [String] = [], seen = Set<String>()
        func put(_ raw: String) { let c = Symbols.fold[raw] ?? raw; if c.unicodeScalars.first?.properties.isWhitespace == false, seen.insert(c).inserted { o.append(c) } }
        for row in rows(text) {
            let t = row.text.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t == "@page" { continue }
            let u = Array((t.hasPrefix("@draw") ? labels(t) : row.text).unicodeScalars)
            var i = 0
            while i < u.count {
                if u[i] == "$" {
                    let dbl = i + 1 < u.count && u[i + 1] == "$", s = i + (dbl ? 2 : 1)
                    var e = s
                    while e < u.count, u[e] != "$" { e += 1 }
                    if e < u.count, e > s, !dbl || (e + 1 < u.count && u[e + 1] == "$") {
                        var f = String.UnicodeScalarView(); f.append(contentsOf: u[s..<e])
                        formula(String(f), put)
                        i = e + (dbl ? 2 : 1)
                        continue
                    }
                }
                put(u[i] == "²" ? "2" : u[i] == "³" ? "3" : String(u[i])); i += 1
            }
        }
        return o
    }

    private static func formula(_ src: String, _ put: (String) -> Void) {
        let T = tokenize(src).filter { $0.unicodeScalars.first?.properties.isWhitespace == false }
        let brackets = ["pmatrix": "()", "bmatrix": "[]", "vmatrix": "|"], skip = Set("{}^_&".map(String.init))
        let quiet: Set<String> = ["frac", "dfrac", "tfrac", "boxed", "text", "mathrm", "mbox", "textrm", "operatorname", "mathbf", "textbf", "overline", "bar", "hat", "dot", "ddot", "tilde", "underline",
                                  "displaystyle", "limits", "nolimits", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "{", "}", "|", "\\"]
        func all(_ s: String) { for c in s.unicodeScalars { put(String(c)) } }
        /// 花括号里的内容，比如环境的名字
        func name(_ i: inout Int) -> String {
            guard i + 1 < T.count, T[i + 1] == "{" else { return "" }
            var s = ""; i += 2
            while i < T.count, T[i] != "}" { s += T[i]; i += 1 }
            return s.replacingOccurrences(of: "*", with: "")
        }
        var i = 0, index = 0 // index：\sqrt[3] 里还没关上的方括号
        while i < T.count {
            let t = T[i]
            defer { i += 1 }
            if !t.hasPrefix("\\") {
                if index > 0, t == "]" { index -= 1 } else if !skip.contains(t) { put(t) }
                continue
            }
            let n = String(t.dropFirst())
            if let s = Symbols.big[n] ?? Symbols.latex[n] { put(s) } else if n == "iint" { put("∫") } else if n == "vec" { put("\u{20d7}") } else if n == "sqrt" {
                if i + 1 < T.count, T[i + 1] == "[" { i += 1; index += 1 }
            } else if n == "begin" { let e = name(&i); if e == "array" { _ = name(&i) }; all(brackets[e] ?? "") } else if n == "end" { _ = name(&i) } else if n == "left" || n == "right" {
                i += 1
                guard i < T.count else { break }
                let d = delimiters[T[i]] ?? T[i]
                if !["{", "}", "‖", "."].contains(d) { put(d) }
            } else if !quiet.contains(n), Symbols.spaces[n] == nil { all(n) }
        }
    }
}

import Foundation

/// LaTeX 公式转成一行 Unicode 文字，给终端版行内公式与标题纯文字用：
///
/// - 希腊字母、关系符号、运算符、箭头等命令换成对应字符；`\sin` 这类函数名去掉反斜杠，后面紧跟字母时补空格；
/// - 上下标每个字都有 Unicode 上下标字符时直接写（`x^2` → `x²`），否则单个字写成 `^q`，多个字写成 `^(…)`；
///   `^\circ` 写成 `°`；
/// - `\frac{a}{b}` 写成 `a/b`，`\sqrt{x}` 写成 `√x`，分子、分母、根号里带运算符或空白时加括号；
/// - `\text{…}` 等只留文字，`\mathbb`、`\mathcal` 换成双线、花体字母，`\mathbf` 等只留字母；
/// - `\left`、`\big` 这类尺寸命令去掉；矩阵环境换成对应的括号（`pmatrix` 圆括号、`bmatrix` 方括号等），
///   其余环境的 `\begin{…}` / `\end{…}` 去掉；`&` 写成空格，`\\` 写成 `; `；
/// - 分组的大括号去掉，空白折叠成一个空格，括号内侧与分号前不留空格；认不出的命令原样保留（连同紧跟的 `{…}`）。
package enum LaTeXText {
    package static func unicode(_ tex: String) -> String {
        var parser = Parser(characters: Array(tex))
        let output = parser.sequence(insideGroup: false)
        return output.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: "( ", with: "(").replacingOccurrences(of: " )", with: ")")
            .replacingOccurrences(of: "[ ", with: "[").replacingOccurrences(of: " ]", with: "]")
            .replacingOccurrences(of: "{ ", with: "{").replacingOccurrences(of: " }", with: "}")
            .replacingOccurrences(of: " ;", with: ";")
    }

    private struct Parser {
        let characters: [Character]
        var index = 0

        private var isAtEnd: Bool { index >= characters.count }

        /// 读到结尾（或分组结束的 `}`）为止。
        mutating func sequence(insideGroup: Bool) -> String {
            var output = Output()
            while !isAtEnd {
                let character = characters[index]
                switch character {
                case "}":
                    index += 1
                    if insideGroup { return output.text }
                case "{":
                    index += 1
                    output.append(sequence(insideGroup: true))
                case "\\":
                    let piece = command()
                    output.append(piece.text)
                    if piece.isOperatorName { output.spaceBeforeLetter = true }
                case "^", "_":
                    index += 1
                    output.append(LaTeXText.script(argument(), superscript: character == "^"))
                case "'":
                    index += 1
                    output.append("′")
                case "~", "&":
                    index += 1
                    output.append(" ")
                default:
                    index += 1
                    output.append(String(character))
                }
            }
            return output.text
        }

        private struct Output {
            var text = ""
            /// 前面是函数名：接下来是字母时先补一个空格
            var spaceBeforeLetter = false

            mutating func append(_ piece: String) {
                guard let first = piece.first else { return }
                if spaceBeforeLetter, first.isLetter { text += " " }
                spaceBeforeLetter = false
                text += piece
            }
        }

        /// 命令的参数：`{…}` 分组、一个命令、或者一个字。
        mutating func argument() -> String {
            while !isAtEnd, characters[index].isWhitespace { index += 1 }
            guard !isAtEnd else { return "" }
            let character = characters[index]
            switch character {
            case "{":
                index += 1
                return sequence(insideGroup: true)
            case "\\":
                return command().text
            default:
                index += 1
                return String(character)
            }
        }

        /// `{…}` 里的原文（`\text` 这类文字模式用），只认转义字符；没有 `{` 时读一个字。
        mutating func rawArgument() -> String {
            while !isAtEnd, characters[index].isWhitespace { index += 1 }
            guard !isAtEnd else { return "" }
            guard characters[index] == "{" else {
                index += 1
                return String(characters[index - 1])
            }
            index += 1
            var depth = 1
            var text = ""
            while !isAtEnd {
                let character = characters[index]
                index += 1
                if character == "\\", !isAtEnd {
                    let escaped = characters[index]
                    index += 1
                    text += LaTeXText.escapes[escaped].map(String.init) ?? "\\\(escaped)"
                    continue
                }
                if character == "{" { depth += 1 }
                if character == "}" {
                    depth -= 1
                    if depth == 0 { break }
                }
                if character != "{" && character != "}" { text.append(character) }
            }
            return text
        }

        /// `[…]` 可选参数；没有时 nil。
        mutating func optionalArgument() -> String? {
            guard !isAtEnd, characters[index] == "[",
                  let close = characters[index...].firstIndex(of: "]")
            else { return nil }
            let inner = String(characters[(index + 1)..<close])
            index = close + 1
            return LaTeXText.unicode(inner)
        }

        /// 从 `\` 开始读一个命令，连同它的参数。
        mutating func command() -> (text: String, isOperatorName: Bool) {
            index += 1
            guard !isAtEnd else { return ("\\", false) }
            let first = characters[index]
            guard first.isLetter else {
                index += 1
                if let escaped = LaTeXText.escapes[first] { return (String(escaped), false) }
                return (LaTeXText.spacing[first] ?? "\\\(first)", false)
            }
            var name = ""
            while !isAtEnd, characters[index].isLetter, characters[index].isASCII {
                name.append(characters[index])
                index += 1
            }
            if !isAtEnd, characters[index] == "*" { index += 1 }
            return expand(name)
        }

        private mutating func expand(_ name: String) -> (text: String, isOperatorName: Bool) {
            if let symbol = LaTeXText.symbols[name] { return (symbol, false) }
            if LaTeXText.operatorNames.contains(name) { return (name, true) }
            if LaTeXText.dropped.contains(name) {
                if ["left", "right", "middle"].contains(name) || name.hasPrefix("big") || name.hasPrefix("Big") {
                    if !isAtEnd, characters[index] == "." { index += 1 }
                }
                return ("", false)
            }
            if LaTeXText.textCommands.contains(name) { return (rawArgument(), false) }
            if LaTeXText.styleCommands.contains(name) { return (argument(), false) }
            if let accent = LaTeXText.accents[name] { return (LaTeXText.accented(argument(), mark: accent), false) }
            switch name {
            case "frac", "dfrac", "tfrac", "cfrac":
                let numerator = argument()
                let denominator = argument()
                return (LaTeXText.grouped(numerator) + "/" + LaTeXText.grouped(denominator), false)
            case "sqrt":
                let degree = optionalArgument()
                let radicand = LaTeXText.grouped(argument())
                switch degree {
                case nil: return ("√" + radicand, false)
                case "3": return ("∛" + radicand, false)
                case "4": return ("∜" + radicand, false)
                case let degree?: return (LaTeXText.script(degree, superscript: true) + "√" + radicand, false)
                }
            case "binom", "dbinom", "tbinom":
                let top = argument()
                let bottom = argument()
                return ("C(\(top), \(bottom))", false)
            case "mathbb":
                return (LaTeXText.letters(argument(), in: LaTeXText.doubleStruck), false)
            case "mathcal", "mathscr":
                return (LaTeXText.letters(argument(), in: LaTeXText.scriptLetters), false)
            case "operatorname":
                if !isAtEnd, characters[index] == "*" { index += 1 }
                return (rawArgument(), true)
            case "pmod":
                return (" (mod \(argument()))", false)
            case "not":
                let negated = argument()
                return (LaTeXText.negations[negated] ?? negated + "\u{0338}", false)
            case "begin", "end":
                let environment = rawArgument()
                guard let brackets = LaTeXText.environmentBrackets[environment] else { return ("", false) }
                return (name == "begin" ? brackets.open : brackets.close, false)
            case "label", "tag":
                _ = rawArgument()
                return ("", false)
            default:
                if !isAtEnd, characters[index] == "{" {
                    return ("\\\(name){" + argument() + "}", false)
                }
                return ("\\\(name)", false)
            }
        }
    }

    // MARK: - 上下标

    /// 上标或下标：每个字都能写成 Unicode 上下标时直接写；不能时单个字写 `^q`，多个字写 `^(…)`。
    static func script(_ content: String, superscript: Bool) -> String {
        let compact = content.filter { !$0.isWhitespace }
        guard !compact.isEmpty else { return "" }
        if superscript, compact == "∘" { return "°" }
        let table = superscript ? superscripts : subscripts
        let mapped = compact.compactMap { table[$0] }
        if mapped.count == compact.count { return String(mapped) }
        let marker = superscript ? "^" : "_"
        if compact.count == 1 { return marker + compact }
        return marker + "(" + content.trimmingCharacters(in: .whitespaces) + ")"
    }

    /// 分子、分母、根号里带运算符或空白时加括号（开头的负号不算）。
    static func grouped(_ content: String) -> String {
        let trimmed = content.trimmingCharacters(in: .whitespaces)
        let body = trimmed.first == "-" || trimmed.first == "−" ? trimmed.dropFirst() : Substring(trimmed)
        guard body.contains(where: { $0.isWhitespace || groupingOperators.contains($0) }) else { return trimmed }
        return "(" + trimmed + ")"
    }

    private static let groupingOperators: Set<Character> = ["+", "-", "−", "±", "∓", "=", "<", ">", "≤", "≥", "≠", "/", "×", "·", ",", "∗", "÷"]

    static func accented(_ content: String, mark: Character) -> String {
        if content.count == 1 { return content + String(mark) }
        guard mark == "\u{0304}" else { return content }
        return content.map { String($0) + "\u{0305}" }.joined()
    }

    static func letters(_ content: String, in table: [Character: Character]) -> String {
        String(content.map { table[$0] ?? $0 })
    }

    // MARK: - 对照表

    static let escapes: [Character: Character] = [
        "{": "{", "}": "}", "%": "%", "$": "$", "&": "&", "#": "#", "_": "_", "|": "‖",
    ]

    static let spacing: [Character: String] = [
        ",": " ", ";": " ", ":": " ", ">": " ", " ": " ", "!": "", "\\": "; ",
    ]

    static let operatorNames: Set<String> = [
        "sin", "cos", "tan", "cot", "sec", "csc", "arcsin", "arccos", "arctan", "sinh", "cosh", "tanh", "coth",
        "log", "ln", "lg", "exp", "lim", "limsup", "liminf", "max", "min", "sup", "inf", "det", "dim", "ker",
        "deg", "gcd", "lcm", "arg", "hom", "Pr", "mod", "bmod",
    ]

    static let dropped: Set<String> = [
        "left", "right", "middle", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr",
        "Biggl", "Biggr", "displaystyle", "textstyle", "scriptstyle", "scriptscriptstyle", "limits", "nolimits",
        "nonumber", "notag",
    ]

    static let textCommands: Set<String> = [
        "text", "textrm", "textit", "textbf", "textsf", "texttt", "textnormal", "mbox", "hbox", "emph",
    ]

    static let styleCommands: Set<String> = [
        "mathrm", "mathit", "mathbf", "mathsf", "mathtt", "mathnormal", "mathfrak", "boldsymbol", "bm",
        "underline", "overbrace", "underbrace",
    ]

    static let accents: [String: Character] = [
        "hat": "\u{0302}", "widehat": "\u{0302}", "bar": "\u{0304}", "overline": "\u{0304}", "vec": "\u{20D7}",
        "overrightarrow": "\u{20D7}", "dot": "\u{0307}", "ddot": "\u{0308}", "tilde": "\u{0303}",
        "widetilde": "\u{0303}", "acute": "\u{0301}", "grave": "\u{0300}", "breve": "\u{0306}", "check": "\u{030C}",
        "mathring": "\u{030A}",
    ]

    static let environmentBrackets: [String: (open: String, close: String)] = [
        "pmatrix": ("(", ")"), "bmatrix": ("[", "]"), "Bmatrix": ("{", "}"), "vmatrix": ("|", "|"),
        "Vmatrix": ("‖", "‖"), "cases": ("{", ""),
    ]

    static let negations: [String: String] = ["=": "≠", "∈": "∉", "⊂": "⊄", "⊆": "⊈", "≡": "≢", "∃": "∄"]

    static let symbols: [String: String] = [
        // 希腊字母
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε", "zeta": "ζ",
        "eta": "η", "theta": "θ", "vartheta": "ϑ", "iota": "ι", "kappa": "κ", "lambda": "λ", "mu": "μ", "nu": "ν",
        "xi": "ξ", "omicron": "ο", "pi": "π", "varpi": "ϖ", "rho": "ρ", "varrho": "ϱ", "sigma": "σ",
        "varsigma": "ς", "tau": "τ", "upsilon": "υ", "phi": "φ", "varphi": "φ", "chi": "χ", "psi": "ψ",
        "omega": "ω", "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π",
        "Sigma": "Σ", "Upsilon": "Υ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
        // 关系
        "leq": "≤", "le": "≤", "geq": "≥", "ge": "≥", "leqslant": "⩽", "geqslant": "⩾", "neq": "≠", "ne": "≠",
        "lt": "<", "gt": ">", "approx": "≈", "equiv": "≡", "sim": "∼", "simeq": "≃", "cong": "≅", "propto": "∝",
        "ll": "≪", "gg": "≫", "in": "∈", "notin": "∉", "ni": "∋", "subset": "⊂", "subseteq": "⊆",
        "supset": "⊃", "supseteq": "⊇", "perp": "⊥", "parallel": "∥", "mid": "|", "nmid": "∤", "models": "⊨",
        "vdash": "⊢", "prec": "≺", "succ": "≻", "doteq": "≐",
        // 运算
        "pm": "±", "mp": "∓", "times": "×", "div": "÷", "cdot": "·", "ast": "∗", "star": "⋆", "circ": "∘",
        "bullet": "•", "oplus": "⊕", "otimes": "⊗", "odot": "⊙", "cup": "∪", "cap": "∩", "setminus": "∖",
        "land": "∧", "wedge": "∧", "lor": "∨", "vee": "∨", "neg": "¬", "lnot": "¬",
        // 大运算符
        "sum": "∑", "prod": "∏", "coprod": "∐", "int": "∫", "iint": "∬", "iiint": "∭", "oint": "∮",
        "bigcup": "⋃", "bigcap": "⋂", "bigoplus": "⨁", "bigotimes": "⨂",
        // 箭头
        "to": "→", "rightarrow": "→", "leftarrow": "←", "gets": "←", "leftrightarrow": "↔", "Rightarrow": "⇒",
        "Leftarrow": "⇐", "Leftrightarrow": "⇔", "iff": "⇔", "implies": "⇒", "impliedby": "⇐", "mapsto": "↦",
        "uparrow": "↑", "downarrow": "↓", "longrightarrow": "⟶", "longleftarrow": "⟵", "Longrightarrow": "⟹",
        "longmapsto": "⟼", "hookrightarrow": "↪", "rightleftharpoons": "⇌", "nearrow": "↗", "searrow": "↘",
        // 其他
        "infty": "∞", "partial": "∂", "nabla": "∇", "hbar": "ℏ", "ell": "ℓ", "Re": "ℜ", "Im": "ℑ",
        "aleph": "ℵ", "forall": "∀", "exists": "∃", "nexists": "∄", "emptyset": "∅", "varnothing": "∅",
        "angle": "∠", "triangle": "△", "square": "□", "prime": "′", "degree": "°", "ldots": "…", "dots": "…",
        "dotsc": "…", "cdots": "⋯", "dotsb": "⋯", "vdots": "⋮", "ddots": "⋱", "langle": "⟨", "rangle": "⟩",
        "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉", "vert": "|", "lvert": "|", "rvert": "|",
        "Vert": "‖", "lVert": "‖", "rVert": "‖", "backslash": "\\", "therefore": "∴", "because": "∵",
        "top": "⊤", "bot": "⊥", "checkmark": "✓", "dagger": "†", "ddagger": "‡", "S": "§", "colon": ":",
        "lbrace": "{", "rbrace": "}", "quad": " ", "qquad": " ", "enspace": " ", "thinspace": " ",
        "dotsm": "⋯", "surd": "√", "clubsuit": "♣", "heartsuit": "♡", "spadesuit": "♠", "diamondsuit": "♢",
    ]

    static let superscripts: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻", "=": "⁼", "(": "⁽", ")": "⁾",
        "a": "ᵃ", "b": "ᵇ", "c": "ᶜ", "d": "ᵈ", "e": "ᵉ", "f": "ᶠ", "g": "ᵍ", "h": "ʰ", "i": "ⁱ", "j": "ʲ",
        "k": "ᵏ", "l": "ˡ", "m": "ᵐ", "n": "ⁿ", "o": "ᵒ", "p": "ᵖ", "r": "ʳ", "s": "ˢ", "t": "ᵗ", "u": "ᵘ",
        "v": "ᵛ", "w": "ʷ", "x": "ˣ", "y": "ʸ", "z": "ᶻ",
        "A": "ᴬ", "B": "ᴮ", "D": "ᴰ", "E": "ᴱ", "G": "ᴳ", "H": "ᴴ", "I": "ᴵ", "J": "ᴶ", "K": "ᴷ", "L": "ᴸ",
        "M": "ᴹ", "N": "ᴺ", "O": "ᴼ", "P": "ᴾ", "R": "ᴿ", "T": "ᵀ", "U": "ᵁ", "V": "ⱽ", "W": "ᵂ",
        "β": "ᵝ", "γ": "ᵞ", "δ": "ᵟ", "θ": "ᶿ", "φ": "ᵠ", "χ": "ᵡ", "′": "′", "*": "*", "∗": "*",
    ]

    static let subscripts: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "−": "₋", "=": "₌", "(": "₍", ")": "₎",
        "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ", "k": "ₖ", "l": "ₗ", "m": "ₘ", "n": "ₙ", "o": "ₒ",
        "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ", "v": "ᵥ", "x": "ₓ",
        "β": "ᵦ", "γ": "ᵧ", "ρ": "ᵨ", "φ": "ᵩ", "χ": "ᵪ",
    ]

    static let doubleStruck: [Character: Character] = letterTable(
        upperStart: 0x1D538, lowerStart: 0x1D552, digitStart: 0x1D7D8,
        exceptions: ["C": "ℂ", "H": "ℍ", "N": "ℕ", "P": "ℙ", "Q": "ℚ", "R": "ℝ", "Z": "ℤ"]
    )

    static let scriptLetters: [Character: Character] = letterTable(
        upperStart: 0x1D49C, lowerStart: nil, digitStart: nil,
        exceptions: ["B": "ℬ", "E": "ℰ", "F": "ℱ", "H": "ℋ", "I": "ℐ", "L": "ℒ", "M": "ℳ", "R": "ℛ"]
    )

    private static func letterTable(upperStart: UInt32, lowerStart: UInt32?, digitStart: UInt32?,
                                    exceptions: [Character: Character]) -> [Character: Character] {
        var table: [Character: Character] = [:]
        for (offset, letter) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() {
            table[letter] = exceptions[letter] ?? Unicode.Scalar(upperStart + UInt32(offset)).map(Character.init)
        }
        if let lowerStart {
            for (offset, letter) in "abcdefghijklmnopqrstuvwxyz".enumerated() {
                table[letter] = Unicode.Scalar(lowerStart + UInt32(offset)).map(Character.init)
            }
        }
        if let digitStart {
            for (offset, digit) in "0123456789".enumerated() {
                table[digit] = Unicode.Scalar(digitStart + UInt32(offset)).map(Character.init)
            }
        }
        return table
    }
}

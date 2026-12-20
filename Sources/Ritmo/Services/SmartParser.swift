import Foundation

/// Interpreta frases en español escritas de forma natural y decide si son
/// un evento o un recordatorio, con fecha, hora y duración.
///
///     "Dentista mañana a las 17:30"         → evento mañana 17:30–18:30
///     "Recuérdame llamar a mamá el viernes" → recordatorio el viernes
///     "Cena con Ana el 24 a las 21 2h"      → evento día 24, 21:00–23:00
///     "Comprar pan"                         → recordatorio en la bandeja
struct SmartParse: Equatable {
    enum Kind: Equatable { case event, reminder }

    var title: String
    var kind: Kind
    var date: Date?          // día (y hora si `hasTime`)
    var hasTime: Bool
    var durationMinutes: Int
    var priority: Bool

    var summary: String {
        var parts: [String] = []
        if let date {
            if date.isSameDay(Date()) { parts.append("Hoy") }
            else if date.isSameDay(Date().adding(days: 1)) { parts.append("Mañana") }
            else { parts.append(date.formatted("EEEdMMM").sentenceCased) }
            if hasTime { parts.append(date.timeString) }
        }
        if kind == .event && hasTime {
            parts.append(durationMinutes % 60 == 0 ? "\(durationMinutes / 60) h" : "\(durationMinutes) min")
        }
        if priority { parts.append("Importante") }
        return parts.joined(separator: " · ")
    }
}

enum SmartParser {
    private static let weekdays: [(String, Int)] = [
        ("lunes", 2), ("martes", 3), ("miercoles", 4), ("jueves", 5),
        ("viernes", 6), ("sabado", 7), ("domingo", 1),
    ]

    private static let months: [(String, Int)] = [
        ("enero", 1), ("febrero", 2), ("marzo", 3), ("abril", 4), ("mayo", 5), ("junio", 6),
        ("julio", 7), ("agosto", 8), ("septiembre", 9), ("setiembre", 9), ("octubre", 10),
        ("noviembre", 11), ("diciembre", 12),
    ]

    private static let reminderPrefixes = ["recuerdame", "recordar", "recordatorio", "acuerdate de", "no olvidar", "tengo que", "hay que"]

    /// Quita tildes y pasa a minúsculas, manteniendo la longitud de cada carácter.
    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
    }

    static func parse(_ input: String, now: Date = Date()) -> SmartParse {
        let cal = Calendar.app
        var text = " " + input.trimmingCharacters(in: .whitespacesAndNewlines) + " "
        var day: Date?
        var hour: Int?
        var minute = 0
        var duration = 60
        var priority = false
        var forcedReminder = false

        /// Busca un patrón (sobre el texto sin tildes), lo elimina del título y devuelve los grupos.
        func take(_ pattern: String) -> [String]? {
            let folded = fold(text)
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) else { return nil }
            var groups: [String] = []
            for i in 0..<m.numberOfRanges {
                if let r = Range(m.range(at: i), in: folded) { groups.append(String(folded[r])) } else { groups.append("") }
            }
            // `fold` conserva la cantidad de caracteres, así que el rango vale para el texto original.
            let ns = text as NSString
            text = ns.replacingCharacters(in: m.range, with: " ")
            return groups
        }

        // Prioridad
        if take(#"\s(!+|importante|urgente)(?=\s)"#) != nil { priority = true }

        // Prefijos de recordatorio
        for p in reminderPrefixes {
            if take(#"^\s*"# + NSRegularExpression.escapedPattern(for: p) + #"\s+(que\s+)?"#) != nil {
                forcedReminder = true
                break
            }
        }

        // Hora relativa: "en 2 horas", "en 20 minutos"
        if let g = take(#"\sen\s+(\d{1,3})\s+(horas?|minutos?|min)(?=\s)"#), let n = Int(g[1]) {
            let target = now.addingTimeInterval(TimeInterval(n * (g[2].hasPrefix("h") ? 3600 : 60)))
            day = target.startOfDay
            hour = cal.component(.hour, from: target)
            minute = cal.component(.minute, from: target)
        }

        // Duración: "2h", "1 hora", "30 min", "durante 45 minutos", "1h30"
        if let g = take(#"\s(?:durante\s+)?(\d{1,2})\s?h(?:oras?)?\s?(\d{1,2})?(?:\s?m(?:in(?:utos)?)?)?(?=\s)"#),
           let h = Int(g[1]) {
            duration = h * 60 + (Int(g[2]) ?? 0)
        } else if let g = take(#"\s(?:durante\s+)?(\d{1,3})\s?m(?:in(?:utos)?)?(?=\s)"#), let m = Int(g[1]) {
            duration = m
        } else if take(#"\s(?:durante\s+)?media\s+hora(?=\s)"#) != nil {
            duration = 30
        }

        // Hora: "a las 17", "a las 5:30", "17:30", "5pm", "a las 8 de la tarde", "a mediodía"
        if hour == nil {
            if take(#"\sa\s+mediodia(?=\s)|\sal\s+mediodia(?=\s)"#) != nil {
                hour = 12
            } else if let g = take(#"\s(?:a\s+las?\s+)?(\d{1,2})(?::|\.|h)(\d{2})(?:\s?h)?(?:\s+de\s+la\s+(manana|tarde|noche))?(?=\s)"#),
                      let h = Int(g[1]), let m = Int(g[2]), h < 24, m < 60 {
                hour = adjust(h, g[3]); minute = m
            } else if let g = take(#"\sa\s+las?\s+(\d{1,2})(?:\s?(am|pm))?(?:\s+(?:de\s+la\s+|por\s+la\s+)?(manana|tarde|noche))?(?=\s)"#),
                      let h = Int(g[1]), h < 24 {
                hour = adjust(h, g[2].isEmpty ? g[3] : g[2])
            } else if let g = take(#"\s(\d{1,2})\s?(am|pm)(?=\s)"#), let h = Int(g[1]), h <= 12 {
                hour = adjust(h, g[2])
            }
        }

        // Día
        if take(#"\spasado\s+manana(?=\s)"#) != nil {
            day = now.startOfDay.adding(days: 2)
        } else if take(#"\smanana(?=\s)"#) != nil {
            day = now.startOfDay.adding(days: 1)
        } else if take(#"\shoy(?=\s)"#) != nil || take(#"\sesta\s+(?:tarde|noche|manana)(?=\s)"#) != nil {
            day = now.startOfDay
        } else if let g = take(#"\s(?:el\s+)?(?:(proximo|siguiente)\s+)?(lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?:\s+que\s+viene)?(?=\s)"#),
                  let wd = weekdays.first(where: { $0.0 == g[2] })?.1 {
            var d = now.startOfDay.adding(days: 1)
            while d.weekday != wd { d = d.adding(days: 1) }
            day = d
        } else if let g = take(#"\s(?:el\s+)?(?:dia\s+)?(\d{1,2})\s+de\s+([a-z]+)(?=\s)"#),
                  let dnum = Int(g[1]), let month = months.first(where: { $0.0 == g[2] })?.1 {
            day = nextDate(day: dnum, month: month, now: now)
        } else if let g = take(#"\s(\d{1,2})/(\d{1,2})(?=\s)"#), let dnum = Int(g[1]), let month = Int(g[2]) {
            day = nextDate(day: dnum, month: month, now: now)
        } else if let g = take(#"\sel\s+(?:dia\s+)?(\d{1,2})(?=\s)"#), let dnum = Int(g[1]), dnum >= 1, dnum <= 31 {
            var comps = cal.dateComponents([.year, .month], from: now)
            comps.day = dnum
            if let d = cal.date(from: comps), d >= now.startOfDay { day = d }
            else {
                comps.month = (comps.month ?? 1) + 1
                day = cal.date(from: comps)
            }
        } else if take(#"\s(?:la\s+)?semana\s+que\s+viene(?=\s)|\sla\s+proxima\s+semana(?=\s)"#) != nil {
            day = now.startOfWeek.adding(days: 7)
        }

        // Hora sin día → hoy (o mañana si ya ha pasado)
        if let h = hour, day == nil {
            let todayAt = cal.date(bySettingHour: h, minute: minute, second: 0, of: now) ?? now
            day = todayAt > now ? now.startOfDay : now.startOfDay.adding(days: 1)
        }

        var date = day
        if let d = day, let h = hour {
            date = cal.date(bySettingHour: h, minute: minute, second: 0, of: d)
        }

        // Título limpio
        var title = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.-"))
        for connector in [" a las", " el", " de", " para", " con"] where fold(title).hasSuffix(connector) {
            title = String(title.dropLast(connector.count)).trimmingCharacters(in: .whitespaces)
        }
        if let first = title.first { title = first.uppercased() + title.dropFirst() }

        let kind: SmartParse.Kind = (hour != nil && !forcedReminder) ? .event : .reminder
        return SmartParse(title: title, kind: kind, date: date, hasTime: hour != nil,
                          durationMinutes: max(5, duration), priority: priority)
    }

    private static func adjust(_ h: Int, _ suffix: String) -> Int {
        switch suffix {
        case "pm", "tarde", "noche": return h < 12 ? h + 12 : h
        case "am", "manana": return h == 12 ? 0 : h
        default:
            // "a las 5" sin más contexto casi siempre es por la tarde.
            return (1...7).contains(h) ? h + 12 : h
        }
    }

    private static func nextDate(day: Int, month: Int, now: Date) -> Date? {
        let cal = Calendar.app
        var comps = DateComponents()
        comps.year = cal.component(.year, from: now)
        comps.month = month
        comps.day = day
        guard let d = cal.date(from: comps) else { return nil }
        if d < now.startOfDay {
            comps.year = (comps.year ?? 0) + 1
            return cal.date(from: comps)
        }
        return d
    }
}

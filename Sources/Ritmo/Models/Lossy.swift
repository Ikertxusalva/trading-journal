import Foundation

// MARK: - Listas y diccionarios tolerantes dentro de cada elemento
//
// Envoltorios para las colecciones internas de los modelos (el historial de un hábito,
// las series de un entreno…): se leen elemento a elemento, así que un elemento ilegible
// se descarta (y se apunta en el `DecodeLog`) sin perder el hábito o el entreno entero.
// Se guardan exactamente igual que la colección sin envolver: el JSON no cambia.
// Si la clave falta o es null, la colección queda vacía.

private struct SkipElement: Decodable {
    init(from decoder: Decoder) throws {}
}

private func noteDropped(_ decoder: Decoder, _ error: Error) {
    // Se cuenta en el tipo de primer nivel (hábitos, entrenos…) al que pertenece.
    let field = decoder.codingPath.first?.stringValue ?? "?"
    (decoder.userInfo[.decodeLog] as? DecodeLog)?.note(field, error)
}

private func lossyElements<T: Decodable>(_ decoder: Decoder) throws -> [T] {
    var items = try decoder.unkeyedContainer()
    var out: [T] = []
    while !items.isAtEnd {
        let index = items.currentIndex
        do {
            out.append(try items.decode(T.self))
        } catch {
            noteDropped(decoder, error)
            if (try? items.decode(SkipElement.self)) == nil || items.currentIndex == index { break }
        }
    }
    return out
}

@propertyWrapper
struct LossyList<Element: Codable & Hashable>: Codable, Hashable {
    var wrappedValue: [Element]
    init(wrappedValue: [Element]) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws { wrappedValue = try lossyElements(decoder) }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(wrappedValue)
    }
}

@propertyWrapper
struct LossySet<Element: Codable & Hashable>: Codable, Hashable {
    var wrappedValue: Set<Element>
    init(wrappedValue: Set<Element>) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws { wrappedValue = Set(try lossyElements(decoder) as [Element]) }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(wrappedValue)
    }
}

@propertyWrapper
struct LossyDictionary<Value: Codable & Hashable>: Codable, Hashable {
    var wrappedValue: [String: Value]
    init(wrappedValue: [String: Value]) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws {
        let items = try decoder.container(keyedBy: AnyCodingKey.self)
        var out: [String: Value] = [:]
        for key in items.allKeys {
            do { out[key.stringValue] = try items.decode(Value.self, forKey: key) } catch { noteDropped(decoder, error) }
        }
        wrappedValue = out
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(wrappedValue)
    }
}

// Si la clave falta o es null, colección vacía (en vez de descartar el elemento entero).
extension KeyedDecodingContainer {
    func decode<T>(_ type: LossyList<T>.Type, forKey key: Key) throws -> LossyList<T> {
        try decodeIfPresent(type, forKey: key) ?? LossyList(wrappedValue: [])
    }
    func decode<T>(_ type: LossySet<T>.Type, forKey key: Key) throws -> LossySet<T> {
        try decodeIfPresent(type, forKey: key) ?? LossySet(wrappedValue: [])
    }
    func decode<T>(_ type: LossyDictionary<T>.Type, forKey key: Key) throws -> LossyDictionary<T> {
        try decodeIfPresent(type, forKey: key) ?? LossyDictionary(wrappedValue: [:])
    }
}

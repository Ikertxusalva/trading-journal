import XCTest
@testable import Ritmo

/// Pruebas de la lógica de Ritmo: calendario, recordatorios, frases de «Añadir»,
/// hábitos, rutinas, retos, entrenos, Salud, DetoxM y guardado.
///
/// Son las mismas que ves en la app en Ajustes → Diagnóstico, así que lo que
/// pasa aquí en cada subida a GitHub es lo mismo que puedes comprobar en tu iPhone.
/// Con REPORT_DIR (en CI: TEST_RUNNER_REPORT_DIR) escribe un informe legible.
@MainActor
final class LogicTests: XCTestCase {
    func testTodaLaLogica() async throws {
        let checks = await Diagnostics.runLogic()
        XCTAssertGreaterThanOrEqual(checks.count, 100, "Faltan pruebas: solo se ejecutaron \(checks.count)")
        for check in checks where !check.passed {
            XCTFail("[\(check.section)] \(check.name) — \(check.detail)")
        }
        try writeReport(checks)
    }

    func testCadaSeccionTienePruebas() async {
        let checks = await Diagnostics.runLogic()
        for section in Diagnostics.logicSections {
            XCTAssertGreaterThanOrEqual(checks.filter { $0.section == section }.count, 4,
                                        "La sección «\(section)» tiene muy pocas pruebas")
        }
    }

    /// Las pruebas no deben dejar los avisos silenciados ni escribir en disco.
    /// (Si programaran avisos de verdad, este proceso sin app fallaría al usar
    /// el centro de notificaciones, así que pasar ya demuestra que no lo hacen.)
    func testElDiagnosticoNoTieneEfectos() async {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ritmo.json")
        let existed = FileManager.default.fileExists(atPath: docs.path)
        _ = await Diagnostics.runLogic()
        XCTAssertFalse(NotificationService.isMuted, "El diagnóstico dejó los avisos silenciados")
        XCTAssertNil(AppStore(storage: .memory).dataFileURL)
        try? await Task.sleep(nanoseconds: 600_000_000) // deja pasar el guardado diferido
        XCTAssertEqual(FileManager.default.fileExists(atPath: docs.path), existed, "El diagnóstico escribió datos en disco")
    }

    /// Es rápido: se puede repetir en el iPhone sin esperar.
    /// Se mide dos veces y vale la mejor: en las máquinas compartidas de CI una pausa
    /// puntual (otra tarea, arranque en frío) no debe contar como lentitud de la app.
    func testRendimiento() async {
        var times: [TimeInterval] = []
        var slowest: [String] = []
        for _ in 0..<2 {
            let start = Date()
            _ = await Diagnostics.runLogic()
            times.append(Date().timeIntervalSince(start))
            slowest.append(Diagnostics.slowestSuites)
        }
        XCTAssertLessThan(times.min() ?? 0, 3, "El diagnóstico tarda demasiado (\(times.map { String(format: "%.2f s", $0) })). Más lentas: \(slowest)")
    }

    private func writeReport(_ checks: [DiagnosticCheck]) throws {
        guard let dir = ProcessInfo.processInfo.environment["REPORT_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let failed = checks.filter { !$0.passed }
        var md = "## Pruebas de la lógica de Life OS\n\n"
        md += failed.isEmpty
            ? "✅ **\(checks.count) de \(checks.count) pruebas correctas**\n\n"
            : "❌ **\(failed.count) de \(checks.count) pruebas fallan**\n\n"
        md += "| Sección | Correctas |\n|---|---|\n"
        for section in Diagnostics.logicSections {
            let s = checks.filter { $0.section == section }
            md += "| \(section) | \(s.filter(\.passed).count)/\(s.count)\(s.allSatisfy(\.passed) ? "" : " ❌") |\n"
        }
        for section in Diagnostics.logicSections {
            md += "\n<details><summary>\(section)</summary>\n\n"
            for c in checks where c.section == section {
                md += "- \(c.passed ? "✅" : "❌") \(c.name)\(c.detail.isEmpty ? "" : " — \(c.detail)")\n"
            }
            md += "\n</details>\n"
        }
        md += "\n<details><summary>Tiempo por sección</summary>\n\n"
        for (name, t) in Diagnostics.lastSuiteTimes {
            md += "- \(name): \(String(format: "%.3f s", t))\n"
        }
        md += "\n</details>\n"
        try md.write(toFile: (dir as NSString).appendingPathComponent("pruebas-logica.md"), atomically: true, encoding: .utf8)
    }
}

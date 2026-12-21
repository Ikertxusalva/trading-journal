import XCTest

/// Pruebas de interfaz: abren Ritmo en un iPhone simulado y la usan como lo
/// harías tú (tocar pestañas, escribir, entrenar…). Se lanzan con `-uitest`:
/// datos de ejemplo en memoria, sin animaciones y sin tocar datos guardados.
final class RitmoUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        XCTAssertTrue(app.buttons["tab.home"].waitForExistence(timeout: 15), "La app no arrancó")
    }

    override func tearDownWithError() throws {
        // Captura final de cada prueba (se ve en el informe de resultados).
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: Utilidades

    /// Cualquier elemento cuya etiqueta contenga el texto (sin distinguir mayúsculas ni tildes).
    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[cd] %@", text)).firstMatch
    }

    private func button(startingWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[cd] %@", text)).firstMatch
    }

    private func open(_ tab: String) {
        let b = app.buttons["tab.\(tab)"]
        XCTAssertTrue(b.waitForExistence(timeout: 5), "No está la pestaña \(tab)")
        b.tap()
    }

    private func expect(_ e: XCUIElement, _ message: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(e.waitForExistence(timeout: timeout), message)
    }

    /// El campo de «Añadir» ya tiene el foco al abrirse; si no, se toca en su sitio.
    private func typeInCapture(_ field: XCUIElement, _ text: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let focused = (field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
        if !focused {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        app.typeText(text)
    }

    /// Desplaza la pantalla hasta que el elemento se pueda tocar.
    private func scrollTo(_ e: XCUIElement, maxSwipes: Int = 8) {
        var n = 0
        // Además de visible, que quede lejos del borde inferior (barra de inicio).
        let bottom = app.windows.firstMatch.frame.maxY - 120
        while !(e.exists && e.isHittable && e.frame.maxY < bottom) && n < maxSwipes {
            app.swipeUp()
            n += 1
        }
    }

    // MARK: Pruebas

    func testTodasLasPestanasAbren() {
        open("calendar")
        expect(element(containing: "Agenda"), "Agenda no se abre")
        open("workout")
        expect(app.buttons["Empezar entreno"], "Entreno no muestra el botón de empezar")
        expect(element(containing: "Preparación"), "Entreno no muestra la preparación")
        open("routines")
        expect(element(containing: "Rutinas activas"), "Rutina no se abre")
        open("health")
        expect(app.buttons["DetoxM"], "Salud no muestra el selector Cuerpo / DetoxM")
        expect(element(containing: "Cómo está tu cuerpo"), "Salud no se abre")
        open("home")
        expect(app.buttons["Ajustes"], "Inicio no se abre")
    }

    func testAnadirConUnaFraseCreaUnRecordatorio() {
        app.buttons["tab.add"].tap()
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        expect(field, "No se abre la hoja de «Añadir»")
        typeInCapture(field, "Comprar pan para la prueba")
        expect(element(containing: "Recordatorio"), "No detecta que es un recordatorio")
        app.buttons["Guardar"].tap()
        app.buttons["Cerrar"].firstMatch.tap()

        open("home")
        let card = button(startingWith: "Recordatorios")
        scrollTo(card)
        card.tap()
        expect(element(containing: "Comprar pan para la prueba"), "El recordatorio no aparece en la lista")
    }

    func testAnadirUnEventoConFechaYHora() {
        app.buttons["tab.add"].tap()
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        expect(field, "No se abre la hoja de «Añadir»")
        typeInCapture(field, "Dentista mañana a las 17:30")
        expect(element(containing: "17:30"), "No entiende la hora de la frase")
        expect(element(containing: "Mañana"), "No entiende «mañana»")
        expect(element(containing: "Evento"), "No detecta que es un evento")
        app.buttons["Guardar"].tap()
        // Tras guardar, el campo se vacía para seguir añadiendo.
        let emptied = NSPredicate(format: "NOT (value CONTAINS 'Dentista')")
        expectation(for: emptied, evaluatedWith: field)
        waitForExpectations(timeout: 5)
    }

    func testMarcarUnHabitoEnInicio() {
        // «Caminar» está sin hacer en los datos de ejemplo.
        let walk = app.buttons["Caminar"].firstMatch
        expect(walk, "No está el hábito «Caminar» en Inicio")
        scrollTo(walk)
        XCTAssertNotEqual(walk.value as? String, "Completado", "El hábito ya estaba hecho")
        walk.tap()
        expectation(for: NSPredicate(format: "value == 'Completado'"), evaluatedWith: walk)
        waitForExpectations(timeout: 5)
        walk.tap()
        expectation(for: NSPredicate(format: "value != 'Completado'"), evaluatedWith: walk)
        waitForExpectations(timeout: 5)
    }

    func testEntrenoCompletoEnModoFoco() {
        open("workout")
        app.buttons["Empezar entreno"].tap()
        expect(element(containing: "Ejercicio 1 de"), "No se abre el modo foco")

        let complete = button(startingWith: "Completar serie")
        expect(complete, "No está el botón «Completar serie»")
        complete.tap()
        expect(element(containing: "por hacer"), "El anillo de series no se actualiza")
        if app.buttons["Saltar"].waitForExistence(timeout: 2) { app.buttons["Saltar"].tap() }

        app.buttons["Tiempo y opciones del entreno"].tap()
        app.buttons["Terminar y guardar"].tap()
        let save = app.buttons["Guardar y terminar"]
        expect(save, "No pide confirmar al terminar")
        save.tap()
        expect(element(containing: "Entreno guardado"), "No confirma que el entreno se guardó")
        expect(app.buttons["Empezar entreno"], "No vuelve a la pantalla de Entreno")
    }

    func testAjustarRepsYPesoEnModoFoco() {
        open("workout")
        app.buttons["Empezar entreno"].tap()
        expect(element(containing: "Ejercicio 1 de"), "No se abre el modo foco")
        let plus = app.buttons.matching(NSPredicate(format: "label CONTAINS[cd] 'más' OR label CONTAINS[cd] 'sumar' OR label CONTAINS[cd] 'aumentar'"))
        XCTAssertGreaterThanOrEqual(plus.count, 2, "Faltan los botones + de reps y peso")
        app.buttons["Minimizar"].tap()
        expect(app.buttons["Entreno en curso. Abrir."], "Al minimizar no aparece el entreno en curso")
        app.buttons["Entreno en curso. Abrir."].tap()
        expect(element(containing: "Ejercicio 1 de"), "No se puede volver al entreno")
    }

    func testSaludYDetoxM() {
        open("health")
        expect(element(containing: "Preparación"), "Salud no muestra la preparación")
        expect(element(containing: "Sueño"), "Salud no muestra el sueño")
        app.buttons["DetoxM"].tap()
        expect(element(containing: "Tu tiempo de pantalla"), "DetoxM no se abre")
        app.buttons["Cuerpo"].tap()
        expect(element(containing: "Cómo está tu cuerpo"), "No se vuelve a Cuerpo")
    }

    func testInformeTuSemana() {
        open("workout")
        let week = button(startingWith: "Tu semana")
        scrollTo(week)
        week.tap()
        expect(element(containing: "Coach Life OS"), "No se abre el informe semanal")
        for period in ["Mes", "Año", "Semana"] {
            app.buttons[period].tap()
        }
        expect(element(containing: "Preparación media"), "El informe no muestra la métrica")
    }

    /// Ejecuta en la app las mismas pruebas que Ajustes → Diagnóstico.
    func testDiagnosticoDentroDeLaApp() {
        app.buttons["Ajustes"].tap()
        let row = app.buttons["settings.diagnostics"]
        scrollTo(row)
        row.tap()
        let result = app.staticTexts["diagnostics.result"]
        expect(result, "No se abre el diagnóstico")
        let done = NSPredicate(format: "label != 'Comprobando…'")
        expectation(for: done, evaluatedWith: result)
        waitForExpectations(timeout: 15)
        XCTAssertEqual(result.label, "Todo funciona", "El diagnóstico encontró fallos: \(app.staticTexts["diagnostics.count"].label)")
    }

    func testCambiarElTema() {
        app.buttons["Ajustes"].tap()
        for mode in ["Oscuro", "Claro", "Sistema"] {
            let b = app.buttons[mode]
            if b.waitForExistence(timeout: 3) { b.tap() }
        }
        app.buttons["Hecho"].tap()
        expect(app.buttons["tab.home"], "La app no sigue funcionando tras cambiar el tema")
    }
}

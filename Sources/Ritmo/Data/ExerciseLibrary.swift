import Foundation

/// Catálogo de ejercicios incluido en la app.
///
/// Sigue la estructura del catálogo de openGym (parte del cuerpo, equipamiento,
/// músculo objetivo, músculos secundarios, instrucciones y modo de registro),
/// con textos redactados para Ritmo en español.
enum ExerciseLibrary {
    private static func ex(
        _ id: String, _ name: String, _ part: BodyPart, _ eq: Equipment, _ target: String,
        _ secondary: [String] = [], _ steps: [String] = [], mode: TrackingMode = .reps
    ) -> Exercise {
        Exercise(id: id, name: name, bodyPart: part, equipment: eq, target: target,
                 secondary: secondary, instructions: steps, mode: mode)
    }

    static let all: [Exercise] = [
        // Pecho
        ex("bench-press", "Press de banca", .chest, .barbell, "Pectoral", ["Tríceps", "Deltoide anterior"], [
            "Túmbate en el banco con los ojos bajo la barra y los pies firmes en el suelo.",
            "Agarra la barra algo más ancho que los hombros y retrae las escápulas.",
            "Baja la barra controlada hasta la parte media del pecho.",
            "Empuja hasta extender los brazos sin despegar los glúteos del banco.",
        ]),
        ex("incline-db-press", "Press inclinado con mancuernas", .chest, .dumbbell, "Pectoral superior", ["Hombros", "Tríceps"], [
            "Ajusta el banco a 30–45°.",
            "Empieza con las mancuernas a la altura del pecho y los codos a 45°.",
            "Empuja hacia arriba juntando ligeramente las mancuernas.",
            "Baja despacio hasta notar el estiramiento del pecho.",
        ]),
        ex("db-bench-press", "Press de banca con mancuernas", .chest, .dumbbell, "Pectoral", ["Tríceps", "Hombros"]),
        ex("push-up", "Flexiones", .chest, .bodyweight, "Pectoral", ["Tríceps", "Core"], [
            "Manos bajo los hombros, cuerpo en línea recta de cabeza a talones.",
            "Baja el pecho hasta casi tocar el suelo con los codos a 45°.",
            "Empuja el suelo hasta extender los brazos.",
        ]),
        ex("cable-fly", "Aperturas en polea", .chest, .cable, "Pectoral", ["Deltoide anterior"]),
        ex("chest-dip", "Fondos en paralelas", .chest, .bodyweight, "Pectoral inferior", ["Tríceps"]),
        ex("machine-chest-press", "Press de pecho en máquina", .chest, .machine, "Pectoral", ["Tríceps"]),

        // Espalda
        ex("deadlift", "Peso muerto", .back, .barbell, "Espalda baja", ["Glúteos", "Isquios", "Trapecio"], [
            "Pies a la anchura de la cadera, barra sobre la mitad del pie.",
            "Agarra la barra, pecho arriba y espalda neutra.",
            "Empuja el suelo con las piernas y extiende la cadera a la vez.",
            "Baja la barra pegada al cuerpo con el mismo control.",
        ]),
        ex("pull-up", "Dominadas", .back, .bodyweight, "Dorsal ancho", ["Bíceps", "Romboides"], [
            "Cuelga de la barra con agarre prono algo más ancho que los hombros.",
            "Lleva el pecho hacia la barra tirando con los codos hacia abajo.",
            "Baja hasta extender los brazos por completo.",
        ]),
        ex("barbell-row", "Remo con barra", .back, .barbell, "Dorsal ancho", ["Romboides", "Bíceps"]),
        ex("db-row", "Remo con mancuerna", .back, .dumbbell, "Dorsal ancho", ["Romboides", "Bíceps"]),
        ex("lat-pulldown", "Jalón al pecho", .back, .cable, "Dorsal ancho", ["Bíceps"]),
        ex("seated-cable-row", "Remo sentado en polea", .back, .cable, "Romboides", ["Dorsal", "Bíceps"]),
        ex("face-pull", "Face pull", .back, .cable, "Deltoide posterior", ["Trapecio", "Rotadores"]),
        ex("inverted-row", "Remo invertido", .back, .bodyweight, "Dorsal ancho", ["Bíceps"]),
        ex("band-pull-apart", "Aperturas con banda", .back, .band, "Deltoide posterior", ["Romboides"]),

        // Hombros
        ex("overhead-press", "Press militar", .shoulders, .barbell, "Deltoides", ["Tríceps", "Core"], [
            "De pie, barra apoyada en la parte alta del pecho.",
            "Aprieta glúteos y abdomen y empuja la barra en vertical.",
            "Mete la cabeza bajo la barra al final del recorrido.",
        ]),
        ex("db-shoulder-press", "Press de hombros con mancuernas", .shoulders, .dumbbell, "Deltoides", ["Tríceps"]),
        ex("lateral-raise", "Elevaciones laterales", .shoulders, .dumbbell, "Deltoide lateral"),
        ex("rear-delt-fly", "Pájaros", .shoulders, .dumbbell, "Deltoide posterior"),
        ex("pike-push-up", "Flexiones pica", .shoulders, .bodyweight, "Deltoides", ["Tríceps"]),
        ex("kb-press", "Press con kettlebell", .shoulders, .kettlebell, "Deltoides", ["Core"]),

        // Brazos
        ex("barbell-curl", "Curl con barra", .upperArms, .barbell, "Bíceps"),
        ex("db-curl", "Curl con mancuernas", .upperArms, .dumbbell, "Bíceps"),
        ex("hammer-curl", "Curl martillo", .upperArms, .dumbbell, "Braquial", ["Antebrazo"]),
        ex("triceps-pushdown", "Extensión de tríceps en polea", .upperArms, .cable, "Tríceps"),
        ex("skull-crusher", "Press francés", .upperArms, .barbell, "Tríceps"),
        ex("overhead-triceps", "Extensión de tríceps sobre la cabeza", .upperArms, .dumbbell, "Tríceps"),
        ex("bench-dip", "Fondos en banco", .upperArms, .bodyweight, "Tríceps", ["Pectoral"]),
        ex("band-curl", "Curl con banda", .upperArms, .band, "Bíceps"),
        ex("farmer-carry", "Paseo del granjero", .lowerArms, .dumbbell, "Agarre", ["Trapecio", "Core"], mode: .time),
        ex("dead-hang", "Colgarse de la barra", .lowerArms, .bodyweight, "Agarre", ["Dorsal"], mode: .time),

        // Piernas
        ex("back-squat", "Sentadilla con barra", .upperLegs, .barbell, "Cuádriceps", ["Glúteos", "Core"], [
            "Barra sobre los trapecios, pies a la anchura de los hombros.",
            "Respira, aprieta el abdomen y baja sentándote entre los talones.",
            "Rodillas en la dirección de los pies, baja hasta romper el paralelo.",
            "Sube empujando el suelo manteniendo el pecho alto.",
        ]),
        ex("front-squat", "Sentadilla frontal", .upperLegs, .barbell, "Cuádriceps", ["Core"]),
        ex("goblet-squat", "Sentadilla goblet", .upperLegs, .dumbbell, "Cuádriceps", ["Glúteos"]),
        ex("romanian-deadlift", "Peso muerto rumano", .upperLegs, .barbell, "Isquiotibiales", ["Glúteos", "Espalda baja"]),
        ex("db-rdl", "Peso muerto rumano con mancuernas", .upperLegs, .dumbbell, "Isquiotibiales", ["Glúteos"]),
        ex("leg-press", "Prensa de piernas", .upperLegs, .machine, "Cuádriceps", ["Glúteos"]),
        ex("leg-curl", "Curl femoral", .upperLegs, .machine, "Isquiotibiales"),
        ex("leg-extension", "Extensión de cuádriceps", .upperLegs, .machine, "Cuádriceps"),
        ex("walking-lunge", "Zancadas caminando", .upperLegs, .dumbbell, "Cuádriceps", ["Glúteos"]),
        ex("bulgarian-split-squat", "Sentadilla búlgara", .upperLegs, .dumbbell, "Cuádriceps", ["Glúteos"]),
        ex("hip-thrust", "Hip thrust", .upperLegs, .barbell, "Glúteos", ["Isquios"]),
        ex("glute-bridge", "Puente de glúteo", .upperLegs, .bodyweight, "Glúteos", ["Isquios"]),
        ex("bw-squat", "Sentadilla sin peso", .upperLegs, .bodyweight, "Cuádriceps", ["Glúteos"]),
        ex("kb-swing", "Swing con kettlebell", .upperLegs, .kettlebell, "Glúteos", ["Isquios", "Core"]),
        ex("band-squat", "Sentadilla con banda", .upperLegs, .band, "Cuádriceps", ["Glúteos"]),
        ex("standing-calf-raise", "Elevación de gemelos de pie", .lowerLegs, .machine, "Gemelos"),
        ex("bw-calf-raise", "Elevación de gemelos sin peso", .lowerLegs, .bodyweight, "Gemelos"),

        // Core
        ex("plank", "Plancha", .waist, .bodyweight, "Abdomen", ["Hombros"], [
            "Antebrazos bajo los hombros, cuerpo recto.",
            "Aprieta glúteos y abdomen, no dejes caer la cadera.",
            "Respira de forma controlada durante todo el tiempo.",
        ], mode: .time),
        ex("side-plank", "Plancha lateral", .waist, .bodyweight, "Oblicuos", mode: .time),
        ex("hanging-leg-raise", "Elevación de piernas colgado", .waist, .bodyweight, "Abdomen", ["Flexores de cadera"]),
        ex("crunch", "Crunch abdominal", .waist, .bodyweight, "Abdomen"),
        ex("russian-twist", "Giros rusos", .waist, .bodyweight, "Oblicuos"),
        ex("cable-crunch", "Crunch en polea", .waist, .cable, "Abdomen"),
        ex("dead-bug", "Dead bug", .waist, .bodyweight, "Abdomen", ["Core profundo"]),
        ex("ab-wheel", "Rueda abdominal", .waist, .bodyweight, "Abdomen", ["Dorsal"]),

        // Cardio / cuerpo completo
        ex("run", "Correr", .cardio, .bodyweight, "Sistema cardiovascular", mode: .time),
        ex("bike", "Bicicleta", .cardio, .cardioMachine, "Sistema cardiovascular", mode: .time),
        ex("rower", "Remo ergómetro", .cardio, .cardioMachine, "Sistema cardiovascular", ["Espalda", "Piernas"], mode: .time),
        ex("jump-rope", "Comba", .cardio, .bodyweight, "Sistema cardiovascular", ["Gemelos"], mode: .time),
        ex("burpee", "Burpees", .fullBody, .bodyweight, "Cuerpo completo"),
        ex("mountain-climber", "Escaladores", .fullBody, .bodyweight, "Core", ["Hombros"], mode: .time),
        ex("thruster", "Thruster", .fullBody, .dumbbell, "Cuádriceps", ["Hombros"]),
        ex("kb-clean-press", "Cargada y press con kettlebell", .fullBody, .kettlebell, "Cuerpo completo"),
    ]

    static let byID: [String: Exercise] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

/// Planes de inicio, con la misma idea que los "starter plans" de openGym:
/// cada plan son varias rutinas y los días de la semana en que tocan.
struct StarterPlan: Identifiable {
    let id: String
    let name: String
    let summary: String
    let level: String
    let minutes: Int
    let templates: [WorkoutTemplate]
}

enum StarterPlans {
    private static func p(_ id: String, _ sets: Int, _ reps: Int, rest: Int = 90) -> PlannedExercise {
        PlannedExercise(exerciseID: id, sets: sets, reps: reps, seconds: reps, restSeconds: rest)
    }

    static var all: [StarterPlan] {
        [
            StarterPlan(
                id: "5x5", name: "Fuerza 5×5",
                summary: "Cinco series de cinco en los básicos, tres días por semana. Pocos ejercicios, cargas altas y un poco más cada sesión.",
                level: "Principiante", minutes: 50,
                templates: [
                    WorkoutTemplate(name: "Día A", emoji: "🏋️", exercises: [
                        p("back-squat", 5, 5, rest: 180), p("bench-press", 5, 5, rest: 180), p("barbell-row", 5, 5, rest: 180),
                    ], weekdays: [2, 6]),
                    WorkoutTemplate(name: "Día B", emoji: "🔩", exercises: [
                        p("back-squat", 5, 5, rest: 180), p("overhead-press", 5, 5, rest: 180), p("deadlift", 1, 5, rest: 180),
                    ], weekdays: [4]),
                ]
            ),
            StarterPlan(
                id: "ppl", name: "Push · Pull · Legs",
                summary: "Empuje, tirón y pierna. Seis días si vas a por todas, tres si prefieres ir con calma.",
                level: "Intermedio", minutes: 60,
                templates: [
                    WorkoutTemplate(name: "Empuje", emoji: "🫸", exercises: [
                        p("bench-press", 4, 8), p("overhead-press", 3, 8), p("incline-db-press", 3, 10),
                        p("lateral-raise", 3, 15, rest: 60), p("triceps-pushdown", 3, 12, rest: 60),
                    ], weekdays: [2, 5]),
                    WorkoutTemplate(name: "Tirón", emoji: "🫷", exercises: [
                        p("deadlift", 3, 5, rest: 150), p("pull-up", 4, 8), p("seated-cable-row", 3, 10),
                        p("face-pull", 3, 15, rest: 60), p("db-curl", 3, 12, rest: 60),
                    ], weekdays: [3, 6]),
                    WorkoutTemplate(name: "Pierna", emoji: "🦵", exercises: [
                        p("back-squat", 4, 8, rest: 150), p("romanian-deadlift", 3, 10), p("leg-press", 3, 12),
                        p("leg-curl", 3, 12, rest: 60), p("standing-calf-raise", 4, 15, rest: 60),
                    ], weekdays: [4, 7]),
                ]
            ),
            StarterPlan(
                id: "upper-lower", name: "Torso / Pierna",
                summary: "Cuatro días alternando tren superior e inferior. Equilibrio entre fuerza y volumen.",
                level: "Intermedio", minutes: 55,
                templates: [
                    WorkoutTemplate(name: "Torso", emoji: "💪", exercises: [
                        p("bench-press", 4, 6), p("barbell-row", 4, 8), p("db-shoulder-press", 3, 10),
                        p("lat-pulldown", 3, 10), p("hammer-curl", 3, 12, rest: 60),
                    ], weekdays: [2, 5]),
                    WorkoutTemplate(name: "Pierna", emoji: "🦵", exercises: [
                        p("back-squat", 4, 6, rest: 150), p("romanian-deadlift", 3, 8), p("bulgarian-split-squat", 3, 10),
                        p("leg-curl", 3, 12, rest: 60), p("plank", 3, 45, rest: 45),
                    ], weekdays: [3, 6]),
                ]
            ),
            StarterPlan(
                id: "full-body", name: "Cuerpo completo",
                summary: "Tres sesiones de cuerpo completo con mancuernas y máquinas. Ideal para empezar.",
                level: "Principiante", minutes: 45,
                templates: [
                    WorkoutTemplate(name: "Full body", emoji: "⚡️", exercises: [
                        p("goblet-squat", 3, 10), p("db-bench-press", 3, 10), p("db-row", 3, 10),
                        p("db-rdl", 3, 10), p("plank", 3, 40, rest: 45),
                    ], weekdays: [2, 4, 6]),
                ]
            ),
            StarterPlan(
                id: "home-bw", name: "En casa sin material",
                summary: "Solo con tu peso corporal. Vale para el salón, un hotel o el parque.",
                level: "Todos", minutes: 30,
                templates: [
                    WorkoutTemplate(name: "Casa", emoji: "🏠", exercises: [
                        p("bw-squat", 4, 20, rest: 60), p("push-up", 4, 12, rest: 60), p("inverted-row", 3, 10, rest: 60),
                        p("glute-bridge", 3, 15, rest: 45), p("pike-push-up", 3, 8, rest: 60),
                        p("plank", 3, 45, rest: 45), p("mountain-climber", 3, 30, rest: 45),
                    ], weekdays: [2, 4, 6]),
                ]
            ),
        ]
    }
}

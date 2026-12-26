import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = SettingsManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                appearanceSection
                voiceSection
                behaviourSection
                aboutSection
            }
            .softTopEdge()
            .foregroundStyle(.white)
            .navigationTitle("Configuración")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color(hex: "000000"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .tint(SettingsManager.shared.accentColor)
        .preferredColorScheme(.dark)
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        Section {
            Toggle("Texto junto al orbe", isOn: $settings.orbCaptionsEnabled)

            VStack(alignment: .leading, spacing: 10) {
                Text("Color principal")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                    ForEach(SettingsManager.accentPresets, id: \.hex) { preset in
                        Button {
                            settings.accentHex = preset.hex
                        } label: {
                            Circle()
                                .fill(Color(hex: preset.hex))
                                .frame(width: 30, height: 30)
                                .overlay {
                                    if settings.accentHex == preset.hex {
                                        Circle().stroke(.white, lineWidth: 2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(preset.name)
                    }
                }
            }
        } header: {
            Text("Apariencia")
        }
    }

    // MARK: Voice

    private var voiceSection: some View {
        Section {
            Toggle("Modo de voz", isOn: $settings.voiceModeEnabled)
            Toggle("Reproducir respuestas en voz", isOn: $settings.autoPlayResponses)
            Toggle("Silenciar", isOn: $settings.isMuted)
            VStack(alignment: .leading) {
                Text("Velocidad de la voz")
                Slider(value: $settings.speechSpeed, in: 0.7...1.4, step: 0.05) {
                    Text("Velocidad")
                } minimumValueLabel: {
                    Text("Lenta")
                } maximumValueLabel: {
                    Text("Rápida")
                }
                Text(String(format: "%.2f×", settings.speechSpeed))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Voz")
        }
    }

    // MARK: Behaviour

    private var behaviourSection: some View {
        Section {
            Toggle("Continuar en segundo plano", isOn: $settings.backgroundAudioEnabled)
            Toggle("Modo rápido (sin búsqueda web)", isOn: $settings.fastMode)
            Toggle("Modelo ligero (respuesta más rápida)", isOn: $settings.lightweightModelMode)
            Toggle("Modo Super (Claude Opus)", isOn: $settings.superModeEnabled)
        } header: {
            Text("Comportamiento")
        } footer: {
            Text("El modo rápido omite la búsqueda web. El modelo ligero usa Claude Haiku. El modo Super usa Claude Opus en un espacio aislado del VPS; el modelo ligero y Super son excluyentes.")
        }
    }

    // MARK: About

    private var aboutSection: some View {
        Section {
            LabeledContent("Modelo", value: "Claude Sonnet")
            LabeledContent("Fast", value: "Claude Haiku")
            LabeledContent("Llamadas", value: "Claude Haiku")
            LabeledContent("Dictado", value: "Apple, en el iPhone")
            LabeledContent("Memoria", value: "Engram")
        } header: {
            Text("Motor")
        } footer: {
            Text("Todos los modos usan Claude Code en tu VPS: Normal con Sonnet, Fast con Haiku y Super con Opus. Las llamadas siempre usan Haiku.")
        }
    }
}

extension View {
    /// Faded top scroll edge. iOS 27 draws a hard divider under the top bar
    /// without this, which is why the chat, the sidebar and this sheet all opt in.
    @ViewBuilder
    func softTopEdge() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }
}

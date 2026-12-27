import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = SettingsManager.shared
    @ObservedObject private var catalog = ModelCatalog.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                modelSection
                appearanceSection
                voiceSection
                behaviourSection
                securitySection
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

    // MARK: Model

    private var modelSection: some View {
        Section {
            ForEach(catalog.engines) { engine in
                DisclosureGroup {
                    ForEach(engine.models) { model in
                        Button { settings.defaultModelID = model.id } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.name)
                                    Text(model.detail).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if settings.defaultModelID == model.id {
                                    Image(systemName: "checkmark").foregroundStyle(settings.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(settings.defaultModelID == model.id ? .isSelected : [])
                    }
                    .disabled(!engine.ready)
                } label: {
                    LabeledContent(engine.name) {
                        Text(engine.ready ? (engine.models.first { $0.id == settings.defaultModelID }?.name ?? "") : "Sin conectar")
                    }
                }
            }
        } header: {
            Text("IA para chats nuevos")
        } footer: {
            Text("Cada chat usa una sola IA y puede cambiar entre sus modelos desde el nombre de arriba. Las llamadas usan el modelo rápido de esa misma IA.")
        }
        .task { await catalog.refresh() }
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
        } header: {
            Text("Comportamiento")
        } footer: {
            Text("El modo rápido omite la búsqueda web.")
        }
    }

    // MARK: Security

    private var securitySection: some View {
        Section {
            StrictModeToggle()
        } header: {
            Text("Seguridad")
        } footer: {
            Text("Makima siempre pide permiso para lo peligroso que reconoce, como borrar o reiniciar. En modo estricto lo pide para todo cambio en tu servidor o en GitHub; solo mirar queda libre. También aplica a las tareas programadas.")
        }
    }

    // MARK: About

    private var aboutSection: some View {
        Section {
            LabeledContent("Llamadas", value: catalog.model(catalog.fastModel(for: settings.defaultModelID)).name)
            LabeledContent("Dictado", value: "Apple, en el iPhone")
            LabeledContent("Memoria", value: "Engram")
        } header: {
            Text("Motor")
        } footer: {
            Text("Claude Code, Codex y OpenCode corren en tu VPS. Al eliminar un chat también se borra su sesión del servidor.")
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

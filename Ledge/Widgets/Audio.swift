import AudioToolbox
import CoreAudio
import SwiftUI

extension DefinitionWidget {
    static let son = DefinitionWidget(
        id: "son", nom: tr("Son"), categorie: .systeme, symbole: "speaker.wave.2", couleur: .pink,
        resume: tr("Volume de la sortie audio."), exemple: Formats.pourcent(0.50), creer: MoteurSon.init)
    static let sortieAudio = DefinitionWidget(
        id: "sortie-audio", nom: tr("Sortie audio"), categorie: .systeme, symbole: "hifispeaker", couleur: .pink,
        resume: tr("Choisit où le son est joué."), exemple: tr("Haut-parleurs"), creer: MoteurSortieAudio.init)
}

/// Accès public à CoreAudio.
nonisolated enum Audio {
    struct Sortie: Identifiable, Equatable { let id: AudioObjectID, nom: String }
    static let systeme = AudioObjectID(kAudioObjectSystemObject)

    static func adresse(_ s: AudioObjectPropertySelector, _ p: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: p, mElement: kAudioObjectPropertyElementMain)
    }
    static let volume = adresse(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    static let muet = adresse(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
    static let parDefaut = adresse(kAudioHardwarePropertyDefaultOutputDevice)
    static let appareils = adresse(kAudioHardwarePropertyDevices)

    static func lire<T: BitwiseCopyable>(_ o: AudioObjectID, _ a: AudioObjectPropertyAddress, _ v: T) -> T? {
        var a = a, v = v, n = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : nil
    }
    @discardableResult static func ecrire<T: BitwiseCopyable>(_ o: AudioObjectID, _ a: AudioObjectPropertyAddress, _ v: T) -> Bool {
        var a = a, v = v
        return AudioObjectSetPropertyData(o, &a, 0, nil, UInt32(MemoryLayout<T>.size), &v) == noErr
    }
    static var sortie: AudioObjectID { lire(systeme, parDefaut, AudioObjectID(0)) ?? 0 }
    static func nom(_ o: AudioObjectID) -> String {
        var a = adresse(kAudioObjectPropertyName), n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size), v: Unmanaged<CFString>?
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? (v?.takeRetainedValue() as String?) ?? tr("Sortie") : tr("Sortie")
    }
    static func sorties() -> [Sortie] {
        var a = appareils, n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(systeme, &a, 0, nil, &n) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(systeme, &a, 0, nil, &n, &ids) == noErr else { return [] }
        return ids.filter { id in
            var f = adresse(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput), t: UInt32 = 0
            return AudioObjectGetPropertyDataSize(id, &f, 0, nil, &t) == noErr && t > 0
        }.map { Sortie(id: $0, nom: nom($0)) }
    }
}

/// Suit les changements annoncés par CoreAudio, sans relevé périodique.
@Observable class MoteurAudio: Moteur {
    @ObservationIgnored private var ecoutes: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    final func suivre(_ o: AudioObjectID, _ a: AudioObjectPropertyAddress, _ f: @escaping @MainActor () -> Void) {
        var a = a
        let b: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { f() } }
        if AudioObjectAddPropertyListenerBlock(o, &a, .main, b) == noErr { ecoutes.append((o, a, b)) }
    }
    final func nePlusSuivre() {
        for (o, a, b) in ecoutes { var a = a; AudioObjectRemovePropertyListenerBlock(o, &a, .main, b) }
        ecoutes = []
    }
    override func arreter() { nePlusSuivre() }
}

@Observable final class MoteurSon: MoteurAudio {
    private(set) var volume = 0.0
    private(set) var muet = false
    @ObservationIgnored private var appareil: AudioObjectID = 0

    override func demarrer() { brancher() }
    override func activer() { brancher() }
    private func brancher() {
        nePlusSuivre()
        appareil = Audio.sortie
        suivre(Audio.systeme, Audio.parDefaut) { [weak self] in self?.brancher() }
        suivre(appareil, Audio.volume) { [weak self] in self?.lire() }
        suivre(appareil, Audio.muet) { [weak self] in self?.lire() }
        lire()
    }
    private func lire() {
        guard let v = Audio.lire(appareil, Audio.volume, Float32(0)) else { etat = .vide(tr("Fixe")); return }
        volume = Double(v); muet = Audio.lire(appareil, Audio.muet, UInt32(0)) == 1; etat = .pret
    }
    override var description: String { muet ? tr("Son coupé") : tr("Volume : \(Formats.pourcent(volume))") }
    override var gabarit: Gabarit? { Gabarit(valeurs: [Formats.pourcent(1), tr("Coupé")], legendes: [tr("Son")]) }
    override func compact() -> AnyView {
        AnyView(Compact(symbole: muet || volume == 0 ? "speaker.slash" : volume < 0.5 ? "speaker.wave.1" : fiche.symbole, valeur: muet ? tr("Coupé") : Formats.pourcent(volume), legende: tr("Son"), jauge: muet ? 0 : Double(volume)))
    }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            Text(Audio.nom(appareil)).foregroundStyle(.secondary)
            if case .vide = etat { Text("Le volume de cette sortie se règle sur l’appareil.").foregroundStyle(.secondary) } else {
                HStack {
                    Button { Audio.ecrire(self.appareil, Audio.muet, UInt32(self.muet ? 0 : 1)) } label: { Image(systemName: self.muet ? "speaker.slash.fill" : "speaker.fill") }
                        .buttonStyle(.borderless).accessibilityLabel(muet ? "Rétablir le son" : "Couper le son")
                    Slider(value: Binding(get: { self.volume }, set: { self.volume = $0; Audio.ecrire(self.appareil, Audio.volume, Float32($0)) }), in: 0...1).accessibilityLabel("Volume")
                    Text(Formats.pourcent(volume)).monospacedDigit().frame(width: 48, alignment: .trailing)
                }
            }
        })
    }
}

@Observable final class MoteurSortieAudio: MoteurAudio {
    private(set) var sorties: [Audio.Sortie] = []
    private(set) var actuelle: AudioObjectID = 0
    override func demarrer() {
        lire()
        for a in [Audio.parDefaut, Audio.appareils] { suivre(Audio.systeme, a) { [weak self] in self?.lire() } }
    }
    private func lire() { sorties = Audio.sorties(); actuelle = Audio.sortie; etat = sorties.isEmpty ? .vide(tr("Aucune")) : .pret }
    private var nom: String { sorties.first { $0.id == actuelle }?.nom ?? tr("Aucune") }
    override var description: String { tr("Sortie audio : \(nom)") }
    override func compact() -> AnyView { AnyView(Compact(symbole: fiche.symbole, valeur: nom, legende: tr("Sortie audio"))) }
    override func panneau() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 6) {
            ForEach(sorties) { s in
                Button { Audio.ecrire(Audio.systeme, Audio.parDefaut, s.id) } label: {
                    HStack { Image(systemName: s.id == self.actuelle ? "checkmark.circle.fill" : "circle").foregroundStyle(.secondary); Text(s.nom); Spacer() }
                        .padding(.vertical, 3).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(s.id == self.actuelle ? .isSelected : [])
            }
        })
    }
}

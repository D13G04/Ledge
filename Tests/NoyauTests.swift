import CoreGraphics
import Foundation
import Testing

private func dossierTemporaire() -> URL {
    let u = URL.temporaryDirectory.appending(path: "ledge-tests-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}

@Suite struct ConfigurationTests {
    @Test func barreDeDepart() {
        let c = Configuration()
        #expect(c.actif.apps.map(\.id) == ["com.apple.finder", "com.apple.Safari"])
        #expect(c.actif.widgets.map(\.type) == ["processeur", "memoire", "batterie", "evenement", "meteo"])
        #expect(c.visibilite == .toujoursVisible)
    }
    @Test func allerRetour() throws {
        let s = Stockage(dossier: dossierTemporaire())
        var c = Configuration()
        c.ajouter(Profil(nom: "Cours", apps: [.safari], widgets: [InstanceWidget(type: "meteo", options: ["ville": .texte("Lausanne"), "lat": .nombre(46.5), "x": .bool(true)])]))
        c.visibilite = .eviteFenetres
        try s.ecrire(c, "reglages")
        guard case .lu(let l) = s.lire(Configuration.self, "reglages") else { Issue.record("non lu"); return }
        #expect(l == c)
    }
    @Test func fichierAbimeMisDeCote() throws {
        let s = Stockage(dossier: dossierTemporaire())
        try Data("{ pas du json".utf8).write(to: s.url("reglages"))
        guard case .abime(let copie?) = s.lire(Configuration.self, "reglages") else { Issue.record("attendu : abîmé"); return }
        #expect(try String(contentsOf: copie, encoding: .utf8) == "{ pas du json")
        #expect(!FileManager.default.fileExists(atPath: s.url("reglages").path))
    }
    @Test func elementAbimeIgnore() throws {
        let j = """
        {"version": 9, "inconnu": 1, "visibilite": "bizarre", "profils": [{"nom": "A", "apps": [{"id": 3}, {"id":"x","nom":"X","chemin":"/x"}],
         "widgets": [{"type":"meteo"}, 12], "apparence": {"taille": 9000, "verre": "inconnu"}}]}
        """
        let c = try JSONDecoder().decode(Configuration.self, from: Data(j.utf8))
        #expect(c.actif.apps.map(\.id) == ["x"])
        #expect(c.actif.widgets.map(\.type) == ["meteo"])
        #expect(c.actif.apparence.taille == 64)
        #expect(c.actif.apparence.verre == .liquide)
        #expect(c.visibilite == .toujoursVisible)
    }
    @Test func profils() {
        var c = Configuration()
        let premier = c.profilActif
        c.supprimerProfil(premier)
        #expect(c.profils.count == 1)
        c.ajouter(c.actif.copie(nom: "Code"))
        #expect(c.actif.nom == "Code")
        #expect(Set(c.profils.flatMap { $0.widgets.map(\.id) }).count == 10)
        c.actif.apps = []
        c.activer(premier)
        #expect(c.actif.apps.count == 2)
        c.renommer(premier, en: "  ")
        #expect(c.actif.nom == "Perso")
        c.supprimerProfil(premier)
        #expect(c.actif.nom == "Code")
    }
}

final class FauxDock: PreferencesDock {
    var valeurs: [String: Any]
    var relances = 0
    var relanceMarche = true
    init(_ v: [String: Any]) { valeurs = v }
    func lire(_ cle: String) -> Any? { valeurs[cle] }
    func ecrire(_ cle: String, _ valeur: Any?) { valeurs[cle] = valeur }
    func appliquer() -> Bool { relances += 1; return relanceMarche }
    func egal(_ v: [String: Any]) -> Bool { NSDictionary(dictionary: valeurs).isEqual(to: v) }
}

@Suite struct DockTests {
    @Test func masquePuisRestaureAvecAbsences() throws {
        let origine: [String: Any] = ["autohide": true, "autohide-time-modifier": 0.5]
        let f = FauxDock(origine), g = GardienDock(dossier: dossierTemporaire(), preferences: f)
        try g.masquer()
        #expect(g.estMasque)
        #expect(f.valeurs["autohide-delay"] as? Double == GardienDock.delaiLedge)
        try g.masquer()
        try g.restaurer()
        #expect(f.egal(origine))
        #expect(f.valeurs["autohide-delay"] == nil)
        #expect(!g.estMasque)
        #expect(FileManager.default.fileExists(atPath: g.premiere.path))
    }
    @Test func sauvegardeJamaisEcrasee() throws {
        let f = FauxDock([:]), g = GardienDock(dossier: dossierTemporaire(), preferences: f)
        try g.masquer()
        let avant = try Data(contentsOf: g.sauvegarde)
        f.valeurs["autohide-time-modifier"] = 3.0
        try g.masquer()
        #expect(try Data(contentsOf: g.sauvegarde) == avant)
        try g.restaurer()
        #expect(f.egal([:]))
    }
    @Test func sauvegardePerdueReprendLaPremiere() throws {
        let origine: [String: Any] = ["autohide": false]
        let f = FauxDock(origine), g = GardienDock(dossier: dossierTemporaire(), preferences: f)
        try g.masquer()
        try FileManager.default.removeItem(at: g.sauvegarde)
        try g.masquer()
        try g.restaurer()
        #expect(f.egal(origine))
    }
    /// Sauvegardes faites avant que Ledge ne réduise le Dock : la taille ne doit jamais se perdre.
    @Test func anciennesSauvegardes() throws {
        let origine: [String: Any] = ["autohide": true, "tilesize": 55]
        let f = FauxDock(origine), g = GardienDock(dossier: dossierTemporaire(), preferences: f)
        let ancienne = try PropertyListSerialization.data(fromPropertyList: ["autohide": true], format: .xml, options: 0)
        try ancienne.write(to: g.premiere)
        // Masquage en cours d'une ancienne version : la taille n'est pas touchée
        try ancienne.write(to: g.sauvegarde)
        try g.masquer()
        #expect(f.valeurs["tilesize"] as? Int == 55)
        try g.restaurer()
        #expect(f.egal(origine))
        // Cycle suivant, avec perte de la sauvegarde en cours
        try g.masquer()
        #expect(f.valeurs["tilesize"] as? Int == GardienDock.tailleLedge)
        try FileManager.default.removeItem(at: g.sauvegarde)
        try g.masquer()
        try g.restaurer()
        #expect(f.egal(origine))
        #expect(try Data(contentsOf: g.premiere) == ancienne)
    }
    @Test func refuseSansAucuneSauvegarde() {
        let f = FauxDock(["autohide-delay": GardienDock.delaiLedge])
        let g = GardienDock(dossier: dossierTemporaire(), preferences: f)
        #expect(throws: GardienDock.Erreur.dejaMasqueSansSauvegarde) { try g.masquer() }
    }
    @Test func relanceRateeGardeLaSauvegarde() throws {
        let f = FauxDock(["autohide": false]), g = GardienDock(dossier: dossierTemporaire(), preferences: f)
        try g.masquer()
        f.relanceMarche = false
        #expect(throws: GardienDock.Erreur.relanceImpossible) { try g.restaurer() }
        #expect(g.estMasque)
    }
}

@Suite struct CalculsTests {
    @Test func processeur() {
        let c = ChargeProcesseur(avant: TicsProcesseur(utilisateur: 100, systeme: 50, inactif: 1000),
                                 apres: TicsProcesseur(utilisateur: 120, systeme: 60, inactif: 1070))
        #expect(abs(c.total - 0.3) < 1e-9)
        #expect(ChargeProcesseur(avant: .init(), apres: .init()).total == 0)
        let boucle = ChargeProcesseur(avant: .init(utilisateur: (1 << 32) - 10), apres: .init(utilisateur: 10, inactif: 20))
        #expect(abs(boucle.utilisateur - 0.5) < 1e-9)
    }
    @Test func debit() {
        #expect(Calculs.debit(avant: 1000, apres: 5000, secondes: 2) == 2000)
        #expect(Calculs.debit(avant: 5000, apres: 1000, secondes: 2) == 0)
        #expect(Calculs.debit(avant: 0, apres: 1000, secondes: 0) == 0)
    }
    @Test func deplacement() {
        let c: [CGFloat] = [10, 30, 50, 70]
        #expect(Calculs.indexDepose(centres: c, depart: 0, position: 12) == 0)
        #expect(Calculs.indexDepose(centres: c, depart: 0, position: 55) == 2)
        #expect(Calculs.indexDepose(centres: c, depart: 3, position: 5) == 0)
        #expect(Calculs.indexDepose(centres: [], depart: 2, position: 5) == 2)
    }
    @Test func toutQuitter() {
        let ouvertes = ["com.apple.finder", "moi", "a", "b", "c"]
        #expect(Calculs.ciblesToutQuitter(ouvertes: ouvertes, epinglees: ["a"], ledge: "moi") == ["b", "c"])
        #expect(Calculs.ciblesToutQuitter(ouvertes: ouvertes, epinglees: [], ledge: "moi", autorisees: ["c", "moi", "com.apple.finder"]) == ["c"])
        #expect(Calculs.ciblesToutQuitter(ouvertes: ouvertes, epinglees: [], ledge: "moi", autorisees: []).isEmpty)
    }
    @Test func placement() {
        let e = CGRect(x: 0, y: 0, width: 1000, height: 600)
        #expect(Calculs.cadreBarre(ecran: e, zoneUtile: e, taille: CGSize(width: 400, height: 50), marge: 8) == CGRect(x: 300, y: 8, width: 400, height: 50))
        #expect(Calculs.cadreAuDessus(ancre: CGRect(x: 0, y: 8, width: 20, height: 50), taille: CGSize(width: 300, height: 200), ecran: e, ecart: 10).minX == 8)
        #expect(Calculs.cadreAuDessus(ancre: CGRect(x: 980, y: 8, width: 20, height: 50), taille: CGSize(width: 300, height: 200), ecran: e, ecart: 10).maxX == 992)
        #expect(Calculs.versAppKit(CGRect(x: 0, y: 0, width: 10, height: 100), hauteurEcranPrincipal: 600).minY == 500)
        #expect(Calculs.echelle(largeurNaturelle: 900, disponible: 1000) == 1)
        #expect(Calculs.echelle(largeurNaturelle: 2000, disponible: 1500) == 0.75)
    }
    @Test func formats() {
        #expect(Formats.pourcent(0.123) == "12 %")
        #expect(Formats.memoire(48 * 1024 * 1024 * 1024) == "48 Go")
        #expect(Formats.debit(500) == "0 Ko/s")
        #expect(Formats.debit(2_340_000) == "2,3 Mo/s")
        #expect(Formats.chrono(65) == "1:05")
        #expect(Formats.chrono(3723) == "1:02:03")
        #expect(Formats.duree(7500) == "2 h 05")
        #expect(Formats.duree(100_000) == "1 j 3 h")
    }
    @Test func formatsAnglais() {
        #expect(Formats.pourcent(0.123, .anglais) == "12%")
        #expect(Formats.memoire(48 * 1024 * 1024 * 1024, .anglais) == "48 GB")
        #expect(Formats.nombre(1234.5, .anglais) == "1,234.5")
        #expect(Formats.debit(500, .anglais) == "0 KB/s")
        #expect(Formats.debit(2_340_000, .anglais) == "2.3 MB/s")
        #expect(Formats.duree(7500, .anglais) == "2h 05m")
        #expect(Formats.duree(100_000, .anglais) == "1d 3h")
        #expect(Formats.duree(720, .anglais) == "12 min")
        #expect(FamilleUnites.lire("1,234.5", .anglais) == 1234.5)
        #expect(FamilleUnites.lire("1,234", .anglais) == 1234)
        #expect(FamilleUnites.lire("0,5", .anglais) == 0.5)
        #expect(FamilleUnites.lire("1,234", .francais) == 1.234)
        #expect(Langue.courante == .francais)
    }
}

@Suite struct MeteoTests {
    @Test func heures() {
        let h = (0..<48).map { Double($0) * 3600 }
        let p = Previsions(utc_offset_seconds: 3600,
                           current: .init(temperature_2m: 1, apparent_temperature: 0, weather_code: 0, is_day: 1, wind_speed_10m: 3, relative_humidity_2m: 50),
                           hourly: .init(time: h, temperature_2m: h, weather_code: h.map { _ in 0 }, precipitation_probability: h.map { _ in nil }),
                           daily: .init(time: [], weather_code: [], temperature_2m_max: [], temperature_2m_min: []))
        #expect(p.prochainesHeures(3, Date(timeIntervalSince1970: 2.5 * 3600)) == [2, 3, 4])
        #expect(p.prochainesHeures(3, Date(timeIntervalSince1970: 47.5 * 3600)) == [47])
    }
    @Test func codes() {
        #expect(CodeMeteo.texte(63) == "Pluie")
        #expect(CodeMeteo.symbole(0, jour: false) == "moon.stars")
        #expect(Previsions.url(.lausanne).absoluteString.contains("latitude=46.516&longitude=6.63282"))
    }
}

@Suite struct ConversionTests {
    private func f(_ n: String) -> FamilleUnites { FamilleUnites.toutes.first { $0.id == n }! }
    @Test func valeurs() {
        #expect(abs(f("Température").convertir(100, de: "°C", vers: "°F")! - 212) < 0.001)
        #expect(abs(f("Longueur").convertir(1, de: "mi", vers: "km")! - 1.609344) < 0.0001)
        #expect(abs(f("Données").convertir(1, de: "Go", vers: "Mo")! - 1000) < 0.001)
        #expect(f("Masse").convertir(1, de: "kg", vers: "km") == nil)
    }
    @Test func saisie() {
        #expect(FamilleUnites.lire("1 234,5") == 1234.5)
        #expect(FamilleUnites.lire("abc") == nil)
        #expect(FamilleUnites.ecrire(0.5) == "0,5")
    }
    @Test func identifiantsUniques() {
        for f in FamilleUnites.toutes { #expect(Set(f.unites.map(\.id)).count == f.unites.count) }
    }
}

@Suite struct PilesEtConcentrationTests {
    private func profil() -> Profil { Profil(nom: "P", widgets: ["a", "b", "c", "d"].map { InstanceWidget(type: $0) }) }
    private func types(_ p: Profil) -> [[String]] { p.cases.map { $0.membres.map(\.type) } }

    @Test func empilerSortirSeparer() {
        var p = profil(); let l = p.cases.map(\.id)
        p.empiler(l[2], sur: l[0])
        #expect(types(p) == [["a", "c"], ["b"], ["d"]])
        #expect(p.cases[0].affiche.type == "a")
        p.empiler(l[3], sur: p.cases[0].id)
        #expect(types(p) == [["a", "c", "d"], ["b"]])
        p.sortirDePile(p.cases[0].membres[0].id)
        #expect(types(p) == [["c", "d"], ["a"], ["b"]])
        p.separer(p.cases[0].id)
        #expect(types(p) == [["c"], ["d"], ["a"], ["b"]])
        #expect(p.widgets.allSatisfy { $0.pile == nil && $0.devant == nil })
    }
    @Test func avancerTourne() {
        var p = profil(); let l = p.cases.map(\.id)
        p.empiler(l[1], sur: l[0]); let id = p.cases[0].id
        p.avancer(id, de: 1); #expect(p.cases[0].affiche.type == "b")
        p.avancer(id, de: 1); #expect(p.cases[0].affiche.type == "a")
        p.avancer(id, de: -1); #expect(p.cases[0].affiche.type == "b")
        p.deplacerCase(0, 2); #expect(types(p) == [["c"], ["d"], ["a", "b"]])
    }
    @Test func pileReduiteAUnSeulWidget() {
        var p = profil(); let l = p.cases.map(\.id)
        p.empiler(l[1], sur: l[0]); p.widgets.remove(at: 0); p.rangerPiles()
        #expect(types(p) == [["b"], ["c"], ["d"]] && p.widgets[0].pile == nil)
    }
    @Test func pileEnregistree() throws {
        var p = profil(); let l = p.cases.map(\.id)
        p.empiler(l[1], sur: l[0]); p.avancer(p.cases[0].id, de: 1)
        #expect(try JSONDecoder().decode(Profil.self, from: JSONEncoder().encode(p)) == p)
    }
    @Test func concentration() {
        var c = Configuration(); let perso = c.actif.id
        let cours = Profil(nom: "Cours"), code = Profil(nom: "Code")
        c.ajouter(cours); c.ajouter(code); c.activer(perso)
        c.suivreConcentration(cours.id); #expect(c.actif.id == cours.id)
        c.suivreConcentration(code.id); #expect(c.actif.id == code.id)
        c.suivreConcentration(nil); #expect(c.actif.id == perso)
        // Un profil choisi à la main pendant le mode reste.
        c.suivreConcentration(cours.id); c.activer(code.id); c.suivreConcentration(nil); #expect(c.actif.id == code.id)
        // Un profil supprimé entre-temps ne casse rien.
        c.suivreConcentration(UUID()); #expect(c.actif.id == code.id)
    }
    @Test func corbeilleMontreeParDefaut() throws {
        // Des réglages enregistrés avant la corbeille la montrent ; un choix enregistré est gardé.
        let ancien = try JSONDecoder().decode(Configuration.self, from: Data(#"{"version":1}"#.utf8))
        #expect(ancien.corbeille)
        var c = Configuration(); c.corbeille = false
        #expect(try !JSONDecoder().decode(Configuration.self, from: JSONEncoder().encode(c)).corbeille)
    }
    @Test func pastilles() {
        #expect(Calculs.pastilleReunie([]) == nil)
        #expect(Calculs.pastilleReunie(["3", "12"]) == "15")
        #expect(Calculs.pastilleReunie(["3", "!"]) == "•")
        #expect(Calculs.pastilleCourte("1500") == "999+")
    }
}

@Suite struct SuiviDouxTests {
    private let pas = 1.0 / 120

    @Test func suitExactementUnMouvementNormal() {
        var s = SuiviDoux(0)
        for i in 1...60 {
            let t = Double(i) * pas, x = 26 * t, p = 1 - (1 + x) * exp(-x)
            #expect(abs(s.suivre(p, t) - p) < 1e-9)
        }
    }
    @Test func unSautDevientProgressif() {
        for (depart, arrivee) in [(0.0, 1.0), (1.0, 0.0)] {
            var s = SuiviDoux(0)
            for i in 1...60 { _ = s.suivre(depart, Double(i) * pas) }
            var avant = s.suivre(depart, 60.5 * pas), plusGrand = 0.0
            for i in 61...100 {
                let v = s.suivre(arrivee, Double(i) * pas)
                plusGrand = max(plusGrand, abs(v - avant)); avant = v
            }
            #expect(plusGrand < 0.08)
            #expect(abs(avant - arrivee) < 1e-9 && s.pose)
        }
    }
    @Test func imageEnRetard() {
        var s = SuiviDoux(0), avant = 0.0
        // Rien pendant 100 ms, puis la suite normale du mouvement.
        for i in 12...80 {
            let t = Double(i) * pas, x = 26 * t, v = s.suivre(1 - (1 + x) * exp(-x), t)
            #expect(abs(v - avant) < 0.12); avant = v
        }
        #expect(avant > 0.99)
    }
    @Test func sautPendantUnRattrapage() {
        var s = SuiviDoux(0), avant = s.suivre(0, pas)
        for i in 2...90 {
            let v = s.suivre(i < 15 ? 1 : 0, Double(i) * pas)
            #expect(abs(v - avant) < 0.08); avant = v
        }
        #expect(avant == 0)
    }
}

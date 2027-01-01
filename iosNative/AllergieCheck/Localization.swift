// Localization.swift — Bilingual labels (FR / EN)

import Foundation

enum AppLanguage: String, Codable, CaseIterable {
    case fr, en

    static let storageKey = "allergie-check-lang"

    static var current: AppLanguage { stored(UserDefaults.standard.string(forKey: storageKey) ?? "") }

    /// An empty value follows the phone.
    static func stored(_ value: String) -> AppLanguage { AppLanguage(rawValue: value) ?? ofPhone }

    /// Versions before 0.9 were in French until another choice was made: keep it that way for them.
    static func keepOldDefault() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: storageKey) == nil else { return }
        let isUpdate = defaults.data(forKey: ProfileStore.storageKey) != nil
        defaults.set(isUpdate ? AppLanguage.fr.rawValue : "", forKey: storageKey)
    }

    /// The language of the phone, for people who did not choose one in the app.
    static var ofPhone: AppLanguage {
        Locale.preferredLanguages.first?.hasPrefix("fr") == true ? .fr : .en
    }
}

struct Labels {
    let lang: AppLanguage

    private func pick(_ fr: String, _ en: String) -> String { lang == .fr ? fr : en }

    // MARK: - Tabs

    var barcodeTab: String { pick("Code-barres", "Barcode") }
    var labelTab: String { pick("Étiquette", "Label") }
    var family: String { pick("Famille", "Family") }

    // MARK: - Common words

    var cancel: String { pick("Annuler", "Cancel") }
    var close: String { pick("Fermer", "Close") }
    var done: String { pick("Terminé", "Done") }
    var edit: String { pick("Modifier", "Edit") }
    var delete: String { pick("Supprimer", "Delete") }
    var back: String { pick("Retour", "Back") }
    var next: String { pick("Continuer", "Continue") }
    var save: String { pick("Enregistrer", "Save") }

    // MARK: - Camera

    var scanAnother: String { pick("Scanner un autre produit", "Scan another product") }
    var aimBarcode: String { pick("Visez le code-barres", "Aim at the barcode") }
    var takePhoto: String { pick("Prendre la photo", "Take photo") }
    var aimLabel: String { pick("Cadrez la liste d’ingrédients", "Frame the ingredient list") }
    var photographLabel: String { pick("Photographier l’étiquette", "Photograph the label") }
    var torch: String { pick("Lampe", "Flashlight") }
    func onOff(_ on: Bool) -> String { on ? pick("Allumée", "On") : pick("Éteinte", "Off") }
    var cameraDeniedTitle: String { pick("La caméra n’est pas autorisée", "Camera access is off") }
    var cameraDeniedText: String { pick("Autorisez-la dans Réglages pour lire un code-barres ou une étiquette.", "Allow it in Settings to read a barcode or a label.") }
    var openSettings: String { pick("Ouvrir Réglages", "Open Settings") }

    // MARK: - Who to check for

    var everyone: String { pick("Tout le monde", "Everyone") }
    var nobody: String { pick("Pour qui vérifier?", "Check for whom?") }
    func people(_ count: Int) -> String { pick("\(count) personnes", "\(count) people") }
    var checkFor: String { pick("Vérifier pour", "Check for") }
    func checkFor(_ who: String) -> String { pick("Vérifier pour : \(who)", "Check for: \(who)") }
    var checkForNote: String { pick("Les résultats et l’historique tiennent compte seulement des personnes cochées.", "Results and history only take the selected people into account.") }
    var choosePeople: String { pick("Choisir les personnes", "Choose people") }

    // MARK: - History

    var history: String { pick("Historique", "History") }
    var seeAll: String { pick("Tout voir", "See all") }
    var historyEmpty: String { pick("Aucun produit vérifié", "No products checked") }
    var historyEmptyText: String { pick("Les produits que vous scannez s’ajoutent ici.", "The products you scan appear here.") }
    var historyNote: String { pick("Les produits restent ici 3 mois, puis s’effacent. Pour en supprimer un avant, touchez Modifier ou glissez-le vers la gauche.", "Products stay here for 3 months, then they are deleted. To delete one sooner, tap Edit or swipe it left.") }
    var historySearch: String { pick("Chercher un produit", "Search for a product") }
    var historyNoMatch: String { pick("Aucun produit trouvé", "No products found") }
    var all: String { pick("Tous", "All") }
    func deleted(_ name: String) -> String { pick("\(name) : supprimé", "\(name): deleted") }

    // MARK: - Product

    var loadingProduct: String { pick("Recherche du produit…", "Looking up the product…") }
    var loadingLabel: String { pick("Lecture de l’étiquette…", "Reading the label…") }
    var unknownProduct: String { pick("Produit sans nom", "Unnamed product") }
    var ocrProductName: String { pick("Étiquette photographiée", "Photographed label") }
    var ingredients: String { pick("Ingrédients", "Ingredients") }
    var unavailable: String { pick("Non disponibles", "Not available") }
    var declaredAllergens: String { pick("Allergènes déclarés dans la fiche", "Allergens declared in the record") }
    var labelText: String { pick("Texte lu sur l’étiquette", "Text read on the label") }
    var labelPhoto: String { pick("Photo de l’étiquette", "Label photo") }
    var alwaysRead: String { pick("Lisez toujours l’étiquette avant de consommer.", "Always read the label before eating.") }

    var notFoundTitle: String { pick("Produit introuvable", "Product not found") }
    var notFoundText: String { pick("Ce code-barres n’est pas dans Open Food Facts. Photographiez la liste d’ingrédients pour vérifier le produit quand même.", "This barcode is not in Open Food Facts. Photograph the ingredient list to check the product anyway.") }
    var networkTitle: String { pick("Connexion impossible", "Cannot connect") }
    var networkText: String { pick("Vérifiez votre connexion Internet, ou photographiez la liste d’ingrédients : cela fonctionne hors ligne.", "Check your Internet connection, or photograph the ingredient list: that works offline.") }
    var noTextTitle: String { pick("Aucun texte lu", "No text found") }
    var noTextText: String { pick("Reprenez la photo de plus près, avec un bon éclairage.", "Take the photo again, closer and in good light.") }
    var unreadableTitle: String { pick("Lecture impossible", "Reading failed") }
    var unreadableText: String { pick("La photo n’a pas pu être lue. Essayez de nouveau.", "The photo could not be read. Please try again.") }
    var retry: String { pick("Réessayer", "Try again") }

    // MARK: - Verdict

    func title(_ verdict: Verdict) -> String {
        switch verdict {
        case .contains(let foods): sentence(foods, fr: "Contient", en: "Contains")
        case .mayContain(let foods): sentence(foods, fr: "Peut contenir", en: "May contain")
        case .nothing: pick("Rien détecté", "Nothing detected")
        case .noIngredients: pick("À vérifier", "Check the label")
        case .noProfile: pick("Non vérifié", "Not checked")
        }
    }

    /// What the title does not say. Nil when everything is on the page already.
    func detail(_ verdict: Verdict) -> String? {
        switch verdict {
        case .contains, .mayContain, .nothing: nil
        case .noIngredients: ingredientsMissing
        case .noProfile: pick("Aucune personne choisie n’a d’aliment à surveiller.", "None of the selected people has a food to avoid.")
        }
    }

    var ingredientsMissing: String { pick("La liste d’ingrédients est absente de la fiche. Photographiez l’étiquette pour vérifier ce produit.", "The ingredient list is missing from the record. Photograph the label to check this product.") }

    /// "Contient du lait et des œufs". Other words have no known gender: "Contient : pomme, kiwi".
    private func sentence(_ foods: [String], fr: String, en: String) -> String {
        guard lang == .fr else { return "\(en) \(list(foods.map { CommonAllergen.named($0)?.en.lowercased() ?? $0 }))" }
        let known = foods.compactMap { CommonAllergen.named($0)?.frAfterContains }
        return known.count == foods.count ? "\(fr) \(list(known))" : "\(fr)\u{00A0}: \(foods.joined(separator: ", "))"
    }

    /// "a, b et c"
    func list(_ items: [String]) -> String {
        guard items.count > 1, let last = items.last else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + pick(" et ", " and ") + last
    }

    var contains: String { pick("Contient", "Contains") }
    var toCheck: String { pick("À vérifier", "Check") }
    var nothingDetected: String { pick("Rien détecté", "Nothing found") }
    var notChecked: String { pick("Non vérifié", "Not checked") }
    func reason(_ food: String, words: [String]) -> String { pick("\(display(food))\u{00A0}: \(words.joined(separator: ", "))", "\(display(food)): \(words.joined(separator: ", "))") }
    func traceReason(_ food: String, words: [String]) -> String {
        let named = words.isEmpty ? foundInRecord : words.joined(separator: ", ")
        return pick("\(display(food)), traces possibles\u{00A0}: \(named)", "\(display(food)), possible traces: \(named)")
    }
    var foundInRecord: String { pick("déclaré dans la fiche Open Food Facts", "declared in the Open Food Facts record") }
    var foundByAI: String { pick("repéré par l’IA", "found by AI") }
    func watchedFor(_ mark: LabelMark) -> String {
        let foods = list(mark.entries.map { $0.lowercased() })
        let people = list(mark.people)
        return (mark.isTrace ? pick("Risque de traces. ", "Possible traces. ") : "")
            + pick("Surveillé pour \(people) (\(foods)).", "Watched for \(people) (\(foods)).")
    }
    var tapWords: String { pick("Touchez un mot surligné pour savoir pourquoi.", "Tap a highlighted word to see why.") }

    // MARK: - Error report

    var report: String { pick("Signaler une erreur", "Report a problem") }
    var reportText: String { pick("L’app n’ajoute jamais le nom des personnes. Le résultat du produit ne change pas.", "The app never adds people’s names. The result for the product does not change.") }
    var reportQuestion: String { pick("Quel est le problème?", "What is the problem?") }
    func reportReasonDetail(_ reason: ErrorReport.Reason) -> String {
        switch reason {
        case .falseAlert: pick("L’app signale un aliment qui n’est pas dans le produit.", "The app reports a food that is not in the product.")
        case .missedAllergen: pick("Un aliment surveillé est dans le produit, sans alerte.", "A watched food is in the product, with no alert.")
        case .wrongProduct: pick("Le nom ou les ingrédients ne sont pas les bons.", "The name or the ingredients are wrong.")
        }
    }
    var reportMissedQuestion: String { pick("Quel aliment a été manqué?", "Which food was missed?") }
    var reportMissedExample: String { pick("Par exemple : sésame", "For example: sesame") }
    var reportCommentQuestion: String { pick("Autre chose à préciser? (facultatif)", "Anything to add? (optional)") }
    var reportPreview: String { pick("Voir ce qui sera envoyé", "See what will be sent") }
    var reportOpenMail: String { pick("Ouvrir le courriel", "Open the email") }
    func reportReason(_ reason: ErrorReport.Reason) -> String {
        switch reason {
        case .falseAlert: pick("Alerte de trop", "Unneeded alert")
        case .missedAllergen: pick("Allergène manqué", "Missed allergen")
        case .wrongProduct: pick("Mauvais produit", "Wrong product")
        }
    }
    var openRecord: String { pick("Corriger la fiche Open Food Facts", "Fix the Open Food Facts record") }
    var reportReasonLabel: String { pick("Raison", "Reason") }
    var reportProduct: String { pick("Produit", "Product") }
    var reportResult: String { pick("Résultat affiché", "Result shown") }
    var reportFoods: String { pick("Aliments en cause", "Foods concerned") }
    var reportMissed: String { pick("Aliment manqué", "Missed food") }
    var reportComment: String { pick("Commentaire", "Comment") }
    func reportLine(_ name: String, _ value: String) -> String { pick("\(name) : \(value)", "\(name): \(value)") }
    var noMailTitle: String { pick("Aucune app de courriel", "No email app") }
    var noMailText: String { pick("Écrivez à \(ErrorReport.address) en indiquant le produit et le problème.", "Write to \(ErrorReport.address) with the product and the problem.") }

    // MARK: - Profiles

    /// "arachides" is stored in lowercase and shown as "Arachides".
    func display(_ food: String) -> String { food.prefix(1).uppercased() + food.dropFirst() }

    func name(_ allergen: CommonAllergen) -> String { pick(allergen.fr, allergen.en) }

    var defaultName: String { pick("Moi", "Me") }
    var addPerson: String { pick("Ajouter une personne", "Add a person") }
    var firstName: String { pick("Prénom", "First name") }
    var rename: String { pick("Modifier le nom", "Edit name") }
    var addPhoto: String { pick("Ajouter une photo", "Add a photo") }
    var changePhoto: String { pick("Modifier la photo", "Edit photo") }
    var choosePhoto: String { pick("Choisir une autre photo", "Choose another photo") }
    var removePhoto: String { pick("Retirer la photo", "Remove photo") }
    var photoFailed: String { pick("Cette photo n’a pas pu être ajoutée", "This photo could not be added") }
    var deletePerson: String { pick("Supprimer cette personne", "Delete this person") }
    func deletePersonText(_ name: String) -> String { pick("Les aliments surveillés pour \(name) seront effacés, aussi sur vos autres appareils.", "The foods watched for \(name) will be deleted, on your other devices too.") }
    var allergy: String { pick("Allergie", "Allergy") }
    var intolerance: String { pick("Intolérance", "Intolerance") }
    func kinds(of profile: Profile) -> String {
        let kinds = (profile.allergies.isEmpty ? [] : [allergy]) + (profile.intolerances.isEmpty ? [] : [intolerance])
        return kinds.isEmpty ? noFood : list(kinds)
    }
    var noFood: String { pick("Aucun aliment à surveiller", "No food to avoid") }
    var toWatch: String { pick("À surveiller", "Foods to avoid") }
    var addFood: String { pick("Ajouter un aliment", "Add a food") }
    var kind: String { pick("Type", "Type") }
    var otherFood: String { pick("Écrire un autre aliment", "Type another food") }
    func add(_ food: String) -> String { pick("Ajouter «\u{00A0}\(food)\u{00A0}»", "Add “\(food)”") }
    var commonNote: String { pick("Selon la liste de Santé Canada. Touchez de nouveau un aliment pour le retirer.", "Based on Health Canada’s list. Tap a food again to remove it.") }
    var alsoWatched: String { pick("Aussi surveillés", "Also watched") }
    var removeFood: String { pick("Retirer cet aliment", "Remove this food") }
    var tracesToggle: String { pick("Alerter pour les traces", "Alert for traces") }
    var tracesNote: String { pick("Mentions «\u{00A0}Peut contenir\u{00A0}»", "“May contain” statements") }

    // MARK: - Watched names

    var namesFixedNote: String { pick("Allergène prioritaire de Santé Canada : ces noms sont toujours surveillés. Vous pouvez en ajouter.", "Health Canada priority allergen: these names are always checked. You can add more.") }
    var namesBaseNote: String { pick("Touchez un nom pour le retirer. Un nom retiré n’est plus détecté.", "Tap a name to remove it. A removed name is no longer detected.") }
    var namesUnknownNote: String { pick("Ce mot n’est pas dans la base. Seuls ce mot et les noms que vous ajoutez seront détectés.", "This word is not in the database. Only this word and the names you add will be detected.") }
    var namesUnknownShort: String { pick("Absent de la base : seul ce mot est détecté", "Not in the database: only this word is detected") }
    var namesMine: String { pick("Ajoutés par vous", "Added by you") }
    var namesRemoved: String { pick("Retirés (touchez pour rétablir)", "Removed (tap to restore)") }
    var namesAdd: String { pick("Ajouter un nom", "Add a name") }
    var namesSuggest: String { pick("Demander des suggestions à l’IA", "Ask AI for suggestions") }
    var namesSuggesting: String { pick("Recherche de suggestions…", "Looking for suggestions…") }
    var namesSuggestions: String { pick("Suggestions de l’IA", "AI suggestions") }
    var namesSuggestionsNote: String { pick("L’IA peut se tromper. Touchez seulement les noms dont vous êtes certain; les autres ne seront pas utilisés.", "AI can be wrong. Tap only the names you are sure of; the others will not be used.") }
    var namesNoSuggestions: String { pick("Aucune suggestion pour ce mot.", "No suggestions for this word.") }
    var namesIncomplete: String { pick("Cette liste peut être incomplète. Lisez toujours l’étiquette.", "This list may be incomplete. Always read the label.") }
    var namesSource: String { pick("Noms adaptés d’Open Food Facts (licence ODbL)", "Names adapted from Open Food Facts (ODbL licence)") }

    // MARK: - Settings

    var settings: String { pick("Réglages", "Settings") }
    var language: String { pick("Langue", "Language") }
    var languageOfPhone: String { pick("Téléphone", "Phone") }
    var sources: String { pick("Données : Open Food Facts et liste des allergènes prioritaires de Santé Canada.", "Data: Open Food Facts and Health Canada’s list of priority allergens.") }
    func version(_ number: String) -> String { "Version \(number)" }

    // MARK: - First launch

    var welcomeTitle: String { pick("Bienvenue dans Allergie Check", "Welcome to Allergie Check") }
    var welcomeText: String { pick("L’app lit la liste d’ingrédients et signale ce que votre famille doit éviter.", "The app reads the ingredient list and points out what your family must avoid.") }
    var welcomeScan: String { pick("Scannez", "Scan") }
    var welcomeScanText: String { pick("Un code-barres ou une photo de l’étiquette.", "A barcode or a photo of the label.") }
    var welcomePeople: String { pick("Vérifiez pour chacun", "Check for everyone") }
    var welcomePeopleText: String { pick("Allergies et intolérances de chaque personne.", "Each person’s allergies and intolerances.") }
    var welcomeRead: String { pick("Lisez toujours l’étiquette", "Always read the label") }
    var welcomeReadText: String { pick("L’app aide à repérer, mais ne garantit pas qu’un produit est sans danger.", "The app helps you spot foods, but does not guarantee that a product is safe.") }
    var start: String { pick("Commencer", "Get started") }
    var whoTitle: String { pick("Pour qui vérifiez-vous?", "Who are you checking for?") }
    var whoText: String { pick("Commencez par une personne. Vous pourrez en ajouter d’autres dans Famille.", "Start with one person. You can add others in Family.") }
    var whoNote: String { pick("Un surnom convient aussi. Si le champ reste vide, le profil s’appellera «\u{00A0}Moi\u{00A0}».", "A nickname works too. If you leave this empty, the profile will be named “Me”.") }
    var avoidTitle: String { pick("Que faut-il éviter?", "What must be avoided?") }
    var avoidText: String { pick("Touchez les aliments à surveiller. Vous pourrez changer cette liste en tout temps.", "Tap the foods to watch for. You can change this list at any time.") }
    var cameraTitle: String { pick("La caméra sert à lire les produits", "The camera reads the products") }
    var cameraText: String { pick("Elle lit le code-barres ou l’étiquette. L’app ne conserve pas vos photos.", "It reads the barcode or the label. The app does not keep your photos.") }
    var cameraAsk: String { pick("iOS demandera votre autorisation", "iOS will ask for your permission") }
    var cameraAskText: String { pick("Vous pourrez la modifier plus tard dans Réglages.", "You can change it later in Settings.") }
    func step(_ number: Int, of total: Int) -> String { pick("Étape \(number) de \(total)", "Step \(number) of \(total)") }

    // MARK: - Dates

    func date(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return pick("Aujourd’hui", "Today") }
        if calendar.isDateInYesterday(date) { return pick("Hier", "Yesterday") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: pick("fr_CA", "en_CA"))
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        return formatter.string(from: date)
    }
}

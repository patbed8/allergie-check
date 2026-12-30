// Localization.swift — Bilingual labels (FR / EN)

import Foundation

enum AppLanguage: String, Codable, CaseIterable {
    case fr, en
}

struct Labels {
    let lang: AppLanguage

    // MARK: - Scanner

    var scanPrompt: String { lang == .fr ? "Appuyez pour scanner" : "Tap to scan" }
    var scanBtn: String { lang == .fr ? "Scanner un produit" : "Scan a product" }
    var ocrBtn: String { lang == .fr ? "Photographier l'étiquette" : "Photograph a label" }
    var cancel: String { lang == .fr ? "Annuler" : "Cancel" }
    var retry: String { lang == .fr ? "Réessayer" : "Try again" }
    var loading: String { lang == .fr ? "Analyse en cours…" : "Scanning..." }
    var ocrLoading: String { lang == .fr ? "Lecture de l'étiquette…" : "Reading label..." }
    var notFoundTitle: String { lang == .fr ? "Produit introuvable" : "Product not found" }
    var notFoundSubtitle: String { lang == .fr ? "Ce produit n'existe pas dans la base de données. Vous pouvez photographier l'étiquette pour analyser les ingrédients." : "This product doesn't exist in the database. You can photograph the label to analyze ingredients." }
    var networkErrorTitle: String { lang == .fr ? "Erreur réseau" : "Network error" }
    var networkErrorSubtitle: String { lang == .fr ? "Impossible de joindre le serveur. Vérifiez votre connexion internet ou photographiez l'étiquette pour analyser les ingrédients hors ligne." : "Cannot reach the server. Check your internet connection or photograph the label to analyze ingredients offline." }
    var unknownProduct: String { lang == .fr ? "Produit sans nom" : "Unknown product" }
    var ocrProductName: String { lang == .fr ? "Produit scanné" : "Scanned product" }
    var ingredients: String { lang == .fr ? "Ingrédients" : "Ingredients" }
    var declaredAllergens: String { lang == .fr ? "Allergènes déclarés" : "Declared allergens" }
    var ocrExtractedText: String { lang == .fr ? "Texte extrait" : "Extracted text" }
    var ocrTextHide: String { lang == .fr ? "Masquer" : "Hide" }
    var ocrTextShow: String { lang == .fr ? "Afficher" : "Show" }
    var ocrPhotoTitle: String { lang == .fr ? "Photo de l'étiquette" : "Label photo" }
    var unavailable: String { lang == .fr ? "Non disponible" : "Not available" }
    var none: String { lang == .fr ? "Aucun" : "None" }
    var scanAdvice: String { lang == .fr ? "Lisez toujours l'étiquette avant de consommer." : "Always read the label before eating." }
    func verdictContains(_ names: String) -> String { lang == .fr ? "Contient : \(names)" : "Contains: \(names)" }
    var verdictCheck: String { lang == .fr ? "À vérifier" : "Check the label" }
    func mayContain(_ names: String) -> String { lang == .fr ? "Peut contenir : \(names)" : "May contain: \(names)" }
    var verdictNothing: String { lang == .fr ? "Rien détecté" : "Nothing detected" }
    func nothingFor(_ names: String) -> String { lang == .fr ? "Rien détecté pour : \(names)" : "Nothing detected for: \(names)" }
    var verdictNoIngredients: String { lang == .fr ? "La liste d'ingrédients est absente de la fiche de ce produit." : "The ingredient list is missing from this product's record." }
    var verdictNoProfile: String { lang == .fr ? "Qui surveiller ?" : "Who are we checking for?" }
    var verdictNoProfileDetail: String { lang == .fr ? "Ce produit n'a pas été vérifié : aucun profil n'a d'allergie ou d'intolérance." : "This product was not checked: no profile has an allergy or intolerance." }
    var openProfiles: String { lang == .fr ? "Remplir un profil" : "Set up a profile" }
    func foundWords(_ words: [String]) -> String {
        let list = words.map { lang == .fr ? "«\u{00A0}\($0)\u{00A0}»" : "“\($0)”" }.joined(separator: ", ")
        return lang == .fr ? "Sur l'étiquette : \(list)" : "On the label: \(list)"
    }
    var foundInRecord: String { lang == .fr ? "Déclaré dans la fiche Open Food Facts" : "Declared in the Open Food Facts record" }
    var foundByAI: String { lang == .fr ? "Repéré par l'IA" : "Found by AI" }
    var scanAgain: String { lang == .fr ? "Scanner à nouveau" : "Scan again" }
    var backHome: String { lang == .fr ? "Retour" : "Back" }
    var permissionTitle: String { lang == .fr ? "Accès à la caméra refusé" : "Camera access denied" }
    var permissionMessage: String { lang == .fr ? "Allergie Check utilise la caméra pour lire les codes-barres et les étiquettes. Autorisez l'accès dans Réglages." : "Allergie Check uses the camera to read barcodes and labels. Allow access in Settings." }
    var permissionBtn: String { lang == .fr ? "Ouvrir Réglages" : "Open Settings" }
    var flash: String { lang == .fr ? "Lampe" : "Flashlight" }
    func onOff(_ on: Bool) -> String { on ? (lang == .fr ? "Allumée" : "On") : (lang == .fr ? "Éteinte" : "Off") }
    var takePhoto: String { lang == .fr ? "Prendre la photo" : "Take photo" }
    var aimBarcode: String { lang == .fr ? "Placez le code-barres dans le cadre" : "Place the barcode inside the frame" }
    var close: String { lang == .fr ? "Fermer" : "Close" }
    var recentTitle: String { lang == .fr ? "Produits récents" : "Recent products" }
    var today: String { lang == .fr ? "Aujourd'hui" : "Today" }
    var yesterday: String { lang == .fr ? "Hier" : "Yesterday" }
    var ocrSourceLabel: String { "OCR" }
    var barcodeSourceLabel: String { lang == .fr ? "Code-barres" : "Barcode" }
    var ocrErrorEmpty: String { lang == .fr ? "Aucun texte détecté sur l'image. Essayez avec une meilleure photo." : "No text detected in the image. Try a clearer photo." }
    var ocrErrorFailed: String { lang == .fr ? "Échec de la lecture. Essayez à nouveau." : "Reading failed. Please try again." }
    var noIngredientsTitle: String { lang == .fr ? "Ingrédients non disponibles" : "Ingredients not available" }
    var noIngredientsSuggest: String { lang == .fr ? "Photographiez l'étiquette pour analyser les ingrédients." : "Photograph the label to analyze ingredients." }

    // MARK: - Profiles

    var myProfile: String { lang == .fr ? "Mon profil" : "My profile" }
    var family: String { lang == .fr ? "Famille" : "Family" }
    var language: String { lang == .fr ? "Langue" : "Language" }
    var editName: String { lang == .fr ? "Modifier le nom" : "Edit name" }
    var saveName: String { lang == .fr ? "Enregistrer" : "Save" }
    var addProfile: String { lang == .fr ? "Ajouter un membre" : "Add a member" }
    var addProfilePlaceholder: String { lang == .fr ? "Nom (ex. Ma femme)" : "Name (e.g. My wife)" }
    var save: String { lang == .fr ? "Ajouter" : "Add" }
    var deleteProfile: String { lang == .fr ? "Supprimer" : "Delete" }
    var allergyPlaceholder: String { lang == .fr ? "Ex. arachides, gluten…" : "E.g. peanuts, gluten…" }
    var intolerancePlaceholder: String { lang == .fr ? "Ex. lactose, fructose…" : "E.g. lactose, fructose…" }
    var noAllergies: String { lang == .fr ? "Aucune allergie configurée." : "No allergies configured." }
    var noIntolerances: String { lang == .fr ? "Aucune intolérance configurée." : "No intolerances configured." }
    var addAllergy: String { lang == .fr ? "Allergie" : "Allergy" }
    var addIntolerance: String { lang == .fr ? "Intolérance" : "Intolerance" }
    var allergies: String { lang == .fr ? "Allergies" : "Allergies" }
    var intolerances: String { lang == .fr ? "Intolérances" : "Intolerances" }
    var synonymsTitle: String { lang == .fr ? "Noms dérivés" : "Derived names" }
    var synonymsSubtitle: String { "FR · EN" }
    var namesFixedNote: String { lang == .fr ? "Allergène prioritaire de Santé Canada : ces noms sont toujours surveillés. Vous pouvez en ajouter." : "Health Canada priority allergen: these names are always checked. You can add more." }
    var namesBaseNote: String { lang == .fr ? "Touchez un nom pour le retirer. Un nom retiré n'est plus détecté." : "Tap a name to remove it. A removed name is no longer detected." }
    var namesUnknownNote: String { lang == .fr ? "Ce mot n'est pas dans la base. Seuls ce mot et les noms que vous ajoutez seront détectés." : "This word is not in the database. Only this word and the names you add will be detected." }
    var namesUnknownShort: String { lang == .fr ? "Absent de la base : seul ce mot est détecté" : "Not in the database: only this word is detected" }
    var namesMine: String { lang == .fr ? "Ajoutés par vous" : "Added by you" }
    var namesRemoved: String { lang == .fr ? "Retirés (touchez pour rétablir)" : "Removed (tap to restore)" }
    var namesAddPlaceholder: String { lang == .fr ? "Ajouter un nom" : "Add a name" }
    var namesSuggest: String { lang == .fr ? "Demander des suggestions à l'IA" : "Ask AI for suggestions" }
    var namesSuggesting: String { lang == .fr ? "Recherche de suggestions…" : "Looking for suggestions…" }
    var namesSuggestions: String { lang == .fr ? "Suggestions de l'IA" : "AI suggestions" }
    var namesSuggestionsNote: String { lang == .fr ? "L'IA peut se tromper. Touchez seulement les noms dont vous êtes certain; les autres ne seront pas utilisés." : "AI can be wrong. Tap only the names you are sure of; the others will not be used." }
    var namesNoSuggestions: String { lang == .fr ? "Aucune suggestion pour ce mot." : "No suggestions for this word." }
    var namesIncomplete: String { lang == .fr ? "Cette liste peut être incomplète. Lisez toujours l'étiquette." : "This list may be incomplete. Always read the label." }
    var namesSource: String { lang == .fr ? "Noms adaptés d'Open Food Facts (licence ODbL)" : "Names adapted from Open Food Facts (ODbL licence)" }
    var tracesToggle: String { lang == .fr ? "Alerter pour « Peut contenir »" : "Alert for “May contain”" }
    var tracesNote: String { lang == .fr ? "Si cette option est désactivée, les mentions « Peut contenir » et les traces sont ignorées pour cette personne." : "When this is off, “May contain” statements and traces are ignored for this person." }
    var noFamily: String { lang == .fr ? "Aucun membre de la famille." : "No family members." }
    var back: String { lang == .fr ? "Retour" : "Back" }
    var deleteConfirmTitle: String { lang == .fr ? "Supprimer" : "Delete" }
    var deleteConfirmMessage: String { lang == .fr ? "Voulez-vous vraiment supprimer ce profil ?" : "Are you sure you want to delete this profile?" }
    var deleteConfirmOk: String { lang == .fr ? "Supprimer" : "Delete" }
    var deleteConfirmCancel: String { lang == .fr ? "Annuler" : "Cancel" }

    func items(_ n: Int) -> String { lang == .fr ? "\(n) élément(s)" : "\(n) item(s)" }
    func members(_ n: Int) -> String { lang == .fr ? "\(n) membre(s)" : "\(n) member(s)" }

    // MARK: - Tabs

    var scannerTab: String { "Scanner" }
    var profilesTab: String { lang == .fr ? "Profils" : "Profiles" }

    // MARK: - Date formatting

    func formatDate(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return today }
        if calendar.isDateInYesterday(date) { return yesterday }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM"
        formatter.locale = Locale(identifier: lang == .fr ? "fr_CA" : "en_CA")
        return formatter.string(from: date)
    }
}

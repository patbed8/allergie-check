// CommonAllergen.swift — The foods offered as buttons, so that nobody has to type them

import Foundation

/// Health Canada's priority allergens, and gluten.
struct CommonAllergen: Identifiable, Sendable {
    /// Same id as the family in AllergenCatalog.
    let id: String
    let fr: String
    let en: String
    /// The name after "Contient" in a French sentence.
    let frAfterContains: String

    static let all: [CommonAllergen] = [
        CommonAllergen(id: "peanut", fr: "Arachides", en: "Peanuts", frAfterContains: "des arachides"),
        CommonAllergen(id: "treeNuts", fr: "Noix", en: "Tree nuts", frAfterContains: "des noix"),
        CommonAllergen(id: "milk", fr: "Lait", en: "Milk", frAfterContains: "du lait"),
        CommonAllergen(id: "egg", fr: "Œufs", en: "Eggs", frAfterContains: "des œufs"),
        CommonAllergen(id: "wheat", fr: "Blé", en: "Wheat", frAfterContains: "du blé"),
        CommonAllergen(id: "soy", fr: "Soya", en: "Soy", frAfterContains: "du soya"),
        CommonAllergen(id: "sesame", fr: "Sésame", en: "Sesame", frAfterContains: "du sésame"),
        CommonAllergen(id: "mustard", fr: "Moutarde", en: "Mustard", frAfterContains: "de la moutarde"),
        CommonAllergen(id: "fish", fr: "Poisson", en: "Fish", frAfterContains: "du poisson"),
        CommonAllergen(id: "crustaceans", fr: "Crustacés", en: "Crustaceans", frAfterContains: "des crustacés"),
        CommonAllergen(id: "molluscs", fr: "Mollusques", en: "Molluscs", frAfterContains: "des mollusques"),
        CommonAllergen(id: "sulphites", fr: "Sulfites", en: "Sulphites", frAfterContains: "des sulfites"),
        CommonAllergen(id: "gluten", fr: "Gluten", en: "Gluten", frAfterContains: "du gluten"),
    ]

    /// Only when the entry is that very name: "lactose" is not shown as "lait".
    static func named(_ entry: String) -> CommonAllergen? {
        let key = AllergenCatalog.normalize(entry)
        return all.first { AllergenCatalog.normalize($0.fr) == key || AllergenCatalog.normalize($0.en) == key }
    }

    /// The entries of a profile that this button stands for.
    func entries(in profile: Profile) -> [String] {
        (profile.allergies + profile.intolerances).filter { Self.named($0)?.id == id }
    }
}

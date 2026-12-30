// AllergenCatalog.swift — Fixed synonym lists (FR + EN) for Canada's priority allergens.
//
// Offline and available on every iPhone. Terms that are not covered here return nil:
// the caller then uses FoodNames, or the exact term as a last resort.
//
// Main sources: Health Canada "Priority food allergens" pages and Québec.ca
// "Allergènes : différentes appellations". Everyday foods, species and some FR/EN
// equivalents were added on top. The lists are not exhaustive.

import Foundation

struct AllergenFamily: Sendable {
    let id: String
    /// Names a user may type in a profile. Compared as a whole, never as a substring.
    let aliases: [String]
    /// Terms to look for on a label.
    let labelTerms: [String]
    /// Broader family, for single foods ("almond" → "treeNuts").
    var parentId: String?
}

enum AllergenCatalog {

    /// Label terms for a profile entry, or nil when the entry is not in the catalog.
    static func labelTerms(for entry: String) -> [String]? {
        index[normalize(entry)]?.labelTerms
    }

    static func family(for entry: String) -> AllergenFamily? {
        index[normalize(entry)]
    }

    /// Label terms of the broader family of a single food, if it has one.
    static func parentLabelTerms(for entry: String) -> [String] {
        guard let parentId = family(for: entry)?.parentId else { return [] }
        return families.first { $0.id == parentId }?.labelTerms ?? []
    }

    /// Terms that name the broader family itself ("noix", "gluten"), without the names of single foods.
    /// "May contain nuts" concerns an almond allergy, "may contain walnuts" does not.
    static func parentGenericTerms(for entry: String) -> [String] {
        guard let parentId = family(for: entry)?.parentId else { return [] }
        let single = Set(families.filter { $0.id != parentId }.flatMap(\.labelTerms).map(normalize))
        return parentLabelTerms(for: entry).filter { !single.contains(normalize($0)) }
    }

    /// Lowercase, no accents, "œ" as "oe", single spaces, no final "s" on each word.
    static func normalize(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: "œ", with: "oe")
            .replacingOccurrences(of: "’", with: "'")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_CA"))
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : String($0) }
            .joined(separator: " ")
    }

    private static let index: [String: AllergenFamily] = {
        var result: [String: AllergenFamily] = [:]
        for family in families {
            for alias in family.aliases { result[normalize(alias)] = family }
        }
        return result
    }()

    // MARK: - Shared term lists

    private static let wheat: [String] = [
        "blé", "wheat", "triticale", "froment", "épeautre", "spelt", "dinkel", "farro", "kamut",
        "amidonnier", "emmer", "engrain", "einkorn", "durum", "boulgour", "bulgur", "couscous",
        "semoule", "semolina", "seitan", "farina", "graham", "atta", "chapelure", "breadcrumbs",
        "farine enrichie", "enriched flour", "wheatmeal", "wheatgerm", "wheatgrass", "wholewheat",
        "wheatflour", "wheatflake", "cous cous", "boulghour", "bulgar", "freekeh", "frik", "maida", "suji", "sooji",
        "panko", "bread crumbs", "crouton", "croûton", "orzo", "udon", "matzo", "matzah", "gliadine", "gliadin",
        "gluténine", "glutenin", "farine tout usage", "farine blanche", "all-purpose flour", "bread flour",
        "cake flour", "pastry flour",
    ]
    private static let barley: [String] = ["orge", "barley", "escourgeon", "malt", "malté", "maltée", "malted"]
    private static let rye: [String] = ["seigle", "rye", "ryebread", "pumpernickel"]
    private static let oats: [String] = ["avoine", "oat", "oatmeal", "oatcake", "oatmilk", "oatbran", "oatflake", "oatflour",
                                         "gruau", "granola", "muesli"]

    private static let almond: [String] = ["amande", "almond", "amandine", "massepain", "marzipan", "frangipane", "calisson"]
    private static let brazilNut: [String] = ["noix du brésil", "brazil nut", "châtaigne du brésil", "noix d'amazonie"]
    private static let cashew: [String] = ["cajou", "anacarde", "cashew", "cashewnut", "anacardium"]
    private static let hazelnut: [String] = ["noisette", "aveline", "hazelnut", "filbert", "gianduja", "gianduia"]
    private static let macadamia: [String] = ["macadamia", "noix du queensland", "queensland nut"]
    private static let pecan: [String] = ["pacane", "pécan", "pecan"]
    private static let pineNut: [String] = ["noix de pin", "pignon", "pignole", "pine nut", "pinenut", "pine kernel",
                                            "pignolia", "pesto"]
    private static let pistachio: [String] = ["pistache", "pistachio"]
    private static let walnut: [String] = ["noix de grenoble", "walnut", "cerneau", "cerneaux"]

    private static let salmon: [String] = ["saumon", "salmon", "sockeye", "lox", "gravlax", "ikura"]
    private static let tuna: [String] = ["thon", "tuna", "albacore", "skipjack", "thunnus", "listao", "germon"]
    private static let cod: [String] = ["morue", "cabillaud", "cod", "codfish", "gadus", "brandade"]
    private static let otherFish: [String] = [
        "poisson", "fish", "anchois", "anchovy", "anchovies", "sardine", "hareng", "herring",
        "maquereau", "mackerel", "truite", "trout", "tilapia", "aiglefin", "haddock", "flétan",
        "halibut", "sole", "goberge", "pollock", "merlu", "hake", "pangasius", "basa", "doré jaune",
        "walleye", "mahi-mahi", "espadon", "swordfish", "surimi", "caviar", "tarama",
        "catfish", "monkfish", "whitefish", "rockfish", "sablefish", "bluefish", "lingcod", "fishmeal", "fishcake",
        "plie", "plaice", "limande", "flounder", "turbot", "lotte", "baudroie", "anglerfish", "perche", "perch",
        "brochet", "carpe", "carp", "dorade", "daurade", "bream", "rouget", "mulet", "mullet", "merlan", "whiting",
        "colin", "saithe", "lieu noir", "lieu jaune", "loup de mer", "bar rayé", "sea bass", "seabass", "branzino",
        "esturgeon", "sturgeon", "sébaste", "vivaneau", "snapper", "mérou", "grouper", "anguille", "eel", "congre",
        "capelan", "capelin", "caplin", "éperlan", "smelt", "sprat", "pilchard", "kipper", "rollmops", "lompe",
        "lumpfish", "omble", "arctic char", "touladi", "corégone", "barbotte", "achigan", "marlin", "requin",
        "shark", "roussette", "bonite", "bonito", "escolar", "chinchard", "rascasse", "merluche", "john dory",
        "églefin", "pangas", "kamaboko", "tobiko", "masago", "katsuobushi", "dashi", "bottarga", "boutargue",
        "taramasalata", "roe", "worcestershire", "nuoc mam", "garum",
    ]
    private static let shrimp: [String] = ["crevette", "shrimp", "prawn"]
    private static let lobster: [String] = ["homard", "lobster", "langouste", "langoustine"]
    private static let crab: [String] = ["crabe", "crab", "crabmeat", "crabstick", "tourteau", "tourteaux", "araignée de mer"]
    private static let otherCrustaceans: [String] = ["crustacé", "crustacean", "écrevisse", "crayfish", "crawfish", "krill",
                                                     "scampi", "gamba", "cigale de mer"]
    private static let molluscs: [String] = [
        "mollusque", "mollusc", "mollusk", "moule", "mussel", "huître", "oyster", "pétoncle", "scallop",
        "palourde", "clam", "calmar", "encornet", "squid", "calamari", "pieuvre", "poulpe", "octopus",
        "escargot", "snail", "ormeau", "abalone", "conque", "conch", "bigorneau", "periwinkle",
        "buccin", "whelk", "cockle",
        "seiche", "encre de sèche", "sépia", "cuttlefish", "calamar", "coquillage", "saint-jacques", "st-jacques",
        "bulot", "praire", "ormer", "clovisse", "quahog", "vongole", "patelle", "limpet", "murex",
    ]
    private static let seafoodNames: [String] = ["fruits de mer", "shellfish", "seafood", "produits de la mer"]

    private static let treeNuts: [String] = [
        ["noix", "nut", "nut meats", "nutmeat", "nutmeal", "pralin", "praliné", "pralinée", "nougat", "turron", "baklava"], almond, brazilNut, cashew, hazelnut, macadamia,
        pecan, pineNut, pistachio, walnut,
    ].flatMap { $0 }
    private static let fish: [String] = [
        otherFish, salmon, tuna, cod, ["produits de la mer", "seafood"],
    ].flatMap { $0 }
    private static let crustaceans: [String] = [
        otherCrustaceans, shrimp, lobster, crab, seafoodNames,
    ].flatMap { $0 }
    private static let glutenSources: [String] = [["gluten", "bière", "beer", "lager", "stout"], wheat, barley, rye, oats].flatMap { $0 }

    // MARK: - Families

    static let families: [AllergenFamily] = [
        // Health Canada priority allergens
        AllergenFamily(
            id: "peanut",
            aliases: ["arachide", "pinotte", "beurre de pinotte", "beurre d'arachide", "cacahuète", "peanut", "peanut butter", "groundnut"],
            labelTerms: ["arachide", "pinotte", "cacahuète", "cacahouète", "peanut", "groundnut", "ground nuts",
                         "arachis", "beer nuts", "goober", "mandelona", "nut meats"]),
        AllergenFamily(
            id: "treeNuts",
            aliases: ["noix", "fruits à coque", "tree nut", "nut"],
            labelTerms: treeNuts),
        AllergenFamily(
            id: "milk",
            aliases: ["lait", "lait de vache", "produits laitiers", "protéines de lait", "protéine bovine",
                      "lactose", "caséine", "milk", "cow's milk", "dairy", "casein"],
            labelTerms: [
                "lait", "milk", "laitier", "laitière", "dairy", "lactose", "lactosérum", "petit-lait",
                "whey", "caséine", "casein", "caséinate", "caseinate", "lactalbumine", "lactalbumin",
                "lactoglobuline", "lactoglobulin", "lactoferrine", "lactoferrin", "beurre", "butter",
                "babeurre", "buttermilk", "crème", "cream", "fromage", "cheese", "yogourt", "yaourt",
                "yogurt", "yoghurt", "yoghourt", "kéfir", "kefir", "ghee", "laitage",
                "milkfat", "milkshake", "butterfat", "buttercream", "butterscotch", "cheesecake", "cheeseburger",
                "lacté", "lactée", "curd", "butyrique", "custard", "crème-dessert", "béchamel", "hollandaise",
                "béarnaise", "chantilly", "panna cotta", "dulce de leche", "latte", "cappuccino", "tzatziki",
                "raita", "labneh", "lassi", "ayran", "skyr", "recaldent", "simplesse", "cheddar", "mozzarella",
                "parmesan", "parmigiano", "grana padano", "pecorino", "asiago", "ricotta", "mascarpone",
                "bocconcini", "burrata", "feta", "brie", "camembert", "gouda", "edam", "emmental", "emmenthal",
                "gruyère", "havarti", "provolone", "colby", "monterey jack", "pepper jack", "muenster", "munster",
                "roquefort", "gorgonzola", "stilton", "raclette", "reblochon", "halloumi", "manchego", "jarlsberg",
                "neufchâtel", "boursin", "fontina", "comté", "cantal", "tomme", "morbier", "livarot", "coulommiers",
                "saint-nectaire", "saint-paulin", "époisses", "maasdam", "tilsit", "limburger",
                "crottin de chavignol", "paneer", "panir", "quark", "queso", "fromagée", "fromagère", "petit suisse",
                "faisselle",
            ]),
        AllergenFamily(
            id: "egg",
            aliases: ["oeuf", "blanc d'oeuf", "jaune d'oeuf", "egg", "egg white", "egg yolk"],
            labelTerms: [
                "oeuf", "œuf", "egg", "albumine", "albumin", "albumen", "conalbumine", "conalbumin",
                "ovalbumine", "ovalbumin", "ovomucine", "ovomucin", "ovotransferrine", "ovotransferrin",
                "globuline", "globulin", "livétine", "livetin", "lysozyme", "vitelline", "vitellin",
                "silicoalbuminate", "silico-albuminate", "mayonnaise", "meringue", "eggnog", "eggshell", "eggwash",
                "lait de poule", "yolk", "omelette", "omelet", "frittata", "quiche", "sabayon", "tamago", "merengue",
                "aïoli", "hollandaise", "béarnaise", "simplesse", "e1105",
            ]),
        AllergenFamily(
            id: "soy",
            aliases: ["soya", "soja", "fève de soya", "soy", "soybean"],
            labelTerms: ["soya", "soja", "soy", "soybean", "soyabean", "soymilk", "soynut", "tofu", "dofu", "edamame", "tempeh",
                         "miso", "natto", "okara", "kinako", "yuba", "tamari",
                         "shoyu", "teriyaki", "hoisin", "soia", "mukimame", "tvp", "textured vegetable protein",
                         "protéine végétale texturée"]),
        AllergenFamily(
            id: "sesame",
            aliases: ["sésame", "graine de sésame", "tahini", "sesame", "sesame seed"],
            labelTerms: ["sésame", "sesame", "tahini", "tahina", "tahin", "sésamol", "sesamol",
                         "sesamolina", "sesamum", "benne", "benniseed", "gingelly", "sim sim", "til",
                         "halva", "halvah", "gomasio", "gomashio", "dukkah", "zaatar", "za'atar", "houmous", "hummus"]),
        AllergenFamily(
            id: "mustard",
            aliases: ["moutarde", "graine de moutarde", "mustard", "mustard seed"],
            labelTerms: ["moutarde", "mustard", "mustardseed", "dijonnaise"]),
        AllergenFamily(
            id: "sulphites",
            aliases: ["sulfite", "sulphite", "dioxyde de soufre", "sulfur dioxide", "sulphur dioxide"],
            labelTerms: [
                "sulfite", "sulphite", "bisulfite", "bisulphite", "métabisulfite", "metabisulphite",
                "dithionite", "dioxyde de soufre", "anhydride sulfureux", "acide sulfureux",
                "agents de sulfitage", "sulfur dioxide", "sulphur dioxide", "sulfurous acid",
                "sulphurous acid", "sulfiting agents", "sulphiting agents", "so2",
                "e220", "e221", "e222", "e223", "e224", "e225", "e226", "e227", "e228",
            ]),
        AllergenFamily(
            id: "wheat",
            aliases: ["blé", "farine de blé", "triticale", "wheat", "wheat flour"],
            labelTerms: wheat + ["gluten"]),
        AllergenFamily(
            id: "gluten",
            aliases: ["gluten", "maladie coeliaque", "coeliaque", "celiac", "celiac disease"],
            labelTerms: glutenSources),
        AllergenFamily(
            id: "fish",
            aliases: ["poisson", "fish"],
            labelTerms: fish),
        AllergenFamily(
            id: "crustaceans",
            aliases: ["crustacé", "crustacean"],
            labelTerms: crustaceans),
        AllergenFamily(
            id: "molluscs",
            aliases: ["mollusque", "mollusc", "mollusk"],
            labelTerms: molluscs + seafoodNames),
        AllergenFamily(
            id: "shellfish",
            aliases: ["fruits de mer", "crustacés et mollusques", "shellfish"],
            labelTerms: crustaceans + molluscs),
        AllergenFamily(
            id: "seafood",
            aliases: ["produits de la mer", "seafood"],
            labelTerms: fish + crustaceans + molluscs),

        // Single foods: only that food, not its whole family
        AllergenFamily(id: "almond", aliases: ["amande", "almond"], labelTerms: almond, parentId: "treeNuts"),
        AllergenFamily(id: "brazilNut", aliases: ["noix du brésil", "brazil nut"], labelTerms: brazilNut, parentId: "treeNuts"),
        AllergenFamily(id: "cashew", aliases: ["cajou", "noix de cajou", "cashew", "cashew nut"], labelTerms: cashew, parentId: "treeNuts"),
        AllergenFamily(id: "hazelnut", aliases: ["noisette", "aveline", "hazelnut", "filbert"], labelTerms: hazelnut, parentId: "treeNuts"),
        AllergenFamily(id: "macadamia", aliases: ["macadamia", "noix de macadamia", "macadamia nut"], labelTerms: macadamia, parentId: "treeNuts"),
        AllergenFamily(id: "pecan", aliases: ["pacane", "noix de pécan", "pecan"], labelTerms: pecan, parentId: "treeNuts"),
        AllergenFamily(id: "pineNut", aliases: ["noix de pin", "pignon", "pine nut"], labelTerms: pineNut, parentId: "treeNuts"),
        AllergenFamily(id: "pistachio", aliases: ["pistache", "pistachio"], labelTerms: pistachio, parentId: "treeNuts"),
        AllergenFamily(id: "walnut", aliases: ["noix de grenoble", "walnut"], labelTerms: walnut, parentId: "treeNuts"),
        AllergenFamily(id: "barley", aliases: ["orge", "barley"], labelTerms: barley, parentId: "gluten"),
        AllergenFamily(id: "rye", aliases: ["seigle", "rye"], labelTerms: rye, parentId: "gluten"),
        AllergenFamily(id: "oats", aliases: ["avoine", "oat"], labelTerms: oats, parentId: "gluten"),
        AllergenFamily(id: "salmon", aliases: ["saumon", "salmon"], labelTerms: salmon, parentId: "fish"),
        AllergenFamily(id: "tuna", aliases: ["thon", "tuna"], labelTerms: tuna, parentId: "fish"),
        AllergenFamily(id: "cod", aliases: ["morue", "cabillaud", "cod"], labelTerms: cod, parentId: "fish"),
        AllergenFamily(id: "shrimp", aliases: ["crevette", "shrimp", "prawn"], labelTerms: shrimp, parentId: "crustaceans"),
        AllergenFamily(id: "lobster", aliases: ["homard", "lobster"], labelTerms: lobster, parentId: "crustaceans"),
        AllergenFamily(id: "crab", aliases: ["crabe", "crab"], labelTerms: crab, parentId: "crustaceans"),

        // Not on Health Canada's list, but already covered by the app in v0.7
        AllergenFamily(id: "celery", aliases: ["céleri", "céleri-rave", "celery", "celeriac"],
                       labelTerms: ["céleri", "celery", "celeriac"]),
        AllergenFamily(id: "lupin", aliases: ["lupin", "lupine"], labelTerms: ["lupin", "lupine"]),
    ]
}

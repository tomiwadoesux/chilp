import Foundation

/// Grocery store sections. A lookup table, not a model. Nigerian staples included.
public enum Sections {
    static let table: [(String, [String])] = [
        ("Produce", ["banana", "apple", "orange", "lemon", "lime", "tomato", "onion", "pepper", "garlic", "ginger", "potato", "yam", "plantain", "cassava", "spinach", "lettuce", "cabbage", "carrot", "cucumber", "avocado", "mango", "pineapple", "watermelon", "pawpaw", "papaya", "grape", "berry", "strawberry", "ugu", "ewedu", "okra", "okro", "scotch bonnet", "ata rodo", "tatashe", "bell pepper", "herb", "coriander", "parsley", "basil", "mushroom", "broccoli", "cauliflower", "celery", "kale", "sweet potato"]),
        ("Dairy & eggs", ["milk", "egg", "butter", "cheese", "yogurt", "yoghurt", "cream", "sour cream", "greek yogurt", "margarine", "evaporated milk", "peak milk", "condensed milk"]),
        ("Meat & fish", ["chicken", "beef", "goat", "turkey", "fish", "tilapia", "catfish", "mackerel", "titus", "sardine", "shrimp", "prawn", "crayfish", "stockfish", "dried fish", "sausage", "bacon", "ham", "lamb", "pork", "ponmo", "kpomo", "gizzard", "suya"]),
        ("Bakery", ["bread", "agege bread", "bagel", "bun", "roll", "croissant", "cake", "muffin", "tortilla", "pita", "puff puff"]),
        ("Pantry", ["rice", "pasta", "spaghetti", "noodle", "indomie", "flour", "sugar", "salt", "oil", "vegetable oil", "palm oil", "groundnut oil", "olive oil", "bean", "beans", "lentil", "garri", "semovita", "semo", "poundo", "amala", "elubo", "oat", "cereal", "cornflake", "peanut butter", "jam", "honey", "tomato paste", "tin tomato", "maggi", "knorr", "seasoning", "curry", "thyme", "spice", "ketchup", "mayonnaise", "vinegar", "soy sauce", "canned", "tin", "sardines", "baked beans", "chocolate", "biscuit", "cookie", "cracker", "chip", "crisp", "chin chin", "plantain chip", "groundnut", "peanut", "nut", "raisin", "custard", "milo", "bournvita", "ovaltine", "cocoa"]),
        ("Beverages", ["water", "coffee", "tea", "juice", "soda", "coke", "diet coke", "pepsi", "fanta", "sprite", "malt", "maltina", "zobo", "kunu", "beer", "wine", "energy drink", "lipton", "green tea"]),
        ("Frozen", ["ice cream", "frozen", "frozen chicken", "frozen fish", "frozen pizza", "frozen pea", "frozen vegetable", "ice"]),
        ("Household", ["detergent", "omo", "ariel", "soap", "bleach", "hypo", "sponge", "tissue", "toilet paper", "paper towel", "napkin", "trash bag", "bin bag", "foil", "cling film", "dish soap", "morning fresh", "candle", "match", "battery", "bulb", "insecticide", "raid", "mop", "broom"]),
        ("Personal care", ["toothpaste", "toothbrush", "shampoo", "conditioner", "deodorant", "lotion", "body cream", "razor", "sanitary pad", "pad", "tampon", "diaper", "pampers", "wipe", "baby wipe", "cotton", "vaseline", "perfume", "bar soap", "dettol", "hand wash", "sanitizer"]),
    ]

    static let index: [(key: [String], section: String)] = table.flatMap { section, names in
        names.map { (key: Fuzzy.tokens($0), section: section) }
    }

    public static let order: [String] = table.map { $0.0 } + ["Other"]

    /// Section for an item name, or "Other". Longest keyword match wins.
    public static func sectionFor(_ name: String) -> String {
        let t = Fuzzy.tokens(name)
        if t.isEmpty { return "Other" }
        var best: (section: String, len: Int)?
        for entry in index {
            let k = entry.key
            if k.isEmpty || k.count > t.count { continue }
            for i in 0...(t.count - k.count) where Array(t[i..<(i + k.count)]) == k {
                if best == nil || k.count > best!.len { best = (entry.section, k.count) }
            }
        }
        return best?.section ?? "Other"
    }

    public static func rank(_ section: String?) -> Int {
        order.firstIndex(of: section ?? "Other") ?? order.count
    }
}

//
//  Recipes.swift
//  "Use it up" – simple dorm recipes for food that expires within two days.
//  Kitchen assumptions: a microwave, a kettle and at most one pan. No AI: each recipe
//  lists keywords, and a food matches when its name contains one of them.
//

import Foundation

struct Recipe: Identifiable, Hashable {
    let id: String
    let title: String
    let minutes: Int
    let equipment: String
    let keywords: [String]
    let ingredients: [String]
    let steps: [String]
}

enum RecipeBook {

    /// Recipes for one food, best match first (at most `limit`).
    static func recipes(for foodName: String, limit: Int = 2) -> [Recipe] {
        let name = foodName.lowercased()
        let matches = all.filter { recipe in recipe.keywords.contains { name.contains($0) } }
        return Array((matches.isEmpty ? [fallback] : matches).prefix(limit))
    }

    static let fallback = Recipe(
        id: "clear-out-fried-rice",
        title: "Fridge clear-out fried rice",
        minutes: 15, equipment: "One pan",
        keywords: [],
        ingredients: ["1 bowl cooked rice (day-old is best)", "Whatever needs eating: vegetables, meat, tofu, egg", "1 tbsp soy sauce", "1 tbsp oil"],
        steps: ["Chop what needs using up into small pieces.",
                "Heat the oil, fry the firm things first for 3–4 minutes.",
                "Add the rice, break it up and fry until hot.",
                "Push it aside, scramble an egg in the gap if you have one, then mix.",
                "Season with soy sauce and eat straight away."])

    static let all: [Recipe] = [
        Recipe(id: "yogurt-parfait", title: "Yogurt fruit parfait", minutes: 5, equipment: "No cooking",
               keywords: ["yogurt", "yoghurt", "granola", "berries"],
               ingredients: ["1 cup yogurt", "Fruit (banana, berries, apple)", "Oats or granola", "Honey (optional)"],
               steps: ["Chop the fruit.", "Layer yogurt, fruit and oats in a cup or jar.", "Drizzle honey on top and eat, or keep for breakfast."]),
        Recipe(id: "overnight-oats", title: "Overnight oats", minutes: 5, equipment: "No cooking",
               keywords: ["milk", "yogurt", "yoghurt", "oat", "banana"],
               ingredients: ["½ cup oats", "½ cup milk or yogurt", "1 banana or other fruit", "Pinch of cinnamon or sugar"],
               steps: ["Mix oats with the milk or yogurt in a jar.", "Add sliced fruit and cinnamon.", "Close and leave in the fridge overnight. Eat cold."]),
        Recipe(id: "mug-omelette", title: "Microwave mug omelette", minutes: 4, equipment: "Microwave",
               keywords: ["egg", "cheese", "ham", "spinach", "pepper", "mushroom", "tomato"],
               ingredients: ["2 eggs", "Splash of milk", "Chopped leftovers: ham, cheese, spinach, peppers", "Salt and pepper"],
               steps: ["Whisk the eggs and milk in a large mug.", "Stir in the chopped leftovers.", "Microwave 60 seconds, stir, then 30–45 seconds more until set."]),
        Recipe(id: "tomato-egg", title: "Tomato and egg stir-fry", minutes: 10, equipment: "One pan",
               keywords: ["tomato", "egg"],
               ingredients: ["2 tomatoes", "2–3 eggs", "1 tsp sugar", "Salt, oil, spring onion"],
               steps: ["Scramble the eggs in hot oil until just set, then take them out.", "Fry the tomato wedges until soft and juicy.", "Add sugar and salt, return the eggs, stir and serve on rice."]),
        Recipe(id: "rice-porridge", title: "Quick rice porridge (congee)", minutes: 15, equipment: "Kettle + microwave",
               keywords: ["rice", "chicken", "ginger"],
               ingredients: ["1 cup cooked rice", "2 cups hot water or stock", "Leftover chicken or egg", "Soy sauce, spring onion, ginger"],
               steps: ["Put rice and hot water in a big bowl.", "Microwave 3 minutes, stir, then 3 more until thick.", "Add shredded chicken or a beaten egg and microwave 1 minute.", "Season with soy sauce and spring onion."]),
        Recipe(id: "chicken-wrap", title: "Leftover chicken wrap", minutes: 5, equipment: "No cooking (or microwave)",
               keywords: ["chicken", "turkey", "wrap", "tortilla", "lettuce"],
               ingredients: ["Tortilla or flatbread", "Leftover chicken", "Lettuce, cucumber, tomato", "Mayo, yogurt or chili sauce"],
               steps: ["Warm the tortilla for 15 seconds.", "Spread sauce, add chicken and vegetables.", "Roll tightly and cut in half."]),
        Recipe(id: "tofu-soy", title: "Soy-glazed tofu", minutes: 12, equipment: "One pan",
               keywords: ["tofu"],
               ingredients: ["1 block firm tofu", "2 tbsp soy sauce", "1 tsp sugar or honey", "Garlic, chili (optional)"],
               steps: ["Pat the tofu dry and cut into cubes.", "Fry in a little oil until golden on two sides.", "Add soy sauce, sugar and garlic, toss until sticky. Serve on rice."]),
        Recipe(id: "noodle-soup", title: "Use-it-all noodle soup", minutes: 8, equipment: "Kettle + bowl",
               keywords: ["noodle", "vegetable", "spinach", "cabbage", "bok choy", "mushroom", "dumpling"],
               ingredients: ["1 pack instant or dry noodles", "Leafy greens or mushrooms", "1 egg (optional)", "Soy sauce or the noodle seasoning"],
               steps: ["Put noodles and sliced greens in a big bowl.", "Pour over boiling water, cover with a plate for 4 minutes.", "Crack in an egg, cover 2 more minutes, season and eat."]),
        Recipe(id: "cheese-toastie", title: "Cheese toastie", minutes: 8, equipment: "One pan",
               keywords: ["cheese", "bread", "ham", "toast"],
               ingredients: ["2 slices bread", "Cheese", "Ham or tomato (optional)", "Butter"],
               steps: ["Butter the outsides of the bread.", "Fill with cheese and extras.", "Toast in a dry pan 2–3 minutes a side, pressing down, until melted."]),
        Recipe(id: "french-toast", title: "French toast", minutes: 10, equipment: "One pan",
               keywords: ["bread", "milk", "egg", "toast"],
               ingredients: ["2 slices stale bread", "1 egg", "¼ cup milk", "Sugar or honey, fruit"],
               steps: ["Whisk egg and milk in a bowl.", "Soak each slice for 10 seconds a side.", "Fry in butter until golden, then top with fruit and honey."]),
        Recipe(id: "banana-mug-cake", title: "Banana mug cake", minutes: 5, equipment: "Microwave",
               keywords: ["banana"],
               ingredients: ["1 ripe banana", "1 egg", "3 tbsp flour or oats", "1 tsp sugar, pinch of baking powder"],
               steps: ["Mash the banana in a large mug.", "Mix in the egg, flour, sugar and baking powder.", "Microwave 90 seconds until risen. Let it cool a minute."]),
        Recipe(id: "smoothie", title: "Clear-out smoothie", minutes: 5, equipment: "Blender or shaker",
               keywords: ["milk", "yogurt", "yoghurt", "banana", "berries", "fruit", "mango", "juice"],
               ingredients: ["1 cup milk, yogurt or juice", "Soft fruit", "Ice or frozen fruit", "Honey (optional)"],
               steps: ["Chop the fruit.", "Blend everything for 30 seconds (or mash and shake hard in a sealed bottle).", "Drink straight away."]),
        Recipe(id: "pasta-bake", title: "Leftover pasta, upgraded", minutes: 6, equipment: "Microwave",
               keywords: ["pasta", "spaghetti", "sauce", "bolognese"],
               ingredients: ["Leftover pasta", "Tomato sauce or a spoon of pesto", "Cheese on top", "Any vegetables that need using"],
               steps: ["Mix pasta, sauce and chopped vegetables in a bowl.", "Cover with cheese.", "Microwave 2–3 minutes until hot and melted."]),
        Recipe(id: "dumpling-fry", title: "Crispy pan-fried dumplings", minutes: 10, equipment: "One pan with lid",
               keywords: ["dumpling", "jiaozi", "bun"],
               ingredients: ["Dumplings (fresh or leftover)", "1 tbsp oil", "¼ cup water", "Vinegar and chili oil to dip"],
               steps: ["Fry the dumplings flat-side down in oil for 2 minutes.", "Add the water and cover until it's gone (4–5 minutes).", "Uncover and crisp for 1 minute. Serve with dipping sauce."]),
        Recipe(id: "veg-salad", title: "5-minute chopped salad", minutes: 5, equipment: "No cooking",
               keywords: ["lettuce", "cucumber", "tomato", "salad", "carrot", "pepper", "avocado"],
               ingredients: ["Whatever vegetables need eating", "Olive oil and vinegar or lemon", "Salt and pepper", "Cheese, egg or tuna (optional)"],
               steps: ["Chop everything bite-sized.", "Dress with oil, vinegar, salt and pepper.", "Add protein if you have some and eat right away."])
    ]
}

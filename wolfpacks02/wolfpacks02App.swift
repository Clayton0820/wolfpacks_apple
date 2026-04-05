//
//  wolfpacks02App.swift
//  wolfpacks02
//
//  Created by Elayna Cuddington on 5/20/25.
//

import SwiftUI
import Foundation
import Firebase
import FirebaseDatabase
import FirebaseStorage
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
//import FirebaseFirestoreSwift
import FirebaseMessaging
import Combine
import MapKit
import CoreLocation
import UserNotifications


//@UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {

        FirebaseApp.configure()

        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self

        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .badge, .sound]
        ) { granted, error in
            print("Permission granted: \(granted)")
        }

        application.registerForRemoteNotifications()

        return true
    }
    
    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        
        print("📱 APNs token received")
        
        Messaging.messaging().apnsToken = deviceToken
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let token = fcmToken else { return }

        print("🔥 FCM Token: \(token)")

        Messaging.messaging().subscribe(toTopic: "allUsers") { error in
            if let error = error {
                print("❌ Topic subscription failed: \(error.localizedDescription)")
            } else {
                print("✅ Successfully subscribed to allUsers topic")
            }
        }
    }
}

//class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
//    func application(_ application: UIApplication,
//                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
//        UNUserNotificationCenter.current().delegate = self
//        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
//            if granted {
//                DispatchQueue.main.async {
//                    UIApplication.shared.registerForRemoteNotifications()
//                }
//            }
//        }
//        FirebaseApp.configure()
//        Messaging.messaging().delegate = self
//        print("✅ Firebase configured")
//        return true
//    }
//    func application(_ application: UIApplication,
//                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
//        let tokenParts = deviceToken.map { String(format: "%02.2hhx", $0) }
//        let token = tokenParts.joined()
//        print("Device Token: \(token)")
//        // send this token to your backend server to send notifications later
//    }
//    
//    // Called if registration fails
//    func application(_ application: UIApplication,
//                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
//        print("Failed to register: \(error)")
//    }
//}

@main
struct wolfpacks02App: App {
    @State private var path: [Route] = []
//    @StateObject private var userViewModel = UserViewModel()
    @StateObject var userViewModel = UserViewModel()
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
//    init() {
//            FirebaseApp.configure()  // ✅ Set up Firebase here
//        }
    
    var body: some Scene {
        WindowGroup{
            NavigationStack(path: $path) {
                LoginScreen(userViewModel: userViewModel, path: $path) // ✅ use same instance
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case .admin:
                            AdminScreen(userViewModel: userViewModel)
                        case .vegetables:
                            VegetablesScreen(userViewModel: userViewModel, path: $path)
                        case .fruits:
                            FruitsScreen(userViewModel: userViewModel, path: $path)
                        case .submission(let report):
                            SubmissionReportScreen(report: report, path: $path)
                        }
                    }
            }
        }
    }
}

extension Color {
    static let wpYellow = Color(red: 1.0, green: 0.84, blue: 0.0) // #FFD700
    static let customBackgroundColor = Color(red: 0.06, green: 0.06, blue: 0.06) // #0F0F0F
    static let lightBackground = Color(red: 1.0, green: 0.99, blue: 0.92) // #FFFCEB
}

extension UIApplication {
    func endEditing() {
        sendAction(#selector(UIResponder.resignFirstResponder),
                   to: nil, from: nil, for: nil)
    }
}


class UserViewModel: ObservableObject {
    @Published var username: String = ""
    @Published var password: String = ""
    @Published var comment: String = ""
    
    @Published var bonusCost: Int = 0
    @Published var fullPriceMultiplier: Float = 1.0
    
    @Published var selectedMenuMeals: [Vegetable] = []
    @Published var vegetables: [String: Int] = [:]
    @Published var vegetablePrices: [String: Int] = [:]
    @Published var vegetableOrder: [String] = []
    
    @State private var hideOats: Bool = false
    @Published var fruits: [String: Int] = [:]
    @Published var fruitOrder: [String] = []
        
    @Published var hasDelivery: Bool = false
    @Published var deliveryCost: Int = 0
    @Published var addressCost: Int = 0
    @Published var address: String = ""
        
    @Published var isWeekLocked: Bool = false

    private let database = Database.database().reference().child("config")
    private let storageReference = Storage.storage().reference()
    //private let databaseRef = Database.database().reference(withPath: "config/isWeekLocked")


    init() {
        database.child("isWeekLocked").observe(.value) { [weak self] snapshot in
            if let value = snapshot.value as? Bool {
                DispatchQueue.main.async {
                    self?.isWeekLocked = value
                }
            }
        }
    }
    
    func lockWeek() {
        database.child("isWeekLocked").setValue(true) { [weak self] error, _ in
            if let error = error {
                print("Failed to lock week: \(error)")
            } else {
                DispatchQueue.main.async {
                    self?.isWeekLocked = true
                }
            }
        }
    }

    func unlockWeek() {
        database.child("isWeekLocked").setValue(false) { [weak self] error, _ in
            if let error = error {
                print("Failed to unlock week: \(error)")
            } else {
                DispatchQueue.main.async {
                    self?.isWeekLocked = false
                }
            }
        }
    }
    
    func saveMealToFirestore(_ meal: Vegetable, completion: @escaping (Bool) -> Void) {
        guard !meal.name.trimmingCharacters(in: .whitespaces).isEmpty else {
            print("❌ Meal name is empty — skipping save")
            completion(false)
            return
        }

        let safeName = meal.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "_")

        let db = Firestore.firestore()
        let docRef = db.collection("meals").document(safeName)

        do {
            try docRef.setData(from: meal) { error in
                if let error = error {
                    print("❌ Error saving meal \(meal.name): \(error.localizedDescription)")
                    completion(false)
                } else {
                    print("✅ Saved meal \(meal.name) to Firestore")
                    completion(true)
                }
            }
        } catch {
            print("❌ Encoding error: \(error.localizedDescription)")
            completion(false)
        }
    }
    
    func saveMealToStorage(_ meal: Vegetable, completion: @escaping (Bool) -> Void) {
        guard !meal.name.trimmingCharacters(in: .whitespaces).isEmpty else {
            print("❌ Meal name is empty — skipping save")
            completion(false)
            return
        }
        
        let safeName = meal.name
            .replacingOccurrences(of: "/", with: "-")  // prevent invalid path chars
            .replacingOccurrences(of: " ", with: "_")   // cleaner filename
        
        let storageRef = Storage.storage().reference().child("meals/\(safeName).json")
        
        do {
            let jsonData = try JSONEncoder().encode(meal)
            storageRef.putData(jsonData, metadata: nil) { metadata, error in
                if let error = error {
                    print("❌ Error saving meal \(meal.name): \(error.localizedDescription)")
                    completion(false)
                } else {
                    print("✅ Saved meal \(meal.name) to Firebase Storage")
                    completion(true)
                }
            }
        } catch {
            print("❌ Encoding error: \(error.localizedDescription)")
            completion(false)
        }
    }
        
    func loadMealFromStorage(named name: String, completion: @escaping (Vegetable?) -> Void) {
        let safeName = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "_")
        
        let ref = Storage.storage().reference().child("meals/\(safeName).json")
        ref.getData(maxSize: 2 * 1024 * 1024) { data, error in
            guard let data = data, error == nil else {
                print("❌ Error loading meal \(name): \(error?.localizedDescription ?? "Unknown error")")
                completion(nil)
                return
            }
            
            do {
                let decodedMeal = try JSONDecoder().decode(Vegetable.self, from: data)
                completion(decodedMeal)
            } catch {
                print("❌ Decode error: \(error.localizedDescription)")
                completion(nil)
            }
        }
    }
    
    func saveSelectedMenu(_ meals: [Vegetable]) async {
        do {
            let json = try JSONEncoder().encode(meals)
            let ref = Storage.storage().reference().child("menu.json")
            try await ref.putDataAsync(json)
            print("Saved selected menu")
        } catch {
            print("Failed saving selected menu: \(error)")
        }
    }


    // Load weekly vegetable menu
    func loadWeeklyMenu(completion: @escaping ([Vegetable]) -> Void) {
        //        let ref = storageReference.child("weekly_menu.json")
        let ref = storageReference.child("menu.json")
        ref.getData(maxSize: Int64.max) { data, error in
            guard let data = data else {
                print("Error loading weekly menu: \(error?.localizedDescription ?? "Unknown error")")
                completion(self.getDefaultMenu())
                return
            }
            
            do {
                let menu = try JSONDecoder().decode([Vegetable].self, from: data)
                completion(menu)
            } catch {
                print("Error parsing weekly menu: \(error)")
                completion(self.getDefaultMenu())
            }
            //            print(String(data: data, encoding: .utf8) ?? "Unreadable")
        }
    }

    func saveWeeklyMenu(_ menu: [Vegetable]) {
        let ref = storageReference.child("weekly_menu.json")
        do {
            let data = try JSONEncoder().encode(menu)
            ref.putData(data, metadata: nil) { metadata, error in
                if let error = error {
                    print("Error saving weekly menu: \(error)")
                } else {
                    print("Weekly menu saved successfully.")
                }
            }
        } catch {
            print("Encoding error: \(error)")
        }
    }

    func resetWeeklyMenu() {
        let ref = storageReference.child("weekly_menu.json")
        ref.delete { error in
            if let error = error {
                print("Error resetting weekly menu: \(error)")
            } else {
                print("Weekly menu reset successfully.")
            }
        }
    }

    func getDefaultMenu() -> [Vegetable] {
        return [
            Vegetable(name: "Meal_1", description: "Description_1", regularPrice: "10", smallPrice: "8", regularCalories: "0", smallCalories: "0", regularCarbs: "0", smallCarbs: "0", regularProtein: "0", smallProtein: "0", regularFat: "0", smallFat: "0"),
            Vegetable(name: "Meal_2", description: "Description_2", regularPrice: "10", smallPrice: "8", regularCalories: "0", smallCalories: "0", regularCarbs: "0", smallCarbs: "0", regularProtein: "0", smallProtein: "0", regularFat: "0", smallFat: "0"),
            Vegetable(name: "Meal_3", description: "Description_3", regularPrice: "10", smallPrice: "8", regularCalories: "0", smallCalories: "0", regularCarbs: "0", smallCarbs: "0", regularProtein: "0", smallProtein: "0", regularFat: "0", smallFat: "0"),
            Vegetable(name: "Meal_4", description: "Description_4", regularPrice: "10", smallPrice: "8", regularCalories: "0", smallCalories: "0", regularCarbs: "0", smallCarbs: "0", regularProtein: "0", smallProtein: "0", regularFat: "0", smallFat: "0")
        ]
    }

    // Fruit methods
    func loadWeeklyFruitMenu(completion: @escaping ([Fruit]) -> Void) {
        let ref = storageReference.child("weekly_fruit_menu.json")
        ref.getData(maxSize: Int64.max) { data, error in
            guard let data = data else {
                print("Error loading weekly fruit menu: \(error?.localizedDescription ?? "Unknown error")")
                completion(self.getDefaultFruitMenu())
                return
            }

            do {
                let menu = try JSONDecoder().decode([Fruit].self, from: data)
                completion(menu)
            } catch {
                print("Error parsing weekly fruit menu: \(error)")
                completion(self.getDefaultFruitMenu())
            }
//            print(String(data: data, encoding: .utf8) ?? "Unreadable")
        }
    }

    func saveWeeklyFruitMenu(_ menu: [Fruit]) {
        let ref = storageReference.child("weekly_fruit_menu.json")
        do {
            let data = try JSONEncoder().encode(menu)
            ref.putData(data, metadata: nil) { metadata, error in
                if let error = error {
                    print("Error saving fruit menu: \(error)")
                } else {
                    print("Weekly fruit menu saved successfully.")
                }
            }
        } catch {
            print("Encoding error: \(error)")
        }
    }

    func resetWeeklyFruitMenu() {
        let ref = storageReference.child("weekly_fruit_menu.json")
        ref.delete { error in
            if let error = error {
                print("Error resetting fruit menu: \(error)")
            } else {
                print("Weekly fruit menu reset successfully.")
            }
        }
    }

    func getDefaultFruitMenu() -> [Fruit] {
        return [
            Fruit(name: "Churro Overnight Oats", calories: "390", carbs: "47", protein: "41", fat: "4"),
            Fruit(name: "Strawberry Cheesecake", calories: "371", carbs: "41", protein: "41", fat: "4"),
            Fruit(name: "Oreo Cheesecake", calories: "416", carbs: "52", protein: "34", fat: "4")
        ]
    }
    
    func setHideOats(_ hidden: Bool) {
        let ref = Database.database().reference()
        ref.child("config").child("hideOats").setValue(hidden)
    }
    
    func loadHideOats(completion: @escaping (Bool) -> Void) {
        let ref = Database.database().reference()
        ref.child("config").child("hideOats").observeSingleEvent(of: .value) { snapshot in
            if let hidden = snapshot.value as? Bool {
                completion(hidden)
            } else {
                completion(false) // default
            }
        }
    }

    func updateUsername(_ newUsername: String) {
//        username = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        self.username = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func updatePassword(_ newPassword: String) {
        let digits = newPassword.filter(\.isNumber)
        switch digits.count {
        case 0..<10:
            self.password = digits
        default:
            self.password = "\(digits.prefix(3))-\(digits.dropFirst(3).prefix(3))-\(digits.dropFirst(6))"
        }
    }
    
//    func listAllMeals(completion: @escaping ([String]) -> Void)
    
    func buildVegOrder(from menu: [Vegetable]) {
        vegetableOrder = menu.flatMap { item in
            [
                "\(item.name) (Regular)",
                "\(item.name) (Small)"
            ]
        }
    }
    
    func addVegetable(name: String, count: Int, price: Int) {
        vegetables[name] = count
        vegetablePrices[name] = price
    }
    
    func buildFruitOrder(from menu: [Fruit]) {
        fruitOrder = menu.map { $0.name }
    }

    func addFruit(name: String, count: Int) {
        fruits[name] = count
    }

    func updateAddress(_ newAddress: String) {
        address = newAddress
    }

    func setDelivery(_ deliverySelected: Bool) {
        hasDelivery = deliverySelected
    }

    func updateComments(_ newComment: String) {
        comment = newComment
    }

    func discountComments(_ discountComment: String) {
        comment += discountComment
//        print(comment)
    }

    func extraCost(_ additionalCost: Int) {
        bonusCost = additionalCost
    }
    
    func deliveryCalc(_ distance: Double) {
        if distance<19 {
            addressCost = 10
        }
        else {
            addressCost = Int(ceil((distance-19)/2)+10)
        }
    }

    func discountCalc(_ discountSavings: Int) {
        fullPriceMultiplier = (100.0 - Float(discountSavings)) / 100.0
    }

    private func calculateTotalPrice() -> Int {
        let vegetableTotal = vegetables.reduce(0) { result, item in
            let (name, count) = item
            let price = vegetablePrices[name] ?? 0
            return result + (count * price)
        }
        let fruitTotal = fruits.reduce(0) { result, item in
            result + (item.value * 6)
        }
        return vegetableTotal + fruitTotal + bonusCost
    }

    func createReport() -> UserReport {
        let deliveryCost = hasDelivery ? addressCost : 0
        print(fullPriceMultiplier)
        let total = ceil(fullPriceMultiplier * Float(calculateTotalPrice()) + Float(deliveryCost) - 0.1)
        return UserReport(
            username: username,
            password: password,
            vegetableOrder: vegetableOrder,
            vegetables: vegetables,
            vegetablePrices: vegetablePrices,
            fruitOrder: fruitOrder,
            fruits: fruits,
            address: address,
            hasDelivery: hasDelivery,
            finalPrice: Int(total),
            comments: comment,
        )
    }
}

struct UserReport: CustomStringConvertible, Hashable {
    let username: String
    let password: String
    let vegetableOrder: [String]
    let vegetables: [String: Int]
    let vegetablePrices: [String: Int]
    let fruitOrder: [String]
    let fruits: [String: Int]
    let hasDelivery: Bool
    let address: String
    let finalPrice: Int
    let comments: String

    init(
        username: String,
        password: String,
        vegetableOrder: [String],
        vegetables: [String: Int],
        vegetablePrices: [String: Int],
        fruitOrder: [String],
        fruits: [String: Int],
        address: String = "No Delivery",
        hasDelivery: Bool = false,
        finalPrice: Int,
        comments: String
    ) {
        self.username = username
        self.password = password
        self.vegetableOrder = vegetableOrder
        self.vegetables = vegetables
        self.vegetablePrices = vegetablePrices
        self.fruitOrder = fruitOrder
        self.fruits = fruits
        self.address = address
        self.hasDelivery = hasDelivery
        self.finalPrice = finalPrice
        self.comments = comments
    }

    var description: String {
        """
        Name: \(username)
        Phone Number: \(password)
        Vegetables: \(vegetableOrder.compactMap { name in
            if let count = vegetables[name] {
                return "\(name): \(count)"
            }
            return nil
        }.joined(separator: ", "))
        Fruits: \(fruitOrder.compactMap { name in
            if let count = fruits[name] {
                return "\(name): \(count)"
            }
            return nil
        }.joined(separator: ", "))
        Prices: \(vegetablePrices.map { "\($0.key): \($0.value)" }.joined(separator: ", "))
        Delivery: \(hasDelivery ? "Yes" : "No")
        Address: \(address)
        Total Price: $\(finalPrice)
        Notes: \(comments)
        """
    }
}


enum Route: Hashable {
    case admin
    case vegetables
    case fruits
    case submission(UserReport)
}


struct Vegetable: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var description: String
    var regularPrice: String
    var smallPrice: String
    var regularCalories: String
    var smallCalories: String
    var regularCarbs: String
    var smallCarbs: String
    var regularProtein: String
    var smallProtein: String
    var regularFat: String
    var smallFat: String

    // ✅ This allows your getDefaultMenu() code to compile
    init(
        name: String,
        description: String,
        regularPrice: String,
        smallPrice: String,
        regularCalories: String,
        smallCalories: String,
        regularCarbs: String,
        smallCarbs: String,
        regularProtein: String,
        smallProtein: String,
        regularFat: String,
        smallFat: String
    ) {
        self.id = UUID().uuidString
        self.name = name
        self.description = description
        self.regularPrice = regularPrice
        self.smallPrice = smallPrice
        self.regularCalories = regularCalories
        self.smallCalories = smallCalories
        self.regularCarbs = regularCarbs
        self.smallCarbs = smallCarbs
        self.regularProtein = regularProtein
        self.smallProtein = smallProtein
        self.regularFat = regularFat
        self.smallFat = smallFat
    }

    // ✅ This prevents decode crash if `id` is missing
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decode(String.self, forKey: .description)
        self.regularPrice = try container.decode(String.self, forKey: .regularPrice)
        self.smallPrice = try container.decode(String.self, forKey: .smallPrice)
        self.regularCalories = try container.decode(String.self, forKey: .regularCalories)
        self.smallCalories = try container.decode(String.self, forKey: .smallCalories)
        self.regularCarbs = try container.decode(String.self, forKey: .regularCarbs)
        self.smallCarbs = try container.decode(String.self, forKey: .smallCarbs)
        self.regularProtein = try container.decode(String.self, forKey: .regularProtein)
        self.smallProtein = try container.decode(String.self, forKey: .smallProtein)
        self.regularFat = try container.decode(String.self, forKey: .regularFat)
        self.smallFat = try container.decode(String.self, forKey: .smallFat)
    }
}

struct Fruit: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var calories: String
    var carbs: String
    var protein: String
    var fat: String
    // ✅ This allows your getDefaultMenu() code to compile
    init(
        name: String,
        calories: String,
        carbs: String,
        protein: String,
        fat: String,
    ) {
        self.id = UUID().uuidString
        self.name = name
        self.calories = calories
        self.carbs = carbs
        self.protein = protein
        self.fat = fat
    }

    // ✅ This prevents decode crash if `id` is missing
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try container.decode(String.self, forKey: .name)
        self.calories = try container.decode(String.self, forKey: .calories)
        self.carbs = try container.decode(String.self, forKey: .carbs)
        self.protein = try container.decode(String.self, forKey: .protein)
        self.fat = try container.decode(String.self, forKey: .fat)
    }
}

func generateReportContent(
    userReports: [UserReport],
    vegetableOrder: [String],
    fruitOrder: [String]
) -> String {
    var stringBuilder = ""

    var totalVegetables: [String: Int] = [:]
    var totalFruits: [String: Int] = [:]

    for report in userReports {
        for (vegName, count) in report.vegetables {
            totalVegetables[vegName, default: 0] += count
        }
        for (fruitName, count) in report.fruits {
            totalFruits[fruitName, default: 0] += count
        }
    }

    stringBuilder += "Weekly Submission Report\n"
    stringBuilder += "\n"
    stringBuilder += "========================\n\n"

    if !totalVegetables.isEmpty {
        stringBuilder += "Total Meals Across All Reports:\n"
        for name in vegetableOrder {
            if let totalCount = totalVegetables[name], totalCount > 0 {
                stringBuilder += "- \(name): \(totalCount)\n"
            }
        }
        stringBuilder += "\n"
    }

    if !totalFruits.isEmpty {
        stringBuilder += "Total Oats Across All Reports:\n"
        for name in fruitOrder {
            if let totalCount = totalFruits[name], totalCount > 0 {
                stringBuilder += "- \(name): \(totalCount)\n"
            }
        }
    }

    stringBuilder += "\n========================\n\n"

    for report in userReports {
        stringBuilder += "Name: \(report.username)\n"
        stringBuilder += "Phone Number: \(report.password)\n"
        stringBuilder += "Delivery: \(report.hasDelivery ? "Yes" : "No")\n"
        stringBuilder += "Address: \(report.hasDelivery ? report.address : "No Delivery")\n"
        stringBuilder += "Total Price: $\(report.finalPrice)\n"

        if !report.vegetables.allSatisfy({ $0.value == 0 }) {
            stringBuilder += "\nMeals:\n"
            for name in vegetableOrder {
                if let count = report.vegetables[name], count > 0 {
                    stringBuilder += "- \(name): \(count)\n"
                }
            }
        } else {
            stringBuilder += ""
        }

        if !report.fruits.allSatisfy({ $0.value == 0 }) {
            stringBuilder += "\nOats:\n"
            for name in fruitOrder {
                if let count = report.fruits[name], count > 0 {
                    stringBuilder += "- \(name): \(count)\n"
                }
            }
        } else {
            stringBuilder += ""
        }
                
        if !report.comments.isEmpty {
            stringBuilder += "\n"
            stringBuilder += "Notes:\(report.comments.replacingOccurrences(of: ";", with: "\n- "))"
            stringBuilder += "\n"
        }

        stringBuilder += "\n========================\n\n"
    }

    return stringBuilder
}

func generateReportCSV(
    userReports: [UserReport],
    vegetableOrder: [String],
    fruitOrder: [String]
) -> String {
    var csv = "Username,Phone Number"

    // Add vegetable headers
    for veg in vegetableOrder {
        csv += ",\(veg)"
    }

    // Add fruit headers
    for fruit in fruitOrder {
        csv += ",\(fruit)"
    }

    // Add Price and Comments columns
    csv += ",Price ($),Address,Comments\n"

    // Totals
    var totalVegetables: [String: Int] = [:]
    var totalFruits: [String: Int] = [:]

    for report in userReports {
        var row = "\(report.username),\(report.password)"

        // Add vegetables in order
        for veg in vegetableOrder {
            let count = report.vegetables[veg] ?? 0
            totalVegetables[veg, default: 0] += count
            row += ",\(count)"
        }

        // Add fruits in order
        for fruit in fruitOrder {
            let count = report.fruits[fruit] ?? 0
            totalFruits[fruit, default: 0] += count
            row += ",\(count)"
        }

        // Add price
        row += ",\(report.finalPrice)"
        
        let trimmedAddress = String(report.address)
            .replacingOccurrences(of: ",", with: "")
        
        row += ",\"\(trimmedAddress)\""

        // Trim first two characters from comments (safely)
        let trimmedComment = String(report.comments.dropFirst(1))
            .replacingOccurrences(of: "\"", with: "'")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: ";", with: ". ")
            .replacingOccurrences(of: ",", with: "")

        row += ",\"\(trimmedComment)\""
        csv += row + "\n"
    }

    // Total row
    var totalRow = "TOTAL,,"

    for veg in vegetableOrder {
        totalRow += "\(totalVegetables[veg, default: 0]),"
    }

    for fruit in fruitOrder {
        totalRow += "\(totalFruits[fruit, default: 0]),"
    }

    totalRow += "," // Empty for price
    totalRow += "," // Empty for delivery
    totalRow += "," // Empty for comments

    csv += totalRow + "\n"

    return csv
}


func generateWeeklyReportFromFirebase(completion: @escaping ([UserReport]) -> Void) {
    let storageRef = Storage.storage().reference().child("WeeklyReports")

    storageRef.listAll { result, error in
        guard let result = result, error == nil else {
            print("❌ Failed to list files: \(error?.localizedDescription ?? "Unknown error")")
            completion([])
            return
        }

        var reports: [UserReport] = []
        let dispatchGroup = DispatchGroup()

        for fileRef in result.items {
            dispatchGroup.enter()
            fileRef.getData(maxSize: 1024 * 1024) { data, error in
                defer { dispatchGroup.leave() }

                if let data = data, let fileContent = String(data: data, encoding: .utf8) {
//                    print("📄 Content:\n\(fileContent)")
                    let report = parseReportFromText(reportText: fileContent)
                    reports.append(report)
                } else {
                    print("⚠️ Failed to read \(fileRef.name): \(error?.localizedDescription ?? "Unknown error")")
                }
            }
        }

        dispatchGroup.notify(queue: .main) {
            completion(reports)
        }
    }
}

func saveFileToDocumentsCSV(filename: String, content: String) {
    let filenameWithExtension = filename.hasSuffix(".csv") ? filename : "\(filename).csv"
    
    guard let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
        print("❌ Unable to access Documents directory")
        return
    }

    let fileURL = documentsURL.appendingPathComponent(filenameWithExtension)

    do {
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        print("✅ File saved to: \(fileURL.path)")

        let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            // ✅ Prevent crash on iPad by setting sourceView
            activityVC.popoverPresentationController?.sourceView = rootVC.view
            activityVC.popoverPresentationController?.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
            activityVC.popoverPresentationController?.permittedArrowDirections = []

            rootVC.present(activityVC, animated: true, completion: nil)
        }
    } catch {
        print("❌ Error saving file: \(error.localizedDescription)")
    }
}



func saveFileToDocumentsTXT(filename: String, content: String) {
    let filenameWithExtension = filename.hasSuffix(".txt") ? filename : "\(filename).txt"
    
    guard let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
        print("❌ Unable to access Documents directory")
        return
    }

    let fileURL = documentsURL.appendingPathComponent(filenameWithExtension)
    let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
//    UIApplication.shared.windows.first?.rootViewController?.present(activityVC, animated: true, completion: nil)
    if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
       let rootVC = windowScene.windows.first?.rootViewController {
        rootVC.present(activityVC, animated: true, completion: nil)
    }


    do {
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        print("✅ File saved to: \(fileURL.path)")
    } catch {
        print("❌ Error saving file: \(error.localizedDescription)")
    }
}

func parseReportFromText(reportText: String) -> UserReport {
//    print("🧾 Raw reportText:\n\(reportText)")

    let lines = reportText.components(separatedBy: "\n")
    
    let username = lines.first(where: { $0.starts(with: "Name: ") })?.replacingOccurrences(of: "Name: ", with: "") ?? ""
    let password = lines.first(where: { $0.starts(with: "Phone Number: ") })?.replacingOccurrences(of: "Phone Number: ", with: "") ?? ""
    
    var vegetables: [String: Int] = [:]
    let vegetablePrices: [String: Int] = [:]
    let vegetableOrder: [String] = []
    
    var fruits: [String: Int] = [:]
    let fruitOrder: [String] = []
    
    var address = "No Delivery"
    var hasDelivery = false
    var finalPrice = 0
    var comments = ""

    for line in lines {
        switch true {
        case line.starts(with: "Address:"):
            address = line.replacingOccurrences(of: "Address: ", with: "").trimmingCharacters(in: .whitespaces)

        case line.starts(with: "Delivery:"):
            hasDelivery = line.replacingOccurrences(of: "Delivery: ", with: "").trimmingCharacters(in: .whitespaces) == "Yes"

        case line.starts(with: "Vegetables:"):
            let items = line.replacingOccurrences(of: "Vegetables: ", with: "").split(separator: ", ")
            for item in items {
                let parts = item.split(separator: ": ")
                if parts.count == 2 {
                    vegetables[String(parts[0])] = Int(parts[1]) ?? 0
                }
            }

        case line.starts(with: "Fruits:"):
            let items = line.replacingOccurrences(of: "Fruits: ", with: "").split(separator: ", ")
            for item in items {
                let parts = item.split(separator: ": ")
                if parts.count == 2 {
                    fruits[String(parts[0])] = Int(parts[1]) ?? 0
                }
            }

        case line.starts(with: "Total Price:"):
            finalPrice = Int(line.replacingOccurrences(of: "Total Price: $", with: "").trimmingCharacters(in: .whitespaces)) ?? 0

        case line.starts(with: "Notes:"):
            comments = line.replacingOccurrences(of: "Notes: ", with: "").trimmingCharacters(in: .whitespaces)
        default:
            break
        }
    }


    return UserReport(
        username: username,
        password: password,
        vegetableOrder: vegetableOrder,
        vegetables: vegetables,
        vegetablePrices: vegetablePrices,
        fruitOrder: fruitOrder,
        fruits: fruits,
        address: address,
        hasDelivery: hasDelivery,
        finalPrice: finalPrice,
        comments: comments
    )
}



func saveDataToFirebaseStorage(report: UserReport, onResult: @escaping (Bool) -> Void = { success in
    if success {
        print("Upload successful.")
    } else {
        print("Upload failed.")
    }
}) {
    // Build the file path: "WeeklyReports/userIDpassword"
    let filePath = "WeeklyReports/\(report.username)\(report.password)"

    // Convert the report data into bytes
    let reportData = report.description.data(using: .utf8) ?? Data()

    // Get a reference to the file in Firebase Storage
    let storageRef = Storage.storage().reference().child(filePath)

    // Start the upload process
    storageRef.putData(reportData, metadata: nil) { metadata, error in
        if let error = error {
            print("Error saving report: \(error.localizedDescription)")
            onResult(false)
        } else {
            print("Report saved successfully at \(filePath)")
            onResult(true)
        }
    }
}



struct LoginScreen: View {
    @ObservedObject var userViewModel: UserViewModel
//    @ObservedObject var discountViewModel: DiscountCodesViewModel
    @Binding var path: [Route]
    

    @State private var isUsernameFocused = false
    @State private var isPasswordFocused = false
    @State private var errorMessage: String? = nil
    @State private var navigateToAdmin = false
    @State private var navigateToVegetables = false

    let dummyUsername = "John Doe"
    let dummyVenmoHandle = "123-456-7890"
    init(userViewModel: UserViewModel, path: Binding<[Route]>) {
        self.userViewModel = userViewModel
        self._path = path

            // Set navigation bar appearance
            let appearance = UINavigationBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(Color.wpYellow)
            appearance.titleTextAttributes = [.foregroundColor: UIColor.black, .font: UIFont.boldSystemFont(ofSize: 20)]
            UINavigationBar.appearance().standardAppearance = appearance
            UINavigationBar.appearance().scrollEdgeAppearance = appearance
        }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                ZStack {
                    Color.customBackgroundColor
                        .ignoresSafeArea()
                    
                    VStack(spacing: 24) {
                        Spacer(minLength: 40)
                        
                        VStack(spacing: 20) {
                            // Username Field
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Name")
                                    .foregroundColor(Color.white)
                                    .font(.system(size: 16, weight: .semibold))
                                
                                TextField("John Doe", text: $userViewModel.username)
                                    .padding()
                                    .onChange(of: userViewModel.username) {
                                        userViewModel.username = userViewModel.username
                                    }
                                    .background(Color(.systemGray5))
                                    .cornerRadius(8)
                            }
                            
                            // Phone Number Field
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Phone Number")
                                    .foregroundColor(Color.white)
                                    .font(.system(size: 16, weight: .semibold))
                                
                                TextField("123-456-7890", text: $userViewModel.password)
                                    .keyboardType(.numberPad)
                                    .onChange(of: userViewModel.password) {
                                        let digits = userViewModel.password.filter { $0.isNumber }
                                        var formatted = ""
                                        for (index, char) in digits.enumerated() {
                                            if index == 3 || index == 6 {
                                                formatted.append("-")
                                            }
                                            if index < 10 {
                                                formatted.append(char)
                                            }
                                        }
                                        if formatted != userViewModel.password {
                                            userViewModel.password = formatted
                                        }
                                    }
                                    .padding()
                                    .background(Color(.systemGray5))
                                    .cornerRadius(8)
                            }

                            // Error Message
                            if let error = errorMessage {
                                Text(error)
                                    .foregroundColor(.red)
                                    .multilineTextAlignment(.center)
                            }

                            // Login Button
                            Button(action: login) {
                                Text("Login")
                                    .font(.system(size: 22, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.wpYellow)
                                    .foregroundColor(.black)
                                    .cornerRadius(10)
                            }
                            .padding()
                        }
                        .frame(maxWidth: 350)
                        .padding()

                        // App Logo
                        Image("wolfpack_ss")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(height: 250)
                            .padding(.top, 20)
                        
                        Spacer(minLength: 60)
                    }
                    .frame(minHeight: geometry.size.height)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Login")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.black)
                }
            }
        }
    }

    
    func login() {
        let username = userViewModel.username
        let password = userViewModel.password
        
        if username == "" || password.isEmpty {
            errorMessage = "Please enter both username and Phone Number."
            return
        }
        
        if password.count != 12 && (username != "Marc" || password != "111") {
            errorMessage = "Please enter a full phone number"
            return
        }

        if userViewModel.isWeekLocked && (username != "Marc" || password != "111") {
            errorMessage = "Ordering for this week is closed. \n Please come back next week."
            return
        }

        errorMessage = nil
//        let userId = username + password
//        discountViewModel.repository.userId = userId
//        discountViewModel.syncDiscountCodes()
        
        userViewModel.updateUsername(username)
        userViewModel.updatePassword(password)
        
        
        if username == "Marc" && password == "111" {
            path.append(.admin)
        } else {
            path.append(.vegetables)
        }
    }
}

struct AdminScreen: View {
    @ObservedObject var userViewModel: UserViewModel
    @StateObject private var mealsViewModel = MealsViewModel()
    @State private var showDialog = false
    @Environment(\.presentationMode) var presentationMode
    
    @State private var savedMenu: [Vegetable] = []
    @State private var savedFruitMenu: [Fruit] = []
    
    func resetWeek() {
        let storageRef = Storage.storage().reference().child("WeeklyReports")
        
        storageRef.listAll { result, error in
            if let error = error {
                print("Failed to list files: \(error.localizedDescription)")
                return
            }
            
            guard let result = result else {
                print("No files found in WeeklyReports")
                return
            }
            
            for item in result.items {
                item.delete { error in
                    if let error = error {
                        print("Failed to delete file: \(item.name), \(error.localizedDescription)")
                    } else {
                        print("Deleted file: \(item.name)")
                    }
                }
            }
        }
    }
    func loadMenu() {
        userViewModel.loadWeeklyMenu { menu in
            savedMenu = menu.map { item in
                Vegetable(
                    name: item.name,
                    description: item.description,
                    regularPrice: item.regularPrice.trimmingCharacters(in: .whitespaces),
                    smallPrice: item.smallPrice.trimmingCharacters(in: .whitespaces),
                    regularCalories: item.regularCalories.trimmingCharacters(in: .whitespaces),
                    smallCalories: item.smallCalories.trimmingCharacters(in: .whitespaces),
                    regularCarbs: item.regularCarbs.trimmingCharacters(in: .whitespaces),
                    smallCarbs: item.smallCarbs.trimmingCharacters(in: .whitespaces),
                    regularProtein: item.regularProtein.trimmingCharacters(in: .whitespaces),
                    smallProtein: item.smallProtein.trimmingCharacters(in: .whitespaces),
                    regularFat: item.regularFat.trimmingCharacters(in: .whitespaces),
                    smallFat: item.smallFat.trimmingCharacters(in: .whitespaces)
                )
            }
            userViewModel.buildVegOrder(from: savedMenu)
        }
    }
    func loadFruitMenu() {
        userViewModel.loadWeeklyFruitMenu { fruitMenu in
            savedFruitMenu = fruitMenu.map { item in
                Fruit(
                    name: item.name,
                    calories: item.calories.trimmingCharacters(in: .whitespaces),
                    carbs: item.carbs.trimmingCharacters(in: .whitespaces),
                    protein: item.protein.trimmingCharacters(in: .whitespaces),
                    fat: item.fat.trimmingCharacters(in: .whitespaces)
                )
            }
            userViewModel.buildFruitOrder(from: savedFruitMenu)
        }
    }
    
    func showFormatSelection(csv: String, txt: String) {
        let alert = UIAlertController(
            title: "Export Format",
            message: "Choose a file format to save the report",
            preferredStyle: .actionSheet
        )

        alert.addAction(UIAlertAction(title: "CSV", style: .default) { _ in
            saveFileToDocumentsCSV(filename: "weekly_report", content: csv)
        })

        alert.addAction(UIAlertAction(title: "TXT", style: .default) { _ in
            saveFileToDocumentsTXT(filename: "weekly_report", content: txt)
        })

        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            alert.popoverPresentationController?.sourceView = rootVC.view
            alert.popoverPresentationController?.sourceRect = CGRect(
                x: rootVC.view.bounds.midX,
                y: rootVC.view.bounds.midY,
                width: 0,
                height: 0
            )
            alert.popoverPresentationController?.permittedArrowDirections = []
            rootVC.present(alert, animated: true)
        }
    }

//    func migrateMealsFromStorageToFirestore() async {
//        let storageRef = Storage.storage().reference().child("meals")
//        let db = Firestore.firestore()
//
//        do {
//            let result = try await storageRef.listAll()
//
//            for item in result.items {
//                let data = try await item.data(maxSize: 2 * 1024 * 1024)
//
//                if let meal = try? JSONDecoder().decode(Vegetable.self, from: data) {
//
//                    let safeName = meal.name
//                        .replacingOccurrences(of: "/", with: "-")
//                        .replacingOccurrences(of: " ", with: "_")
//
//                    try db.collection("meals")
//                        .document(safeName)
//                        .setData(from: meal)
//
//                    print("✅ Migrated \(meal.name)")
//                }
//            }
//
//            print("🎉 Migration complete!")
//
//        } catch {
//            print("❌ Migration failed: \(error)")
//        }
//    }

    var body: some View {
        VStack {
            Spacer()
            
            VStack(spacing: 16) {
                Text("Welcome to the Admin Dashboard")
                    .font(.title2)
                    .multilineTextAlignment(.center)
                
                Group {
                    Button(action: {
                        if userViewModel.isWeekLocked {
                            userViewModel.unlockWeek()
                        } else {
                            userViewModel.lockWeek()
                        }
                    }) {
                        Text(userViewModel.isWeekLocked ? "Unlock Week" : "Lock Week")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .pink))
                    
                    //                    NavigationLink(destination: WeeklyMenuInputScreen(userViewModel: userViewModel)) {
                    //                        Text("Set Weekly Menu")
                    //                    }
                    NavigationLink(destination: SingleMealInputScreen(userViewModel: userViewModel)) {
                        Text("Add Meal")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .green))
                    
                    NavigationLink(
                        destination: MealSelectionScreen(mealsViewModel: mealsViewModel, userViewModel: userViewModel)
                    ) {
                        Text("Select Meals for Menu")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .orange))
                    
                    //                    NavigationLink(destination: MealListScreen(viewModel: mealsViewModel)) {
                    //                        Text("View / Edit Meals")
                    //                    }
//                    .buttonStyle(DashboardButtonStyle(color: .blue))
                    
                    NavigationLink(destination: WeeklyFruitInputScreen(userViewModel: userViewModel)) {
                        Text("Set Oats Menu")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .blue))
                    
                    Button(action: {
                        loadMenu()
                        loadFruitMenu()
                        generateWeeklyReportFromFirebase { allUserReports in
                            let csv = generateReportCSV(
                                userReports: allUserReports,
                                vegetableOrder: userViewModel.vegetableOrder,
                                fruitOrder: userViewModel.fruitOrder
                            )
                            
                            let txt = generateReportContent(
                                userReports: allUserReports,
                                vegetableOrder: userViewModel.vegetableOrder,
                                fruitOrder: userViewModel.fruitOrder
                            )
                            
                            showFormatSelection(csv: csv, txt: txt)
                            
                            //                            saveFileToDocuments(filename: "weekly_report", content: csv)
                            
                            //                            let reportContent = generateReportContent(
                            //                                userReports: allUserReports,
                            //                                vegetableOrder: userViewModel.vegetableOrder,
                            //                                fruitOrder: userViewModel.fruitOrder
                            //                            )
                            //                            saveFileToDocuments(filename: "weekly_report.txt", content: reportContent)
                        }
                    }) {
                        Text("Download Weekly Report")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .wpYellow))
                    
                    NavigationLink(destination: DiscountCodesScreen()) {
                        Text("Discount Codes")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .purple))
                    
                    NavigationLink(destination: SendPushNotificationScreen()) {
                        Text("Send Push Notification")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .teal))
                    
                    Button(action: {
                        showDialog = true
                    }) {
                        Text("Reset Week")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .red))
                    .alert(isPresented: $showDialog) {
                        Alert(
                            title: Text("Confirm Reset"),
                            message: Text("Are you sure you want to reset the week? This will clear all submission reports."),
                            primaryButton: .destructive(Text("Yes")) {
                                resetWeek()
                            },
                            secondaryButton: .cancel()
                        )
                    }
                    
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        Text("Logout")
                    }
                    .buttonStyle(DashboardButtonStyle(color: .gray))
                    .padding(.vertical, 16)
                }
            }
            .padding(.horizontal, 8)
            
            Spacer()
        }
//        .task {
//            await migrateMealsFromStorageToFirestore()
//        }
        .navigationBarTitle("Admin Dashboard", displayMode: .inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Admin Dashboard")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color.yellow)
            }
        }
    }
}

struct DashboardButtonStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 24, weight: .bold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(color)
            .cornerRadius(32)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
    }
}

func sendPushToAllUsers(message: String, completion: @escaping () -> Void) {
    let functions = Functions.functions()
    
    functions.httpsCallable("sendPushToAllUsers").call(["message": message]) { result, error in
        if let error = error {
            print("Error sending push: \(error.localizedDescription)")
        } else {
            print("Push sent successfully")
        }
        completion()
    }
}

struct SendPushNotificationScreen: View {
    @State private var message: String = ""
    @State private var isSending = false
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Send Push Notification")
                .font(.title2)
            
            TextField("Enter message...", text: $message)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding(.horizontal)
            
            Button(action: {
                sendNotification()
            }) {
                if isSending {
                    ProgressView()
                } else {
                    Text("Send")
                }
            }
            .buttonStyle(DashboardButtonStyle(color: .blue))
            .disabled(message.trimmingCharacters(in: .whitespaces).isEmpty || isSending)
            
            Spacer()
        }
        .padding()
    }
    
    func sendNotification() {
        guard !message.isEmpty else { return }
        isSending = true
        
        sendPushToAllUsers(message: message) {
            isSending = false
        }
    }
}

//struct WeeklyMenuInputScreen: View {
//    @ObservedObject var userViewModel: UserViewModel
//    @Environment(\.dismiss) var dismiss
//    
//    @State private var savedMenu: [Vegetable] = []
//    @State private var isLoading = true
//    
//    var body: some View {
//        Group {
//            if isLoading {
//                ProgressView("Loading Menu...")
//                    .frame(maxWidth: .infinity, maxHeight: .infinity)
//            } else {
//                ScrollView {
//                    VStack(spacing: 16) {
//                        Text("Set Weekly Menu")
//                            .font(.title)
//                            .bold()
//                            .underline()
//                            .multilineTextAlignment(.center)
//                        
//                        ForEach(savedMenu.indices, id: \.self) { i in
////                            let vegetable = savedMenu[i]
//                            VStack(alignment: .leading, spacing: 10) {
//                                Group {
//                                        Text("Meal \(i + 1) Name")
//                                        .fontWeight(.bold)
//                                        .frame(maxWidth: .infinity)
//                                        .multilineTextAlignment(.center)
//                                        TextField("", text: Binding(
//                                            get: { savedMenu[i].name },
//                                            set: { savedMenu[i].name = $0 }
//                                        ))
//                                        .textFieldStyle(.roundedBorder)
//                                        .multilineTextAlignment(.center)
//
//                                        Text("Meal \(i + 1) Description")
//                                        .fontWeight(.bold)
//                                        .frame(maxWidth: .infinity)
//                                        .multilineTextAlignment(.center)
//                                        TextField("", text: Binding(
//                                            get: { savedMenu[i].description },
//                                            set: { savedMenu[i].description = $0 }
//                                        ))
//                                        .textFieldStyle(.roundedBorder)
//                                        .multilineTextAlignment(.center)
//                                    }
//
//                                Group {
//                                    HStack {
//                                        VStack(alignment: .leading) {
//                                            Text("Small Price")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].smallPrice },
//                                                set: { savedMenu[i].smallPrice = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//
//                                        VStack(alignment: .leading) {
//                                            Text("Regular Price")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].regularPrice },
//                                                set: { savedMenu[i].regularPrice = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//                                    }
//                                }
//                                
//                                Group {
//                                    HStack {
//                                        VStack(alignment: . leading) {
//                                            Text("Small Calories")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].smallCalories },
//                                                set: { savedMenu[i].smallCalories = $0 }
//                                            ))
//                                            .keyboardType(.numberPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//                                        
//                                        VStack(alignment: .leading) {
//                                            Text("Regular Calories")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].regularCalories },
//                                                set: { savedMenu[i].regularCalories = $0 }
//                                            ))
//                                            .keyboardType(.numberPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//                                    }
//                                }
//                                
//                                Group {
//                                    HStack {
//                                        VStack(alignment: .leading) {
//                                            Text("Small Carbs")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].smallCarbs },
//                                                set: { savedMenu[i].smallCarbs = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//
//                                        VStack(alignment: .leading) {
//                                            Text("Regular Carbs")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].regularCarbs },
//                                                set: { savedMenu[i].regularCarbs = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//                                    }
//                                }
//                                Group {
//                                    HStack {
//                                        VStack(alignment: .leading) {
//                                            Text("Small Protein")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].smallProtein },
//                                                set: { savedMenu[i].smallProtein = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//
//                                        VStack(alignment: .leading) {
//                                            Text("Regular Protein")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].regularProtein },
//                                                set: { savedMenu[i].regularProtein = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//                                    }
//                                }
//                                
//                                Group {
//                                    HStack {
//                                        VStack(alignment: .leading) {
//                                            Text("Small Fats")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].smallFat },
//                                                set: { savedMenu[i].smallFat = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//
//                                        VStack(alignment: .leading) {
//                                            Text("Regular Fats")
//                                                .fontWeight(.bold)
//                                                .frame(maxWidth: .infinity)
//                                                .multilineTextAlignment(.center)
//                                            TextField("", text: Binding(
//                                                get: { savedMenu[i].regularFat },
//                                                set: { savedMenu[i].regularFat = $0 }
//                                            ))
//                                            .keyboardType(.decimalPad)
//                                            .textFieldStyle(.roundedBorder)
//                                            .multilineTextAlignment(.center)
//                                        }
//                                    }
//                                }
//                            }
//                            .padding()
//                            .background(Color(.systemGray5))
//                            .cornerRadius(12)
//                        }
//
//                        Button("Save") {
//                            userViewModel.saveWeeklyMenu(savedMenu)
//                            dismiss()
//                        }
//                        .font(.system(size: 20, weight: .semibold))
//                        .frame(maxWidth: .infinity)
//                        .padding()
//                        .background(Color.blue)
//                        .foregroundColor(.white)
//                        .cornerRadius(12)
//
//                        Button("Reset Menu") {
//                            userViewModel.resetWeeklyMenu()
//                            savedMenu = userViewModel.getDefaultMenu()
//                        }
//                        .font(.system(size: 20, weight: .semibold))
//                        .frame(maxWidth: .infinity)
//                        .padding()
//                        .background(Color.red)
//                        .foregroundColor(.white)
//                        .cornerRadius(12)
//                    }
//                    .padding()
//                }
//            }
//        }
//        .onAppear {
//            userViewModel.loadWeeklyMenu { menu in
//                if menu.isEmpty {
//                    savedMenu = userViewModel.getDefaultMenu()
//                } else {
//                    savedMenu = menu
//                }
//                isLoading = false
//            }
//        }
//    }
//}

struct SingleMealInputScreen: View {
    @ObservedObject var userViewModel: UserViewModel
    @Environment(\.dismiss) var dismiss
    
    @State private var meal = Vegetable(
        name: "",
        description: "",
        regularPrice: "",
        smallPrice: "",
        regularCalories: "",
        smallCalories: "",
        regularCarbs: "",
        smallCarbs: "",
        regularProtein: "",
        smallProtein: "",
        regularFat: "",
        smallFat: ""
    )
    
    @State private var isSaving = false
    @State private var saveMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
//                Text("Add New Meal")
//                    .font(.title)
//                    .bold()
//                    .underline()
//                    .multilineTextAlignment(.center)
//                    .padding(.vertical,12)

                Group {
                    Text("Meal Name")
                        .fontWeight(.bold)
                    TextField("", text: $meal.name)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.center)

                    VStack(alignment: .leading) {
                        Text("Description")
                            .fontWeight(.bold)
                            .frame(maxWidth: .infinity, alignment: .center)

                        TextEditor(text: $meal.description)
                            .font(.system(size: 16))
                            .padding(0)
                            .frame(minHeight: 36)
                            .background(Color(UIColor.systemBackground))
                            .cornerRadius(8)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.gray.opacity(0.2)))
                    }
                }

                Group {
                    HStack {
                        VStack {
                            Text("Small Price").fontWeight(.bold)
                            TextField("", text: $meal.smallPrice)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                        VStack {
                            Text("Regular Price").fontWeight(.bold)
                            TextField("", text: $meal.regularPrice)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                    }

                    HStack {
                        VStack {
                            Text("Small Calories").fontWeight(.bold)
                            TextField("", text: $meal.smallCalories)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                        VStack {
                            Text("Regular Calories").fontWeight(.bold)
                            TextField("", text: $meal.regularCalories)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                    }
                    
                    HStack {
                        VStack {
                            Text("Small Carbs").fontWeight(.bold)
                            TextField("", text: $meal.smallCarbs)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                        VStack {
                            Text("Regular Carbs").fontWeight(.bold)
                            TextField("", text: $meal.regularCarbs)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                    }
                    
                    HStack {
                        VStack {
                            Text("Small Protein").fontWeight(.bold)
                            TextField("", text: $meal.smallProtein)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                        VStack {
                            Text("Regular Protein").fontWeight(.bold)
                            TextField("", text: $meal.regularProtein)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                    }
                    
                    HStack {
                        VStack {
                            Text("Small Fat").fontWeight(.bold)
                            TextField("", text: $meal.smallFat)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                        VStack {
                            Text("Regular Fat").fontWeight(.bold)
                            TextField("", text: $meal.regularFat)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                        }
                    }
                }

                Button {
                    isSaving = true
                    userViewModel.saveMealToFirestore(meal) { success in
                        isSaving = false
                        saveMessage = success ? "✅ Meal saved successfully!" : "❌ Failed to save meal."
                        if success { dismiss() }
                    }
                } label: {
                    Text(isSaving ? "Saving..." : "Save Meal")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }
                .disabled(meal.name.isEmpty || isSaving)
                .padding(.top,24)
                
                if let saveMessage = saveMessage {
                    Text(saveMessage)
                        .foregroundColor(saveMessage.contains("✅") ? .green : .red)
                        .padding(.top, 4)
                }
            }
            .padding()
        }
        .navigationBarTitle("Meal Details", displayMode: .inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Meal Details")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color.yellow)
            }
        }
    }
}

@MainActor
class MealsViewModel: ObservableObject {
    @Published var meals: [Vegetable] = []

    private let db = Firestore.firestore()

    func fetchMeals() async {
        do {
            let snapshot = try await db.collection("meals")
                .order(by: "name")
                .getDocuments()

            meals = snapshot.documents.compactMap {
                try? $0.data(as: Vegetable.self)
            }

        } catch {
            print("❌ Error fetching meals: \(error)")
        }
    }

    func loadMeal(named name: String) async -> Vegetable? {
        let safeName = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "_")

        do {
            let doc = try await db.collection("meals")
                .document(safeName)
                .getDocument()

            return try doc.data(as: Vegetable.self)
        } catch {
            print("❌ Error loading meal: \(error)")
            return nil
        }
    }

    func deleteMeal(named name: String) async {
        let safeName = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "_")

        try? await db.collection("meals")
            .document(safeName)
            .delete()
    }
    
    func updateMeal(_ meal: Vegetable) async {
        let safeName = meal.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "_")

        do {
            try db.collection("meals")
                .document(safeName)
                .setData(from: meal)
            
            // optional: refresh list
            await fetchMeals()
            
        } catch {
            print("❌ Error updating meal: \(error)")
        }
    }
}


struct MealSelectionScreen: View {
    @ObservedObject var mealsViewModel: MealsViewModel
    @ObservedObject var userViewModel: UserViewModel
    
    @State private var selectedMeals: [Vegetable] = []
    @State private var selectedMealForDetails: Vegetable?
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack {
            List(mealsViewModel.meals) { meal in
                HStack {
                    Button {
                        selectedMealForDetails = meal
                    } label: {
                        Text(meal.name)
                            .foregroundColor(.blue)
                            .underline()
                    }
                    
                    Spacer()
                    
                    Button {
                        toggleSelection(meal)
                    } label: {
                        if selectedMeals.contains(where: { $0.id == meal.id }) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                        } else {
                            Image(systemName: "circle")
                        }
                    }
                    .disabled(
                        selectedMeals.count >= 4 &&
                        !selectedMeals.contains(where: { $0.id == meal.id })
                    )
                }
            }
            
            Text("Selected: \(selectedMeals.count)/4")
                .font(.subheadline)
            
            Button("Save Selection") {
                Task {
                    userViewModel.selectedMenuMeals = selectedMeals
                    await userViewModel.saveSelectedMenu(selectedMeals)
                    dismiss()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedMeals.count != 4)
            .padding()
        }
        .sheet(item: $selectedMealForDetails) { meal in
            MealDetailView(meal: meal, viewModel: mealsViewModel)
        }
        .navigationTitle("Select 4 Meals")
        .task {
            await mealsViewModel.fetchMeals()
        }
    }

    private func toggleSelection(_ meal: Vegetable) {
        if let index = selectedMeals.firstIndex(where: { $0.id == meal.id }) {
            selectedMeals.remove(at: index)
        } else if selectedMeals.count < 4 {
            selectedMeals.append(meal)
        }
    }
}

struct MealDetailView: View {
    let meal: Vegetable
    @ObservedObject var viewModel: MealsViewModel
    
    @Environment(\.dismiss) var dismiss
    @State private var showEdit = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    
                    Text(meal.name)
                        .font(.title)
                        .bold()
                    
                    Text(meal.description)
                        .font(.body)
                    
                    Divider()
                    
                    Group {
                        Text("Regular Price: \(meal.regularPrice)")
                        Text("Small Price: \(meal.smallPrice)")
                        
                        Text("Regular Calories: \(meal.regularCalories)")
                        Text("Small Calories: \(meal.smallCalories)")
                        
                        Text("Regular Carbs: \(meal.regularCarbs)")
                        Text("Small Carbs: \(meal.smallCarbs)")
                        
                        Text("Regular Protein: \(meal.regularProtein)")
                        Text("Small Protein: \(meal.smallProtein)")
                        
                        Text("Regular Fat: \(meal.regularFat)")
                        Text("Small Fat: \(meal.smallFat)")
                    }
                    .font(.subheadline)
                }
                .padding()
            }
            .navigationTitle("Meal Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Back") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Edit") {
                        showEdit = true
                    }
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            MealEditView(meal: meal, viewModel: viewModel)
        }
    }
}

struct WeeklyFruitInputScreen: View {
    @ObservedObject var userViewModel: UserViewModel
    @Environment(\.dismiss) var dismiss
    
    @State private var hideOats: Bool = false
    @State private var savedMenu: [Fruit] = []
    @State private var isLoading = true
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading Menu...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        Text("Set Oats Menu")
                            .font(.title)
                            .bold()
                            .underline()
                            .multilineTextAlignment(.center)
                        
                        Toggle(isOn: $hideOats) {
                            Text("Hide Oats")
                                .font(.system(size: 22, weight: .bold))
                        }
                        .toggleStyle(.automatic)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 64)
                        .onChange(of: hideOats) { _, newValue in
                            userViewModel.setHideOats(newValue)
                        }
                        
                        ForEach(savedMenu.indices, id: \.self) { i in
//                            let fruit = savedMenu[i]
                            VStack(alignment: .leading, spacing: 6) {
                                Group {
                                    Text("Oats \(i + 1) Name")
                                        .fontWeight(.bold)
                                        .frame(maxWidth: .infinity)
                                        .multilineTextAlignment(.center)
                                    TextField("", text: Binding(
                                        get: { savedMenu[i].name },
                                        set: { savedMenu[i].name = $0 }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .frame(maxWidth: .infinity)
                                    .multilineTextAlignment(.center)
                                }
                                
                                Group {
                                    HStack {
                                        VStack(alignment: . leading) {
                                            Text("Calories")
                                                .fontWeight(.bold)
                                                .frame(maxWidth: .infinity)
                                                .multilineTextAlignment(.center)
                                            TextField("", text: Binding(
                                                get: { savedMenu[i].calories },
                                                set: { savedMenu[i].calories = $0 }
                                            ))
                                            .keyboardType(.numberPad)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(maxWidth: .infinity)
                                            .multilineTextAlignment(.center)
                                        }
                                    }
                                }
                                
                                Group {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text("Carbs")
                                                .fontWeight(.bold)
                                                .frame(maxWidth: .infinity)
                                                .multilineTextAlignment(.center)
                                            TextField("", text: Binding(
                                                get: { savedMenu[i].carbs },
                                                set: { savedMenu[i].carbs = $0 }
                                            ))
                                            .keyboardType(.decimalPad)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(maxWidth: .infinity)
                                            .multilineTextAlignment(.center)
                                        }
                                    }
                                }
                                Group {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text("Protein")
                                                .fontWeight(.bold)
                                                .frame(maxWidth: .infinity)
                                                .multilineTextAlignment(.center)
                                            TextField("", text: Binding(
                                                get: { savedMenu[i].protein },
                                                set: { savedMenu[i].protein = $0 }
                                            ))
                                            .keyboardType(.decimalPad)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(maxWidth: .infinity)
                                            .multilineTextAlignment(.center)
                                        }
                                    }
                                }
                                
                                Group {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text("Fats")
                                                .fontWeight(.bold)
                                                .frame(maxWidth: .infinity)
                                                .multilineTextAlignment(.center)
                                            TextField("", text: Binding(
                                                get: { savedMenu[i].fat },
                                                set: { savedMenu[i].fat = $0 }
                                            ))
                                            .keyboardType(.decimalPad)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(maxWidth: .infinity)
                                            .multilineTextAlignment(.center)
                                        }
                                    }
                                }
                            }
                            .padding()
                            .background(Color(.systemGray5))
                            .cornerRadius(12)
                        }
                        .padding(.vertical, 8)

                        Button("Save") {
                            userViewModel.saveWeeklyFruitMenu(savedMenu)
                            dismiss()
                        }
                        .font(.system(size: 20, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)

                        Button("Reset Menu") {
                            userViewModel.resetWeeklyFruitMenu()
                            savedMenu = userViewModel.getDefaultFruitMenu()
                        }
                        .font(.system(size: 20, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.red)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .padding()
                }
            }
        }
        .onAppear {
            userViewModel.loadWeeklyFruitMenu { menu in
                if menu.isEmpty {
                    savedMenu = userViewModel.getDefaultFruitMenu()
                } else {
                    savedMenu = menu
                }
                isLoading = false
            }
            userViewModel.loadHideOats { hidden in
                hideOats = hidden
            }
        }
    }
}

struct MealEditView: View {
    @Environment(\.dismiss) var dismiss
    
    @ObservedObject var viewModel: MealsViewModel
    @State private var meal: Vegetable
    @State private var isSaving = false

    init(meal: Vegetable, viewModel: MealsViewModel) {
        self.viewModel = viewModel
        _meal = State(initialValue: meal)
    }

    var body: some View {
        NavigationView {
            Form {
                
                Section(header: Text("Basic Info")) {
                    labeledField("Name", text: $meal.name)
                    labeledField("Description", text: $meal.description)
                }
                
                Section(header: Text("Pricing")) {
                    labeledField("Regular Price", text: $meal.regularPrice)
                    labeledField("Small Price", text: $meal.smallPrice)
                }
                
                Section(header: Text("Calories")) {
                    labeledField("Regular Calories", text: $meal.regularCalories)
                    labeledField("Small Calories", text: $meal.smallCalories)
                }
                
                Section(header: Text("Carbs")) {
                    labeledField("Regular Carbs", text: $meal.regularCarbs)
                    labeledField("Small Carbs", text: $meal.smallCarbs)
                }
                
                Section(header: Text("Protein")) {
                    labeledField("Regular Protein", text: $meal.regularProtein)
                    labeledField("Small Protein", text: $meal.smallProtein)
                }
                
                Section(header: Text("Fat")) {
                    labeledField("Regular Fat", text: $meal.regularFat)
                    labeledField("Small Fat", text: $meal.smallFat)
                }
            }
            .navigationTitle("Edit Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        save()
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                        }
                    }
                }
            }
        }
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundColor(.gray)
            TextField(label, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func save() {
        isSaving = true
        
        Task {
            await viewModel.updateMeal(meal)
            isSaving = false
            dismiss()
        }
    }
}

struct DiscountCodesScreen: View {
    @StateObject private var viewModel = DiscountCodesViewModel()

    @State private var code = ""
    @State private var percent = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("Manage Discount Codes")
                .font(.title2)
                .bold()

            TextField("Discount Code", text: $code)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .foregroundColor(Color.primary)

            TextField("Discount Percent", text: $percent)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .keyboardType(.numberPad)
                .foregroundColor(Color.primary)

            Button("Add Code") {
                if let value = Int(percent), !code.isEmpty {
                    viewModel.addDiscount(code: code, value: value)
                    code = ""
                    percent = ""
                }
            }
            .padding()
            .background(Color.green)
            .foregroundColor(.white)
            .cornerRadius(8)

            List {
                ForEach(viewModel.discountMap.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                    HStack {
                        Text("\(key): \(value)%")
                        Spacer()
                        Button("Remove") {
                            viewModel.removeDiscount(code: key)
                        }
                        .foregroundColor(.red)
                    }
                }
            }
        }
        .padding()
        .onAppear {
            viewModel.loadDiscounts()
        }
    }
}

class DiscountCodesViewModel: ObservableObject {
    @Published var discountMap: [String: Int] = [:]
    private let repo = DiscountCodesRepository()

    func loadDiscounts() {
        Task {
            self.discountMap = await repo.load()
        }
    }

    func addDiscount(code: String, value: Int) {
        discountMap[code] = value
        Task {
            await repo.save(discountMap)
        }
    }

    func removeDiscount(code: String) {
        discountMap.removeValue(forKey: code)
        Task {
            await repo.save(discountMap)
        }
    }
}

class DiscountCodesRepository {
    private let storageRef = Storage.storage().reference().child("MarcAdmin/discountCodes.json")

    func save(_ map: [String: Int]) async {
        do {
            let json = try JSONSerialization.data(withJSONObject: map)
            _ = try await storageRef.putDataAsync(json)
        } catch {
            print("❌ Save error: \(error.localizedDescription)")
        }
    }

    func load() async -> [String: Int] {
        do {
            let data: Data = try await withCheckedThrowingContinuation { continuation in
                storageRef.getData(maxSize: 1_000_000) { data, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else if let data = data {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(returning: Data())
                    }
                }
            }

            let json = try JSONSerialization.jsonObject(with: data) as? [String: Int]
            return json ?? [:]

        } catch {
            print("❌ Load error: \(error.localizedDescription)")
            return [:]
        }
    }
}

struct DismissKeyboardOnTap: ViewModifier {
    func body(content: Content) -> some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    UIApplication.shared.endEditing()
                }
            content
        }
    }
}

extension View {
    func dismissKeyboardOnTap() -> some View {
        modifier(DismissKeyboardOnTap())
    }
}


struct LoadingView: View {
    @State private var scale: CGFloat = 2.0
    let imageName = "wolfpack_ss" // Add to Assets.xcassets

    var body: some View {
        ZStack {
//            Color.customBackgroundColor.ignoresSafeArea()
            Color(UIColor.systemBackground).ignoresSafeArea()

            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(width: 100)
                .scaleEffect(scale)
                .onAppear {
                    withAnimation(
                        Animation.linear(duration: 0.5)
                            .repeatForever(autoreverses: true)
                    ) {
                        scale = 1.5
                    }
                }
        }
    }
}


struct VegetablesScreen: View {
    @ObservedObject var userViewModel: UserViewModel
    
    @Binding var path: [Route]
    
    // States to track existing data, loading, and saved menu
    @State private var existingData: Bool = false
    @State private var vegetableCounts: [String] = []
    @State private var savedMenu: [Vegetable] = []
    @State private var isLoading: Bool = false
    @State private var navigateToFruits = false
    @FocusState private var isTextEditorFocused: Bool
    
    // Vegetable counts as Strings (for TextFields)
    @State private var carrotLargeCount: String = ""
    @State private var carrotSmallCount: String = ""
    @State private var broccoliLargeCount: String = ""
    @State private var broccoliSmallCount: String = ""
    @State private var spinachLargeCount: String = ""
    @State private var spinachSmallCount: String = ""
    @State private var potatoLargeCount: String = ""
    @State private var potatoSmallCount: String = ""
    
    @State private var carrotLargeExtra: Bool = false
    @State private var carrotSmallExtra: Bool = false
    @State private var broccoliLargeExtra: Bool = false
    @State private var broccoliSmallExtra: Bool = false
    @State private var spinachLargeExtra: Bool = false
    @State private var spinachSmallExtra: Bool = false
    @State private var potatoLargeExtra: Bool = false
    @State private var potatoSmallExtra: Bool = false

    @State private var hideOats: Bool = false
    @State private var userComments: String = ""
    @State private var bonusComments: String = ""
    @State private var bonusPrice: Int = 0
    
    @State private var showDeliveryDialog = false
    @State private var deliveryAddress = ""
    
    // Vegetable counts as Strings (for TextFields)
    @State private var appleLargeCount: String = ""
    @State private var bananaLargeCount: String = ""
    @State private var orangeLargeCount: String = ""

    
    @State private var userCode: String = ""
    @State private var userDiscount: Int = 0
    @State private var toastMessage: String = ""
    @State private var showToast: Bool = false
    @State private var discountMap: [String: Int] = [:]
    @State private var report: UserReport? = nil
    
    var storageRef: StorageReference {
        Storage.storage().reference().child("WeeklyReports/\(userViewModel.username)\(userViewModel.password)")
    }

    func loadMenu() {
        userViewModel.loadWeeklyMenu { menu in
            savedMenu = menu.map { item in
                Vegetable(
                    name: item.name,
                    description: item.description,
                    regularPrice: item.regularPrice.trimmingCharacters(in: .whitespaces),
                    smallPrice: item.smallPrice.trimmingCharacters(in: .whitespaces),
                    regularCalories: item.regularCalories.trimmingCharacters(in: .whitespaces),
                    smallCalories: item.smallCalories.trimmingCharacters(in: .whitespaces),
                    regularCarbs: item.regularCarbs.trimmingCharacters(in: .whitespaces),
                    smallCarbs: item.smallCarbs.trimmingCharacters(in: .whitespaces),
                    regularProtein: item.regularProtein.trimmingCharacters(in: .whitespaces),
                    smallProtein: item.smallProtein.trimmingCharacters(in: .whitespaces),
                    regularFat: item.regularFat.trimmingCharacters(in: .whitespaces),
                    smallFat: item.smallFat.trimmingCharacters(in: .whitespaces)
                )
            }
            userViewModel.buildVegOrder(from: savedMenu)
            isLoading = false
        }
    }
    
    func loadUserReport() {
        storageRef.getMetadata { metadata, error in
            guard error == nil else {
                print("No report found: WeeklyReports/\(userViewModel.username)\(userViewModel.password)")
                return
            }
            
            existingData = true
            storageRef.getData(maxSize: Int64.max) { data, error in
                guard let data = data, error == nil else {
                    print("Failed to download report: \(error?.localizedDescription ?? "Unknown error")")
                    return
                }
                
                let fileContent = String(decoding: data, as: UTF8.self)
                
                let lines = fileContent.split(separator: "\n").map(String.init)
                for line in lines {
                    if line.starts(with: "Vegetables:") {
                        print("Veggies \(line)")
                        let vegEntries = line.replacingOccurrences(of: "Vegetables: ", with: "").split(separator: ", ")
                        vegetableCounts = vegEntries.map { entry in
                            let parts = entry.split(separator: ": ")
                            return parts.count > 1 ? String(parts[1]) : ""
                        }
//                        print(vegEntries)
                    }
                    
                    if line.starts(with: "Notes:") {
                        let commentA = line.replacingOccurrences(of: "Notes: ", with: "").trimmingCharacters(in: .whitespaces)
                        print(commentA)
                        if !commentA.isEmpty {
                            let extraIndex = commentA.range(of: ";Extra")?.lowerBound
                            let discountIndex = commentA.range(of: ";Used Discount")?.lowerBound
                            let startIndex = min(extraIndex ?? commentA.endIndex, discountIndex ?? commentA.endIndex)
                            
                            if startIndex == commentA.startIndex {
                                userComments = ""
                            } else if startIndex == commentA.endIndex {
                                userComments = commentA.replacingOccurrences(of: ";", with: "")
                            } else {
                                userComments = String(commentA[..<startIndex]).replacingOccurrences(of: ";", with: "")
                            }
                        }
                    }
                }
                
                // Map counts
                if vegetableCounts.count >= 8 {
                    carrotLargeCount = vegetableCounts[0]
                    carrotSmallCount = vegetableCounts[1]
                    broccoliLargeCount = vegetableCounts[2]
                    broccoliSmallCount = vegetableCounts[3]
                    spinachLargeCount = vegetableCounts[4]
                    spinachSmallCount = vegetableCounts[5]
                    potatoLargeCount = vegetableCounts[6]
                    potatoSmallCount = vegetableCounts[7]
                }
            }
        }
    }
    
    private func addVegetablesAndExtras() {
        userViewModel.addVegetable(name: "\(savedMenu[0].name) (Regular)", count: Int(carrotLargeCount) ?? 0, price: Int(savedMenu[0].regularPrice) ?? 10)
        userViewModel.addVegetable(name: "\(savedMenu[0].name) (Small)", count: Int(carrotSmallCount) ?? 0, price: Int(savedMenu[0].smallPrice) ?? 8)
        
        userViewModel.addVegetable(name: "\(savedMenu[1].name) (Regular)", count: Int(broccoliLargeCount) ?? 0, price: Int(savedMenu[1].regularPrice) ?? 10)
        userViewModel.addVegetable(name: "\(savedMenu[1].name) (Small)", count: Int(broccoliSmallCount) ?? 0, price: Int(savedMenu[1].smallPrice) ?? 8)
        
        userViewModel.addVegetable(name: "\(savedMenu[2].name) (Regular)", count: Int(spinachLargeCount) ?? 0, price: Int(savedMenu[2].regularPrice) ?? 10)
        userViewModel.addVegetable(name: "\(savedMenu[2].name) (Small)", count: Int(spinachSmallCount) ?? 0, price: Int(savedMenu[2].smallPrice) ?? 8)
        
        userViewModel.addVegetable(name: "\(savedMenu[3].name) (Regular)", count: Int(potatoLargeCount) ?? 0, price: Int(savedMenu[3].regularPrice) ?? 10)
        userViewModel.addVegetable(name: "\(savedMenu[3].name) (Small)", count: Int(potatoSmallCount) ?? 0, price: Int(savedMenu[3].smallPrice) ?? 8)
        
        // Handle extras
        if carrotLargeExtra { addExtra("Regular", veg: savedMenu[0], count: carrotLargeCount) }
        if carrotSmallExtra { addExtra("Small", veg: savedMenu[0], count: carrotSmallCount) }
        if broccoliLargeExtra { addExtra("Regular", veg: savedMenu[1], count: broccoliLargeCount) }
        if broccoliSmallExtra { addExtra("Small", veg: savedMenu[1], count: broccoliSmallCount) }
        if spinachLargeExtra { addExtra("Regular", veg: savedMenu[2], count: spinachLargeCount) }
        if spinachSmallExtra { addExtra("Small", veg: savedMenu[2], count: spinachSmallCount) }
        if potatoLargeExtra { addExtra("Regular", veg: savedMenu[3], count: potatoLargeCount) }
        if potatoSmallExtra { addExtra("Small", veg: savedMenu[3], count: potatoSmallCount) }
        
        userViewModel.extraCost(bonusPrice)
        
        let fullComments = userComments.isEmpty ? bonusComments : ";\(userComments)\(bonusComments)"
        userViewModel.updateComments(fullComments)
    }

    private func addExtra(_ size: String, veg: Vegetable, count: String) {
        let c = Int(count) ?? 0
        bonusPrice += c * 2
        bonusComments += ";Extra Protein on \(veg.name) (\(size)) (\(c) Count)"
    }

    
    var body: some View {
        ZStack {
            if savedMenu.count >= 4 {
                VStack(spacing: 0) {
                    VStack {
                        Text("Menu")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.wpYellow)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.black)
                    }
                    .frame(maxWidth: .infinity)
                    .background(Color.black)
                    .ignoresSafeArea(edges: .top) // extend the background into the notch
                    .padding(.top, 20)
                        
                    ScrollView {
                        VStack(spacing: 16) {
                            
                            VegetableRow(
                                name: savedMenu[0].name,
                                description: savedMenu[0].description,
                                regularPrice: Int(savedMenu[0].regularPrice) ?? 10,
                                regularCalories: Int(savedMenu[0].regularCalories) ?? 0,
                                regularCarbs: Int(savedMenu[0].regularCarbs) ?? 0,
                                regularProtein: Int(savedMenu[0].regularProtein) ?? 0,
                                regularFat: Int(savedMenu[0].regularFat) ?? 0,
                                smallPrice: Int(savedMenu[0].smallPrice) ?? 6,
                                smallCalories: Int(savedMenu[0].smallCalories) ?? 0,
                                smallCarbs: Int(savedMenu[0].smallCarbs) ?? 0,
                                smallProtein: Int(savedMenu[0].smallProtein) ?? 0,
                                smallFat: Int(savedMenu[0].smallFat) ?? 0,
                                largeCount: $carrotLargeCount,
                                smallCount: $carrotSmallCount,
                                onPriceChange: { bonusPrice += $0 },
                                onPriceChangeSmall: { bonusPrice += $0 },
                                onLargeCommentUpdate: { bonusComments += $0 },
                                onSmallCommentUpdate: { bonusComments += $0 },
                                isLargeExtra: $carrotLargeExtra,
                                isSmallExtra: $carrotSmallExtra
                            )
                            
                            VegetableRow(
                                name: savedMenu[1].name,
                                description: savedMenu[1].description,
                                regularPrice: Int(savedMenu[1].regularPrice) ?? 10,
                                regularCalories: Int(savedMenu[1].regularCalories) ?? 0,
                                regularCarbs: Int(savedMenu[1].regularCarbs) ?? 0,
                                regularProtein: Int(savedMenu[1].regularProtein) ?? 0,
                                regularFat: Int(savedMenu[1].regularFat) ?? 0,
                                smallPrice: Int(savedMenu[1].smallPrice) ?? 6,
                                smallCalories: Int(savedMenu[1].smallCalories) ?? 0,
                                smallCarbs: Int(savedMenu[1].smallCarbs) ?? 0,
                                smallProtein: Int(savedMenu[1].smallProtein) ?? 0,
                                smallFat: Int(savedMenu[1].smallFat) ?? 0,
                                largeCount: $broccoliLargeCount,
                                smallCount: $broccoliSmallCount,
                                onPriceChange: { bonusPrice += $0 },
                                onPriceChangeSmall: { bonusPrice += $0 },
                                onLargeCommentUpdate: { bonusComments += $0 },
                                onSmallCommentUpdate: { bonusComments += $0 },
                                isLargeExtra: $broccoliLargeExtra,
                                isSmallExtra: $broccoliSmallExtra
                            )
                            
                            VegetableRow(
                                name: savedMenu[2].name,
                                description: savedMenu[2].description,
                                regularPrice: Int(savedMenu[2].regularPrice) ?? 10,
                                regularCalories: Int(savedMenu[2].regularCalories) ?? 0,
                                regularCarbs: Int(savedMenu[2].regularCarbs) ?? 0,
                                regularProtein: Int(savedMenu[2].regularProtein) ?? 0,
                                regularFat: Int(savedMenu[2].regularFat) ?? 0,
                                smallPrice: Int(savedMenu[2].smallPrice) ?? 6,
                                smallCalories: Int(savedMenu[2].smallCalories) ?? 0,
                                smallCarbs: Int(savedMenu[2].smallCarbs) ?? 0,
                                smallProtein: Int(savedMenu[2].smallProtein) ?? 0,
                                smallFat: Int(savedMenu[2].smallFat) ?? 0,
                                largeCount: $spinachLargeCount,
                                smallCount: $spinachSmallCount,
                                onPriceChange: { bonusPrice += $0 },
                                onPriceChangeSmall: { bonusPrice += $0 },
                                onLargeCommentUpdate: { bonusComments += $0 },
                                onSmallCommentUpdate: { bonusComments += $0 },
                                isLargeExtra: $spinachLargeExtra,
                                isSmallExtra: $spinachSmallExtra
                            )
                            
                            VegetableRow(
                                name: savedMenu[3].name,
                                description: savedMenu[3].description,
                                regularPrice: Int(savedMenu[3].regularPrice) ?? 10,
                                regularCalories: Int(savedMenu[3].regularCalories) ?? 0,
                                regularCarbs: Int(savedMenu[3].regularCarbs) ?? 0,
                                regularProtein: Int(savedMenu[3].regularProtein) ?? 0,
                                regularFat: Int(savedMenu[3].regularFat) ?? 0,
                                smallPrice: Int(savedMenu[3].smallPrice) ?? 6,
                                smallCalories: Int(savedMenu[3].smallCalories) ?? 0,
                                smallCarbs: Int(savedMenu[3].smallCarbs) ?? 0,
                                smallProtein: Int(savedMenu[3].smallProtein) ?? 0,
                                smallFat: Int(savedMenu[3].smallFat) ?? 0,
                                largeCount: $potatoLargeCount,
                                smallCount: $potatoSmallCount,
                                onPriceChange: { bonusPrice += $0 },
                                onPriceChangeSmall: { bonusPrice += $0 },
                                onLargeCommentUpdate: { bonusComments += $0 },
                                onSmallCommentUpdate: { bonusComments += $0 },
                                isLargeExtra: $potatoLargeExtra,
                                isSmallExtra: $potatoSmallExtra
                            )
                            
                            //                            TextField("Comments/Allergies/Requests", text: $userComments)
                            //                                .cornerRadius(8)
                            //                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            
                            ZStack(alignment: .topLeading) {
                                // TextEditor
                                TextEditor(text: $userComments)
                                    .padding(8)
                                    .frame(height: 100)
                                    .background(Color(UIColor.systemBackground))
                                    .cornerRadius(8)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.gray.opacity(0.5), lineWidth: 1)
                                    )
                                    .focused($isTextEditorFocused)
                                
                                // Placeholder
                                if userComments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isTextEditorFocused {
                                    Text("Comments/Allergies/Requests")
                                        .foregroundColor(.gray)
                                        .padding(.horizontal, 12)
                                        .padding(.top, 16)
                                }
                            }
                            
                            if hideOats {
                                // Show discount code + Submit flow
                                VStack(spacing: 20) {
                                    HStack(alignment: .center, spacing: 16) {
                                        TextField("Discount Code", text: $userCode)
                                            .font(.system(size: 18))
                                            .padding(12)
                                            .background(Color(.systemGray5))
                                            .foregroundColor(Color.primary)
                                            .cornerRadius(8)
                                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray))
                                            .frame(maxWidth: UIScreen.main.bounds.width * 0.6)
                                        
                                        Button(action: {
                                            if let discount = discountMap[userCode] {
                                                userDiscount = discount
                                                toastMessage = "Discount Applied: \(userDiscount)%"
                                                bonusComments += ";Used Discount Code \"\(userCode)\" (\(userDiscount)% off)"
//                                                userViewModel.discountComments(";Used Discount Code \"\(userCode)\" (\(userDiscount)% off)")
                                            } else {
                                                toastMessage = "Invalid Discount Code"
                                            }
                                            showToast = true
                                        }) {
                                            Text("Apply Discount")
                                                .font(.system(size: 18))
                                                .foregroundColor(.black)
                                                .padding()
                                                .frame(maxHeight: .infinity)
                                                .background(Color.wpYellow)
                                                .cornerRadius(8)
                                        }
                                    }
                                    .padding(.horizontal, 0)
                                    
                                    Button(action: {
                                        // Add vegetables (same as your existing code)
                                        addVegetablesAndExtras()
                                        
                                        // Fruits are hidden → force zero
                                        userViewModel.addFruit(name: "\(savedMenu[0].name)", count: 0)
                                        userViewModel.addFruit(name: "\(savedMenu[1].name)", count: 0)
                                        userViewModel.addFruit(name: "\(savedMenu[2].name)", count: 0)
                                        
                                        userViewModel.discountCalc(userDiscount)
//                                        if userDiscount >0 {
//                                            userViewModel.discountComments(";Used Discount Code \"\(userCode)\" (\(userDiscount)% off)")
//                                        }
                                        
                                        showDeliveryDialog = true
                                    }) {
                                        Text("Submit")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(.yellow)
                                            .frame(maxWidth: .infinity)
                                            .padding()
                                            .background(Color.black)
                                            .cornerRadius(16)
                                    }
                                    .padding(.horizontal, 40)
                                }
                                .padding()
                                .overlay(
                                    Group {
                                        if showToast {
                                            Text(toastMessage)
                                                .padding()
                                                .background(Color.black.opacity(0.8))
                                                .foregroundColor(.white)
                                                .cornerRadius(10)
                                                .transition(.opacity)
                                                .onAppear {
                                                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                                        withAnimation {
                                                            showToast = false
                                                        }
                                                    }
                                                }
                                        }
                                    }
                                )
                            } else {
                                // Normal flow → show Next button to FruitsScreen
                                Button(action: {
                                    addVegetablesAndExtras()
                                    path.append(.fruits)
                                }) {
                                    Text("Next")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundColor(.yellow)
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color.black)
                                        .cornerRadius(16)
                                }
                                .padding(.horizontal, 40)
                            }
                        }
                        .padding()
                    }
                    .background(Color(.systemGray5))
                }
                .edgesIgnoringSafeArea(.top)
            } else {
                LoadingView()
//                ProgressView("Loading menu...")
//                    .frame(maxWidth: .infinity, minHeight: 200)
            }
            if showDeliveryDialog {
                DeliveryDialog(
                    deliveryAddress: $deliveryAddress,
                    showDeliveryDialog: $showDeliveryDialog,
                    report: $report,
                    path: $path,
                    userViewModel: userViewModel
                )
            }
        }
        .onAppear {
            if savedMenu.isEmpty {
                isLoading = true
                loadMenu()
            }
            loadUserReport()
            userViewModel.loadHideOats { hidden in
                hideOats = hidden
            }
            Task { @MainActor in
                discountMap = await DiscountCodesRepository().load()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Menu")
                    .font(.system(size: 24, weight: .bold))  // Smaller and thinner font
                    .foregroundColor(.black)                  // Optional color
            }
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                UIApplication.shared.endEditing()
            }
        )
    }
}

struct VegetableRow: View {
    let name: String
    let description: String
    let regularPrice: Int
    let regularCalories: Int
    let regularCarbs: Int
    let regularProtein: Int
    let regularFat: Int
    let smallPrice: Int
    let smallCalories: Int
    let smallCarbs: Int
    let smallProtein: Int
    let smallFat: Int

    @Binding var largeCount: String
    @Binding var smallCount: String
    
    let onPriceChange: (Int) -> Void
    let onPriceChangeSmall: (Int) -> Void
    let onLargeCommentUpdate: (String) -> Void
    let onSmallCommentUpdate: (String) -> Void
    
    @Binding var isLargeExtra: Bool
    @Binding var isSmallExtra: Bool
    @State private var isLargeExtraToggle: Bool = false
    @State private var isSmallExtraToggle: Bool = false

//    @State private var isLargeExtra = false
//    @State private var isSmallExtra = false

    var body: some View {
        VStack(alignment: .center, spacing: 12) {
            VStack(spacing: 4) {
                Text(name)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color.wpYellow)
                    .underline()

                Text(description)
                    .font(.system(size: 16))
                    .italic()
                    .foregroundColor(Color.wpYellow)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Color(red: 15/255, green: 15/255, blue: 15/255))

            HStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text("Regular ($\(regularPrice))")
                        .font(.system(size: 18))
                        .underline()
                    Text("Calories: \(regularCalories)")
                        .font(.system(size: 16))
                    Text("\(regularCarbs)g Carbs | \(regularProtein)g Protein | \(regularFat)g Fat")
                        .font(.system(size: 12))
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

                VStack(spacing: 4) {
                    Text("Small ($\(smallPrice))")
                        .font(.system(size: 18))
                        .underline()
                    Text("Calories: \(smallCalories)")
                        .font(.system(size: 16))
                    Text("\(smallCarbs)g Carbs | \(smallProtein)g Protein | \(smallFat)g Fat")
                        .font(.system(size: 12))
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            }

            HStack(spacing: 16) {
                TextField("Regular Count", text: $largeCount)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 20, weight: .bold))
                    .textFieldStyle(RoundedBorderTextFieldStyle())

                TextField("Small Count", text: $smallCount)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 20, weight: .bold))
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)

            HStack {
                HStack {
                    Text("Extra Protein (+$2)")
                        .font(.system(size: 14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .layoutPriority(1)

                    Toggle("", isOn: $isLargeExtraToggle)
                        .labelsHidden()
                        .scaleEffect(0.75)
                        .frame(width: 40)
                        .contentShape(Rectangle())
                        .onChange(of: isLargeExtraToggle) {
                            let count = Int(largeCount) ?? 0
                            isLargeExtra = isLargeExtraToggle && count > 0
                        }
                }
                .onChange(of: largeCount) {
                    let count = Int(largeCount) ?? 0
                    isLargeExtra = isLargeExtraToggle && count > 0
                }
                .frame(maxWidth: .infinity, alignment: .center)
//                HStack(alignment: .top) {
//                    HStack(alignment: .center, spacing: 8) {
//                        Toggle(isOn: $isLargeExtra) {
//                            Text("Extra Protein (+$2)")
//                                .font(.system(size: 16))
//                        }
//                        .onChange(of: isLargeExtra) {
//                            let additionalCostLarge = (Int(largeCount) ?? 0) * (isLargeExtra ? 2 : 0)
//                            onPriceChange(additionalCostLarge)
//                            
//                            if isLargeExtra {
//                                let commentTextLarge = ";Extra Protein on \(name) (Regular) (\(largeCount) Count)"
//                                onLargeCommentUpdate(commentTextLarge)
//                            } else {
//                                onLargeCommentUpdate("") // Optional: clear if unchecked
//                            }
//                        }
//                    }
//                    .frame(maxWidth: .infinity, alignment: .leading)
//                }
//                       
//                HStack(alignment: .top) {
//                    HStack(alignment: .center, spacing: 8) {
//                        Toggle(isOn: $isSmallExtra) {
//                            Text("Extra Protein (+$2)")
//                                .font(.system(size: 16))
//                        }
//                        .onChange(of: isSmallExtra) {
//                            let additionalCostSmall = (Int(smallCount) ?? 0) * (isSmallExtra ? 2 : 0)
//                            onPriceChange(additionalCostSmall)
//                            
//                            if isSmallExtra {
//                                let commentTextSmall = ";Extra Protein on \(name) (Small) (\(smallCount) Count)"
//                                onSmallCommentUpdate(commentTextSmall)
//                            } else {
//                                onSmallCommentUpdate("") // Optional: clear if unchecked
//                            }
//                        }
//                    }
//                    .frame(maxWidth: .infinity, alignment: .leading)
//                }

                HStack {
                    Text("Extra Protein (+$2)")
                        .font(.system(size: 14))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .layoutPriority(1)

                    Toggle("", isOn: $isSmallExtraToggle)
                        .labelsHidden()
                        .scaleEffect(0.75)
                        .frame(width: 40)
                        .contentShape(Rectangle())
                        .onChange(of: isSmallExtraToggle) {
                            let count = Int(smallCount) ?? 0
                            isSmallExtra = isSmallExtraToggle && count > 0
                        }
                }
                .onChange(of: smallCount) {
                    let count = Int(smallCount) ?? 0
                    isSmallExtra = isSmallExtraToggle && count > 0
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal)

        }
        .padding(.vertical, 8)
    }
}

struct FruitsScreen: View {
    @ObservedObject var userViewModel: UserViewModel
    @State private var existingData: Bool = false
    @State private var fruitCounts: [String] = []
    @State private var savedMenu: [Fruit] = []
    @State private var isLoading: Bool = false
    @Binding var path: [Route]
    
    @State private var report: UserReport? = nil
    @State private var navigateToSubmission = false
    @State private var showDeliveryDialog = false
    @State private var deliveryAddress = ""
    @Environment(\.presentationMode) var presentationMode
    
    // Vegetable counts as Strings (for TextFields)
    @State private var appleLargeCount: String = ""
    @State private var bananaLargeCount: String = ""
    @State private var orangeLargeCount: String = ""

    
    @State private var userCode: String = ""
    @State private var userDiscount: Int = 0
    @State private var toastMessage: String = ""
    @State private var showToast: Bool = false
    
    @State private var discountMap: [String: Int] = [:]
    
//    let discountMap: [String: Int] = ["SAVE10": 10, "FRESH15": 15] // Example codes

    
    var storageRef: StorageReference {
        Storage.storage().reference().child("WeeklyReports/\(userViewModel.username)\(userViewModel.password)")
    }
    
    // Firebase Storage reference derived from username and password
    //    private var storageRef: StorageReference {
    //        let username = userViewModel.username
    //        let password = userViewModel.password
    //        return Storage.storage().reference().child("WeeklyReports/\(username)\(password)")
    //    }
    func loadFruitMenu() {
        userViewModel.loadWeeklyFruitMenu { menu in
            savedMenu = menu.map { item in
                Fruit(
                    name: item.name,
                    calories: item.calories.trimmingCharacters(in: .whitespaces),
                    carbs: item.carbs.trimmingCharacters(in: .whitespaces),
                    protein: item.protein.trimmingCharacters(in: .whitespaces),
                    fat: item.fat.trimmingCharacters(in: .whitespaces)
                )
            }
            userViewModel.buildFruitOrder(from: savedMenu)
            isLoading = false
        }
    }
    
    func loadUserReport() {
        storageRef.getMetadata { metadata, error in
            guard error == nil else {
                print("No report found: WeeklyReports/\(userViewModel.username)\(userViewModel.password)")
                return
            }
            
            existingData = true
            storageRef.getData(maxSize: Int64.max) { data, error in
                guard let data = data, error == nil else {
                    print("Failed to download report: \(error?.localizedDescription ?? "Unknown error")")
                    return
                }
                
                let fileContent = String(decoding: data, as: UTF8.self)
                
                let lines = fileContent.split(separator: "\n").map(String.init)
                for line in lines {
                    if line.starts(with: "Fruits:") {
                        let fruitEntries = line.replacingOccurrences(of: "Fruits: ", with: "").split(separator: ", ")
                        fruitCounts = fruitEntries.map { entry in
                            let parts = entry.split(separator: ": ")
                            return parts.count > 1 ? String(parts[1]) : ""
                        }
                    }
                }
                
                // Map counts
                if fruitCounts.count >= 3 {
                    appleLargeCount = fruitCounts[0]
                    bananaLargeCount = fruitCounts[1]
                    orangeLargeCount = fruitCounts[2]
                }
            }
        }
    }
    
    var body: some View {
        ZStack {
            if savedMenu.count >= 3 {
                VStack(spacing: 0) {
                    VStack {
                        Text("Menu")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.wpYellow)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.black)
                    }
                    .frame(maxWidth: .infinity)
                    .background(Color.black)
                    .ignoresSafeArea(edges: .top) // extend the background into the notch
                    .padding(.top, 20)
                        
                    ScrollView {
                        VStack(spacing: 16) {
                            
                            FruitRow(
                                name: savedMenu[0].name,
                                calories: Int(savedMenu[0].calories) ?? 0,
                                carbs: Int(savedMenu[0].carbs) ?? 0,
                                fat: Int(savedMenu[0].fat) ?? 0,
                                protein: Int(savedMenu[0].protein) ?? 0,
                                largeCount: $appleLargeCount
                            )
                            
                            FruitRow(
                                name: savedMenu[1].name,
                                calories: Int(savedMenu[1].calories) ?? 0,
                                carbs: Int(savedMenu[1].carbs) ?? 0,
                                fat: Int(savedMenu[1].fat) ?? 0,
                                protein: Int(savedMenu[1].protein) ?? 0,
                                largeCount: $bananaLargeCount
                            )
                            
                            FruitRow(
                                name: savedMenu[2].name,
                                calories: Int(savedMenu[2].calories) ?? 0,
                                carbs: Int(savedMenu[2].carbs) ?? 0,
                                fat: Int(savedMenu[2].fat) ?? 0,
                                protein: Int(savedMenu[2].protein) ?? 0,
                                largeCount: $orangeLargeCount
                            )
                            HStack(alignment: .center, spacing: 16) {
                                TextField("Discount Code", text: $userCode)
                                    .font(.system(size: 18))
                                    .padding(12)
                                    .background(Color(.systemGray5))
                                    .foregroundColor(Color.primary)
                                    .cornerRadius(8)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray))
                                    .frame(maxWidth: UIScreen.main.bounds.width * 0.6)

                                Button(action: {
                                    if let discount = discountMap[userCode] {
                                        userDiscount = discount
                                        toastMessage = "Discount Applied: \(userDiscount)%"
                                        userViewModel.discountComments(";Used Discount Code \"\(userCode)\" (\(userDiscount)% off)")
                                    } else {
                                        toastMessage = "Invalid Discount Code"
                                    }
                                    showToast = true
                                }) {
                                    Text("Apply Discount")
                                        .font(.system(size: 18))
                                        .foregroundColor(.black)
                                        .padding()
                                        .frame(maxHeight: .infinity)
                                        .background(Color.wpYellow)
                                        .cornerRadius(8)
                                }
                            }
                            .padding(.horizontal)


                            Button(action: {
                                userViewModel.addFruit(name: "\(savedMenu[0].name)", count: Int(appleLargeCount) ?? 0)
                                userViewModel.addFruit(name: "\(savedMenu[1].name)", count: Int(bananaLargeCount) ?? 0)
                                userViewModel.addFruit(name: "\(savedMenu[2].name)", count: Int(orangeLargeCount) ?? 0)
                                
                                userViewModel.discountCalc(userDiscount)
                                
                                showDeliveryDialog = true
                                
                            }) {
                                Text("Submit")
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundColor(.yellow)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.black)
                                    .cornerRadius(16)
                            }
                            .padding(.horizontal, 40)
                        }
                        .padding()
                        .overlay(
                            Group {
                                if showToast {
                                    Text(toastMessage)
                                        .padding()
                                        .background(Color.black.opacity(0.8))
                                        .foregroundColor(.white)
                                        .cornerRadius(10)
                                        .transition(.opacity)
                                        .onAppear {
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                                withAnimation {
                                                    showToast = false
                                                }
                                            }
                                        }
                                }
                            }
                        )

                    }
//                    .background(Color(UIColor.systemGray6))
                    .background(Color(.systemGray5))
                }
                .edgesIgnoringSafeArea(.top)
            } else {
                LoadingView()
//                ProgressView("Loading menu...")
//                    .frame(maxWidth: .infinity, minHeight: 200)
            }
            if showDeliveryDialog {
                DeliveryDialog(
                    deliveryAddress: $deliveryAddress,
                    showDeliveryDialog: $showDeliveryDialog,
                    report: $report,
                    path: $path,
                    userViewModel: userViewModel
                )
            }
        }
        .onAppear {
            if savedMenu.isEmpty {
                isLoading = true
                loadFruitMenu()
            }
            loadUserReport()
            Task { @MainActor in
                discountMap = await DiscountCodesRepository().load()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Oats")
                    .font(.system(size: 24, weight: .bold))  // Smaller and thinner font
                    .foregroundColor(.black)                  // Optional color
            }
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                UIApplication.shared.endEditing()
            }
        )
    }
}

class AddressSearchViewModel: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var searchQuery: String = "" {
        didSet {
            completer.queryFragment = searchQuery
        }
    }
    @Published var results: [MKLocalSearchCompletion] = []
    @Published var selectedAddress: String = ""
    @Published var distanceInMiles: Double?

    private var completer: MKLocalSearchCompleter

    override init() {
        self.completer = MKLocalSearchCompleter()
        super.init()
        self.completer.delegate = self
        self.completer.resultTypes = .address
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        self.results = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        print("Error with autocomplete: \(error.localizedDescription)")
    }

    // 🔹 Select a result → resolve to coordinates & distance
    func selectResult(_ result: MKLocalSearchCompletion) {
        let searchRequest = MKLocalSearch.Request(completion: result)
        let search = MKLocalSearch(request: searchRequest)

        search.start { [weak self] response, error in
            guard let self = self, let mapItem = response?.mapItems.first else {
                print("Could not resolve address: \(error?.localizedDescription ?? "unknown error")")
                return
            }

            // Save chosen address
            let placemark = mapItem.placemark
            let addressString = [placemark.name,
                                 placemark.locality,
                                 placemark.administrativeArea,
                                 placemark.postalCode]
                .compactMap { $0 }
                .joined(separator: ", ")

            DispatchQueue.main.async {
                self.selectedAddress = addressString
                self.searchQuery = addressString
                self.results = []

                // 🔹 Compute distance to (30,-100)
                let fixedLocation = CLLocation(latitude: 29.594116, longitude: -95.212030)
                if let coordinate = placemark.location?.coordinate {
                    let destLocation = CLLocation(latitude: coordinate.latitude,
                                                  longitude: coordinate.longitude)
                    let meters = fixedLocation.distance(from: destLocation)
                    self.distanceInMiles = meters / 1609.34
                }
            }
        }
    }
}

struct DeliveryDialog: View {
    @Binding var deliveryAddress: String
    @Binding var showDeliveryDialog: Bool
    @Binding var report: UserReport?
    @Binding var path: [Route]

    var userViewModel: UserViewModel

    @StateObject private var searchVM = AddressSearchViewModel()

    var body: some View {
        ZStack {
            Color.black.opacity(0.95)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 16) {
                Text("Delivery")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.wpYellow)

                Text("Do you want delivery? (Starting at $10)")
                    .font(.system(size: 18))
                    .foregroundColor(.wpYellow)

                VStack(spacing: 0) {
                    TextField("If Yes, Enter Delivery Address", text: $searchVM.searchQuery)
                        .padding()
                        .background(Color(.systemGray5))
                        .foregroundColor(.primary)
                        .cornerRadius(8)

                    if !searchVM.results.isEmpty {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(searchVM.results, id: \.self) { result in
                                    Button {
                                        UIApplication.shared.sendAction(
                                                                    #selector(UIApplication.resignFirstResponder),
                                                                    to: nil,
                                                                    from: nil,
                                                                    for: nil
                                                                )
                                        searchVM.selectResult(result)
//                                        deliveryAddress = searchVM.selectedAddress
                                        searchVM.results = []
                                    } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(result.title)
                                                .bold()
                                                .foregroundColor(.primary)

                                            if !result.subtitle.isEmpty {
                                                Text(result.subtitle)
                                                    .font(.subheadline)
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .padding()
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color(.systemBackground))
                                    }

                                    Divider()
                                }
                            }
                        }
                        .frame(maxHeight: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .shadow(radius: 3)
                    }

                    if let miles = searchVM.distanceInMiles {
                        Text("Delivery Cost: $\(userViewModel.addressCost)")
                            .foregroundColor(.wpYellow)
                            .padding(.top, 8)
                    }
                }
                .onChange(of: searchVM.distanceInMiles) { oldValue, newValue in
                    if let miles = newValue {
                        userViewModel.deliveryCalc(miles)
                    }
                }


                HStack {
                    Button(action: {
                        deliveryAddress = searchVM.selectedAddress
                        userViewModel.updateAddress(deliveryAddress)
                        userViewModel.setDelivery(true)
                        let newReport = userViewModel.createReport()
                        self.report = newReport
                        saveDataToFirebaseStorage(report: newReport)
                        showDeliveryDialog = false
                        path.append(.submission(newReport))
                    }) {
                        Text("Yes")
                            .foregroundColor(.black)
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.wpYellow)
                            .cornerRadius(10)
                    }
                    .disabled(searchVM.selectedAddress.isEmpty)

                    Button(action: {
                        userViewModel.updateAddress("No Delivery")
                        userViewModel.setDelivery(false)
                        let newReport = userViewModel.createReport()
                        self.report = newReport
                        saveDataToFirebaseStorage(report: newReport)
                        showDeliveryDialog = false
                        path.append(.submission(newReport))
                    }) {
                        Text("No")
                            .foregroundColor(.black)
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.wpYellow)
                            .cornerRadius(10)
                    }
                }
            }
            .padding()
        }
    }
}




struct FruitRow: View {
    var name: String
    var calories: Int
    var carbs: Int
    var fat: Int
    var protein: Int
    @Binding var largeCount: String
//    var onLargeCountChange: (String) -> Void

    var body: some View {
        let customBackgroundColor = Color(red: 0.06, green: 0.06, blue: 0.06) // #0F0F0F

        VStack(alignment: .center, spacing: 8) {
            // Title box
            Text(name)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.wpYellow)
                .underline()
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(customBackgroundColor)
                .padding(.horizontal)

            // Nutrition info
            VStack(spacing: 4) {
                Text("Regular ($6)")
                    .font(.system(size: 18))
                    .underline()
                Text("Calories: \(calories)")
                    .font(.system(size: 16))
                Text("\(carbs) g Carbs | \(protein) g Protein | \(fat) g Fat")
                    .font(.system(size: 12))
            }

            // Input field
            HStack {
                TextField("Count", text: $largeCount)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 20, weight: .bold))
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            .frame(maxWidth: UIScreen.main.bounds.width * 0.5)

            Spacer().frame(height: 2)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
}

struct SubmissionReportScreen: View {
    @Environment(\.openURL) var openURL
    @Environment(\.dismiss) var dismiss
    
    let report: UserReport
    @Binding var path: [Route]

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Order Confirmed")
                    .font(.system(size: 36, weight: .bold, design: .default))
                    .italic()
                    .foregroundColor(.red)
                    .underline()
                
                Spacer()
                
                Group {
                    HStack {
                        Text("Name:")
                            .fontWeight(.bold)
                        Text(report.username)
                    }
                    
                    HStack {
                        Text("Phone Number:")
                            .fontWeight(.bold)
                        Text(report.password)
                    }
                    
                    HStack {
                        Text("Delivery:")
                            .fontWeight(.bold)
                        Text(report.hasDelivery ? "Yes" : "No")
                    }
                    
                    HStack {
                        Text("Address:")
                            .fontWeight(.bold)
                        Text(report.address)
                    }
                }
                .font(.system(size: 20))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                
                Spacer()
                
                if report.vegetables.values.contains(where: { $0 > 0 }) {
                    VStack(alignment: .leading) {
                        Text("Meals:")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .underline()
                        
                        ForEach(report.vegetables.sorted(by: { $0.key < $1.key }), id: \.key) { veg, count in
                            if count > 0 {
                                HStack {
                                    Text("- \(veg):")
                                    Text("\(count)").bold()
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                }
                
                
                if report.fruits.values.contains(where: { $0 > 0 }) {
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("Oats:")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .underline()
                        
                        ForEach(report.fruits.sorted(by: { $0.key < $1.key }), id: \.key) { fruit, count in
                            if count > 0 {
                                HStack {
                                    Text("- \(fruit):")
                                    Text("\(count)").bold()
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                }
                
                if !report.comments.isEmpty {
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("Notes:")
                            .font(.title3)
                            .fontWeight(.semibold)
                            .underline()
                        
                        Text(report.comments
                            .split(separator: ";")
                            .map { "- \($0)" }
                            .joined(separator: "\n"))
                        .font(.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                }
                
                Spacer()
                
                Text("Total Price: $\(report.finalPrice)")
                    .font(.title)
                    .bold()
                
                Text(.init("""
                        Pay via [Venmo](https://venmo.com/u/Yrian-Montelongo) or [CashApp](https://cash.app/$YMontel) or [Zelle](https://enroll.zellepay.com/qr-codes?data=ewogICJhY3Rpb24iIDogInBheW1lbnQiLAogICJuYW1lIiA6ICJXT0xGUEFDSyBNUCBMTEMiLAogICJ0b2tlbiIgOiAid29sZnBhY2ttcC5sbGNAZ21haWwuY29tIgp9)
                        """))
                .font(.title3)
                .multilineTextAlignment(.center)
                .padding()
                
                Button(action: {
                    path.removeAll()
                    //                        dismiss() // Or navigate to login screen
                }) {
                    Text("Return to Login")
                        .font(.system(size: 24, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.black)
                        .foregroundColor(.yellow)
                        .cornerRadius(16)
                }
                .padding(.horizontal, 12)
            }
            .padding(.top)
        }
        .background(Color(.systemGray6))
        .navigationTitle("Order Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Order Details")
                    .font(.title2.bold())
                    .foregroundColor(.black)
            }
        }
    }
}

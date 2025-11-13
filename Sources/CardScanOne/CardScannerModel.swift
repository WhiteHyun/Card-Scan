import Foundation
import SwiftUI
import Combine

// MARK: - Card Information Model
struct CardInfo: Identifiable {
    let id = UUID()
    var number: String?
    var expiryDate: String?
    
    var isComplete: Bool {
        return number != nil && expiryDate != nil
    }
    
    var formattedNumber: String {
        number ?? "카드번호 없음"
    }
    
    var formattedExpiry: String {
        expiryDate ?? "유효기간 없음"
    }
}

// MARK: - Card Scanner View Model
@MainActor
final class CardScannerViewModel: ObservableObject {
    @Published var cardInfo = CardInfo()
    @Published var isScanning = false
    @Published var detectedTexts: [String] = []
    @Published var showAlert = false
    @Published var alertMessage = ""
    
    func updateCardNumber(_ number: String) {
        if cardInfo.number != number {
            cardInfo.number = number
        }
    }
    
    func updateExpiryDate(_ date: String) {
        if cardInfo.expiryDate != date {
            cardInfo.expiryDate = date
        }
    }
    
    func reset() {
        cardInfo = CardInfo()
        detectedTexts = []
    }
    
    func showMessage(_ message: String) {
        alertMessage = message
        showAlert = true
    }
}

// MARK: - Card Number Validator
struct CardValidator {
    
    static func validateCardNumber(_ number: String) -> Bool {
        let digits = number.compactMap { Int(String($0)) }
        guard digits.count == number.count, digits.count >= 13 else { return false }
        
        return luhnCheck(digits)
    }
    
    private static func luhnCheck(_ digits: [Int]) -> Bool {
        var sum = 0
        let reversedDigits = digits.reversed()
        
        for (index, digit) in reversedDigits.enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        
        return sum % 10 == 0
    }
    
    static func extractCardNumber(from text: String) -> String? {
        let patterns = [
            #"(\d{13,19})"#,
            #"(\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4})"#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []),
               let match = regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) {
                if let range = Range(match.range, in: text) {
                    let number = String(text[range]).replacingOccurrences(of: "[^0-9]", with: "", options: .regularExpression)
                    
                    if (13...19).contains(number.count) && validateCardNumber(number) {
                        return formatCardNumber(number)
                    }
                }
            }
        }
        
        return nil
    }
    
    static func extractExpiryDate(from text: String) -> String? {
        let patterns = [
            #"(0[1-9]|1[0-2])[/\-](\d{2})"#,
            #"(0[1-9]|1[0-2])[/\-](20\d{2})"#
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []),
               let match = regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) {
                if let range = Range(match.range, in: text) {
                    let dateString = String(text[range])
                    if isValidExpiryDate(dateString) {
                        return formatExpiryDate(dateString)
                    }
                }
            }
        }
        
        return nil
    }
    
    static func formatCardNumber(_ number: String) -> String {
        var formatted = ""
        for (index, char) in number.enumerated() {
            if index > 0 && index % 4 == 0 {
                formatted += " "
            }
            formatted.append(char)
        }
        return formatted
    }
    
    static func formatExpiryDate(_ date: String) -> String {
        let cleaned = date.replacingOccurrences(of: "[^0-9]", with: "", options: .regularExpression)
        
        if cleaned.count >= 4 {
            let month = String(cleaned.prefix(2))
            let year = String(cleaned.dropFirst(2).prefix(2))
            return "\(month)/\(year)"
        }
        
        return date
    }
    
    private static func isValidExpiryDate(_ date: String) -> Bool {
        let cleaned = date.replacingOccurrences(of: "[^0-9]", with: "", options: .regularExpression)
        guard cleaned.count >= 4 else { return false }
        
        let month = Int(cleaned.prefix(2)) ?? 0
        return (1...12).contains(month)
    }
}

// MARK: - Haptic Feedback Helper
struct HapticFeedback {
    static func success() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }
    
    static func error() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.error)
    }
    
    static func warning() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
    }
}

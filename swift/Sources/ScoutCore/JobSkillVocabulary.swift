import Foundation

/// Exact aliases used by both skill-scoped searches and résumé scoring.
/// Related but distinct tools and qualifications are not interchangeable.
enum JobSkillVocabulary {
    static func key(_ skill: String) -> String {
        let trimmed = skill.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.utf8.allSatisfy { $0 < 128 }
            ? trimmed.lowercased()
            : trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                              locale: Locale(identifier: "en_US_POSIX")).lowercased()
        let key = lower.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        switch key {
        case "ms office", "microsoft 365", "office 365": return "microsoft office"
        case "microsoft excel", "ms excel": return "excel"
        case "microsoft word", "ms word": return "word"
        case "microsoft powerpoint", "ms powerpoint", "power point": return "powerpoint"
        case "g suite": return "google workspace"
        case "customer care", "customer support", "client support", "client service", "client services",
             "member service", "member services": return "customer service"
        case "call-center", "contact-center", "call-centre", "contact-centre",
             "contact center", "contact centre", "call centre": return "call center"
        case "crm", "customer relationship management": return "crm software"
        case "ehr", "emr", "electronic health records", "electronic medical records": return "ehr/emr"
        case "kyc", "know-your-customer": return "know your customer"
        case "aml", "anti money laundering", "antimoney laundering": return "anti-money laundering"
        case "fraud investigation": return "fraud investigations"
        case "payment dispute", "card dispute", "card disputes": return "payment disputes"
        case "fnol": return "first notice of loss"
        case "10key", "10 key", "ten key", "ten-key": return "10-key"
        case "icd10", "icd 10": return "icd-10"
        default: return key
        }
    }
}

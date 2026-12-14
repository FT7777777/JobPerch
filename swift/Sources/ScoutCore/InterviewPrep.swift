import Foundation

/// Practice questions and a checklist for a remote job interview, by job type.
public enum InterviewPrep {
    public static let general = [
        "Tell me about yourself.",
        "Why do you want to work here, and why this role?",
        "Why do you want to work remotely, and how do you stay focused at home?",
        "Tell me about a time you made a mistake and how you fixed it.",
        "How do you organize your day when nobody is checking on you?",
        "What questions do you have for us?",
    ]

    static let byCategory: [String: [String]] = [
        Cat.callCenter: [
            "How do you handle an angry caller who keeps interrupting you?",
            "How do you balance call time targets with solving the customer's problem?",
            "Tell me about a time you turned an unhappy customer around.",
            "How do you stay positive after a run of difficult calls?",
        ],
        Cat.service: [
            "What does great customer service mean to you?",
            "How do you handle a customer asking for something you can't give them?",
            "Tell me about a time you went above and beyond for a customer.",
            "How do you handle many customers waiting at once?",
        ],
        Cat.chat: [
            "How many chats are you comfortable handling at the same time?",
            "How do you sound warm and friendly in writing?",
            "How do you make sure your written replies have no mistakes when you're working fast?",
            "What would you do if a customer stops replying in the middle of a chat?",
        ],
        Cat.data: [
            "What's your typing speed, and how do you make sure your entries are accurate?",
            "How do you double-check your work on long, repetitive tasks?",
            "Which spreadsheet or database tools have you used?",
            "How do you handle confidential information?",
        ],
        Cat.health: [
            "What do you know about HIPAA and keeping patient information private?",
            "Have you worked with medical billing codes (CPT, ICD-10) or insurance claims?",
            "How would you handle a patient upset about a bill?",
            "Which health record or billing systems have you used?",
        ],
        Cat.insClaim: [
            "How would you explain a denied claim to an upset customer?",
            "How do you stay accurate when reviewing many claims a day?",
            "What do you know about deductibles, copays and coverage?",
        ],
        Cat.it: [
            "Walk me through how you'd help someone who says the internet is down.",
            "How do you explain a technical fix to someone who isn't technical?",
            "How do you decide when to escalate a ticket?",
        ],
        Cat.sales: [
            "Sell me something on your desk.",
            "How do you handle hearing no many times a day?",
            "Tell me about a sale you're proud of.",
        ],
        Cat.finance: [
            "How would you spot a possibly fraudulent transaction?",
            "How do you handle sensitive financial information?",
            "How would you calm a customer who thinks money was stolen from their account?",
        ],
    ]

    /// Practice questions for this job: the ones for its job type first, then the general ones.
    public static func questions(category: String) -> [String] {
        (byCategory[category] ?? []) + general
    }

    /// Things to check before a video or phone interview from home.
    public static let checklist = [
        "Test your internet, camera, microphone and headset 30 minutes before.",
        "Open the meeting link early, and have the interviewer's phone number in case it fails.",
        "Pick a quiet spot with light in front of you and a plain background.",
        "Keep your resume, the job listing and a few notes open in another window.",
        "Have a glass of water, and silence your phone and notifications.",
        "Prepare two or three questions about the team, training and schedule.",
        "Send a thank-you note the same day.",
    ]
}

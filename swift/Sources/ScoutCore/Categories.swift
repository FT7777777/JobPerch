import Foundation

/// Job type names shown in the app (same text as the Go version so saved settings carry over).
public enum Cat {
    public static let data = "Data entry & admin"
    public static let service = "Customer service & support"
    public static let callCenter = "Call & contact center"
    public static let chat = "Chat & email support"
    public static let health = "Healthcare admin & billing"
    public static let insClaim = "Insurance claims & benefits"
    public static let it = "IT & tech support"
    public static let sales = "Sales & account management"
    public static let accounting = "Accounting, bookkeeping & payroll"
    public static let finance = "Banking, lending & fraud"
    public static let hr = "HR & recruiting"
    public static let marketing = "Marketing & social media"
    public static let writing = "Writing & editing"
    public static let design = "Design & creative"
    public static let project = "Project & operations coordination"
    public static let education = "Education, tutoring & admissions"
    public static let translation = "Translation & interpreting"
    public static let legal = "Legal & compliance"
    public static let logistics = "Logistics, dispatch & purchasing"
    public static let ai = "AI training, data labeling & moderation"
    public static let tech = "Software, data & engineering"
    public static let clinical = "Clinical & telehealth (licensed)"
    public static let realEstate = "Real estate & property"
    public static let retail = "Retail & store operations"
    public static let food = "Food service & culinary"
    public static let warehouse = "Warehouse & fulfillment"
    public static let manufacturing = "Manufacturing & production"
    public static let trades = "Skilled trades & construction"
    public static let facilities = "Facilities, cleaning & maintenance"
    public static let security = "Security & protective services"
    public static let driving = "Driving & delivery"
    public static let hospitality = "Hospitality, tourism & events"
    public static let personalCare = "Personal care & wellness"
    public static let caregiving = "Caregiving & direct support"
    public static let labScience = "Laboratory & scientific research"
    public static let childcare = "Childcare & youth programs"
    public static let automotive = "Automotive & equipment service"
    public static let publicSafety = "Public safety & emergency response"
    public static let agriculture = "Agriculture & outdoor services"
    public static let library = "Libraries, archives & museums"
    public static let nonprofit = "Nonprofit, outreach & community services"
    public static let cybersecurity = "Cybersecurity & information security"
    public static let dataAnalytics = "Data analytics & business intelligence"
    public static let qualityTesting = "Software testing & quality assurance"
    public static let productUX = "Product management & UX research"
    public static let ecommerce = "E-commerce & marketplace operations"
    public static let customerSuccess = "Customer success & implementation"
    public static let technicalWriting = "Technical documentation & knowledge management"
    public static let mediaProduction = "Media, audio & video production"
    public static let gaming = "Gaming, esports & interactive entertainment"
    public static let telecom = "Telecommunications & network field services"
    public static let energy = "Energy, utilities & renewables"
    public static let environment = "Environmental & sustainability services"
    public static let architecture = "Architecture, surveying & drafting"
    public static let aviation = "Aviation, airport & aerospace services"
    public static let dental = "Dental & oral healthcare"
    public static let veterinary = "Veterinary & animal care"
    public static let pharma = "Pharmacy & pharmaceutical operations"
    public static let researchMarket = "Market research & consumer insights"
    public static let government = "Government & public administration"
    public static let sports = "Sports, recreation & athletics"
    public static let medicalRecords = "Medical records & health information"
    public static let underwriting = "Insurance underwriting & policy operations"
    public static let travelPlanning = "Travel planning & reservations operations"
    public static let documentControl = "Document control & records operations"
    public static let grantsResearch = "Grants & research administration"
    public static let accessibility = "Accessibility & disability services"
    public static let extra = "My extra keywords"
}

struct CatDef {
    let name: String
    let re: Rx
    let terms: [String]      // words sent to job sites that support keyword search
    let isDefault: Bool      // switched on for new users
    init(name: String, _ re: Rx, _ terms: [String], _ isDefault: Bool) {
        self.name = name; self.re = re; self.terms = terms; self.isDefault = isDefault
    }
}

/// Checked in order; the first match wins, so specific types come before general ones.
let specializedCatDefs: [CatDef] = [
    CatDef(name: Cat.medicalRecords, kw(#"\b(medical records (specialist|technician|clerk)|health information (technician|specialist)|medical coder|clinical coder|release of information specialist)\b"#), ["medical records specialist","health information technician","medical coder"], false),
    CatDef(name: Cat.underwriting, kw(#"\b(insurance underwriter|underwriting (assistant|associate|specialist|analyst)|policy (processing|issuance) (specialist|associate|clerk))\b"#), ["insurance underwriter","underwriting assistant","policy processing specialist"], false),
    CatDef(name: Cat.travelPlanning, kw(#"\b(corporate travel (consultant|coordinator)|travel (coordinator|planner|consultant|advisor|agent)|ticketing (agent|specialist)|travel operations specialist)\b"#), ["corporate travel consultant","travel coordinator","ticketing agent"], false),
    CatDef(name: Cat.documentControl, kw(#"\b(document control (specialist|coordinator|clerk)|document controller|records management (specialist|associate|assistant)|document imaging (clerk|specialist|associate))\b"#), ["document control specialist","records management specialist","document imaging clerk"], false),
    CatDef(name: Cat.grantsResearch, kw(#"\b(grants? (administrator|specialist|coordinator|writer)|research administration (specialist|coordinator)|research administrator|sponsored programs (specialist|coordinator))\b"#), ["grant administrator","grants coordinator","research administrator"], false),
    CatDef(name: Cat.accessibility, kw(#"\b(accessibility (specialist|coordinator|analyst|tester)|disability services (coordinator|specialist)|assistive technology (specialist|consultant)|digital accessibility specialist)\b"#), ["accessibility specialist","disability services coordinator","assistive technology specialist"], false),
    CatDef(name: Cat.cybersecurity, kw(#"\b(cyber ?security|information security|soc analyst|penetration tester|security engineer|incident response analyst|security operations analyst)\b"#), ["security analyst","cybersecurity","penetration tester","SOC analyst"], false),
    CatDef(name: Cat.dataAnalytics, kw(#"\b(data (analyst|scientist|visualization specialist)|business intelligence (analyst|developer)|bi (analyst|developer)|reporting analyst|analytics (analyst|specialist)|statistician)\b"#), ["data analyst","business intelligence","reporting analyst","data scientist"], false),
    CatDef(name: Cat.qualityTesting, kw(#"\b(qa (tester|analyst|engineer|specialist)|software (tester|test engineer)|test automation (engineer|specialist)|quality assurance (analyst|tester|engineer)|manual tester|automation tester)\b"#), ["QA tester","software tester","test automation","QA analyst"], false),
    CatDef(name: Cat.productUX, kw(#"\b(product (owner|manager|analyst|operations specialist)|ux researcher|user researcher|user experience researcher|usability researcher)\b"#), ["product owner","product analyst","UX researcher","product manager"], false),
    CatDef(name: Cat.ecommerce, kw(#"\b(e[ -]?commerce (specialist|associate|coordinator|analyst)|marketplace (specialist|associate|coordinator)|online merchandising (specialist|associate)|catalog specialist|digital merchandising (specialist|associate))\b"#), ["ecommerce specialist","marketplace specialist","catalog specialist","online merchandising"], false),
    CatDef(name: Cat.customerSuccess, kw(#"\b((customer|client) success (specialist|associate|manager|partner|coordinator)|implementation (specialist|consultant|coordinator)|customer onboarding (specialist|coordinator))\b"#), ["customer success","client success","implementation specialist","customer onboarding"], false),
    CatDef(name: Cat.technicalWriting, kw(#"\b(technical (writer|editor|author|documentation specialist)|knowledge (base|management) (specialist|writer|coordinator)|documentation (writer|analyst)|information architect)\b"#), ["technical writer","documentation specialist","knowledge management","technical editor"], false),
    CatDef(name: Cat.mediaProduction, kw(#"\b(audio (engineer|technician|editor|producer)|video (producer|editor|technician)|podcast (producer|editor)|broadcast (technician|operator|engineer)|sound (engineer|technician)|camera operator|production assistant)\b"#), ["audio engineer","video producer","podcast producer","broadcast technician"], false),
    CatDef(name: Cat.gaming, kw(#"\b(game (tester|developer|designer|producer)|gameplay programmer|video game tester|esports (coordinator|producer|analyst)|level designer|game qa)\b"#), ["game tester","game developer","game designer","esports coordinator"], false),
    CatDef(name: Cat.telecom, kw(#"\b(fiber (optic )?(technician|installer|splicer)|telecom(munications)? (technician|installer)|cable (technician|installer)|tower technician|broadband technician|telecommunications field engineer)\b"#), ["fiber technician","telecommunications technician","cable installer","tower technician"], false),
    CatDef(name: Cat.energy, kw(#"\b(solar (installer|technician)|wind turbine technician|utility (technician|worker|operator)|meter reader|power plant operator|substation technician|energy auditor|water treatment operator)\b"#), ["solar installer","wind turbine technician","utility technician","meter reader"], false),
    CatDef(name: Cat.environment, kw(#"\b(environmental (technician|scientist|specialist|analyst|consultant)|sustainability (analyst|specialist|coordinator)|recycling (coordinator|technician)|conservation technician|ecologist)\b"#), ["environmental technician","sustainability analyst","environmental scientist","recycling coordinator"], false),
    CatDef(name: Cat.architecture, kw(#"\b(architectural (designer|drafter|technician)|cad (drafter|technician|designer)|bim (technician|modeler|coordinator)|land surveyor|survey technician|drafting technician|architect)\b"#), ["architectural designer","CAD drafter","land surveyor","BIM technician"], false),
    CatDef(name: Cat.aviation, kw(#"\b(flight attendant|ramp agent|baggage handler|aircraft (mechanic|technician|maintenance technician)|airport (operations agent|operations specialist|agent)|air traffic controller|avionics technician)\b"#), ["flight attendant","ramp agent","aircraft mechanic","aircraft technician"], false),
    CatDef(name: Cat.dental, kw(#"\b(dental (assistant|hygienist|technician|receptionist|lab technician)|orthodontic assistant|dentist|orthodontist)\b"#), ["dental assistant","dental hygienist","dental technician","dental receptionist"], false),
    CatDef(name: Cat.veterinary, kw(#"\b(veterinar(y|ian)( (technician|assistant|receptionist))?|vet tech|animal care (technician|assistant|attendant)|kennel attendant|pet groomer|animal shelter worker)\b"#), ["veterinary technician","veterinary assistant","animal care technician","pet groomer"], false),
    CatDef(name: Cat.pharma, kw(#"\b(pharmacy (technician|assistant|clerk)|pharmacist|pharmaceutical (technician|manufacturing associate)|pharmacovigilance (associate|specialist)|drug safety associate)\b"#), ["pharmacy technician","pharmacist","pharmacy assistant","pharmaceutical technician"], false),
    CatDef(name: Cat.researchMarket, kw(#"\b(market research (analyst|associate|specialist)|consumer insights (analyst|specialist|associate)|survey researcher|research interviewer|market intelligence analyst)\b"#), ["market research analyst","consumer insights","survey researcher","research interviewer"], false),
    CatDef(name: Cat.government, kw(#"\b(public affairs (specialist|analyst|officer)|government (program analyst|program specialist|administrative assistant)|municipal clerk|permit (technician|specialist)|city clerk|public administration specialist)\b"#), ["public affairs specialist","government program analyst","municipal clerk","permit technician"], false),
    CatDef(name: Cat.sports, kw(#"\b(athletic trainer|recreation (specialist|coordinator|attendant|assistant)|sports (coach|official|coordinator)|lifeguard|athletics (coordinator|assistant)|referee|swim instructor)\b"#), ["athletic trainer","recreation specialist","sports coach","recreation attendant"], false),
]

let expandedCatDefs: [CatDef] = [
    CatDef(name: Cat.retail, kw(#"\b(retail (sales )?associate|store associate|cashier|stock(er| associate| clerk)|merchandis(er|ing associate)|loss prevention associate)\b"#), ["retail associate","cashier","stocker","merchandiser"], false),
    CatDef(name: Cat.food, kw(#"\b(barista|restaurant server|food server|waiter|waitress|line cook|prep cook|dishwasher|chef|baker|food service (worker|associate)|kitchen (crew|assistant)|restaurant crew)\b"#), ["barista","server","line cook","food service worker"], false),
    CatDef(name: Cat.warehouse, kw(#"\b(warehouse (associate|worker|operator|technician|clerk)|fulfillment (associate|worker)|order picker|picker packer|forklift operator|package handler|material handler|distribution center associate)\b"#), ["warehouse associate","order picker","forklift operator","package handler"], false),
    CatDef(name: Cat.manufacturing, kw(#"\b(production (associate|worker|operator|technician)|manufacturing (associate|worker|operator|technician)|machine operator|assembly (worker|technician|operator)|assembler|cnc (operator|machinist)|machinist|quality control inspector)\b"#), ["production associate","machine operator","assembler","production technician"], false),
    CatDef(name: Cat.trades, kw(#"\b(electrician|plumber|hvac (technician|installer|mechanic)|carpenter|welder|construction (worker|laborer|technician|estimator)|roofer|pipefitter|drywall installer|mason)\b"#), ["electrician","plumber","HVAC technician","carpenter"], false),
    CatDef(name: Cat.facilities, kw(#"\b(maintenance (technician|worker|mechanic|assistant)|facilities (technician|coordinator|assistant)|custodian|janitor|housekeeper|housekeeping (attendant|associate)|groundskeeper|building maintenance)\b"#), ["maintenance technician","custodian","janitor","housekeeper"], false),
    CatDef(name: Cat.security, kw(#"\b(security (guard|officer|patrol|dispatcher|screener)|access control officer|protective services officer|asset protection officer|unarmed guard)\b"#), ["security officer","security guard","security dispatcher","access control officer"], false),
    CatDef(name: Cat.driving, kw(#"\b(delivery driver|truck driver|cdl driver|bus driver|shuttle driver|courier|route driver|chauffeur|van driver|driver helper|parcel delivery driver)\b"#), ["delivery driver","truck driver","courier","bus driver"], false),
    CatDef(name: Cat.hospitality, kw(#"\b(hotel (front desk|receptionist|concierge|night auditor)|front desk (agent|attendant)|guest services attendant|guest room attendant|event staff|banquet (server|attendant)|tour guide|valet attendant|bell attendant)\b"#), ["hotel front desk","hotel receptionist","guest services attendant","event staff"], false),
    CatDef(name: Cat.personalCare, kw(#"\b(hair ?stylist|barber|esthetician|aesthetician|nail technician|massage therapist|personal trainer|fitness instructor|spa attendant|beauty advisor)\b"#), ["hair stylist","esthetician","massage therapist","fitness instructor"], false),
    CatDef(name: Cat.caregiving, kw(#"\b(caregiver|home health aide|personal care (aide|assistant)|direct support professional|residential support worker|companion caregiver|nursing assistant|certified nursing assistant|cna)\b"#), ["caregiver","home health aide","direct support professional","personal care aide"], false),
    CatDef(name: Cat.labScience, kw(#"\b(lab(oratory)? (technician|assistant|technologist|associate)|research (assistant|associate|technician|scientist)|clinical research (coordinator|associate)|chemist|microbiologist|biologist|scientist)\b"#), ["laboratory technician","research assistant","lab technician","scientist"], false),
    CatDef(name: Cat.childcare, kw(#"\b(child ?care (worker|assistant|provider|teacher)|day ?care (worker|assistant|teacher)|preschool (aide|assistant|teacher)|after school (counselor|assistant|instructor)|camp counselor|nanny)\b"#), ["childcare worker","daycare assistant","preschool aide","after school counselor"], false),
    CatDef(name: Cat.automotive, kw(#"\b(automotive (technician|mechanic|service advisor)|auto mechanic|diesel mechanic|tire technician|lube technician|vehicle technician|auto body technician|equipment (technician|mechanic))\b"#), ["automotive technician","auto mechanic","tire technician","service technician"], false),
    CatDef(name: Cat.publicSafety, kw(#"\b(firefighter|police officer|correctional officer|emergency (dispatcher|medical technician)|911 dispatcher|paramedic|emt|public safety officer)\b"#), ["firefighter","police officer","emergency dispatcher","paramedic"], false),
    CatDef(name: Cat.agriculture, kw(#"\b(farm (worker|hand|laborer)|agricultural (worker|technician)|greenhouse (worker|technician)|landscap(er|ing technician)|horticulturist|nursery worker|irrigation technician|arborist)\b"#), ["farm worker","greenhouse technician","landscape technician","horticulture"], false),
    CatDef(name: Cat.library, kw(#"\b(librarian|library (assistant|technician|clerk|associate)|archivist|archives (assistant|technician)|museum (attendant|assistant|technician)|collections curator)\b"#), ["library assistant","librarian","archivist","museum attendant"], false),
    CatDef(name: Cat.nonprofit, kw(#"\b(community outreach (worker|coordinator|specialist)|outreach (coordinator|specialist)|fundraising (coordinator|associate|specialist)|donor relations (associate|coordinator)|nonprofit program assistant)\b"#), ["community outreach","fundraising coordinator","nonprofit program assistant"], false),
]

let legacyCatDefs: [CatDef] = [
	CatDef(name: Cat.clinical, kw(#"nurse"#, #"\brn\b"#, #"\blpn\b"#, #"\blvn\b"#, #"\bnp\b"#, #"physician"#, #"pharmacist"#, #"therapist"#, #"psycholog"#, #"(mental health|licensed|professional|clinical|substance( abuse)?|addiction|behavioral health|genetic) counselor"#, #"social worker"#, #"\blcsw\b"#, #"\blpc\b"#,
		#"clinician"#, #"clinical (reviewer|documentation|pharmacist|educator)"#, #"dietitian"#, #"nutritionist"#, #"case manager"#, #"care manager"#, #"telehealth"#, #"medical director"#, #"psychiatr"#, #"optometr"#, #"dentist"#, #"audiolog"#),
		["nurse", "telehealth", "case manager"], false),
	CatDef(name: Cat.ai, kw(#"ai (trainer|training|tutor|writer|data|rater|evaluator|annotator)"#, #"data annotat"#, #"annotator"#, #"annotation"#, #"data label"#, #"labeler"#, #"search (engine )?evaluator"#,
		#"rater"#, #"content moderat"#, #"moderator"#, #"trust (and|&) safety"#, #"prompt (writer|engineer)"#, #"rlhf"#, #"model evaluat"#),
		["AI trainer", "annotation", "content moderator"], true),
	CatDef(name: Cat.education, kw(#"tutor"#, #"teacher"#, #"instructor"#, #"instructional design"#, #"curriculum"#, #"academic (advisor|coach|success)"#, #"admissions? (counselor|advisor|representative|coordinator|specialist)"#,
		#"enrollment (counselor|advisor|coach)"#, #"faculty"#, #"adjunct"#, #"professor"#, #"teaching"#, #"learning (specialist|designer|experience)"#, #"trainer"#, #"training (specialist|coordinator|facilitator)"#, #"education"#, #"student (success|services|support)"#),
		["tutor", "admissions", "instructional"], true),
	CatDef(name: Cat.health, kw(#"medical bill"#, #"billing (specialist|representative|rep|coordinator|associate|analyst)"#, #"medical cod"#, #"coding specialist"#, #"coder"#,
		#"medical records?"#, #"health information"#, #"insurance verification"#, #"benefits? verification"#, #"prior auth"#, #"authorization"#,
		#"patient (access|registration|service|engagement|account|financial|intake|care coordinator|scheduler|experience|advocate|navigator)"#, #"scheduler"#, #"scheduling"#,
		#"intake"#, #"referral"#, #"revenue cycle"#, #"reimbursement"#, #"eligibility"#, #"enrollment"#, #"pharmacy tech"#, #"care coordinator"#, #"medical (receptionist|secretary|assistant|scribe)"#,
		#"denials?"#, #"cash posting"#, #"payment posting"#, #"medical claims?"#, #"health ?care (claims|admin)"#, #"utilization"#, #"credentialing"#, #"release of information"#, #"\bhim\b"#, #"cdi specialist"#),
		["billing", "patient", "medical records", "prior authorization", "coder"], true),
	CatDef(name: Cat.insClaim, kw(#"claims?"#, #"adjuster"#, #"examiner"#, #"benefits? (specialist|analyst|administrator|coordinator|associate|representative|advisor)"#,
		#"\bpip\b"#, #"policy ?(service|holder)"#, #"underwriting (assistant|technician|associate)"#, #"subrogation"#, #"fnol"#, #"first notice of loss"#,
		#"loss (specialist|representative)"#, #"retirement plan"#, #"401\(?k\)?"#, #"insurance (specialist|representative|associate|coordinator|processor|service|verification)"#, #"licensed insurance"#, #"leave (specialist|administrator)"#, #"disability (specialist|examiner)"#),
		["claims", "benefits", "insurance", "adjuster"], true),
	CatDef(name: Cat.it, kw(#"help ?desk"#, #"service desk"#, #"desktop support"#, #"it support"#, #"it (specialist|technician|analyst|associate)"#, #"technical support"#, #"tech support"#, #"\bnoc\b"#,
		#"system administrator"#, #"sysadmin"#, #"network (technician|administrator|specialist)"#, #"support engineer"#, #"application support"#, #"product support"#, #"software support"#, #"technical (specialist|analyst)"#),
		["help desk", "technical support", "IT support"], true),
	CatDef(name: Cat.tech, kw(#"engineer"#, #"developer"#, #"software"#, #"programmer"#, #"devops"#, #"data (analyst|scientist|engineer)"#, #"analytics"#, #"\bbi\b"#, #"business intelligence"#, #"\bqa\b"#,
		#"quality assurance"#, #"test(er|ing) (analyst|engineer|specialist)"#, #"cyber"#, #"security analyst"#, #"cloud"#, #"database"#, #"web (developer|designer)"#, #"salesforce (admin|developer)"#, #"sql"#, #"python"#),
		["developer", "data analyst", "QA", "engineer"], true),
	CatDef(name: Cat.translation, kw(#"interpret"#, #"translat"#, #"locali[sz]ation"#, #"sign language"#, #"\basl\b"#, #"linguist"#), ["interpreter", "translator"], true),
	CatDef(name: Cat.legal, kw(#"paralegal"#, #"legal (assistant|secretary|specialist|analyst|coordinator)"#, #"compliance"#, #"contract (specialist|administrator|analyst|manager)"#, #"attorney"#, #"lawyer"#,
		#"litigation"#, #"docket"#, #"title (examiner|processor|officer)"#, #"regulatory"#, #"privacy (analyst|specialist)"#, #"\bkyc\b"#, #"\baml\b"#), ["paralegal", "compliance"], true),
	CatDef(name: Cat.finance, kw(#"loan"#, #"mortgage"#, #"underwrit"#, #"credit (analyst|specialist)"#, #"fraud"#, #"anti-money"#, #"banking"#, #"bank (specialist|representative)"#, #"escrow"#, #"closing (coordinator|specialist)"#,
		#"financial (analyst|advisor|representative|specialist|services)"#, #"wealth"#, #"investment"#, #"brokerage"#, #"teller"#, #"deposit"#, #"dispute"#, #"chargeback"#), ["loan", "underwriter", "fraud", "mortgage"], true),
	CatDef(name: Cat.accounting, kw(#"accountant"#, #"accounting"#, #"bookkeep"#, #"accounts? (payable|receivable)"#, #"\bap\b"#, #"\bar\b"#, #"payroll"#, #"tax (preparer|associate|specialist|professional|analyst)"#,
		#"auditor"#, #"audit (associate|analyst)"#, #"reconcil"#, #"treasury"#, #"billing"#, #"invoic"#, #"general ledger"#, #"cpa"#, #"finance (assistant|associate|specialist|coordinator)"#),
		["accounting", "bookkeeper", "payroll", "accounts payable"], true),
	CatDef(name: Cat.hr, kw(#"recruit"#, #"talent acquisition"#, #"sourcer"#, #"\bhr\b"#, #"human resources"#, #"people (operations|partner|coordinator|ops)"#, #"onboarding (specialist|coordinator)"#,
		#"employee (relations|experience)"#, #"benefits"#, #"hris"#, #"compensation analyst"#, #"workforce"#), ["recruiter", "HR", "talent"], true),
	CatDef(name: Cat.sales, kw(#"sales"#, #"\bsdr\b"#, #"\bbdr\b"#, #"business development"#, #"account (manager|executive|coordinator)"#, #"inside sales"#, #"lead generation"#, #"appointment setter"#,
		#"insurance (agent|producer)"#, #"customer success"#, #"client success"#, #"partnerships?"#, #"renewals?"#, #"upsell"#, #"closer"#), ["sales", "account manager", "customer success"], true),
	CatDef(name: Cat.marketing, kw(#"marketing"#, #"social media"#, #"\bseo\b"#, #"\bsem\b"#, #"\bppc\b"#, #"paid (search|social|media)"#, #"content (strategist|specialist|creator|marketing|coordinator)"#,
		#"community (manager|specialist|coordinator)"#, #"email (marketing|specialist)"#, #"brand"#, #"influencer"#, #"growth"#, #"public relations"#, #"\bpr\b"#, #"communications"#, #"campaign"#, #"ecommerce"#, #"e-commerce"#),
		["marketing", "social media", "content"], true),
	CatDef(name: Cat.writing, kw(#"writer"#, #"copywrit"#, #"editor"#, #"editorial"#, #"proofread"#, #"copy ?edit"#, #"technical writ"#, #"journalist"#, #"reporter"#, #"grant writ"#, #"blogger"#, #"content writ"#),
		["writer", "editor", "copywriter"], true),
	CatDef(name: Cat.design, kw(#"designer"#, #"design"#, #"\bux\b"#, #"\bui\b"#, #"illustrat"#, #"video (editor|producer)"#, #"animat"#, #"photograph"#, #"creative"#, #"motion graphics"#, #"art director"#),
		["designer", "video editor"], true),
	CatDef(name: Cat.logistics, kw(#"dispatch"#, #"logistics"#, #"freight"#, #"supply chain"#, #"procurement"#, #"purchasing"#, #"buyer"#, #"inventory"#, #"shipping"#, #"transportation"#, #"fleet"#, #"order (management|processing|specialist)"#, #"vendor (management|coordinator)"#, #"sourcing"#),
		["dispatcher", "logistics", "procurement"], true),
	CatDef(name: Cat.realEstate, kw(#"leasing"#, #"property (manager|administrator|coordinator|accountant|management)"#, #"real estate"#, #"realtor"#, #"transaction coordinator"#, #"hoa"#, #"tenant"#),
		["leasing", "property", "real estate"], true),
	CatDef(name: Cat.chat, kw(#"\bchat\b"#, #"live chat"#, #"e-?mail (support|agent|specialist|representative|associate|response)"#, #"non[- ]?(phone|voice)"#,
		#"text(ing)? (support|agent|specialist)"#, #"messaging (support|agent|specialist)"#, #"social (media )?(support|care) (agent|specialist|associate|representative)"#,
		#"(written|digital|asynchronous) (support|customer support|care)"#, #"ticket(ing)? (support|specialist|agent)"#, #"help ?center (agent|specialist)"#),
		["chat support", "live chat", "email support", "chat agent", "non-phone customer service", "email support agent", "messaging support", "digital customer support", "non-voice support"], true),
	CatDef(name: Cat.callCenter, kw(#"\bcall\s*cent(er|re)\b"#, #"\bcontact\s*cent(er|re)\b"#, #"\b(customer care center|customer service center|telephone banking|phone banking|call handling|call taker|phone customer service|contact center csr)\b"#, #"call (agent|representative|rep|specialist|associate)"#, #"contact (agent|representative|specialist)"#,
		#"\b(inbound|outbound) (calls?|call (agent|representative|rep|specialist)|customer (service|support|care)|phone (agent|support)|contact cent(er|re)|sales (agent|representative)|telephone (agent|support))\b"#, #"phone (support|agent|rep|representative|sales|specialist|associate)"#, #"telephone"#, #"telesales"#, #"teleservices?"#, #"telemarket"#,
		#"answering service"#, #"bpo"#, #"customer (contact|engagement) (center|representative|agent|specialist|advisor)"#, #"service center (representative|agent|advisor)"#, #"\b(contact centre advisor|telephone operator|switchboard operator|call support specialist)\b"#,
		#"(work[- ]at[- ]home|work[- ]from[- ]home|wah|home[- ]based|virtual|remote) (call )?(agent|advisor|representative|rep|associate)"#,
		#"reservations? (agent|sales|specialist|representative|associate)"#, #"(voice|omnichannel|multichannel) (agent|support|specialist|representative|associate)"#,
		#"(order|booking) (taker|agent)"#, #"inside sales (agent|representative)"#),
		["call center", "contact center", "inbound call center", "contact center representative", "call center agent", "customer care", "phone support", "outbound call center", "telephone banking", "work from home agent", "reservations", "virtual agent", "contact centre advisor", "telephone operator", "switchboard operator", "patient contact center", "member contact center", "customer service center", "customer contact representative", "voice support", "inbound customer service", "outbound customer service", "phone banking", "patient service center"], true),
	CatDef(name: Cat.service, kw(#"customer (service|support|care|experience|solutions|relations|advocate|happiness)"#, #"member (service|support|advocate|experience|care)"#,
		#"client (service|support|care|experience|relations)"#, #"service (representative|rep|associate|agent|advisor|specialist)"#, #"support (specialist|representative|rep|associate|agent|advocate)"#,
		#"retention (specialist|agent)"#, #"guest (service|relations)"#, #"reservations? (agent|specialist|sales)"#, #"travel (agent|advisor|consultant)"#,
		#"care (advocate|representative)"#, #"consumer (advocate|care)"#, #"\b(client care advisor|customer resolutions specialist|customer resolution specialist|customer liaison|member experience advisor|customer assistance representative)\b"#, #"cx (associate|specialist|agent)"#, #"account (representative|specialist)"#, #"collections? (specialist|representative|agent)"#, #"concierge"#),
		["customer service", "call center", "member services", "support specialist", "customer advocate", "client experience", "customer relations", "customer resolutions", "customer liaison"], true),
	CatDef(name: Cat.project, kw(#"project (coordinator|manager|assistant|associate|analyst|specialist)"#, #"program (coordinator|assistant|associate|specialist|manager)"#, #"implementation (specialist|consultant|coordinator)"#,
		#"scrum"#, #"business analyst"#, #"event (coordinator|planner|specialist)"#, #"operations (analyst|manager)"#, #"strategy (&|and) operations"#, #"bizops"#, #"business operations"#, #"product (manager|owner|specialist)"#),
		["project coordinator", "program coordinator", "coordinator"], true),
	CatDef(name: Cat.data, kw(#"data entry"#, #"administrative"#, #"admin(istrator)? assistant"#, #"office (assistant|coordinator|clerk|administrator|manager)"#, #"clerk"#, #"receptionist"#,
		#"virtual assistant"#, #"executive assistant"#, #"personal assistant"#, #"transcription"#, #"transcriptionist"#, #"typist"#, #"captioner"#, #"records (specialist|clerk|coordinator)"#,
		#"document(ation)? (specialist|processor|clerk|control|coordinator)"#, #"back office"#, #"office support"#, #"administrative support"#, #"records management (specialist|associate|assistant)"#, #"operations (assistant|associate|specialist|coordinator)"#, #"assistant"#,
		#"processing (specialist|associate|clerk)"#, #"processor"#, #"data (specialist|coordinator|associate|processor)"#, #"\b(document imaging (clerk|specialist|associate)|records technician|file clerk|data capture operator|data quality associate)\b"#, #"quality (reviewer|auditor)"#, #"mail ?room"#, #"indexing"#, #"secretary"#,
		#"data (input|keyer|keying|capture|verification|validation|collection|cleanup|clean[- ]up|integrity|quality)"#, #"keyer"#, #"order (entry|processing|processor)"#, #"(claims|invoice|payment|application|enrollment|intake|loan|mortgage) (processor|processing)"#,
		#"(intake|enrollment|registration|scheduling|admissions) (coordinator|specialist|clerk|representative)"#, #"(medical|legal|general) transcription"#, #"(catalog|product data|listing|content) (specialist|coordinator|associate)"#, #"\bentry level (admin|office)"#),
		["data entry", "administrative", "assistant", "transcription", "data entry clerk", "order entry", "data processor", "typist", "document processing", "office support", "records management", "document imaging", "records technician"], true),
]

let catDefs = specializedCatDefs + expandedCatDefs + legacyCatDefs

/// Explicit secondary roles can be recovered when a different legacy category
/// won the first match. Do not use broad words such as assistant, support or
/// sales alone: they would silently expand narrow occupational searches.
let explicitSecondaryRoles: [(name: String, re: Rx)] = [
    (Cat.chat, kw(#"\b(live chat|chat (agent|support|representative|specialist)|email support|non[- ]?(phone|voice)|messaging support|ticketing support)\b"#)),
    (Cat.callCenter, kw(#"\b(call\s*cent(er|re)|contact\s*cent(er|re)|inbound call|outbound call|phone support|telephone banking|call handling|call taker)\b"#)),
    (Cat.service, kw(#"\b(customer (service|support|care|experience|advocate)|member (services?|support|care)|client (services?|support|care)|customer happiness)\b"#)),
    (Cat.data, kw(#"\b(data (entry|input|keying|capture|verification|validation)|administrative assistant|office clerk|records clerk|document processing|order entry|(claims|loan|invoice|payment|application) (processor|processing))\b"#)),
    (Cat.accounting, kw(#"\b(accounts? (payable|receivable)|payroll (specialist|clerk|associate|coordinator)|bookkeep(er|ing)|invoice processing|general ledger)\b"#)),
    (Cat.it, kw(#"\b(help ?desk|service desk|desktop support|technical support|it support|application support)\b"#)),
    (Cat.insClaim, kw(#"\b(claims (processor|adjuster|examiner|representative|specialist)|insurance verification|policyholder service|first notice of loss)\b"#)),
    (Cat.hr, kw(#"\b(human resources|talent acquisition|employee relations|hr (assistant|coordinator|specialist)|benefits administration)\b"#)),
    (Cat.sales, kw(#"\b(inside sales|sales representative|account executive|business development representative|appointment setter)\b"#)),
    (Cat.project, kw(#"\b(project coordinator|program coordinator|project assistant|implementation coordinator|business operations)\b"#))
]


public enum Categories {
    /// Display order: the original four first, then the rest.
    public static let all: [String] = [Cat.data, Cat.service, Cat.callCenter, Cat.chat, Cat.health, Cat.insClaim, Cat.it, Cat.sales, Cat.accounting, Cat.finance, Cat.hr, Cat.marketing, Cat.writing, Cat.design, Cat.project, Cat.education, Cat.translation, Cat.legal, Cat.logistics, Cat.ai, Cat.realEstate, Cat.tech, Cat.clinical, Cat.retail, Cat.food, Cat.warehouse, Cat.manufacturing, Cat.trades, Cat.facilities, Cat.security, Cat.driving, Cat.hospitality, Cat.personalCare, Cat.caregiving, Cat.labScience, Cat.childcare, Cat.automotive, Cat.publicSafety, Cat.agriculture, Cat.library, Cat.nonprofit, Cat.cybersecurity, Cat.dataAnalytics, Cat.qualityTesting, Cat.productUX, Cat.ecommerce, Cat.customerSuccess, Cat.technicalWriting, Cat.mediaProduction, Cat.gaming, Cat.telecom, Cat.energy, Cat.environment, Cat.architecture, Cat.aviation, Cat.dental, Cat.veterinary, Cat.pharma, Cat.researchMarket, Cat.government, Cat.sports, Cat.medicalRecords, Cat.underwriting, Cat.travelPlanning, Cat.documentControl, Cat.grantsResearch, Cat.accessibility]

    /// Stable groupings for the occupational search picker, independent of display priority.
    public static let searchGroups: [(name: String, categories: [String])] = [
        ("Customer support & office", [Cat.data, Cat.service, Cat.callCenter, Cat.chat, Cat.sales, Cat.customerSuccess, Cat.documentControl]),
        ("Business & finance", [Cat.accounting, Cat.finance, Cat.insClaim, Cat.hr, Cat.project, Cat.legal, Cat.realEstate, Cat.ecommerce, Cat.researchMarket, Cat.underwriting]),
        ("Technology & data", [Cat.it, Cat.tech, Cat.ai, Cat.cybersecurity, Cat.dataAnalytics, Cat.qualityTesting, Cat.productUX, Cat.technicalWriting, Cat.telecom]),
        ("Health & science", [Cat.health, Cat.clinical, Cat.caregiving, Cat.labScience, Cat.dental, Cat.veterinary, Cat.pharma, Cat.personalCare, Cat.medicalRecords]),
        ("Creative & education", [Cat.marketing, Cat.writing, Cat.design, Cat.education, Cat.translation, Cat.mediaProduction, Cat.gaming, Cat.childcare, Cat.library, Cat.sports, Cat.grantsResearch, Cat.accessibility]),
        ("Retail & hospitality", [Cat.retail, Cat.food, Cat.hospitality, Cat.travelPlanning]),
        ("Trades & transport", [Cat.logistics, Cat.warehouse, Cat.manufacturing, Cat.trades, Cat.facilities, Cat.driving, Cat.automotive, Cat.agriculture, Cat.energy, Cat.environment, Cat.architecture, Cat.aviation]),
        ("Public & community services", [Cat.security, Cat.publicSafety, Cat.government, Cat.nonprofit]),
    ]

    /// Filter category names and their real employer-search aliases.
    public static func matchingSearchCategories(_ query: String) -> [String] {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return all }
        return all.filter { name in
            let aliases = catDefs.first(where: { $0.name == name })?.terms ?? []
            let text = ([name] + aliases).joined(separator: " ").lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    /// Apply a group or filtered selection without losing other selected types.
    public static func updatingSelection(_ current: [String], categories: [String], enabled: Bool) -> [String] {
        var selected = Set(current)
        if enabled { selected.formUnion(categories) } else { selected.subtract(categories) }
        let known = all.filter { selected.contains($0) }
        return known + current.filter { !all.contains($0) && selected.contains($0) }
    }

    /// Switched on for new users.
    public static var defaults: [String] {
        let on = Dictionary(uniqueKeysWithValues: catDefs.map { ($0.name, $0.isDefault) })
        return all.filter { on[$0] == true }
    }

    /// The search words for the given job types.
    public static func terms(_ cats: Set<String>) -> [String] {
        catDefs.filter { cats.contains($0.name) }.flatMap { $0.terms }
    }
}

/// Occupation presets replace only the occupational selection.
public enum JobTypePreset: String, CaseIterable, Identifiable, Sendable {
    case defaults, all, callCenter, office, healthcare, technology, finance, local
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .defaults: return "Recommended defaults"
        case .all: return "All job types"
        case .callCenter: return "Call / contact center · all industries"
        case .office: return "Office & administration"
        case .healthcare: return "Healthcare & insurance"
        case .technology: return "Technology & data"
        case .finance: return "Finance & accounting"
        case .local: return "Retail, hospitality & logistics"
        }
    }
    public var categories: [String] {
        let types: [String]
        switch self {
        case .defaults: return Categories.defaults
        case .all: return Categories.all
        case .callCenter: types = [Cat.service, Cat.callCenter, Cat.chat]
        case .office: types = [Cat.data, Cat.hr, Cat.project, Cat.legal, Cat.documentControl]
        case .healthcare: types = [Cat.health, Cat.insClaim, Cat.clinical, Cat.caregiving, Cat.dental, Cat.veterinary, Cat.pharma, Cat.medicalRecords, Cat.underwriting]
        case .technology: types = [Cat.it, Cat.tech, Cat.ai, Cat.cybersecurity, Cat.dataAnalytics, Cat.qualityTesting, Cat.productUX, Cat.technicalWriting, Cat.telecom]
        case .finance: types = [Cat.accounting, Cat.finance, Cat.insClaim, Cat.underwriting]
        case .local: types = [Cat.retail, Cat.food, Cat.hospitality, Cat.warehouse, Cat.logistics, Cat.driving, Cat.travelPlanning]
        }
        let selected = Set(types)
        return Categories.all.filter { selected.contains($0) }
    }
    public func apply(to settings: inout Settings) {
        settings.categories = categories
        if self == .callCenter {
            // Support channels, not the employer's industry, define this search.
            settings.filterIndustries = []
            settings.filterCategories = []
        }
    }
}

/// Search presets make explicit, scoped changes without resetting other filters.
public enum JobSearchPreset: String, CaseIterable, Identifiable, Sendable {
    case callCenter, phoneSupport, chatEmail, customerService, dataEntry, healthcareAdmin, technology, finance, localJobs, allOccupations
    case medicalRecords, underwriting, travelPlanning, documentControl, grantsResearch, accessibility, hrRecruiting, logisticsDispatch, education, customerSuccess, ecommerce, cybersecurity
    case accountingPayroll, bankingFraud, insuranceClaims, salesAccounts, marketingSocial, projectOperations, legalCompliance, propertyRealEstate, marketResearch, governmentPublic, nonprofitCommunity, libraryArchives
    case techSupport, softwareEngineering, analyticsBI, softwareQA, productDesign, aiTraining, creativeDesign, writingEditing, translationLanguages, technicalDocs, mediaProduction, gamingEsports, telecomNetwork
    case clinicalCare, caregiving, labResearch, dentalCare, veterinaryCare, pharmacy, personalWellness, childcareYouth
    case retailStores, foodCulinary, warehouseFulfillment, manufacturingProduction, constructionTrades, facilitiesMaintenance, securityProtection, deliveryDriving, hotelEvents, automotiveService, emergencyPublicSafety, agricultureOutdoor, utilitiesEnergy, environmentSustainability, architectureDrafting, aviationAirport, sportsRecreation
    case fresh, threeDays, balanced, twoWeeks, broad, ninetyDays, anyDate, datedOnly, gentle
    case remote, fullyRemote, hybrid, office, remoteHybrid, allModes
    case fullTime, partTime, contract, temporary, anyEmployment, entryLevel, allExperience
    case listedPay, anyPay, pay20, pay25, healthInsurance, paidTraining, retirement, equipment, anyBenefits
    case weekday, dayShift, flexible, evening, weekends, anySchedule
    case companySites, jobBoards, allSources
    public var id: String { rawValue }
    public static let groups = ["Occupations","Business & professional","Technology & creative","Health & science","Field & service occupations","Recency & speed","Work arrangement","Employment","Pay & benefits","Schedule","Sources"]
    private static let occupationGroups: Set<String> = ["Occupations", "Business & professional", "Technology & creative", "Health & science", "Field & service occupations"]
    public var group: String {
        switch self {
        case .callCenter, .phoneSupport, .chatEmail, .customerService, .dataEntry, .healthcareAdmin, .technology, .finance, .localJobs, .allOccupations, .medicalRecords, .underwriting, .travelPlanning, .documentControl, .grantsResearch, .accessibility, .hrRecruiting, .logisticsDispatch, .education, .customerSuccess, .ecommerce, .cybersecurity: return "Occupations"
        case .accountingPayroll, .bankingFraud, .insuranceClaims, .salesAccounts, .marketingSocial, .projectOperations, .legalCompliance, .propertyRealEstate, .marketResearch, .governmentPublic, .nonprofitCommunity, .libraryArchives: return "Business & professional"
        case .techSupport, .softwareEngineering, .analyticsBI, .softwareQA, .productDesign, .aiTraining, .creativeDesign, .writingEditing, .translationLanguages, .technicalDocs, .mediaProduction, .gamingEsports, .telecomNetwork: return "Technology & creative"
        case .clinicalCare, .caregiving, .labResearch, .dentalCare, .veterinaryCare, .pharmacy, .personalWellness, .childcareYouth: return "Health & science"
        case .retailStores, .foodCulinary, .warehouseFulfillment, .manufacturingProduction, .constructionTrades, .facilitiesMaintenance, .securityProtection, .deliveryDriving, .hotelEvents, .automotiveService, .emergencyPublicSafety, .agricultureOutdoor, .utilitiesEnergy, .environmentSustainability, .architectureDrafting, .aviationAirport, .sportsRecreation: return "Field & service occupations"
        case .fresh, .threeDays, .balanced, .twoWeeks, .broad, .ninetyDays, .anyDate, .datedOnly, .gentle: return "Recency & speed"
        case .remote, .fullyRemote, .hybrid, .office, .remoteHybrid, .allModes: return "Work arrangement"
        case .fullTime, .partTime, .contract, .temporary, .anyEmployment, .entryLevel, .allExperience: return "Employment"
        case .listedPay, .anyPay, .pay20, .pay25, .healthInsurance, .paidTraining, .retirement, .equipment, .anyBenefits: return "Pay & benefits"
        case .weekday, .dayShift, .flexible, .evening, .weekends, .anySchedule: return "Schedule"
        case .companySites, .jobBoards, .allSources: return "Sources"
        }
    }
    public var title: String {
        switch self {
        case .callCenter: return "Call / contact center · all industries"
        case .phoneSupport: return "Phone & contact center only"
        case .chatEmail: return "Chat & email only"
        case .customerService: return "Customer support"
        case .dataEntry: return "Data entry & administration"
        case .healthcareAdmin: return "Healthcare administration & insurance"
        case .technology: return "Technology & data"
        case .finance: return "Finance & accounting"
        case .localJobs: return "Retail, hospitality & logistics"
        case .allOccupations: return "All job types"
        case .medicalRecords: return "Medical records & coding"
        case .underwriting: return "Insurance underwriting & policies"
        case .travelPlanning: return "Travel planning & booking"
        case .documentControl: return "Document control & records"
        case .grantsResearch: return "Grants & research administration"
        case .accessibility: return "Accessibility & disability services"
        case .hrRecruiting: return "HR & recruiting"
        case .logisticsDispatch: return "Logistics & dispatch"
        case .education: return "Education & tutoring"
        case .customerSuccess: return "Customer success & onboarding"
        case .ecommerce: return "E-commerce & merchandising"
        case .cybersecurity: return "Cybersecurity & privacy"
        case .accountingPayroll: return "Accounting, payroll & bookkeeping"
        case .bankingFraud: return "Banking, lending & fraud"
        case .insuranceClaims: return "Claims & benefits"
        case .salesAccounts: return "Sales & account management"
        case .marketingSocial: return "Marketing & social media"
        case .projectOperations: return "Project & operations coordination"
        case .legalCompliance: return "Legal & compliance"
        case .propertyRealEstate: return "Real estate & property"
        case .marketResearch: return "Market research & insights"
        case .governmentPublic: return "Government & public administration"
        case .nonprofitCommunity: return "Nonprofit & community outreach"
        case .libraryArchives: return "Libraries, archives & museums"
        case .techSupport: return "IT & technical support"
        case .softwareEngineering: return "Software & engineering"
        case .analyticsBI: return "Analytics & business intelligence"
        case .softwareQA: return "Software testing & quality assurance"
        case .productDesign: return "Product & UX research"
        case .aiTraining: return "AI training & data labeling"
        case .creativeDesign: return "Graphic design & creative"
        case .writingEditing: return "Writing & editing"
        case .translationLanguages: return "Translation & interpreting"
        case .technicalDocs: return "Technical writing & documentation"
        case .mediaProduction: return "Audio, video & media production"
        case .gamingEsports: return "Gaming & esports"
        case .telecomNetwork: return "Telecom & network services"
        case .clinicalCare: return "Licensed clinical & telehealth"
        case .caregiving: return "Caregiving & direct support"
        case .labResearch: return "Laboratory & science"
        case .dentalCare: return "Dental & oral healthcare"
        case .veterinaryCare: return "Veterinary & animal care"
        case .pharmacy: return "Pharmacy & pharmaceutical"
        case .personalWellness: return "Personal care & wellness"
        case .childcareYouth: return "Childcare & youth programs"
        case .retailStores: return "Retail & store operations"
        case .foodCulinary: return "Food service & culinary"
        case .warehouseFulfillment: return "Warehouse & fulfillment"
        case .manufacturingProduction: return "Manufacturing & production"
        case .constructionTrades: return "Skilled trades & construction"
        case .facilitiesMaintenance: return "Facilities & maintenance"
        case .securityProtection: return "Security & protective services"
        case .deliveryDriving: return "Driving & delivery"
        case .hotelEvents: return "Hotels, tourism & events"
        case .automotiveService: return "Automotive & equipment service"
        case .emergencyPublicSafety: return "Public safety & emergency response"
        case .agricultureOutdoor: return "Agriculture & outdoor services"
        case .utilitiesEnergy: return "Energy & utilities"
        case .environmentSustainability: return "Environment & sustainability"
        case .architectureDrafting: return "Architecture & drafting"
        case .aviationAirport: return "Aviation & airport services"
        case .sportsRecreation: return "Sports & recreation"
        case .fresh: return "Fresh & fast · 1 day"
        case .threeDays: return "Recent · 3 days"
        case .balanced: return "Balanced · 7 days"
        case .twoWeeks: return "Last 14 days"
        case .broad: return "Broad · 30 days"
        case .ninetyDays: return "Last 90 days"
        case .anyDate: return "Any posting date"
        case .datedOnly: return "Known posting date only"
        case .gentle: return "Gentle search"
        case .remote: return "Remote only"
        case .fullyRemote: return "Remote · no stated in-person attendance"
        case .hybrid: return "Hybrid only"
        case .office: return "In-office only"
        case .remoteHybrid: return "Remote or hybrid"
        case .allModes: return "All work arrangements"
        case .fullTime: return "Full-time only"
        case .partTime: return "Part-time only"
        case .contract: return "Contract only"
        case .temporary: return "Temporary or seasonal"
        case .anyEmployment: return "Any employment type"
        case .entryLevel: return "Entry-level jobs"
        case .allExperience: return "All experience levels"
        case .listedPay: return "Listed pay only"
        case .anyPay: return "Any pay (including unlisted)"
        case .pay20: return "Listed pay · minimum $20/hour"
        case .pay25: return "Listed pay · minimum $25/hour"
        case .healthInsurance: return "Health insurance stated"
        case .paidTraining: return "Paid training stated"
        case .retirement: return "401(k) stated"
        case .equipment: return "Equipment provided stated"
        case .anyBenefits: return "Any benefits"
        case .weekday: return "Monday–Friday stated"
        case .dayShift: return "Day shift stated"
        case .flexible: return "Flexible schedule stated"
        case .evening: return "Evening/night shift stated"
        case .weekends: return "Weekend schedule stated"
        case .anySchedule: return "Any schedule"
        case .companySites: return "Company career sites only"
        case .jobBoards: return "Job boards only"
        case .allSources: return "Company sites and job boards"
        }
    }
    public func apply(to settings: inout Settings) {
        if Self.occupationGroups.contains(group) { settings.filterCategories = [] }
        switch self {
        case .callCenter: JobTypePreset.callCenter.apply(to: &settings)
        case .phoneSupport: settings.categories = [Cat.callCenter]
        case .chatEmail: settings.categories = [Cat.chat]
        case .customerService: settings.categories = [Cat.service, Cat.callCenter, Cat.chat, Cat.customerSuccess]
        case .dataEntry: settings.categories = [Cat.data]
        case .healthcareAdmin: settings.categories = [Cat.health, Cat.insClaim]
        case .technology: JobTypePreset.technology.apply(to: &settings)
        case .finance: JobTypePreset.finance.apply(to: &settings)
        case .localJobs: JobTypePreset.local.apply(to: &settings)
        case .allOccupations: JobTypePreset.all.apply(to: &settings)
        case .medicalRecords: settings.categories = [Cat.medicalRecords]
        case .underwriting: settings.categories = [Cat.underwriting]
        case .travelPlanning: settings.categories = [Cat.travelPlanning, Cat.hospitality]
        case .documentControl: settings.categories = [Cat.documentControl, Cat.data]
        case .grantsResearch: settings.categories = [Cat.grantsResearch]
        case .accessibility: settings.categories = [Cat.accessibility]
        case .hrRecruiting: settings.categories = [Cat.hr]
        case .logisticsDispatch: settings.categories = [Cat.logistics, Cat.warehouse]
        case .education: settings.categories = [Cat.education, Cat.childcare]
        case .customerSuccess: settings.categories = [Cat.customerSuccess]
        case .ecommerce: settings.categories = [Cat.ecommerce]
        case .cybersecurity: settings.categories = [Cat.cybersecurity]
        case .accountingPayroll: settings.categories = [Cat.accounting]
        case .bankingFraud: settings.categories = [Cat.finance]
        case .insuranceClaims: settings.categories = [Cat.insClaim]
        case .salesAccounts: settings.categories = [Cat.sales]
        case .marketingSocial: settings.categories = [Cat.marketing]
        case .projectOperations: settings.categories = [Cat.project]
        case .legalCompliance: settings.categories = [Cat.legal]
        case .propertyRealEstate: settings.categories = [Cat.realEstate]
        case .marketResearch: settings.categories = [Cat.researchMarket]
        case .governmentPublic: settings.categories = [Cat.government]
        case .nonprofitCommunity: settings.categories = [Cat.nonprofit]
        case .libraryArchives: settings.categories = [Cat.library]
        case .techSupport: settings.categories = [Cat.it]
        case .softwareEngineering: settings.categories = [Cat.tech]
        case .analyticsBI: settings.categories = [Cat.dataAnalytics]
        case .softwareQA: settings.categories = [Cat.qualityTesting]
        case .productDesign: settings.categories = [Cat.productUX]
        case .aiTraining: settings.categories = [Cat.ai]
        case .creativeDesign: settings.categories = [Cat.design]
        case .writingEditing: settings.categories = [Cat.writing]
        case .translationLanguages: settings.categories = [Cat.translation]
        case .technicalDocs: settings.categories = [Cat.technicalWriting]
        case .mediaProduction: settings.categories = [Cat.mediaProduction]
        case .gamingEsports: settings.categories = [Cat.gaming]
        case .telecomNetwork: settings.categories = [Cat.telecom]
        case .clinicalCare: settings.categories = [Cat.clinical]
        case .caregiving: settings.categories = [Cat.caregiving]
        case .labResearch: settings.categories = [Cat.labScience]
        case .dentalCare: settings.categories = [Cat.dental]
        case .veterinaryCare: settings.categories = [Cat.veterinary]
        case .pharmacy: settings.categories = [Cat.pharma]
        case .personalWellness: settings.categories = [Cat.personalCare]
        case .childcareYouth: settings.categories = [Cat.childcare]
        case .retailStores: settings.categories = [Cat.retail]
        case .foodCulinary: settings.categories = [Cat.food]
        case .warehouseFulfillment: settings.categories = [Cat.warehouse]
        case .manufacturingProduction: settings.categories = [Cat.manufacturing]
        case .constructionTrades: settings.categories = [Cat.trades]
        case .facilitiesMaintenance: settings.categories = [Cat.facilities]
        case .securityProtection: settings.categories = [Cat.security]
        case .deliveryDriving: settings.categories = [Cat.driving]
        case .hotelEvents: settings.categories = [Cat.hospitality]
        case .automotiveService: settings.categories = [Cat.automotive]
        case .emergencyPublicSafety: settings.categories = [Cat.publicSafety]
        case .agricultureOutdoor: settings.categories = [Cat.agriculture]
        case .utilitiesEnergy: settings.categories = [Cat.energy]
        case .environmentSustainability: settings.categories = [Cat.environment]
        case .architectureDrafting: settings.categories = [Cat.architecture]
        case .aviationAirport: settings.categories = [Cat.aviation]
        case .sportsRecreation: settings.categories = [Cat.sports]
        case .fresh: settings.days = 1; settings.searchSpeed = "fast"
        case .threeDays: settings.days = 3
        case .balanced: settings.days = 7; settings.searchSpeed = "normal"
        case .twoWeeks: settings.days = 14
        case .broad: settings.days = 30; settings.searchSpeed = "normal"
        case .ninetyDays: settings.days = 90
        case .anyDate: settings.days = 365; settings.requirePostingDate = false
        case .datedOnly: settings.requirePostingDate = true
        case .gentle: settings.searchSpeed = "gentle"
        case .remote: settings.workModes = [.remote]; settings.searchNoInPerson = false
        case .fullyRemote: settings.workModes = [.remote]; settings.searchNoInPerson = true
        case .hybrid: settings.workModes = [.hybrid]; settings.onlyUSWide = false
        case .office: settings.workModes = [.office]; settings.onlyUSWide = false
        case .remoteHybrid: settings.workModes = [.remote, .hybrid]; settings.onlyUSWide = false
        case .allModes: settings.workModes = Set(WorkMode.allCases); settings.onlyUSWide = false
        case .fullTime: settings.searchEmploymentTypes = ["Full-time"]
        case .partTime: settings.searchEmploymentTypes = ["Part-time"]
        case .contract: settings.searchEmploymentTypes = ["Contract"]
        case .temporary: settings.searchEmploymentTypes = ["Temporary", "Seasonal"]
        case .anyEmployment: settings.searchEmploymentTypes = []
        case .entryLevel: settings.searchEntryLevelOnly = true; settings.includeSenior = false
        case .allExperience: settings.searchEntryLevelOnly = false; settings.includeSenior = true
        case .listedPay: settings.requirePay = true
        case .anyPay: settings.requirePay = false; settings.minPayHourly = 0
        case .pay20: settings.requirePay = true; settings.minPayHourly = 20
        case .pay25: settings.requirePay = true; settings.minPayHourly = 25
        case .healthInsurance: settings.searchRequiredBenefits = ["Health insurance"]
        case .paidTraining: settings.searchRequiredBenefits = ["Paid training"]
        case .retirement: settings.searchRequiredBenefits = ["401(k)"]
        case .equipment: settings.searchEquipmentProvided = true
        case .anyBenefits: settings.searchRequiredBenefits = []; settings.searchEquipmentProvided = false
        case .weekday: settings.searchSchedules = ["Monday–Friday"]
        case .dayShift: settings.searchSchedules = ["Day shift"]
        case .flexible: settings.searchSchedules = ["Flexible schedule"]
        case .evening: settings.searchSchedules = ["Evening shift", "Night shift", "Overnight shift"]
        case .weekends: settings.searchSchedules = ["Weekends"]
        case .anySchedule: settings.searchSchedules = []
        case .companySites: settings.useSaved = true; settings.useFeeds = false
        case .jobBoards: settings.useSaved = false; settings.useFeeds = true
        case .allSources: settings.useSaved = true; settings.useFeeds = true
        }
    }
}

let reSenior = kw(#"senior"#, #"sr\b\.?"#, #"manager"#, #"director"#, #"vice president"#, #"\bvp\b"#, #"head of"#, #"principal"#, #"chief"#, #"supervisor"#, #"lead\b"#, #"staff (engineer|accountant)"#, #"executive director"#)
let reNotSenior = kw(#"(account|case|care|community|social media|content|property|project|program|product|office|claims|benefits|(customer|client) success) manager"#, #"team lead\b"#, #"lead generation"#)
let reIntern = kw(#"intern\b"#, #"internship"#, #"co[- ]?op\b"#, #"externship"#, #"volunteer"#, #"unpaid"#)

let explicitContactCenterTitle = Rx(#"(?i)\b(?:call|contact)\s*cent(?:er|re)\b|\b(?:customer care|customer service)\s*cent(?:er|re)\b|\b(?:call taker|call handling|telephone banking|phone banking|patient service cent(?:er|re)|customer contact (?:agent|representative|specialist|advisor)|(?:inbound|outbound) (?:customer service|customer support|call agent|call representative)|(?:phone|telephone|voice) (?:customer service|customer support|support))\b"#)

private let titleSeparators = Rx(#"(?<=\p{L})[-–—‑](?=\p{L})|[\s\u00A0]+"#)

/// Normalize only search text; preserve the original title for display and application.
func normalizedCategoryTitle(_ title: String) -> String {
    titleSeparators.replace(title, with: " ").trimmed
}

func titleAllowedForSearch(_ normalized: String, includeSenior: Bool) -> Bool {
    if reIntern.matches(normalized) { return false }
    return includeSenior || !reSenior.matches(reNotSenior.replace(normalized, with: ""))
}

/// A job type for a title, or nil if it doesn't fit any (senior roles excluded unless asked).
public func categorize(_ title: String, includeSenior: Bool = false) -> String? {
    let normalized = normalizedCategoryTitle(title)
    guard titleAllowedForSearch(normalized, includeSenior: includeSenior) else { return nil }
    return catDefs.first { $0.re.matches(normalized) || (normalized != title && $0.re.matches(title)) }?.name
}

// MARK: - Industries

/// Industries used to filter, sort and group jobs, from the company's group name.
public let industries = ["Call centers & outsourcing", "Banking & finance", "Insurance", "Healthcare", "Tech & telecom", "Retail & e-commerce",
                         "Travel & transportation", "Education", "Government & nonprofit", "Home, energy & services", "Staffing", "Translation", "Other"]

public func industryOf(_ group: String) -> String {
    let g = group.lowercased()
    if g.contains("translation") || g.contains("language") { return "Translation" }
    if g.contains("health") || g.contains("pharma") || g.contains("medical") { return "Healthcare" }
    if g.contains("insur") || g.contains("claims") || g.contains("broker") || g.contains("retirement") { return "Insurance" }
    if g.contains("bank") || g.contains("financ") || g.contains("mortgage") || g.contains("loan") || g.contains("invest") || g.contains("wealth") || g.contains("credit") { return "Banking & finance" }
    if g.contains("call") || g.contains("contact") || g.contains("outsourc") || g.contains("work-at-home") || g.contains("customer experience") { return "Call centers & outsourcing" }
    if g.contains("tech") || g.contains("saas") || g.contains("telecom") || g.contains("software") || g.contains("ai ") || g.hasPrefix("ai") { return "Tech & telecom" }
    if g.contains("retail") || g.contains("commerce") { return "Retail & e-commerce" }
    if g.contains("travel") || g.contains("hospitality") || g.contains("transport") || g.contains("auto") { return "Travel & transportation" }
    if g.contains("educat") || g.contains("tutor") { return g.contains("government") ? "Government & nonprofit" : "Education" }
    if g.contains("government") || g.contains("nonprofit") { return "Government & nonprofit" }
    if g.contains("staffing") || g.contains("recruit") { return "Staffing" }
    if g.contains("energy") || g.contains("utilit") || g.contains("solar") || g.contains("home") || g.contains("security") || g.contains("real estate") { return "Home, energy & services" }
    return "Other"
}

// MARK: - Icons

/// An SF Symbol for each job type.
public func categoryIcon(_ cat: String) -> String {
    switch cat {
    case Cat.data: return "keyboard"
    case Cat.service: return "person.2.fill"
    case Cat.callCenter: return "headphones"
    case Cat.chat: return "bubble.left.and.bubble.right.fill"
    case Cat.health: return "cross.case.fill"
    case Cat.insClaim: return "doc.text.magnifyingglass"
    case Cat.it: return "desktopcomputer"
    case Cat.sales: return "chart.line.uptrend.xyaxis"
    case Cat.accounting: return "dollarsign.circle.fill"
    case Cat.finance: return "building.columns.fill"
    case Cat.hr: return "person.crop.rectangle.stack.fill"
    case Cat.marketing: return "megaphone.fill"
    case Cat.writing: return "pencil.line"
    case Cat.design: return "paintpalette.fill"
    case Cat.project: return "list.bullet.clipboard.fill"
    case Cat.education: return "graduationcap.fill"
    case Cat.translation: return "character.bubble.fill"
    case Cat.legal: return "scale.3d"
    case Cat.logistics: return "shippingbox.fill"
    case Cat.ai: return "cpu"
    case Cat.tech: return "chevron.left.forwardslash.chevron.right"
    case Cat.clinical: return "stethoscope"
    case Cat.realEstate: return "house.fill"
    case Cat.retail: return "cart.fill"
    case Cat.food: return "fork.knife"
    case Cat.warehouse: return "shippingbox.fill"
    case Cat.manufacturing: return "gearshape.2.fill"
    case Cat.trades: return "hammer.fill"
    case Cat.facilities: return "wrench.and.screwdriver.fill"
    case Cat.security: return "shield.fill"
    case Cat.driving: return "truck.box.fill"
    case Cat.hospitality: return "bed.double.fill"
    case Cat.personalCare: return "figure.mind.and.body"
    case Cat.caregiving: return "heart.fill"
    case Cat.labScience: return "testtube.2"
    case Cat.childcare: return "figure.2.and.child.holdinghands"
    case Cat.automotive: return "car.fill"
    case Cat.publicSafety: return "cross.case.fill"
    case Cat.agriculture: return "leaf.fill"
    case Cat.library: return "books.vertical.fill"
    case Cat.nonprofit: return "hands.sparkles.fill"
    case Cat.cybersecurity: return "lock.shield.fill"
    case Cat.dataAnalytics: return "chart.bar.xaxis"
    case Cat.qualityTesting: return "checkmark.seal.fill"
    case Cat.productUX: return "square.stack.3d.up.fill"
    case Cat.ecommerce: return "bag.fill"
    case Cat.customerSuccess: return "person.crop.circle.badge.checkmark"
    case Cat.technicalWriting: return "doc.text.fill"
    case Cat.mediaProduction: return "waveform"
    case Cat.gaming: return "gamecontroller.fill"
    case Cat.telecom: return "antenna.radiowaves.left.and.right"
    case Cat.energy: return "bolt.fill"
    case Cat.environment: return "leaf.circle.fill"
    case Cat.architecture: return "ruler.fill"
    case Cat.aviation: return "airplane"
    case Cat.dental: return "cross.case.fill"
    case Cat.veterinary: return "pawprint.fill"
    case Cat.pharma: return "pills.fill"
    case Cat.researchMarket: return "chart.pie.fill"
    case Cat.government: return "building.columns.fill"
    case Cat.sports: return "sportscourt.fill"
    case Cat.medicalRecords: return "cross.case"
    case Cat.underwriting: return "doc.text.magnifyingglass"
    case Cat.travelPlanning: return "airplane"
    case Cat.documentControl: return "folder"
    case Cat.grantsResearch: return "building.columns"
    case Cat.accessibility: return "accessibility"
    case Cat.extra: return "text.magnifyingglass"
    default: return "briefcase.fill"
    }
}

/// An SF Symbol for each industry.
public func industryIcon(_ industry: String) -> String {
    switch industry {
    case "Call centers & outsourcing": return "phone.connection.fill"
    case "Banking & finance": return "banknote.fill"
    case "Insurance": return "umbrella.fill"
    case "Healthcare": return "cross.fill"
    case "Tech & telecom": return "antenna.radiowaves.left.and.right"
    case "Retail & e-commerce": return "cart.fill"
    case "Travel & transportation": return "airplane"
    case "Education": return "book.fill"
    case "Government & nonprofit": return "building.columns"
    case "Home, energy & services": return "bolt.house.fill"
    case "Staffing": return "person.3.fill"
    case "Translation": return "globe"
    default: return "building.2"
    }
}

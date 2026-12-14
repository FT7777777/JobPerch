package main

import (
	"fmt"
	"html"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Category names shown in the app.
const (
	CatData        = "Data entry & admin"
	CatService     = "Customer service & support"
	CatCallCenter  = "Call & contact center"
	CatHealth      = "Healthcare admin & billing"
	CatInsClaim    = "Insurance claims & benefits"
	CatIT          = "IT & tech support"
	CatSales       = "Sales & account management"
	CatAccounting  = "Accounting, bookkeeping & payroll"
	CatFinance     = "Banking, lending & fraud"
	CatHR          = "HR & recruiting"
	CatMarketing   = "Marketing & social media"
	CatWriting     = "Writing & editing"
	CatDesign      = "Design & creative"
	CatProject     = "Project & operations coordination"
	CatEducation   = "Education, tutoring & admissions"
	CatTranslation = "Translation & interpreting"
	CatLegal       = "Legal & compliance"
	CatLogistics   = "Logistics, dispatch & purchasing"
	CatAI          = "AI training, data labeling & moderation"
	CatTech        = "Software, data & engineering"
	CatClinical    = "Clinical & telehealth (licensed)"
	CatRealEstate  = "Real estate & property"
	CatExtra       = "My extra keywords"
)

func kw(words ...string) *regexp.Regexp {
	return regexp.MustCompile(`(?i)\b(` + strings.Join(words, "|") + `)`)
}

type catDef struct {
	Name    string
	Re      *regexp.Regexp
	Terms   []string // words sent to job sites that support keyword search
	Default bool     // switched on for new users
}

// catDefs is checked in order; the first match wins, so specific types come before general ones.
var catDefs = []catDef{
	{CatClinical, kw(`nurse`, `\brn\b`, `\blpn\b`, `\blvn\b`, `\bnp\b`, `physician`, `pharmacist`, `therapist`, `psycholog`, `(mental health|licensed|professional|clinical|substance( abuse)?|addiction|behavioral health|genetic) counselor`, `social worker`, `\blcsw\b`, `\blpc\b`,
		`clinician`, `clinical (reviewer|documentation|pharmacist|educator)`, `dietitian`, `nutritionist`, `case manager`, `care manager`, `telehealth`, `medical director`, `psychiatr`, `optometr`, `dentist`, `audiolog`),
		[]string{"nurse", "telehealth", "case manager"}, false},
	{CatAI, kw(`ai (trainer|training|tutor|writer|data|rater|evaluator|annotator)`, `data annotat`, `annotator`, `annotation`, `data label`, `labeler`, `search (engine )?evaluator`,
		`rater`, `content moderat`, `moderator`, `trust (and|&) safety`, `prompt (writer|engineer)`, `rlhf`, `model evaluat`),
		[]string{"AI trainer", "annotation", "content moderator"}, true},
	{CatEducation, kw(`tutor`, `teacher`, `instructor`, `instructional design`, `curriculum`, `academic (advisor|coach|success)`, `admissions? (counselor|advisor|representative|coordinator|specialist)`,
		`enrollment (counselor|advisor|coach)`, `faculty`, `adjunct`, `professor`, `teaching`, `learning (specialist|designer|experience)`, `trainer`, `training (specialist|coordinator|facilitator)`, `education`, `student (success|services|support)`),
		[]string{"tutor", "admissions", "instructional"}, true},
	{CatHealth, kw(`medical bill`, `billing (specialist|representative|rep|coordinator|associate|analyst)`, `medical cod`, `coding specialist`, `coder`,
		`medical records?`, `health information`, `insurance verification`, `benefits? verification`, `prior auth`, `authorization`,
		`patient (access|registration|service|engagement|account|financial|intake|care coordinator|scheduler|experience|advocate|navigator)`, `scheduler`, `scheduling`,
		`intake`, `referral`, `revenue cycle`, `reimbursement`, `eligibility`, `enrollment`, `pharmacy tech`, `care coordinator`, `medical (receptionist|secretary|assistant|scribe)`,
		`denials?`, `cash posting`, `payment posting`, `medical claims?`, `health ?care (claims|admin)`, `utilization`, `credentialing`, `release of information`, `\bhim\b`, `cdi specialist`),
		[]string{"billing", "patient", "medical records", "prior authorization", "coder"}, true},
	{CatInsClaim, kw(`claims?`, `adjuster`, `examiner`, `benefits? (specialist|analyst|administrator|coordinator|associate|representative|advisor)`,
		`\bpip\b`, `policy ?(service|holder)`, `underwriting (assistant|technician|associate)`, `subrogation`, `fnol`, `first notice of loss`,
		`loss (specialist|representative)`, `retirement plan`, `401\(?k\)?`, `insurance (specialist|representative|associate|coordinator|processor|service|verification)`, `licensed insurance`, `leave (specialist|administrator)`, `disability (specialist|examiner)`),
		[]string{"claims", "benefits", "insurance", "adjuster"}, true},
	{CatIT, kw(`help ?desk`, `service desk`, `desktop support`, `it support`, `it (specialist|technician|analyst|associate)`, `technical support`, `tech support`, `\bnoc\b`,
		`system administrator`, `sysadmin`, `network (technician|administrator|specialist)`, `support engineer`, `application support`, `product support`, `software support`, `technical (specialist|analyst)`),
		[]string{"help desk", "technical support", "IT support"}, true},
	{CatTech, kw(`engineer`, `developer`, `software`, `programmer`, `devops`, `data (analyst|scientist|engineer)`, `analytics`, `\bbi\b`, `business intelligence`, `\bqa\b`,
		`quality assurance`, `test(er|ing) (analyst|engineer|specialist)`, `cyber`, `security analyst`, `cloud`, `database`, `web (developer|designer)`, `salesforce (admin|developer)`, `sql`, `python`),
		[]string{"developer", "data analyst", "QA", "engineer"}, true},
	{CatTranslation, kw(`interpret`, `translat`, `locali[sz]ation`, `sign language`, `\basl\b`, `linguist`), []string{"interpreter", "translator"}, true},
	{CatLegal, kw(`paralegal`, `legal (assistant|secretary|specialist|analyst|coordinator)`, `compliance`, `contract (specialist|administrator|analyst|manager)`, `attorney`, `lawyer`,
		`litigation`, `docket`, `title (examiner|processor|officer)`, `regulatory`, `privacy (analyst|specialist)`, `\bkyc\b`, `\baml\b`), []string{"paralegal", "compliance"}, true},
	{CatFinance, kw(`loan`, `mortgage`, `underwrit`, `credit (analyst|specialist)`, `fraud`, `anti-money`, `banking`, `bank (specialist|representative)`, `escrow`, `closing (coordinator|specialist)`,
		`financial (analyst|advisor|representative|specialist|services)`, `wealth`, `investment`, `brokerage`, `teller`, `deposit`, `dispute`, `chargeback`), []string{"loan", "underwriter", "fraud", "mortgage"}, true},
	{CatAccounting, kw(`accountant`, `accounting`, `bookkeep`, `accounts? (payable|receivable)`, `\bap\b`, `\bar\b`, `payroll`, `tax (preparer|associate|specialist|professional|analyst)`,
		`auditor`, `audit (associate|analyst)`, `reconcil`, `treasury`, `billing`, `invoic`, `general ledger`, `cpa`, `finance (assistant|associate|specialist|coordinator)`),
		[]string{"accounting", "bookkeeper", "payroll", "accounts payable"}, true},
	{CatHR, kw(`recruit`, `talent acquisition`, `sourcer`, `\bhr\b`, `human resources`, `people (operations|partner|coordinator|ops)`, `onboarding (specialist|coordinator)`,
		`employee (relations|experience)`, `benefits`, `hris`, `compensation analyst`, `workforce`), []string{"recruiter", "HR", "talent"}, true},
	{CatSales, kw(`sales`, `\bsdr\b`, `\bbdr\b`, `business development`, `account (manager|executive|coordinator)`, `inside sales`, `lead generation`, `appointment setter`,
		`insurance (agent|producer)`, `customer success`, `client success`, `partnerships?`, `renewals?`, `upsell`, `closer`), []string{"sales", "account manager", "customer success"}, true},
	{CatMarketing, kw(`marketing`, `social media`, `\bseo\b`, `\bsem\b`, `\bppc\b`, `paid (search|social|media)`, `content (strategist|specialist|creator|marketing|coordinator)`,
		`community (manager|specialist|coordinator)`, `email (marketing|specialist)`, `brand`, `influencer`, `growth`, `public relations`, `\bpr\b`, `communications`, `campaign`, `ecommerce`, `e-commerce`),
		[]string{"marketing", "social media", "content"}, true},
	{CatWriting, kw(`writer`, `copywrit`, `editor`, `editorial`, `proofread`, `copy ?edit`, `technical writ`, `journalist`, `reporter`, `grant writ`, `blogger`, `content writ`),
		[]string{"writer", "editor", "copywriter"}, true},
	{CatDesign, kw(`designer`, `design`, `\bux\b`, `\bui\b`, `illustrat`, `video (editor|producer)`, `animat`, `photograph`, `creative`, `motion graphics`, `art director`),
		[]string{"designer", "video editor"}, true},
	{CatLogistics, kw(`dispatch`, `logistics`, `freight`, `supply chain`, `procurement`, `purchasing`, `buyer`, `inventory`, `shipping`, `transportation`, `fleet`, `order (management|processing|specialist)`, `vendor (management|coordinator)`, `sourcing`),
		[]string{"dispatcher", "logistics", "procurement"}, true},
	{CatRealEstate, kw(`leasing`, `property (manager|administrator|coordinator|accountant|management)`, `real estate`, `realtor`, `transaction coordinator`, `hoa`, `tenant`),
		[]string{"leasing", "property", "real estate"}, true},
	{CatCallCenter, kw(`call cent(er|re)`, `contact cent(er|re)`, `call (agent|representative|rep|specialist|associate)`, `contact (agent|representative|specialist)`,
		`inbound`, `outbound`, `phone (support|agent|rep|representative|sales|specialist|associate)`, `telephone`, `telesales`, `teleservices?`, `telemarket`,
		`answering service`, `bpo`, `customer (contact|engagement) (center|representative|agent|specialist)`, `service center (representative|agent)`),
		[]string{"call center", "contact center", "inbound", "phone"}, true},
	{CatService, kw(`customer (service|support|care|experience|solutions)`, `member (service|support|advocate|experience)`,
		`client (service|support|care)`, `service (representative|rep|associate|agent|advisor|specialist)`, `support (specialist|representative|rep|associate|agent|advocate)`,
		`chat (support|agent)`, `retention (specialist|agent)`, `guest (service|relations)`, `reservations? (agent|specialist|sales)`, `travel (agent|advisor|consultant)`,
		`care (advocate|representative)`, `consumer (advocate|care)`, `cx (associate|specialist|agent)`, `account (representative|specialist)`, `collections? (specialist|representative|agent)`, `concierge`),
		[]string{"customer service", "call center", "member services", "support specialist"}, true},
	{CatProject, kw(`project (coordinator|manager|assistant|associate|analyst|specialist)`, `program (coordinator|assistant|associate|specialist|manager)`, `implementation (specialist|consultant|coordinator)`,
		`scrum`, `business analyst`, `event (coordinator|planner|specialist)`, `operations (analyst|manager)`, `strategy (&|and) operations`, `bizops`, `business operations`, `product (manager|owner|specialist)`),
		[]string{"project coordinator", "program coordinator", "coordinator"}, true},
	{CatData, kw(`data entry`, `administrative`, `admin(istrator)? assistant`, `office (assistant|coordinator|clerk|administrator|manager)`, `clerk`, `receptionist`,
		`virtual assistant`, `executive assistant`, `personal assistant`, `transcription`, `transcriptionist`, `typist`, `captioner`, `records (specialist|clerk|coordinator)`,
		`document(ation)? (specialist|processor|clerk|control)`, `back office`, `operations (assistant|associate|specialist|coordinator)`, `assistant`,
		`processing (specialist|associate|clerk)`, `processor`, `data (specialist|coordinator|associate|processor)`, `quality (reviewer|auditor)`, `mail ?room`, `indexing`, `secretary`),
		[]string{"data entry", "administrative", "assistant", "transcription"}, true},
}

// AllCategories is the display order: the original four first, then the rest.
var AllCategories = []string{CatData, CatService, CatCallCenter, CatHealth, CatInsClaim, CatIT, CatSales, CatAccounting, CatFinance, CatHR, CatMarketing, CatWriting,
	CatDesign, CatProject, CatEducation, CatTranslation, CatLegal, CatLogistics, CatAI, CatRealEstate, CatTech, CatClinical}

// DefaultCategories are switched on for new users.
func DefaultCategories() []string {
	on := map[string]bool{}
	for _, d := range catDefs {
		on[d.Name] = d.Default
	}
	var out []string
	for _, c := range AllCategories {
		if on[c] {
			out = append(out, c)
		}
	}
	return out
}

// CategoryTerms returns the search words for the given job types.
func CategoryTerms(cats map[string]bool) []string {
	var out []string
	for _, d := range catDefs {
		if cats[d.Name] {
			out = append(out, d.Terms...)
		}
	}
	return out
}

var (
	reSenior    = kw(`senior`, `sr\b\.?`, `manager`, `director`, `vice president`, `\bvp\b`, `head of`, `principal`, `chief`, `supervisor`, `lead\b`, `staff (engineer|accountant)`, `executive director`)
	reNotSenior = kw(`(account|case|care|community|social media|content|property|project|program|product|office|claims|benefits|(customer|client) success) manager`, `team lead\b`, `lead generation`)
	reIntern    = kw(`intern\b`, `internship`, `co-?op\b`, `externship`, `volunteer`, `unpaid`)
)

// Categorize returns a job type for a title, or "" if it doesn't fit any (senior roles excluded).
func Categorize(title string) string { return CategorizeWith(title, false) }

// CategorizeWith is Categorize with the option to keep senior and manager roles.
func CategorizeWith(title string, includeSenior bool) string {
	if reIntern.MatchString(title) {
		return ""
	}
	if !includeSenior && reSenior.MatchString(reNotSenior.ReplaceAllString(title, "")) {
		return ""
	}
	for _, d := range catDefs {
		if d.Re.MatchString(title) {
			return d.Name
		}
	}
	return ""
}

// reExcludeTitle is still used for the user's extra keywords: they skip senior roles.
var reExcludeTitle = reSenior

// ---------- remote & location ----------

var states = map[string]string{
	"alabama": "AL", "alaska": "AK", "arizona": "AZ", "arkansas": "AR", "california": "CA", "colorado": "CO", "connecticut": "CT",
	"delaware": "DE", "florida": "FL", "georgia": "GA", "hawaii": "HI", "idaho": "ID", "illinois": "IL", "indiana": "IN", "iowa": "IA",
	"kansas": "KS", "kentucky": "KY", "louisiana": "LA", "maine": "ME", "maryland": "MD", "massachusetts": "MA", "michigan": "MI",
	"minnesota": "MN", "mississippi": "MS", "missouri": "MO", "montana": "MT", "nebraska": "NE", "nevada": "NV", "new hampshire": "NH",
	"new jersey": "NJ", "new mexico": "NM", "new york": "NY", "north carolina": "NC", "north dakota": "ND", "ohio": "OH", "oklahoma": "OK",
	"oregon": "OR", "pennsylvania": "PA", "rhode island": "RI", "south carolina": "SC", "south dakota": "SD", "tennessee": "TN", "texas": "TX",
	"utah": "UT", "vermont": "VT", "virginia": "VA", "washington": "WA", "west virginia": "WV", "wisconsin": "WI", "wyoming": "WY",
	"district of columbia": "DC", "puerto rico": "PR",
}

var stateRes = func() map[string]*regexp.Regexp {
	m := map[string]*regexp.Regexp{}
	for name := range states {
		m[name] = regexp.MustCompile(`\b` + name + `\b`)
	}
	return m
}()

var stateAbbr = func() map[string]bool {
	m := map[string]bool{}
	for _, a := range states {
		m[a] = true
	}
	return m
}()

var (
	reRemote     = regexp.MustCompile(`(?i)\b(remote|virtual|work[- ]from[- ]home|wfh|telecommut|telework|anywhere in the (us|u\.s\.|united states)|home[- ]based|work at home)`)
	reHybrid     = regexp.MustCompile(`(?i)\bhybrid\b|\bon[- ]?site\b|\bin[- ]office\b`)
	reForeign    = regexp.MustCompile(`(?i)\b(canada|mexico|india|philippines|united kingdom|\buk\b|ireland|germany|poland|brazil|colombia|costa rica|argentina|south africa|australia|singapore|japan|china|spain|portugal|netherlands|france|romania|egypt|kenya|nigeria|jamaica|honduras|guatemala|el salvador|dominican|latam|emea|apac|europe)\b`)
	reUS         = regexp.MustCompile(`(?i)\b(united states|usa|u\.s\.a?\.?|\bus\b|nationwide|anywhere)`)
	reAbbrToken  = regexp.MustCompile(`(?:^|[\s,\-/(|;:])([A-Z]{2})(?:$|[\s,\-/)|;:])`)
	reStateLimit = regexp.MustCompile(`(?i)(eligible states|following states|must (reside|live) in|residents? of|approved states|hiring in the following|states? (we|where we) (can )?hire|not able to hire in|cannot hire in)`)
)

// statesIn returns US state codes mentioned in a location string.
func statesIn(loc string) map[string]bool {
	found := map[string]bool{}
	low := strings.ToLower(loc)
	for name, re := range stateRes {
		text := low
		if name == "virginia" {
			text = strings.ReplaceAll(low, "west virginia", "")
		}
		if name == "washington" {
			text = strings.ReplaceAll(text, "washington, d.c", "")
			text = strings.ReplaceAll(text, "washington dc", "")
		}
		if re.MatchString(text) {
			found[states[name]] = true
		}
	}
	// Split on separators so back-to-back codes like "US-FL | US-MI" are all read.
	for _, tok := range strings.FieldsFunc(loc, func(r rune) bool {
		return r == ' ' || r == ',' || r == '-' || r == '/' || r == '(' || r == ')' || r == '|' || r == ';' || r == ':' || r == '.'
	}) {
		if len(tok) == 2 && tok == strings.ToUpper(tok) && stateAbbr[tok] && tok != "US" {
			found[tok] = true
		}
	}
	return found
}

// LocationCheck decides whether a job is fully remote and open to someone in your state (Georgia by default).
// Returns scope ("US-wide" / your state's name / "N states (incl. XX)") and ok.
func LocationCheck(location string, remoteFlag bool, workplace string) (string, bool) {
	loc := strings.TrimSpace(location)
	wp := strings.ToLower(workplace)
	if strings.Contains(wp, "hybrid") || strings.Contains(wp, "onsite") || strings.Contains(wp, "on-site") || strings.Contains(wp, "on site") {
		return "", false
	}
	isRemote := remoteFlag || strings.Contains(wp, "remote") || reRemote.MatchString(loc)
	if !isRemote {
		return "", false
	}
	if reHybrid.MatchString(loc) {
		return "", false
	}
	st := statesIn(loc)
	if len(st) > 0 {
		h := HomeState()
		if st[h] {
			if len(st) == 1 {
				return HomeStateName(), true
			}
			return fmt.Sprintf("%d states (incl. %s)", len(st), h), true
		}
		// A list of several states without yours means you can't apply, even with a generic "US-Remote" tag.
		if len(st) >= 2 {
			return "", false
		}
		// Only other states listed. "Remote - US, Atlanta, GA" style already covered; "Remote (Any US) - HQ Austin, TX" is ambiguous.
		if regexp.MustCompile(`(?i)(any|all|anywhere in the) (us|u\.s\.|united states|states)|nationwide|us[- ]remote|remote[- ,(]+(us|usa|united states)\b`).MatchString(loc) {
			return "US-wide", true
		}
		return "", false
	}
	if reForeign.MatchString(loc) && !reUS.MatchString(loc) {
		return "", false
	}
	return "US-wide", true
}

// StateNote warns when the description restricts which states can apply and your state isn't mentioned.
func StateNote(desc string) string {
	loc := reStateLimit.FindStringIndex(desc)
	if loc == nil {
		return ""
	}
	end := loc[1] + 900
	if end > len(desc) {
		end = len(desc)
	}
	window := desc[loc[0]:end]
	if homeRe().MatchString(window) {
		return ""
	}
	return "Only some states can apply — check that " + HomeStateName() + " is eligible"
}

// ---------- pay ----------

var (
	reMoney = regexp.MustCompile(`(?i)\$\s?(\d{1,3}(?:,\d{3})+|\d+)(\.\d{1,2})?\s?(k)?(?:\s*(?:-|–|—|to|and)\s*(?:usd\s*)?\$?\s?(\d{1,3}(?:,\d{3})+|\d+)(\.\d{1,2})?\s?(k)?)?`)
	reHour  = regexp.MustCompile(`(?i)^.{0,40}?(per hour|an hour|/\s?hr|/\s?hour|hourly|\bhr\b|p/h)`)
	reYear  = regexp.MustCompile(`(?i)^.{0,40}?(per year|a year|annual|/\s?yr|/\s?year|yearly|salary|per annum)`)
	rePayCx = regexp.MustCompile(`(?i)(pay|salary|compensation|wage|rate|range|earn|hourly|base|starting|\bhr\b)`)
)

func toNum(s, dec, k string) float64 {
	f, _ := strconv.ParseFloat(strings.ReplaceAll(s, ",", "")+dec, 64)
	if k != "" {
		f *= 1000
	}
	return f
}

func fmtMoney(f float64, hourly bool) string {
	if hourly {
		if f == float64(int(f)) {
			return "$" + strconv.Itoa(int(f))
		}
		return "$" + strconv.FormatFloat(f, 'f', 2, 64)
	}
	i := int(f + 0.5)
	s := strconv.Itoa(i)
	out := ""
	for len(s) > 3 {
		out = "," + s[len(s)-3:] + out
		s = s[:len(s)-3]
	}
	return "$" + s + out
}

// ParsePay finds a believable pay figure/range in text. Returns "" if none.
func ParsePay(text string) string {
	type cand struct {
		s     string
		score int
	}
	var best *cand
	for _, m := range reMoney.FindAllStringSubmatchIndex(text, -1) {
		g := func(i int) string {
			if m[2*i] < 0 {
				return ""
			}
			return text[m[2*i]:m[2*i+1]]
		}
		lo := toNum(g(1), g(2), g(3))
		hi := 0.0
		if g(4) != "" {
			hi = toNum(g(4), g(5), g(6))
			if g(3) != "" && g(6) == "" && hi < 1000 {
				hi *= 1000
			}
		}
		after := text[m[1]:min(len(text), m[1]+45)]
		before := text[max(0, m[0]-60):m[0]]
		hourly := reHour.MatchString(after)
		yearly := reYear.MatchString(after) || regexp.MustCompile(`(?i)(salary|annual)`).MatchString(before)
		if !hourly && !yearly {
			if lo >= 8 && lo <= 150 {
				hourly = true
			} else if lo >= 18000 {
				yearly = true
			}
		}
		ok := func(v float64) bool {
			if v == 0 {
				return true
			}
			if hourly {
				return v >= 7.25 && v <= 150
			}
			return v >= 15000 && v <= 400000
		}
		if !(hourly || yearly) || !ok(lo) || !ok(hi) || (hi != 0 && hi < lo) {
			continue
		}
		if strings.Contains(strings.ToLower(after[:min(len(after), 15)]), "bonus") || regexp.MustCompile(`(?i)(bonus|stipend|reimburse|referral|tuition|allowance|401|match|fee)\W*$`).MatchString(before) {
			continue
		}
		unit := "/yr"
		if hourly {
			unit = "/hr"
		}
		s := fmtMoney(lo, hourly)
		if hi != 0 && hi != lo {
			s += "–" + fmtMoney(hi, hourly)
		}
		s += unit
		score := 1
		if rePayCx.MatchString(before) {
			score += 2
		}
		if hi != 0 {
			score++
		}
		if best == nil || score > best.score {
			best = &cand{s, score}
		}
	}
	if best == nil {
		return ""
	}
	return best.s
}

// FormatRange formats min/max numbers given by a job feed.
func FormatRange(lo, hi float64, interval string) string {
	if lo <= 0 && hi <= 0 {
		return ""
	}
	iv := strings.ToLower(interval)
	hourly := strings.Contains(iv, "hour") || (iv == "" && lo > 0 && lo < 200)
	if lo <= 0 {
		lo = hi
	}
	s := fmtMoney(lo, hourly)
	if hi > 0 && hi != lo {
		s += "–" + fmtMoney(hi, hourly)
	}
	if hourly {
		return s + "/hr"
	}
	return s + "/yr"
}

// ---------- degree ----------

var (
	reDegreeReq  = regexp.MustCompile(`(?i)(bachelor'?s?|associate'?s? degree|b\.?a\.?/b\.?s\.?|4[- ]year degree|college degree|degree (is )?required|degree in)`)
	reDegreeAlt  = regexp.MustCompile(`(?i)(or equivalent (work )?experience|or equivalent combination|degree (is )?preferred|preferred:? .{0,40}degree|in lieu of (a )?degree|degree or equivalent)`)
	reHighSchool = regexp.MustCompile(`(?i)(high school diploma|\bged\b|high school education|hs diploma|no degree)`)
)

func DegreeStatus(desc string) string {
	switch {
	case reDegreeReq.MatchString(desc) && !reDegreeAlt.MatchString(desc):
		return "Degree required"
	case reDegreeReq.MatchString(desc):
		return "Degree preferred / or experience"
	case reHighSchool.MatchString(desc):
		return "No degree required"
	}
	return "Degree not stated"
}

// ---------- scams ----------

var reScam = regexp.MustCompile(`(?i)(telegram|whatsapp|signal app|google hangouts|starter kit|purchase (your own )?equipment|buy (your own )?equipment|send (you )?a check|deposit (the|a) check|cashier'?s check|reship|package forwarding|commission[- ]only|unlimited earning|be your own boss|mlm|network marketing|pay (a|the) (training )?fee|registration fee|no interview|crypto|bitcoin|gift cards?|onlyfans|fansly|fan chat|chatter for (creators|models)|adult (content|entertainment)|\(18\+\))`)

func ScamReason(text string) string {
	if m := reScam.FindString(text); m != "" {
		return "mentions “" + m + "”"
	}
	return ""
}

// ---------- text helpers ----------

var reTags = regexp.MustCompile(`(?s)<[^>]*>`)
var reSpace = regexp.MustCompile(`\s+`)

func StripHTML(s string) string {
	s = html.UnescapeString(s) // feeds sometimes double-escape
	s = regexp.MustCompile(`(?i)<\s*(br|/p|/li|/div|/h\d)[^>]*>`).ReplaceAllString(s, "\n")
	s = reTags.ReplaceAllString(s, " ")
	s = html.UnescapeString(s)
	return strings.TrimSpace(reSpace.ReplaceAllString(s, " "))
}

// ParseWorkdayPosted turns "Posted 3 Days Ago" into a time.
func ParseWorkdayPosted(s string, now time.Time) time.Time {
	l := strings.ToLower(s)
	switch {
	case strings.Contains(l, "today"):
		return now
	case strings.Contains(l, "yesterday"):
		return now.AddDate(0, 0, -1)
	case strings.Contains(l, "30+"):
		return now.AddDate(0, 0, -31)
	}
	if m := regexp.MustCompile(`(\d+)\+?\s*day`).FindStringSubmatch(l); m != nil {
		n, _ := strconv.Atoi(m[1])
		return now.AddDate(0, 0, -n)
	}
	return time.Time{}
}

func ParseAnyTime(s string) time.Time {
	s = strings.TrimSpace(s)
	if s == "" {
		return time.Time{}
	}
	if n, err := strconv.ParseInt(s, 10, 64); err == nil {
		if n > 1e12 {
			return time.UnixMilli(n)
		}
		return time.Unix(n, 0)
	}
	layouts := []string{time.RFC3339Nano, time.RFC3339, "2006-01-02T15:04:05", "2006-01-02T15:04:05.000Z0700", "2006-01-02 15:04:05", "2006-01-02",
		"Mon, 02 Jan 2006 15:04:05 -0700", "Mon, 02 Jan 2006 15:04:05 MST", "01/02/2006", "January 2, 2006", "Jan 2, 2006", "2006-01-02T15:04:05Z0700"}
	for _, l := range layouts {
		if t, err := time.Parse(l, s); err == nil {
			return t
		}
	}
	if len(s) >= 10 {
		if t, err := time.Parse("2006-01-02", s[:10]); err == nil {
			return t
		}
	}
	return time.Time{}
}

var reFirstNum = regexp.MustCompile(`\$([\d,]+(?:\.\d+)?)`)

// PayHourly turns a pay label like "$45,000–$55,000/yr" into an hourly figure (lower end) for filtering.
func PayHourly(pay string) float64 {
	m := reFirstNum.FindStringSubmatch(pay)
	if m == nil {
		return 0
	}
	v, _ := strconv.ParseFloat(strings.ReplaceAll(m[1], ",", ""), 64)
	if strings.HasSuffix(pay, "/yr") {
		v /= 2080
	}
	return float64(int(v*100+0.5)) / 100
}

var reSnippetStart = regexp.MustCompile(`(?i)(job summary|position summary|position overview|role overview|job overview|about the (role|job|position|opportunity)|overview|what you('|’)?ll do|what you will do|responsibilities|job description|the role|primary duties)`)

// Snippet picks a short, readable piece of the description to preview in the app.
func Snippet(desc string) string {
	d := strings.TrimSpace(desc)
	if loc := reSnippetStart.FindStringIndex(d); loc != nil && loc[0] < len(d)-200 {
		d = d[loc[0]:]
	}
	r := []rune(d)
	if len(r) > 650 {
		cut := string(r[:650])
		if i := strings.LastIndex(cut, ". "); i > 300 {
			cut = cut[:i+1]
		}
		return cut + " …"
	}
	return d
}

// FormatPeriodRange formats a pay range given with a period such as "hourly", "monthly", "yearly",
// converting monthly, weekly and daily figures to yearly.
func FormatPeriodRange(lo, hi float64, period string) string {
	p := strings.ToLower(period)
	switch {
	case strings.Contains(p, "hour"):
		return FormatRange(lo, hi, "hour")
	case strings.Contains(p, "month"):
		return FormatRange(lo*12, hi*12, "year")
	case strings.Contains(p, "week"):
		return FormatRange(lo*52, hi*52, "year")
	case strings.Contains(p, "day"):
		return FormatRange(lo*260, hi*260, "year")
	case p == "":
		return FormatRange(lo, hi, "")
	}
	return FormatRange(lo, hi, "year")
}

// ---------- closed postings & scam scoring (1.6) ----------

var reClosed = regexp.MustCompile(`(?i)(no longer accepting applications|no longer accepting applicants|position has been filled|this (job|position|posting|requisition) (has )?(expired|closed|been closed|is closed|is no longer available)|job (posting )?is no longer available|posting has expired|applications? (are|is) (now )?closed|this job has been filled)`)

// ClosedReason reports a posting that says it's no longer open.
func ClosedReason(desc string) string {
	if m := reClosed.FindString(desc); m != "" {
		return "says “" + m + "”"
	}
	return ""
}

var scamSignals = []struct {
	re     *regexp.Regexp
	weight int
	why    string
}{
	{regexp.MustCompile(`(?i)(interview|recruiter|hiring manager|contact|reach out|message)[^.]{0,60}\b(telegram|whatsapp|signal app|google hangouts|wire app)\b|\b(telegram|whatsapp|google hangouts|wire app)\b[^.]{0,40}(interview|recruiter|hiring manager)|interview (will be )?(conducted )?(via|over|by) (text|chat|im|instant message)`), 3, "interviews over chat apps"},
	{regexp.MustCompile(`(?i)(send (you )?a check|deposit (the|a|your) check|cashier'?s check|mobile deposit|reimburse(d)? (you )?for (your )?equipment)`), 3, "check-deposit scheme"},
	{regexp.MustCompile(`(?i)(purchase|buy) (your own |the |necessary )?(equipment|software|laptop|supplies|gift cards?)`), 3, "asks you to buy equipment"},
	{regexp.MustCompile(`(?i)(starter kit|training fee|registration fee|application fee|pay (a|the|for) (training|certification|background check|onboarding)|processing fee)`), 3, "asks you to pay fees"},
	{regexp.MustCompile(`(?i)(reship|package (handler|forwarding|inspector)|parcel forwarding|receive packages)`), 3, "package reshipping"},
	{regexp.MustCompile(`(?i)(paid|pay you|payment|salary|wages|compensation|receive|send)[^.]{0,40}\b(western union|moneygram|zelle|cash ?app|bitcoin|gift cards?)\b`), 2, "unusual payment methods"},
	{regexp.MustCompile(`(?i)(send|provide|submit|share|email|text)( us| me)? (your|a copy of your|a photo of your) (social security number|ssn|bank (account|routing)( number| details| information)?|driver'?s license|credit card)`), 3, "asks for ID or bank info up front"},
	{regexp.MustCompile(`(?i)\b[\w.+-]+@(gmail|yahoo|outlook|hotmail|aol|icloud|proton(mail)?)\.(com|me)\b`), 2, "recruiter uses a personal email"},
	{regexp.MustCompile(`(?i)(no interview( required| needed)?|hired (on the spot|immediately)|start (today|immediately) and (earn|get paid))`), 2, "no real hiring process"},
	{regexp.MustCompile(`(?i)(commission[- ]only|unlimited (earning|income)|be your own boss|financial freedom|network marketing|\bmlm\b|residual income|recruit (others|your friends))`), 2, "commission-only or MLM"},
	{regexp.MustCompile(`(?i)(mystery shopper|envelope stuffing|assembl(e|ing) products at home|typing captchas?|paid to (like|watch|click))`), 3, "classic work-from-home scam"},
	{regexp.MustCompile(`(?i)(onlyfans|fansly|fan chat|chatter for (creators|models)|adult (content|entertainment)|\(18\+\))`), 3, "adult content work"},
	{regexp.MustCompile(`(?i)(text (us|me|our (recruiter|hiring manager)) (at|on)|contact (us|me) (on|via) (whatsapp|telegram))`), 3, "asks you to text a number"},
}

// ScamCheck scores a job-board listing against common job-scam signs. It returns the reasons
// when the score is high enough to drop the listing.
func ScamCheck(title, desc, company, pay, category string) string {
	score, why := scamScore(title, desc, company, pay, category)
	if score >= 3 {
		return strings.Join(why, ", ")
	}
	return ""
}

// ScamPoints is the scam score (0 = no warning signs); 3 or more drops the listing.
func ScamPoints(title, desc, company, pay, category string) int {
	s, _ := scamScore(title, desc, company, pay, category)
	return s
}

func scamScore(title, desc, company, pay, category string) (int, []string) {
	text := title + " \n " + desc
	score := 0
	var why []string
	for _, s := range scamSignals {
		if s.re.MatchString(text) {
			score += s.weight
			why = append(why, s.why)
		}
	}
	if UnrealisticPay(pay) {
		score += 3
		why = append(why, "made-up pay range")
	}
	// Entry-level work promising unrealistic pay.
	if h := PayHourly(pay); !regexp.MustCompile(`(?i)senior|lead|engineer|manager|bilingual|licensed|certified|nurse|coder`).MatchString(title) {
		entry := category == CatData || regexp.MustCompile(`(?i)entry[- ]level|no experience|data entry|typist|clerk`).MatchString(title)
		switch {
		case entry && h >= 40:
			score += 3
			why = append(why, "unrealistic pay for entry-level work")
		case h >= 40 && (category == CatService || category == CatAI):
			score += 2
			why = append(why, "unrealistic pay for entry-level work")
		}
	}
	// Pay advertised in the title ("Data Entry Clerk $45 per Hour") is a common bait pattern.
	if regexp.MustCompile(`\$\s?\d`).MatchString(title) {
		score++
		why = append(why, "pay in the job title")
	}
	// Generic, nameless "companies".
	if regexp.MustCompile(`(?i)^(remote|work from home|wfh|online|data entry|hiring|jobs?|careers?|staffing)( (jobs?|work|hiring|now|inc|llc|company|solutions|team))*\.?$`).MatchString(strings.TrimSpace(company)) {
		score += 2
		why = append(why, "no real company name")
	}
	return score, why
}

// ---------- titles & locations (1.6.5) ----------

var (
	reTitleJunk  = regexp.MustCompile(`(?i)^\s*(job posting title|job title|position title|title)\s*[:\-–]*\s*`)
	reTitleDash  = regexp.MustCompile(`\s*-{2,}\s*`)
	reTitleOnly  = regexp.MustCompile(`(?i)([A-Za-z ,/&]+?)\s+(only|residents( only)?)\b`)
	reLocUSCodes = regexp.MustCompile(`\bUS-([A-Z]{2})\b`)
)

// CleanTitle removes hiring-system clutter like "Job Posting Title" and "---".
func CleanTitle(t string) string {
	t = reTitleJunk.ReplaceAllString(strings.TrimSpace(t), "")
	t = reTitleDash.ReplaceAllString(t, " – ")
	t = strings.TrimSpace(strings.Trim(t, "–- "))
	// "Remote – Customer Service Rep" → "Customer Service Rep (Remote)"
	if low := strings.ToLower(t); strings.HasPrefix(low, "remote – ") {
		t = t[len("remote – "):] + " (Remote)"
	}
	return strings.Join(strings.Fields(t), " ")
}

// Regions named in job titles, and the states each covers. A sales territory named after one usually means living there.
var titleRegions = []struct {
	re     *regexp.Regexp
	states string
}{
	{regexp.MustCompile(`(?i)\b(southeast(ern)?|south east|southern|the south)\b`), "AL AR FL GA KY LA MS NC SC TN VA WV"},
	{regexp.MustCompile(`(?i)\b(east coast|eastern)\b`), "ME NH VT MA RI CT NY NJ PA DE MD DC VA NC SC GA FL WV"},
	{regexp.MustCompile(`(?i)\b(mid[- ]?atlantic|dmv area)\b`), "NY NJ PA DE MD DC VA WV"},
	{regexp.MustCompile(`(?i)\b(new england)\b`), "CT ME MA NH RI VT"},
	{regexp.MustCompile(`(?i)\b(northeast(ern)?|north east)\b`), "CT ME MA NH RI VT NY NJ PA"},
	{regexp.MustCompile(`(?i)\b(tri[- ]?state|new york metro)\b`), "NY NJ CT"},
	{regexp.MustCompile(`(?i)\b(midwest(ern)?|great lakes|upper midwest|north central|great plains)\b`), "IL IN IA KS MI MN MO NE ND OH SD WI"},
	{regexp.MustCompile(`(?i)\b(southwest(ern)?)\b`), "AZ NM TX OK NV"},
	{regexp.MustCompile(`(?i)\b(south central)\b`), "TX OK AR LA"},
	{regexp.MustCompile(`(?i)\b(pacific northwest|pnw|northwest)\b`), "WA OR ID"},
	{regexp.MustCompile(`(?i)\b(west coast)\b`), "WA OR CA"},
	{regexp.MustCompile(`(?i)\b(bay area|socal|norcal)\b`), "CA"},
	{regexp.MustCompile(`(?i)\b(mountain west|rocky mountains?)\b`), "CO UT WY MT ID NV AZ NM"},
}

// TitleExcludesHome reports a title that limits the job to places that don't include your state:
// "… – TX, TN, PA, MI, FL Only", "Account Executive - Florida", "Mid-Atlantic Account Executive".
func TitleExcludesHome(title string) bool {
	h := HomeState()
	inRegion, outRegion := false, false
	for _, r := range titleRegions {
		if r.re.MatchString(title) {
			if strings.Contains(" "+r.states+" ", " "+h+" ") {
				inRegion = true
			} else {
				outRegion = true
			}
		}
	}
	if inRegion {
		return false
	}
	for _, m := range reTitleOnly.FindAllStringSubmatch(title, -1) {
		st := statesIn(m[1])
		if len(st) > 0 && !st[h] {
			return true
		}
	}
	if outRegion {
		return true
	}
	// A title segment that is just a state's name, e.g. "FACTS Account Executive- Florida" or "(Texas)".
	segs := regexp.MustCompile(`\s*(?:-|–|—|\||\(|\)|,|:|/)\s*`).Split(title, -1)
	for _, seg := range segs {
		if strings.TrimSpace(seg) == h || homeNameRe().MatchString(seg) {
			return false
		}
	}
	for _, seg := range segs {
		seg = strings.TrimSuffix(strings.TrimSuffix(strings.TrimSpace(seg), " Only"), " only")
		seg = strings.TrimSpace(seg)
		if seg == "" {
			continue
		}
		low := strings.ToLower(seg)
		if code, ok := states[low]; ok && code != h {
			return true
		}
		if len(seg) == 2 && stateAbbr[seg] && seg != h && seg != "US" && seg != "IT" {
			return true
		}
	}
	return false
}

// TitleExcludesGeorgia is kept for older tests; it checks against your chosen state.
func TitleExcludesGeorgia(title string) bool { return TitleExcludesHome(title) }

// UnrealisticPay spots made-up ranges like "$75,000–$950,000/yr".
func UnrealisticPay(pay string) bool {
	m := reMoney.FindStringSubmatch(pay)
	if m == nil || m[4] == "" {
		return false
	}
	lo, hi := toNum(m[1], m[2], m[3]), toNum(m[4], m[5], m[6])
	if lo <= 0 || hi <= lo {
		return false
	}
	return hi/lo > 4 || hi > 600000
}

// ShortLocation turns long lists like "US-Remote | US-AZ | US-AR | …" into "Remote · 24 states (incl. GA)" (your state).
func ShortLocation(loc string) string {
	codes := map[string]bool{}
	for _, m := range reLocUSCodes.FindAllStringSubmatch(loc, -1) {
		if stateAbbr[m[1]] && m[1] != "US" {
			codes[m[1]] = true
		}
	}
	if len(codes) < 4 {
		return loc
	}
	out := fmt.Sprintf("Remote · %d states", len(codes))
	if h := HomeState(); codes[h] {
		out += " (incl. " + h + ")"
	}
	return out
}

// ---------- your state (1.8) ----------

var (
	homeMu    sync.RWMutex
	homeState = "GA"
)

// SetHomeState chooses the state whose residents must be able to apply (two-letter code).
func SetHomeState(code string) {
	code = strings.ToUpper(strings.TrimSpace(code))
	if !stateAbbr[code] || code == "US" {
		code = "GA"
	}
	homeMu.Lock()
	homeState = code
	homeMu.Unlock()
}

func HomeState() string {
	homeMu.RLock()
	defer homeMu.RUnlock()
	return homeState
}

// HomeStateName is the full name, e.g. "Georgia".
func HomeStateName() string {
	h := HomeState()
	for name, code := range states {
		if code == h {
			return strings.Title(name)
		}
	}
	return h
}

func homeNameRe() *regexp.Regexp {
	return regexp.MustCompile(`(?i)\b` + regexp.QuoteMeta(strings.ToLower(HomeStateName())) + `\b`)
}

// homeRe matches your state's name or its two-letter code.
func homeRe() *regexp.Regexp {
	return regexp.MustCompile(`(?i)\b` + regexp.QuoteMeta(strings.ToLower(HomeStateName())) + `\b|\b` + HomeState() + `\b`)
}

package main

import (
	"html"
	"regexp"
	"strconv"
	"strings"
	"time"
)

// Category names shown in the app, in display order.
const (
	CatData     = "Data entry & admin"
	CatService  = "Customer service & support"
	CatHealth   = "Healthcare admin & billing"
	CatInsClaim = "Insurance claims & benefits"
	CatExtra    = "My extra keywords"
)

var AllCategories = []string{CatData, CatService, CatHealth, CatInsClaim}

func kw(words ...string) *regexp.Regexp {
	return regexp.MustCompile(`(?i)\b(` + strings.Join(words, "|") + `)`)
}

var (
	reHealth = kw(`medical bill`, `billing (specialist|representative|rep|coordinator|associate|analyst)`, `medical cod`, `coding specialist`,
		`medical records?`, `health information`, `insurance verification`, `benefits? verification`, `prior auth`, `authorization`,
		`patient (access|registration|service|engagement|account|financial|intake|care coordinator|scheduler|experience)`, `scheduler`, `scheduling`,
		`intake`, `referral`, `revenue cycle`, `reimbursement`, `eligibility`, `enrollment`, `pharmacy tech`, `care coordinator`,
		`medical receptionist`, `denials?`, `cash posting`, `payment posting`, `medical claims?`, `health ?care (claims|admin)`, `utilization`, `credentialing`)
	reClaims = kw(`claims?`, `adjuster`, `examiner`, `benefits? (specialist|analyst|administrator|coordinator|associate|representative|advisor)`,
		`\bpip\b`, `policy ?(service|holder)`, `underwriting (assistant|technician|associate)`, `subrogation`, `fnol`, `first notice of loss`,
		`loss (specialist|representative)`, `retirement plan`, `401\(?k\)?`, `insurance (specialist|representative|associate|coordinator|processor|service)`, `licensed insurance`)
	reService = kw(`customer (service|support|care|experience|success associate|solutions)`, `call cent`, `contact cent`, `member (service|support|advocate|experience)`,
		`client (service|support|care)`, `service (representative|rep|associate|agent|advisor|specialist)`, `support (specialist|representative|rep|associate|agent|advocate)`,
		`chat (support|agent)`, `help ?desk`, `service desk`, `technical support`, `tech support`, `retention (specialist|agent)`, `guest (service|relations)`,
		`care (advocate|representative)`, `consumer (advocate|care)`, `cx (associate|specialist|agent)`, `account (representative|specialist)`, `collections? (specialist|representative|agent)`)
	reData = kw(`data entry`, `administrative`, `admin(istrator)? assistant`, `office (assistant|coordinator|clerk|administrator)`, `clerk`, `receptionist`,
		`virtual assistant`, `executive assistant`, `transcription`, `transcriptionist`, `typist`, `records (specialist|clerk|coordinator)`,
		`document(ation)? (specialist|processor|clerk|control)`, `back office`, `operations (assistant|associate|specialist|coordinator)`,
		`processing (specialist|associate|clerk)`, `processor`, `data (specialist|coordinator|associate|processor)`, `quality (reviewer|auditor)`, `mail ?room`, `indexing`)
	reExcludeTitle = kw(`senior`, `sr\.?`, `manager`, `director`, `vice president`, `\bvp\b`, `head of`, `principal`, `engineer`, `developer`, `architect`,
		`scientist`, `attorney`, `counsel\b`, `nurse`, `\brn\b`, `\blpn\b`, `physician`, `pharmacist`, `therapist`, `clinician`, `dentist`, `supervisor`,
		`account executive`, `sales executive`, `software`, `intern\b`, `internship`, `chief`, `actuar`)
)

// Categorize returns a category for a job title or "" if it isn't one of the user's job types.
func Categorize(title string) string {
	t := title
	if reExcludeTitle.MatchString(t) {
		return ""
	}
	switch {
	case reHealth.MatchString(t):
		return CatHealth
	case reClaims.MatchString(t):
		return CatInsClaim
	case reService.MatchString(t):
		return CatService
	case reData.MatchString(t):
		return CatData
	}
	return ""
}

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
	for _, m := range reAbbrToken.FindAllStringSubmatch(" "+loc+" ", -1) {
		if stateAbbr[m[1]] && m[1] != "US" {
			found[m[1]] = true
		}
	}
	return found
}

// LocationCheck decides whether a job is fully remote and open to someone in Georgia.
// Returns scope ("US-wide" / "Georgia") and ok.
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
		if st["GA"] {
			if len(st) == 1 {
				return "Georgia", true
			}
			return "US (incl. GA)", true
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

// StateNote warns when the description restricts which states can apply and Georgia isn't mentioned.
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
	if regexp.MustCompile(`(?i)\bgeorgia\b|\bGA\b`).MatchString(window) {
		return ""
	}
	return "Only some states can apply — check that Georgia is eligible"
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

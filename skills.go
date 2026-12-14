package main

import (
	"archive/zip"
	"bytes"
	"io"
	"regexp"
	"sort"
	"strings"
)

// Skills the app looks for in job descriptions and in the user's resume.
// Each entry: display name -> pattern (case-insensitive, word boundaries added).
var skillDefs = [][2]string{
	// software & tools
	{"Microsoft Office", `microsoft office|ms office|office 365|microsoft 365`},
	{"Excel", `excel`}, {"Word", `microsoft word|ms word`}, {"Outlook", `outlook`},
	{"Google Workspace", `google workspace|g suite|google sheets|google docs`},
	{"Salesforce", `salesforce`}, {"Zendesk", `zendesk`}, {"Freshdesk", `freshdesk`}, {"ServiceNow", `servicenow`},
	{"HubSpot", `hubspot`}, {"Intercom", `intercom`}, {"Gorgias", `gorgias`}, {"Kustomer", `kustomer`},
	{"CRM software", `crm`}, {"Ticketing systems", `ticketing (system|software|tool)s?|help ?desk software`},
	{"Five9", `five9`}, {"Genesys", `genesys`}, {"Avaya", `avaya`}, {"RingCentral", `ringcentral`},
	{"QuickBooks", `quickbooks`}, {"SAP", `sap`}, {"Workday", `workday`},
	{"Epic", `epic`}, {"Cerner", `cerner|oracle health`}, {"athenahealth", `athena(health|one)?`}, {"eClinicalWorks", `eclinicalworks|ecw`},
	{"EHR/EMR", `ehr|emr|electronic (health|medical) records?`},
	{"Guidewire", `guidewire`}, {"Duck Creek", `duck creek`}, {"Xactimate", `xactimate`},
	// healthcare admin
	{"ICD-10", `icd-?10`}, {"CPT", `cpt`}, {"HCPCS", `hcpcs`}, {"HIPAA", `hipaa`}, {"Medical terminology", `medical terminology`},
	{"Prior authorization", `prior auth(orization)?s?|pre-?authorization`}, {"Insurance verification", `insurance verification|verify(ing)? insurance|benefits? verification`},
	{"Eligibility", `eligibility`}, {"Medical billing", `medical billing`}, {"Medical coding", `medical coding|coding specialist|certified coder`},
	{"Denials & appeals", `denials?|appeals?`}, {"EOBs", `eob|explanation of benefits`}, {"Revenue cycle", `revenue cycle|rcm`},
	{"Medicare", `medicare`}, {"Medicaid", `medicaid`}, {"Patient registration", `patient registration|patient intake|registration`},
	{"Scheduling", `scheduling|schedule appointments|appointment setting`}, {"CPC certification", `cpc|ccs|rhit|rhia|cpb`},
	// insurance
	{"Property & casualty license", `property (and|&) casualty|p&c|2-?20 license|adjuster'?s? license|all lines adjuster`},
	{"Life & health license", `life (and|&) health|2-?15 license|2-?40 license`},
	{"Claims handling", `claims? (handling|processing|adjusting|review)|process(ing)? claims|adjudicat`},
	{"Auto claims", `auto claims|automobile claims|vehicle claims`}, {"Workers' compensation", `workers'? comp(ensation)?`},
	{"PIP", `pip|personal injury protection`}, {"Subrogation", `subrogation`}, {"Underwriting", `underwriting`},
	{"Policy servicing", `policy (service|servicing|changes)|endorsements?`}, {"FNOL", `fnol|first notice of loss`},
	{"Benefits administration", `benefits? administration|open enrollment|cobra|401\(?k\)?`},
	// customer service
	{"Call center", `call cent(er|re)|contact cent(er|re)`}, {"Inbound calls", `inbound (calls|phone)`}, {"Outbound calls", `outbound (calls|phone)`},
	{"High call volume", `high (call )?volume`}, {"De-escalation", `de-?escalat`}, {"Chat & email support", `chat support|live chat|email support|chat and email`},
	{"Troubleshooting", `troubleshoot`}, {"Technical support", `technical support|tech support`}, {"Sales", `sales|upsell|cross-?sell`},
	{"Retention", `retention|save (the )?account`}, {"Collections", `collections?`}, {"KPIs & metrics", `kpis?|aht|csat|nps|average handle time`},
	{"Bilingual (Spanish)", `bilingual|spanish`},
	// data & admin
	{"Data entry", `data entry`}, {"Typing speed", `typing|wpm|words per minute`}, {"10-key", `10-?key|ten-?key`},
	{"Transcription", `transcription|transcribe`}, {"Document management", `document management|filing|scanning documents|records management`},
	{"Accounts payable", `accounts payable|a/p`}, {"Accounts receivable", `accounts receivable|a/r`}, {"Billing & invoicing", `invoic(e|ing)|billing`},
	{"Bookkeeping", `bookkeeping|reconcil`}, {"Payroll", `payroll`}, {"Calendar management", `calendar management|manage calendars?|travel arrangements`},
	{"Administrative support", `administrative support|office administration|clerical`},
}

var skillRes = func() []*regexp.Regexp {
	out := make([]*regexp.Regexp, len(skillDefs))
	for i, d := range skillDefs {
		out[i] = regexp.MustCompile(`(?i)\b(` + d[1] + `)(\b|\W|$)`)
	}
	return out
}()

// FindSkills lists the known skills mentioned in a text.
func FindSkills(text string) []string {
	var out []string
	for i, re := range skillRes {
		name := skillDefs[i][0]
		// "Epic" and "SAP" are common words in other senses; need a nearby hint.
		if name == "Epic" && !regexp.MustCompile(`(?i)\bepic\b.{0,40}(system|emr|ehr|software|experience|certif|cadence|prelude|resolute)|(experience|knowledge|proficien\w*) (in|with) epic\b`).MatchString(text) {
			continue
		}
		if re.MatchString(text) {
			out = append(out, name)
		}
	}
	sort.Strings(out)
	return out
}

// ResumeText pulls plain text out of a resume file (.docx, .txt, .rtf, .md or .html).
func ResumeText(name string, data []byte) (string, error) {
	low := strings.ToLower(name)
	switch {
	case strings.HasSuffix(low, ".docx"):
		zr, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
		if err != nil {
			return "", err
		}
		for _, f := range zr.File {
			if f.Name == "word/document.xml" {
				rc, err := f.Open()
				if err != nil {
					return "", err
				}
				b, _ := io.ReadAll(rc)
				rc.Close()
				x := regexp.MustCompile(`</w:p>|<w:br/>|<w:tab/>`).ReplaceAllString(string(b), "\n")
				return StripHTML(x), nil
			}
		}
		return "", errNoText
	case strings.HasSuffix(low, ".rtf"):
		s := regexp.MustCompile(`\\[a-z]+-?\d* ?|[{}]`).ReplaceAllString(string(data), " ")
		return reSpace.ReplaceAllString(s, " "), nil
	case strings.HasSuffix(low, ".html"), strings.HasSuffix(low, ".htm"):
		return StripHTML(string(data)), nil
	case strings.HasSuffix(low, ".pdf"):
		return "", errPDF
	}
	return string(data), nil
}

type textErr string

func (e textErr) Error() string { return string(e) }

const (
	errNoText = textErr("couldn't find any text in that file")
	errPDF    = textErr("PDF files can't be read here. Open the PDF, select all the text, copy it, and paste it into the box instead. Or upload the Word (.docx) version")
)

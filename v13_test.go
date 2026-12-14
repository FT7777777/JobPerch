package main

import (
	"archive/zip"
	"bytes"
	"reflect"
	"testing"
)

func TestFindSkills(t *testing.T) {
	desc := "Answer inbound calls in a high volume call center. Verify insurance and eligibility, knowledge of ICD-10 and CPT. Experience with Epic EMR preferred. Excel and Salesforce. Excellent attitude, ASAP start, 401(k) match."
	got := FindSkills(desc)
	want := []string{"Benefits administration", "CPT", "Call center", "CRM software", "EHR/EMR", "Eligibility", "Epic", "Excel", "High call volume", "ICD-10", "Inbound calls", "Insurance verification", "Salesforce"}
	_ = want
	has := map[string]bool{}
	for _, g := range got {
		has[g] = true
	}
	for _, w := range []string{"Call center", "ICD-10", "CPT", "Epic", "Excel", "Salesforce", "Inbound calls", "High call volume", "EHR/EMR", "Eligibility", "Benefits administration"} {
		if !has[w] {
			t.Errorf("missing %s in %v", w, got)
		}
	}
	if has["SAP"] {
		t.Error("ASAP matched SAP")
	}
	if len(FindSkills("This is an epic opportunity")) != 0 {
		t.Errorf("epic false positive: %v", FindSkills("This is an epic opportunity"))
	}
}

func TestResumeDocx(t *testing.T) {
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	w, _ := zw.Create("word/document.xml")
	w.Write([]byte(`<w:document><w:body><w:p><w:r><w:t>Skills: Data Entry, 10-key, Microsoft Office</w:t></w:r></w:p><w:p><w:r><w:t>Call center representative</w:t></w:r></w:p></w:body></w:document>`))
	zw.Close()
	text, err := ResumeText("Resume.docx", buf.Bytes())
	if err != nil {
		t.Fatal(err)
	}
	got := FindSkills(text)
	want := []string{"10-key", "Call center", "Data entry", "Microsoft Office"}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("%v", got)
	}
	if _, err := ResumeText("x.pdf", []byte("%PDF")); err != errPDF {
		t.Error("pdf should explain")
	}
}
